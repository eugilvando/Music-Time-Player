import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../infrastructure/lastfm.dart';
import '../persistence/library_store.dart';

/// Disposable, read-only service data, separate from local favorites/history.
class LastFmProfileIndex extends ChangeNotifier {
  LastFmProfileIndex(this.preferences, this.store, {required this.api});
  final SharedPreferences preferences;
  final LibraryStore store;
  final Future<LastFmClient> Function() api;
  Timer? _timer;
  Future<void>? _pending;
  bool _disposed = false;
  bool running = false;
  bool suspended = false;
  String status = 'Aguardando inicialização';
  DateTime? updatedAt;
  Map<String, int> counts = {};
  String get user =>
      (preferences.getString('lastfm.profile_user') ?? '').trim();
  bool get offline =>
      (preferences.getBool('visual.offline_only') ?? false) ||
      (preferences.getBool('integrations.local_only') ?? false) ||
      !(preferences.getBool('lastfm.recommendations') ?? true);
  bool get automatic => preferences.getBool('lastfm.index_auto') ?? true;
  bool get pro => preferences.getBool('lastfm.pro') ?? false;
  static const freeStatus =
      'Conta grátis: o app mostra só os dados do Last.fm já salvos.';
  int get delaySeconds =>
      (preferences.getInt('lastfm.index_delay_seconds') ?? 30).clamp(10, 300);
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void schedule({Duration? delay}) {
    _timer?.cancel();
    if (_disposed || suspended) return;
    if (!pro) {
      status = freeStatus;
      _notify();
      unawaited(loadSaved().catchError((Object _) {}));
      return;
    }
    if (!automatic || user.isEmpty) {
      status = automatic
          ? 'Informe seu usuário do Last.fm para atualizar os dados.'
          : 'Atualização automática desativada';
      _notify();
      return;
    }
    status = 'Atualização agendada após a inicialização';
    _notify();
    _timer = Timer(delay ?? Duration(seconds: delaySeconds), () {
      if (offline) {
        schedule(delay: const Duration(minutes: 1));
        status = 'Atualização adiada: modo offline ativo';
        _notify();
      } else {
        unawaited(_refreshWhenOld());
      }
    });
  }

  /// Opening the app several times a day does not read everything again.
  static const fresh = Duration(hours: 6);
  Future<void> _refreshWhenOld() async {
    try {
      await loadSaved();
    } catch (_) {
      // The refresh below reports what is wrong.
    }
    if (_disposed) return;
    final last = updatedAt;
    if (last != null &&
        counts.length == 4 &&
        DateTime.now().toUtc().difference(last.toUtc()) < fresh) {
      status = 'Dados do Last.fm atualizados';
      _notify();
      return;
    }
    await refresh();
  }

  Future<void> _schema() => store.database.execute(
    'CREATE TABLE IF NOT EXISTS lastfm_profile_cache (user TEXT NOT NULL, kind TEXT NOT NULL, payload TEXT NOT NULL, updated_at TEXT NOT NULL, PRIMARY KEY(user,kind))',
  );

  /// Date and size of the saved indexes, for a session that cannot update them.
  Future<void> loadSaved() async {
    if (_disposed || user.isEmpty) return;
    await _schema();
    if (_disposed) return;
    final rows = await store.database.query(
      'lastfm_profile_cache',
      where: "user=? AND kind IN ('loved','recent','overall','1month')",
      whereArgs: [user.toLowerCase()],
    );
    if (_disposed || rows.isEmpty) return;
    DateTime? newest;
    final saved = <String, int>{};
    for (final row in rows) {
      final date = DateTime.tryParse(row['updated_at'] as String);
      if (date != null && (newest == null || date.isAfter(newest))) {
        newest = date;
      }
      saved[row['kind'] as String] =
          (jsonDecode(row['payload'] as String) as List).length;
    }
    updatedAt = newest;
    counts = saved;
    _notify();
  }

  Future<List<LastFmTrack>?> cached(String kind) async {
    await _schema();
    final rows = await store.database.query(
      'lastfm_profile_cache',
      where: 'user=? AND kind=?',
      whereArgs: [user.toLowerCase(), kind],
    );
    if (rows.isEmpty) return null;
    return [
      for (final row in jsonDecode(rows.single['payload'] as String) as List)
        LastFmTrack(
          row['title'] as String,
          row['artist'] as String,
          row['album'] as String,
          row['playedAt'] == null
              ? null
              : DateTime.parse(row['playedAt'] as String),
        ),
    ];
  }

  Future<List<LastFmTrack>> tracks(String kind) async {
    if (!{'loved', 'recent', 'overall', '1month'}.contains(kind)) {
      throw ArgumentError('Índice inválido');
    }
    final saved = await cached(kind);
    if (saved != null) return saved;
    if (!pro) throw const LastFmProRequired();
    await refresh();
    final result = await cached(kind);
    if (result == null) {
      throw StateError(
        'Dados do Last.fm indisponíveis. Confira usuário, chave e internet.',
      );
    }
    return result;
  }

  Future<void> refresh() {
    if (_disposed || suspended) return Future.value();
    if (_pending != null) return _pending!;
    _timer?.cancel();
    late final Future<void> job;
    job = _refresh().whenComplete(() {
      if (identical(_pending, job)) _pending = null;
    });
    _pending = job;
    return job;
  }

  Future<void> _refresh() async {
    if (!pro) {
      status = freeStatus;
      _notify();
      return;
    }
    if (offline || user.isEmpty) {
      status = offline
          ? 'Modo offline ativo: usando os dados salvos.'
          : 'Informe seu usuário Last.fm.';
      _notify();
      return;
    }
    final profile = user;
    running = true;
    status = 'Atualizando os dados do Last.fm…';
    _notify();
    try {
      final client = await api();
      if (_disposed || suspended || offline || !pro) return;
      final snapshots = <String, List<LastFmTrack>>{};
      for (final kind in ['loved', 'recent', 'overall', '1month']) {
        if (_disposed || suspended || offline || user != profile) return;
        status =
            'Atualizando Last.fm: ${switch (kind) {
              'loved' => 'favoritos',
              'recent' => 'recentes',
              'overall' => 'mais ouvidas',
              _ => 'último mês',
            }}';
        _notify();
        snapshots[kind] = kind == 'loved' || kind == 'recent'
            ? await client.profileTracks(profile, loved: kind == 'loved')
            : await client.topTracks(profile, kind);
      }
      if (_disposed || suspended || offline || user != profile) return;
      await _schema();
      final now = DateTime.now().toUtc();
      await store.database.transaction((txn) async {
        for (final entry in snapshots.entries) {
          await txn.rawInsert(
            'INSERT OR REPLACE INTO lastfm_profile_cache(user,kind,payload,updated_at) VALUES(?,?,?,?)',
            [
              profile.toLowerCase(),
              entry.key,
              jsonEncode([
                for (final track in entry.value)
                  {
                    'title': track.title,
                    'artist': track.artist,
                    'album': track.album,
                    'playedAt': track.playedAt?.toUtc().toIso8601String(),
                  },
              ]),
              now.toIso8601String(),
            ],
          );
        }
      });
      updatedAt = now;
      counts = snapshots.map((key, value) => MapEntry(key, value.length));
      status = 'Dados do Last.fm atualizados';
    } catch (_) {
      status = 'Não foi possível atualizar os dados do Last.fm. Confira usuário, chave e internet. Os dados anteriores continuam.';
    } finally {
      running = false;
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}

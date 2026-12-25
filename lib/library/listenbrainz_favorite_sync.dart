import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/track.dart';
import '../infrastructure/brainz.dart';
import '../infrastructure/lastfm.dart';
import '../persistence/library_store.dart';
import 'catalog.dart' show CatalogIndex;
import 'library_desk.dart';
import 'listenbrainz_favorites.dart';
import 'scrobble_match.dart';

/// What making both sides the same would do.
class FavoritePlan {
  FavoritePlan({
    required this.first,
    required this.arrive,
    required this.send,
    required this.leaveHere,
    required this.leaveThere,
    required this.doubts,
    required this.outside,
    required this.links,
    required this.mark,
    required this.none,
  });

  /// The two sides were never joined: nothing leaves either of them.
  final bool first;

  /// Songs of the library: favorites that come, that go, and that stop being
  /// it here and in the service.
  final List<String> arrive, send, leaveHere, leaveThere;

  /// Loved songs that can be more than one of the library, and the ones that
  /// are not in it.
  final int doubts, outside;

  /// Songs and recordings that are a favorite on both sides.
  final List<(String, String)> links;

  /// How the service was, to tell with one reading that nothing changed.
  final String mark;

  /// The service has no favorites at all.
  final bool none;

  int get leaving => leaveHere.length + leaveThere.length;
  bool get asks =>
      !first &&
      (leaving > ListenBrainzFavoriteSync.most ||
          none && leaveHere.isNotEmpty);
}

/// Keeps the favorites of the app and the loved songs of ListenBrainz the
/// same, once a day. What was the same the last time tells which side
/// changed.
class ListenBrainzFavoriteSync {
  ListenBrainzFavoriteSync(
    this.favorites,
    this.preferences, {
    this.now = DateTime.now,
  });
  final ListenBrainzFavorites favorites;
  final SharedPreferences preferences;
  final DateTime Function() now;

  /// On when the person joined the two sides.
  static const key = 'listenbrainz.favorites_both';

  /// The account they were joined with, when it was looked at, how it was,
  /// and how many songs are in doubt.
  static const accountKey = 'listenbrainz.favorites_account',
      lastKey = 'listenbrainz.favorites_last',
      markKey = 'listenbrainz.favorites_mark',
      doubtsKey = 'listenbrainz.favorites_doubts';

  /// More than this never leaves without asking.
  static const most = 20;

  /// The library as it is in memory, to not read it again.
  List<Track> Function()? library;

  /// The favorites of the app changed.
  void Function()? onChanged;

  /// Many would leave at once: waits for the person.
  FavoritePlan? waiting;

  bool working = false;
  DateTime? _wait;

  LibraryStore get store => favorites.store;
  String get _user => favorites.account().toLowerCase();
  bool get on => preferences.getBool(key) ?? false;
  bool get joined =>
      _user.isNotEmpty && preferences.getString(accountKey) == _user;
  int get doubts => preferences.getInt(doubtsKey) ?? 0;
  DateTime? get last =>
      DateTime.tryParse(preferences.getString(lastKey) ?? '');

  /// Turns it off: both sides stay as they are.
  Future<void> turnOff() async {
    waiting = null;
    await preferences.setBool(key, false);
    await preferences.setBool('listenbrainz.sync_favorites', false);
    for (final name in [accountKey, lastKey, markKey, doubtsKey]) {
      await preferences.remove(name);
    }
    if (_user.isEmpty) return;
    await favorites.initialize();
    await store.database.delete(
      'listenbrainz_loved',
      where: 'account=?',
      whereArgs: [_user],
    );
  }

  /// The person stopped having [tracks] as favorites. A few go at once; many
  /// wait for the next comparison, which asks first.
  Future<void> removed(List<Track> tracks) async {
    if (!on || !joined || tracks.length > most) return;
    await favorites.withdraw(tracks);
  }

  /// Once a day, with [rest]: nothing playing. True when it looked.
  Future<bool> tick({required bool Function() rest}) async {
    final time = now();
    if (!on ||
        !joined ||
        working ||
        waiting != null ||
        !favorites.online() ||
        !rest() ||
        _wait != null && time.isBefore(_wait!)) {
      return false;
    }
    final before = last;
    // A date in the future means the clock changed.
    if (before != null &&
        !time.isBefore(before) &&
        time.difference(before) < const Duration(hours: 24)) {
      return false;
    }
    try {
      await run();
    } catch (_) {
      // Tries again in an hour; a manual one says what happened.
      _wait = time.add(const Duration(hours: 1));
    }
    return true;
  }

  /// Compares and applies, unless many would leave.
  Future<FavoritePlan?> run() async {
    final plan = await compare();
    if (plan == null) return null;
    if (plan.asks) {
      waiting = plan;
      favorites.changed();
      return plan;
    }
    await apply(plan);
    return plan;
  }


  static String _markOf(({List<LovedRecording> items, int total}) page) =>
      '${page.total}|${sha256.convert(utf8.encode([for (final item in page.items.take(100)) item.key].join(',')))}';

  /// Null when nothing changed on either side, found out with one reading.
  Future<FavoritePlan?> compare() async {
    if (working) return null;
    working = true;
    favorites.changed();
    try {
      final user = _user;
      if (user.isEmpty) throw const BrainzFailure(401);
      await favorites.initialize();
      final first = !joined;
      final head = await favorites.lovedRecordings(pages: 1);
      final mark = _markOf(head);
      final mine = await store.favoriteIds();
      final outbox = {
        for (final row in await store.database.query(
          'listenbrainz_feedback_outbox',
          columns: ['track_id', 'status'],
          where: 'account=?',
          whereArgs: [user],
        ))
          row['track_id'] as String: row['status'] as String,
      };
      final base = <String, Set<String>>{}, seen = <String>{};
      for (final row in await store.database.query(
        'listenbrainz_loved',
        where: 'account=?',
        whereArgs: [user],
      )) {
        final id = row['track_id'] as String;
        (base[row['recording'] as String] ??= {}).add(id);
        if (row['seen'] == 1) seen.add(id);
      }
      final tracked = {for (final ids in base.values) ...ids};
      final quiet =
          !first &&
          preferences.getString(markKey) == mark &&
          tracked.every((id) => mine.contains(id) || outbox[id] == 'remove') &&
          mine.every((id) => tracked.contains(id) || outbox.containsKey(id));
      if (quiet) {
        await preferences.setString(lastKey, now().toIso8601String());
        return null;
      }
      final remote = head.items.length >= head.total
          ? head.items
          : (await favorites.lovedRecordings()).items;

      // The loved songs that are new to the app.
      final unknown = [
        for (final item in remote)
          if (!base.containsKey(item.key)) item,
      ];
      final tracks =
          library?.call() ??
          await store.loadTracks(includeCovers: false, includeHidden: true);
      final found = unknown.isEmpty
          ? const <List<String>>[]
          : await LibraryDesk.shared.askTracks(tracks, matchLoved, [
              for (final item in unknown) item.track,
            ]);
      final links = <(String, String)>[], arrive = <String>{};
      var doubts = 0, outside = 0;
      // Songs with a loved recording right now.
      final alive = <String>{
        for (final item in remote) ...?base[item.key],
      };
      for (final (i, item) in unknown.indexed) {
        final ids = found[i];
        if (ids.isEmpty) {
          outside++;
          continue;
        }
        // Of many, the one that already is a favorite.
        final own = ids.where(mine.contains).toList();
        if (own.isEmpty && ids.length > 1) {
          doubts++;
          continue;
        }
        final id = own.isEmpty ? ids.single : own.first;
        // The app is still to say that it is not a favorite anymore.
        if (outbox[id] == 'remove') continue;
        links.add((id, item.key));
        alive.add(id);
        if (own.isEmpty) arrive.add(id);
      }
      for (final item in remote) {
        for (final id in base[item.key] ?? const <String>{}) {
          links.add((id, item.key));
        }
      }
      return FavoritePlan(
        first: first,
        arrive: arrive.toList(),
        send: [
          for (final id in mine)
            if (!alive.contains(id) &&
                !tracked.contains(id) &&
                (first
                    ? outbox[id] != 'unmatched' && outbox[id] != 'rejected'
                    : !outbox.containsKey(id)))
              id,
        ],
        leaveHere: first
            ? const []
            : [
                for (final id in seen)
                  // One the service never listed may only be late.
                  if (mine.contains(id) && !alive.contains(id)) id,
              ],
        leaveThere: first
            ? const []
            : [
                for (final id in tracked)
                  if (!mine.contains(id) &&
                      outbox[id] != 'remove' &&
                      alive.contains(id))
                    id,
              ],
        doubts: doubts,
        outside: outside,
        links: links,
        mark: mark,
        none: remote.isEmpty,
      );
    } finally {
      working = false;
      favorites.changed();
    }
  }

  Future<List<Track>> _tracksOf(List<String> ids) async {
    if (ids.isEmpty) return const [];
    final wanted = ids.toSet();
    final all =
        library?.call() ??
        await store.loadTracks(includeCovers: false, includeHidden: true);
    return [
      for (final track in all)
        if (wanted.contains(track.id)) track,
    ];
  }

  /// With [keepAll] nothing leaves: what one side lost comes back to it.
  Future<void> apply(FavoritePlan plan, {bool keepAll = false}) async {
    final user = _user;
    if (user.isEmpty) return;
    await preferences.setBool(key, true);
    await preferences.setBool('listenbrainz.sync_favorites', true);
    final here = [...plan.arrive, if (keepAll) ...plan.leaveThere];
    if (here.isNotEmpty) await store.setFavorites(here, true);
    if (!keepAll && plan.leaveHere.isNotEmpty) {
      await store.setFavorites(plan.leaveHere, false);
    }
    await store.database.transaction((txn) async {
      for (final id in plan.leaveHere) {
        // Loving it again, now or later, sends it again.
        for (final table in [
          'listenbrainz_loved',
          'listenbrainz_feedback_outbox',
        ]) {
          await txn.delete(
            table,
            where: 'account=? AND track_id=?',
            whereArgs: [user, id],
          );
        }
      }
      final batch = txn.batch();
      for (final (id, recording) in plan.links) {
        batch.rawInsert(
          'INSERT OR REPLACE INTO listenbrainz_loved(account,track_id,recording,seen) VALUES(?,?,?,1)',
          [user, id, recording],
        );
      }
      if (plan.first && plan.send.isNotEmpty) {
        // Sent once by an earlier version, and not there now.
        for (final id in plan.send) {
          batch.delete(
            'listenbrainz_feedback_outbox',
            where: "account=? AND track_id=? AND status='sent'",
            whereArgs: [user, id],
          );
        }
      }
      await batch.commit(noResult: true);
    });
    await favorites.enqueue(
      await _tracksOf([...plan.send, if (keepAll) ...plan.leaveHere]),
    );
    if (!keepAll) {
      await favorites.withdraw(await _tracksOf(plan.leaveThere));
    }
    await preferences.setString(accountKey, user);
    await preferences.setString(markKey, plan.mark);
    await preferences.setInt(doubtsKey, plan.doubts);
    await preferences.setString(lastKey, now().toIso8601String());
    waiting = null;
    _wait = null;
    if (here.isNotEmpty || plan.leaveHere.isNotEmpty) onChanged?.call();
    favorites.changed();
  }

  /// Asks again tomorrow; nothing changes until then.
  Future<void> later() async {
    waiting = null;
    await preferences.setString(lastKey, now().toIso8601String());
    favorites.changed();
  }
}

/// The songs of the library each loved one can be.
List<List<String>> matchLoved(CatalogIndex index, List<LastFmTrack> loved) {
  final matcher = LibraryMatcher(index.tracks);
  return [
    for (final track in loved)
      {for (final found in matcher.find(track)) found.id}.toList(),
  ];
}

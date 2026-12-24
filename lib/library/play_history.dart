import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../domain/track.dart';
import '../persistence/library_store.dart';
import '../persistence/scrobble_archive.dart';
import 'catalog.dart';
import 'listening_insights.dart';
import 'scrobble_match.dart';

/// A play reported by a service, and which service it was.
typedef ReportedPlay = ({String source, Scrobble play});

/// A play of `outside_plays`. [id] is empty when the song is not in the
/// library; only then the names are kept.
typedef OutsidePlay = ({
  String id,
  int at,
  int listened,
  String title,
  String artist,
  String album,
});

String outsideKey(String id, int at, String artist, String title) =>
    '$at\u0000$id\u0000$artist\u0000$title';

typedef OutsideInput = ({
  List<Track> library,

  /// What played in this app: the song and when, in seconds.
  List<(String, int, String)> local,
  List<ReportedPlay> reported,

  /// The keys of what is already in `outside_plays`.
  Set<String> known,
});

typedef OutsideChange = ({List<OutsidePlay> added, List<String> removed});

/// Plays closer than this, of the same song, are one play told twice.
const samePlaySeconds = 60;

/// Works out which reported plays did not happen in this app and to which
/// song of the library each one belongs. Runs in another isolate.
OutsideChange outsidePlays(OutsideInput input) {
  final matcher = LibraryMatcher(input.library);
  final here = <int, List<(String, int, String)>>{};
  void note(String id, int at, String title) => here
      .putIfAbsent(at ~/ samePlaySeconds, () => [])
      .add((id, at, title));
  bool told(String id, int at, String title) {
    final slot = at ~/ samePlaySeconds;
    for (var i = slot - 1; i <= slot + 1; i++) {
      for (final (other, moment, name) in here[i] ?? const <(String, int, String)>[]) {
        if ((moment - at).abs() <= samePlaySeconds &&
            (id.isNotEmpty && other == id || name == title)) {
          return true;
        }
      }
    }
    return false;
  }

  for (final (id, at, title) in input.local) {
    note(id, at, matchKey(title));
  }
  int second(Scrobble play) => play.playedAt!.millisecondsSinceEpoch ~/ 1000;
  // Who sends to both services has each play twice: one of them is enough.
  final brainz = <int>{};
  for (final row in input.reported) {
    if (row.source == 'listenbrainz') brainz.add(second(row.play));
  }
  final times = brainz.toList()..sort();
  bool near(int at) {
    var low = 0, high = times.length;
    while (low < high) {
      final middle = (low + high) ~/ 2;
      if (times[middle] < at - samePlaySeconds) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    return low < times.length && times[low] <= at + samePlaySeconds;
  }

  final reported = [
    for (final row in input.reported)
      if (row.source == 'listenbrainz' || !near(second(row.play))) row.play,
  ]..sort((a, b) => a.playedAt!.compareTo(b.playedAt!));

  final found = <String, Track?>{};
  final left = Set.of(input.known);
  final added = <OutsidePlay>[];
  for (final play in reported) {
    final track = found.putIfAbsent(
      '${play.artist}\u0000${play.title}\u0000${play.album}',
      () => matcher.find(play).firstOrNull,
    );
    final at = second(play), title = matchKey(play.title);
    final id = track?.id ?? '';
    if (told(id, at, title)) continue;
    note(id, at, title);
    final artist = track == null ? play.artist : '';
    final name = track == null ? play.title : '';
    if (left.remove(outsideKey(id, at, artist, name))) continue;
    final length = track != null && track.duration > Duration.zero
        ? track.duration
        : play.duration;
    added.add((
      id: id,
      at: at,
      // Heard, even when nobody knows for how long.
      listened: math.max(1, length.inMilliseconds),
      title: name,
      artist: artist,
      album: track == null ? play.album : '',
    ));
  }
  return (added: added, removed: left.toList());
}

/// [outsidePlays] away from the interface. A whole library and a history of
/// years copied at once would hold it for a second: they go in parts.
Future<OutsideChange> outsidePlaysInParts(OutsideInput input) async {
  if (input.library.length + input.reported.length < 8000) {
    return compute(outsidePlays, input);
  }
  final port = ReceivePort();
  final worker = await Isolate.spawn(
    _outsideWorker,
    port.sendPort,
    onError: port.sendPort,
    onExit: port.sendPort,
  );
  final inbox = StreamIterator(port);
  try {
    await inbox.moveNext();
    final to = inbox.current as SendPort;
    Future<void> tell<T>(List<T> values) async {
      const part = 1500;
      for (var i = 0; i < values.length; i += part) {
        to.send(values.sublist(i, math.min(i + part, values.length)));
        await Future<void>.delayed(Duration.zero);
      }
    }

    await tell<Track>(input.library);
    await tell<(String, int, String)>(input.local);
    await tell<ReportedPlay>(input.reported);
    await tell<String>(input.known.toList());
    to.send(null);
    final added = <OutsidePlay>[], removed = <String>[];
    while (await inbox.moveNext()) {
      switch (inbox.current) {
        case final List<OutsidePlay> part:
          added.addAll(part);
        case final List<String> part:
          removed.addAll(part);
        case true:
          return (added: added, removed: removed);
        default:
          throw StateError('The history could not be put together');
      }
    }
    throw StateError('The history could not be put together');
  } finally {
    port.close();
    worker.kill(priority: Isolate.immediate);
  }
}

Future<void> _outsideWorker(SendPort home) async {
  final port = ReceivePort();
  home.send(port.sendPort);
  final library = <Track>[];
  final local = <(String, int, String)>[];
  final reported = <ReportedPlay>[];
  final known = <String>{};
  await for (final part in port) {
    if (part == null) break;
    if (part is List<Track>) library.addAll(part);
    if (part is List<(String, int, String)>) local.addAll(part);
    if (part is List<ReportedPlay>) reported.addAll(part);
    if (part is List<String>) known.addAll(part);
  }
  final change = outsidePlays((
    library: library,
    local: local,
    reported: reported,
    known: known,
  ));
  const part = 4000;
  for (var i = 0; i < change.added.length; i += part) {
    home.send(
      change.added.sublist(i, math.min(i + part, change.added.length)),
    );
  }
  for (var i = 0; i < change.removed.length; i += part) {
    home.send(
      change.removed.sublist(i, math.min(i + part, change.removed.length)),
    );
  }
  home.send(true);
}

/// A service whose plays can be read.
class OutsideReader {
  const OutsideReader({
    required this.source,
    required this.user,
    required this.first,
    required this.read,
  });
  final String source, user;

  /// When the account began; null when it is not known.
  final Future<DateTime?> Function(ListeningRequest request) first;
  final Future<void> Function(
    DateTime from,
    DateTime until,
    ListeningRequest request,
  )
  read;
}

/// One history with what played here and what other players registered in the
/// connected services. The services are read little by little, the newest
/// first, and what was read stays on this computer.
class PlayHistory extends ChangeNotifier {
  PlayHistory(
    this.store, {
    required this.library,
    required this.enabled,
    this.ready = _always,
    this.readers = _none,
    this.accounts = _any,
    this.changed,
    DateTime Function()? now,
  }) : now = now ?? DateTime.now;

  static bool _always() => true;
  static List<OutsideReader> _none() => const [];
  static Map<String, String> _any() => const {};

  final LibraryStore store;
  final List<Track> Function() library;
  final bool Function() enabled;

  /// False while something else owns the data, like a backup coming back.
  final bool Function() ready;
  final List<OutsideReader> Function() readers;

  /// The account of each service; plays of another one stay out. A service
  /// that is not here counts with every account it has.
  final Map<String, String> Function() accounts;

  /// Called after the numbers changed.
  final VoidCallback? changed;
  final DateTime Function() now;
  late final archive = ScrobbleArchive(store.database, now: now);

  bool working = false, failed = false;
  bool _disposed = false;

  /// The year being read, while an old part of the history arrives.
  int? year;

  /// Plays brought from elsewhere and, of them, the ones whose song is not in
  /// the library.
  int plays = 0, missing = 0;
  DateTime? since, updatedAt;
  final _firsts = <String, DateTime?>{};
  Future<void>? _job;
  ListeningRequest? _request;

  void _tell() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _request?.cancelled = true;
    super.dispose();
  }

  /// Stops reading; what was read stays.
  void stop() => _request?.cancelled = true;

  /// Reads what is new and puts it with what played here. A second call while
  /// one is running waits for it.
  Future<void> update() => _job ??= _update().whenComplete(() => _job = null);

  /// Updates with a choice that has just changed.
  Future<void> restart() async {
    stop();
    await _job;
    await update();
  }

  Future<void> _update() async {
    if (_disposed || !ready()) return;
    working = true;
    failed = false;
    _tell();
    final request = _request = ListeningRequest();
    try {
      await fold();
      if (!enabled()) return;
      for (final reader in readers()) {
        await _read(reader, request);
      }
      updatedAt = now();
    } on ListeningCancelled {
      // Closed or turned off.
    } catch (_) {
      // Without a connection the rest arrives in the next update.
      failed = true;
      try {
        await fold();
      } catch (_) {
        // The next update puts it together.
      }
    } finally {
      working = false;
      year = null;
      _tell();
    }
  }

  static int _second(DateTime at) => at.millisecondsSinceEpoch ~/ 1000;

  Future<void> _read(OutsideReader reader, ListeningRequest request) async {
    final today = now();
    // What is recent is what is missed first.
    final recent = today.subtract(const Duration(days: 45));
    await reader.read(recent, today, request);
    request.check();
    await fold();
    final key = '${reader.source}|${reader.user.toLowerCase()}';
    if (!_firsts.containsKey(key)) _firsts[key] = await reader.first(request);
    request.check();
    final first = _firsts[key];
    if (first == null) return;
    final edge = _second(
      today.subtract(ScrobbleArchive.unsettled + const Duration(days: 1)),
    );
    var read = 0;
    for (var y = today.year; y >= math.max(2002, first.toLocal().year); y--) {
      final from = y == first.toLocal().year ? first : DateTime(y);
      final until = y == today.year ? today : DateTime(y + 1);
      final gaps = await archive.gaps(
        reader.source,
        reader.user,
        _second(from),
        _second(until),
      );
      if (gaps.every((gap) => gap.from >= edge)) continue;
      year = y;
      _tell();
      await reader.read(from, until, request);
      request.check();
      // The first years show at once; matching the library for each of the
      // others would be work done again and again.
      if (++read == 1 || read % 4 == 0) await fold();
    }
    if (read > 0) await fold();
  }

  /// Puts together what is already on this computer. Does nothing when
  /// neither the plays read nor the library changed.
  Future<bool> fold() async {
    final db = store.database;
    final active = enabled();
    final kept = active ? await _sources() : const <Map<String, Object?>>[];
    final signature = active && kept.isNotEmpty
        ? '1|${await store.catalogVersion()}|${kept.map((r) => r.values.join(':')).join('|')}'
        : '';
    await count();
    final before = await db.query('outside_state');
    final same = (before.firstOrNull?['signature'] ?? '') == signature;
    final previous = plays;
    if (!same) {
      if (signature.isEmpty) {
        await db.delete('outside_plays');
      } else {
        // The library is not loaded yet: nothing would be recognized.
        final tracks = library();
        if (tracks.isEmpty) return false;
        await _apply(await outsidePlaysInParts(await _input(tracks, kept)));
      }
      await db.insert('outside_state', {
        'id': 1,
        'signature': signature,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    if (same) return false;
    await count();
    store.historyVersion++;
    // Discover is worked out once a day: a history that grew a lot is worth
    // another page.
    if ((plays - previous).abs() > 200) await _forgetDiscover();
    if (!_disposed) changed?.call();
    _tell();
    return true;
  }

  Future<void> count() async {
    final row = (await store.database.rawQuery(
      "SELECT COUNT(*) AS plays, SUM(track_id='') AS missing, MIN(at) AS first FROM outside_plays",
    )).single;
    plays = row['plays'] as int;
    missing = (row['missing'] as int?) ?? 0;
    since = switch (row['first']) {
      final int at => DateTime.fromMillisecondsSinceEpoch(at * 1000),
      _ => null,
    };
  }

  Future<List<Map<String, Object?>>> _sources() async {
    for (final statement in ScrobbleArchive.createStatements) {
      await store.database.execute(statement);
    }
    final wanted = accounts();
    return [
      for (final row in await store.database.rawQuery(
        'SELECT source,user,COUNT(*) AS plays,MAX(at) AS last,SUM(at%1000003) AS mark FROM scrobble_archive GROUP BY source,user ORDER BY source,user',
      ))
        if (wanted[row['source']] case final user
            when user == null || user.toLowerCase() == row['user'])
          row,
    ];
  }

  Future<OutsideInput> _input(
    List<Track> tracks,
    List<Map<String, Object?>> kept,
  ) async {
    final db = store.database;
    final end = _second(now()) + 86400;
    const part = 5000;

    /// A table by the number of its rows, a part at a time.
    Future<void> each(
      String select,
      String row,
      void Function(Map<String, Object?>) take,
    ) async {
      var after = -1;
      while (true) {
        final rows = await db.rawQuery(
          'SELECT $row AS place, $select AND $row>? ORDER BY $row LIMIT $part',
          [after],
        );
        rows.forEach(take);
        if (rows.length < part) return;
        after = rows.last['place'] as int;
      }
    }

    final local = <(String, int, String)>[];
    await each(
      'h.track_id,h.started_at,t.title FROM history h JOIN tracks t ON t.id=h.track_id WHERE 1',
      'h.id',
      (row) {
        if (DateTime.tryParse('${row['started_at']}') case final at?) {
          local.add((
            row['track_id'] as String,
            _second(at),
            row['title'] as String,
          ));
        }
      },
    );
    final reported = <ReportedPlay>[];
    for (final row in kept) {
      final source = row['source'] as String, user = row['user'] as String;
      final span = (await db.rawQuery(
        'SELECT MIN(at) AS first,MAX(at) AS last FROM scrobble_archive WHERE source=? AND user=? AND at>0 AND at<?',
        [source, user, end],
      )).first;
      if (span['first'] == null) continue;
      final last = span['last'] as int;
      const season = 120 * 86400;
      for (var at = span['first'] as int; at <= last; at += season) {
        for (final play in await archive.plays(
          source,
          user,
          at,
          math.min(at + season, end),
        )) {
          reported.add((source: source, play: play));
        }
      }
    }
    final known = <String>{};
    await each(
      'track_id,at,artist,title FROM outside_plays WHERE 1',
      'outside_plays.rowid',
      (row) => known.add(
        outsideKey(
          row['track_id'] as String,
          row['at'] as int,
          row['artist'] as String,
          row['title'] as String,
        ),
      ),
    );
    return (
      library: List.of(tracks),
      local: local,
      reported: reported,
      known: known,
    );
  }

  /// In parts, so nothing else waits long for the database. With a statement
  /// for each play, a history of years took a minute.
  Future<void> _apply(OutsideChange change) async {
    const part = 2000;
    void check() {
      if (_disposed || !ready()) throw ListeningCancelled();
    }

    final db = store.database;
    for (var i = 0; i < change.removed.length; i += part) {
      check();
      await db.rawDelete(
        'DELETE FROM outside_plays WHERE rowid IN (SELECT o.rowid FROM json_each(?) j CROSS JOIN outside_plays o'
        r" WHERE o.at=json_extract(j.value,'$[0]') AND o.track_id=json_extract(j.value,'$[1]') AND o.artist=json_extract(j.value,'$[2]') AND o.title=json_extract(j.value,'$[3]'))",
        [
          jsonEncode([
            for (final key in change.removed.skip(i).take(part))
              if (key.split('\u0000') case [
                final at,
                final id,
                final artist,
                final title,
              ])
                [int.parse(at), id, artist, title],
          ]),
        ],
      );
    }
    // Few closings: on a slow disk each one takes longer than its plays.
    const together = 20000;
    for (var i = 0; i < change.added.length; i += together) {
      check();
      await db.transaction((txn) async {
        // The trigger counts one play at a time. Many are counted at once, in
        // the same transaction.
        final trigger = change.added.length < 200
            ? null
            : (await txn.rawQuery(
                    "SELECT sql FROM sqlite_master WHERE type='trigger' AND name='outside_stats_insert'",
                  )).firstOrNull?['sql']
                  as String?;
        final last =
            (await txn.rawQuery(
                  'SELECT COALESCE(MAX(rowid),0) AS last FROM outside_plays',
                )).single['last']
                as int;
        if (trigger != null) {
          await txn.execute('DROP TRIGGER outside_stats_insert');
        }
        final these = change.added.skip(i).take(together).toList();
        for (var j = 0; j < these.length; j += part) {
          await txn.rawInsert(
            'INSERT OR IGNORE INTO outside_plays(track_id,at,started_at,listened_ms,title,artist,album)'
            r" SELECT json_extract(value,'$[0]'),json_extract(value,'$[1]'),json_extract(value,'$[2]'),json_extract(value,'$[3]'),json_extract(value,'$[4]'),json_extract(value,'$[5]'),json_extract(value,'$[6]') FROM json_each(?)",
            [
              jsonEncode([
                for (final play in these.skip(j).take(part))
                  [
                    play.id,
                    play.at,
                    DateTime.fromMillisecondsSinceEpoch(
                      play.at * 1000,
                      isUtc: true,
                    ).toIso8601String(),
                    play.listened,
                    play.title,
                    play.artist,
                    play.album,
                  ],
              ]),
            ],
          );
        }
        if (trigger != null) {
          await txn.rawInsert(
            "INSERT INTO track_stats(track_id,play_count,last_played) SELECT track_id,COUNT(*),MAX(started_at) FROM outside_plays WHERE rowid>? AND track_id<>'' GROUP BY track_id"
            ' ON CONFLICT(track_id) DO UPDATE SET play_count=play_count+excluded.play_count,'
            " last_played=MAX(COALESCE(last_played,''),excluded.last_played)",
            [last],
          );
          await txn.execute(trigger);
        }
      });
    }
  }

  Future<void> _forgetDiscover() async {
    final known = await store.database.rawQuery(
      "SELECT 1 FROM sqlite_master WHERE type='table' AND name='discover_page'",
    );
    if (known.isNotEmpty) await store.database.delete('discover_page');
    store.remembered.remove('discover');
  }
}

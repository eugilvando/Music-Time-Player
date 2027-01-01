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
import 'library_desk.dart';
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

typedef OutsideChange = ({
  List<OutsidePlay> added,
  List<String> removed,

  /// Which song each name is: artist, title, album and the song, or empty.
  List<OutsideName> names,
});
typedef OutsideName = (String, String, String, String);

String _nameKey(String artist, String title, String album) =>
    '$artist\u0000$title\u0000$album';

/// The song of the library of each play, or empty.
List<String> _songsOf(CatalogIndex index, List<Scrobble> plays) => [
  for (final play in plays) matcherOf(index).find(play).firstOrNull?.id ?? '',
];

/// Plays closer than this, of the same song, are one play told twice.
const samePlaySeconds = 60;

/// Works out which reported plays did not happen in this app and to which
/// song of the library each one belongs. Runs in another isolate. With the
/// [names] already known, the library needs only their songs.
OutsideChange outsidePlays(OutsideInput input, {Map<String, String>? names}) {
  final matcher = names == null ? LibraryMatcher(input.library) : null;
  final byId = {
    if (names != null)
      for (final track in input.library) track.id: track,
  };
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
  final added = <OutsidePlay>[], known = <OutsideName>[];
  for (final play in reported) {
    final label = _nameKey(play.artist, play.title, play.album);
    final track = found.putIfAbsent(label, () {
      final song = matcher == null
          ? byId[names![label]]
          : matcher.find(play).firstOrNull;
      known.add((play.artist, play.title, play.album, song?.id ?? ''));
      return song;
    });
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
  return (added: added, removed: left.toList(), names: known);
}

OutsideChange _outsideWithNames((OutsideInput, Map<String, String>) work) =>
    outsidePlays(work.$1, names: work.$2);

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
    final names = <OutsideName>[];
    while (await inbox.moveNext()) {
      switch (inbox.current) {
        case final List<OutsidePlay> part:
          added.addAll(part);
        case final List<String> part:
          removed.addAll(part);
        case final List<OutsideName> part:
          names.addAll(part);
        case true:
          return (added: added, removed: removed, names: names);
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
  for (var i = 0; i < change.names.length; i += part) {
    home.send(
      change.names.sublist(i, math.min(i + part, change.names.length)),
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
    this.count,
  });
  final String source, user;

  /// How many plays the account has; null when it is not known.
  final Future<int?> Function(ListeningRequest request)? count;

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
    LibraryDesk? desk,
  }) : now = now ?? DateTime.now,
       desk = desk ?? LibraryDesk.shared;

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
  final LibraryDesk desk;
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
  Future<void> update() async {
    if (_onlyLibrary) await _job;
    await (_job ??= _update().whenComplete(() => _job = null));
  }

  /// [_job] does not ask the services.
  bool _onlyLibrary = false;

  /// When the services were last asked, with or without an answer.
  DateTime? asked;

  /// The statistics were opened: what is new comes, unless it was asked for a
  /// short time ago. Without a connection there is no insisting either.
  Future<void> visit() => _after(const Duration(minutes: 15));

  /// The window came back. After half a day it is as if the app opened again.
  Future<void> wake() => _after(const Duration(hours: 12));

  Future<void> _after(Duration time) async {
    final last = asked;
    if (last != null && now().difference(last).abs() < time) return;
    await update();
  }

  /// Plays were read for something else, like a report: they come in now.
  /// Asks nothing of the services.
  Future<void> gathered() async {
    // What is being read puts everything together as it goes.
    if (_job != null && !_onlyLibrary) return;
    await libraryChanged();
  }

  /// Reads every year again. What is here stays until each part arrives.
  Future<void> readAgain() async {
    stop();
    await _job;
    for (final reader in readers()) {
      await _forgetRanges(reader);
    }
    await update();
  }

  Future<void> _forgetRanges(OutsideReader reader) async {
    final db = store.database;
    for (final statement in ScrobbleArchive.createStatements) {
      await db.execute(statement);
    }
    await db.delete(
      'scrobble_ranges',
      where: 'source=? AND user=?',
      whereArgs: [reader.source, reader.user.toLowerCase()],
    );
    _firsts.remove('${reader.source}|${reader.user.toLowerCase()}');
  }

  /// The library changed: plays may belong to other songs now. Asks nothing
  /// of the services.
  Future<void> libraryChanged() =>
      _job ??= _again().whenComplete(() => _job = null);

  Future<void> _again() async {
    if (_disposed || !ready()) return;
    _onlyLibrary = true;
    try {
      await fold();
    } catch (_) {
      // The next update puts it together.
    } finally {
      _onlyLibrary = false;
    }
  }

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
      asked = now();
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

  static const late = Duration(days: 2), weekly = Duration(days: 7);

  static int _second(DateTime at) => at.millisecondsSinceEpoch ~/ 1000;

  Future<void> _read(OutsideReader reader, ListeningRequest request) async {
    final today = now();
    final db = store.database, account = reader.user.toLowerCase();
    for (final statement in ScrobbleArchive.createStatements) {
      await db.execute(statement);
    }
    final moment = _second(today);
    final last = (await db.query(
      'scrobble_reads',
      where: 'source=? AND user=?',
      whereArgs: [reader.source, account],
    )).firstOrNull;
    final at = last?['at'] as int?, deep = last?['deep'] as int?;
    // Players send some plays late. Two days cover almost all of them, and
    // once a week the last weeks are read again.
    final brief =
        at != null &&
        deep != null &&
        at <= moment &&
        moment - deep < weekly.inSeconds;
    // What is recent is what is missed first.
    final recent = brief
        ? DateTime.fromMillisecondsSinceEpoch(at * 1000).subtract(late)
        : today.subtract(const Duration(days: 45));
    await reader.read(recent, today, request);
    request.check();
    await db.insert('scrobble_reads', {
      'source': reader.source,
      'user': account,
      'at': moment,
      'deep': brief ? deep : moment,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    await fold();
    await _years(reader, request, today);
    if (await _short(reader, request)) {
      await _forgetRanges(reader);
      await _years(reader, request, today);
      await _short(reader, request, settled: true);
    }
  }

  /// A difference this small is of plays told twice in the same second.
  static const _slack = 20;

  /// Whether the account has plays that are not here, though every year was
  /// read: they were sent later with an old date, like an imported history.
  /// What is still missing after reading all again is kept in mind, so that
  /// it is not read every time.
  Future<bool> _short(
    OutsideReader reader,
    ListeningRequest request, {
    bool settled = false,
  }) async {
    final told = await reader.count?.call(request);
    request.check();
    if (told == null) return false;
    final db = store.database, account = reader.user.toLowerCase();
    final kept =
        (await db.rawQuery(
              'SELECT COUNT(*) AS plays FROM scrobble_archive WHERE source=? AND user=?',
              [reader.source, account],
            )).single['plays']
            as int;
    final name = '${reader.source}#count';
    if (settled) {
      await db.insert('scrobble_reads', {
        'source': name,
        'user': account,
        'at': told,
        'deep': kept,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      return false;
    }
    final last = (await db.query(
      'scrobble_reads',
      where: 'source=? AND user=?',
      whereArgs: [name, account],
    )).firstOrNull;
    final usual = last == null
        ? 0
        : math.max(0, (last['at'] as int) - (last['deep'] as int));
    return told - kept > usual + _slack;
  }

  Future<void> _years(
    OutsideReader reader,
    ListeningRequest request,
    DateTime today,
  ) async {
    final key = '${reader.source}|${reader.user.toLowerCase()}';
    if (!_firsts.containsKey(key)) _firsts[key] = await reader.first(request);
    request.check();
    final first = _firsts[key];
    if (first == null) return;
    final edge = _second(
      today.subtract(ScrobbleArchive.unsettled + weekly + const Duration(days: 1)),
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
  /// neither the plays read nor the library changed, and otherwise works only
  /// on what did.
  Future<bool> fold() async {
    final db = store.database;
    final active = enabled();
    final (kept, news) = active
        ? await _sources()
        : (const <Map<String, Object?>>[], const <Map<String, Object?>>[]);
    final catalog = await store.catalogVersion();
    final signature = kept.isEmpty
        ? ''
        : jsonEncode([
            2,
            catalog,
            [for (final row in kept) row.values.toList()],
          ]);
    await count();
    final before = await db.query('outside_state');
    final stored = '${before.firstOrNull?['signature'] ?? ''}';
    if (stored == signature && (kept.isEmpty || news.isEmpty)) return false;
    final previous = plays;
    var names = const <OutsideName>[];
    var whole = true;
    if (signature.isEmpty) {
      _moved = await db.delete('outside_plays');
    } else {
      // The library is not loaded yet: nothing would be recognized.
      final tracks = library();
      if (tracks.isEmpty) return false;
      final part = await _changed(tracks, kept, news, stored, catalog);
      final change = part ?? await outsidePlaysInParts(await _input(tracks, kept));
      whole = part == null;
      await _apply(change);
      _moved = change.added.length + change.removed.length;
      names = change.names;
    }
    worked = whole ? 'whole' : 'part';
    final last = news.isEmpty ? null : news.last['id'];
    await db.transaction((txn) async {
      await txn.execute(_namesTable);
      if (whole) await txn.delete('outside_names');
      const together = 2000;
      for (var i = 0; i < names.length; i += together) {
        await txn.rawInsert(
          'INSERT OR REPLACE INTO outside_names(artist,title,album,track_id)'
          r" SELECT json_extract(value,'$[0]'),json_extract(value,'$[1]'),json_extract(value,'$[2]'),json_extract(value,'$[3]') FROM json_each(?)",
          [
            jsonEncode([
              for (final (artist, title, album, id)
                  in names.skip(i).take(together))
                [artist, title, album, id],
            ]),
          ],
        );
      }
      if (last != null) {
        await txn.delete('scrobble_changes', where: 'id<=?', whereArgs: [last]);
      }
      await txn.insert('outside_state', {
        'id': 1,
        'signature': signature,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
    await count();
    // Discover is worked out once a day: a history that grew a lot is worth
    // another page.
    if ((plays - previous).abs() > 200) await _forgetDiscover();
    if (_moved == 0) return false;
    arrived++;
    store.historyVersion++;
    if (!_disposed) changed?.call();
    _tell();
    return true;
  }

  /// How the last change was worked out, for the tests.
  @visibleForTesting
  String worked = '';

  /// Grows when plays of other players come or go.
  int arrived = 0;

  /// Plays that the last change took or put.
  int _moved = 0;

  static const _namesTable =
      'CREATE TABLE IF NOT EXISTS outside_names(artist TEXT NOT NULL,title TEXT NOT NULL,album TEXT NOT NULL,track_id TEXT NOT NULL,PRIMARY KEY(artist,title,album)) WITHOUT ROWID';

  static String _these(List<Map<String, Object?>> kept, String table) =>
      '(${List.filled(kept.length, '($table.source=? AND $table.user=?)').join(' OR ')})';
  static List<Object?> _whose(List<Map<String, Object?>> kept) => [
    for (final row in kept) ...[row['source'], row['user']],
  ];

  /// Only the plays that changed since the last time, or whose song did. Null
  /// when it is not known what changed or it is better to do all of it.
  Future<OutsideChange?> _changed(
    List<Track> tracks,
    List<Map<String, Object?>> kept,
    List<Map<String, Object?>> news,
    String stored,
    int catalog,
  ) async {
    final Object? state;
    try {
      state = jsonDecode(stored);
    } on FormatException {
      // Of 5.0.1, or nothing yet.
      return null;
    }
    if (state is! List || state.length != 3 || state[0] != 2) return null;
    final before = {
      for (final row in state[2] as List)
        if (row is List) (row[0], row[1]): (row[2] as int, row[4] as int),
    };
    if (before.length != kept.length) return null;
    var spans = <(int, int)>[];
    for (final row in kept) {
      final old = before[(row['source'], row['user'])];
      if (old == null) return null;
      var (plays, mark) = old;
      for (final change in news) {
        if (change['source'] != row['source'] || change['user'] != row['user']) {
          continue;
        }
        plays += change['plays'] as int;
        mark += change['mark'] as int;
        spans.add((change['start'] as int, change['stop'] as int));
      }
      // Something else changed the archive, like a backup.
      if (plays != row['plays'] || mark != row['mark']) return null;
    }
    final db = store.database;
    await db.execute(_namesTable);
    final names = <String, String>{};
    if (state[1] != catalog) {
      final times = await _renamed(tracks, kept, names);
      if (times == null) return null;
      spans.addAll([for (final at in times) (at, at)]);
    }
    const day = 86400;
    final end = _second(now()) + day;
    spans = _merged(spans, 6 * 3600);
    if (spans.length > 1500) return null;
    spans = _merged([
      for (final (from, until) in spans) await _alone(kept, from, until),
    ], 0);
    final local = <(String, int, String)>[];
    final reported = <ReportedPlay>[];
    final known = <String>{};
    for (final (from, until) in spans) {
      for (final row in kept) {
        final source = row['source'] as String;
        for (final play in await archive.plays(
          source,
          row['user'] as String,
          math.max(1, from),
          math.min(until + 1, end),
        )) {
          reported.add((source: source, play: play));
        }
      }
      if (reported.length > 6000) return null;
      String text(int at) => DateTime.fromMillisecondsSinceEpoch(
        at * 1000,
        isUtc: true,
      ).toIso8601String();
      for (final row in await db.rawQuery(
        'SELECT h.track_id,h.started_at,t.title FROM history h JOIN tracks t ON t.id=h.track_id WHERE h.started_at>=? AND h.started_at<?',
        [text(from - day), text(until + day)],
      )) {
        if (DateTime.tryParse('${row['started_at']}') case final heard?) {
          final at = _second(heard);
          if (at < from - 2 * samePlaySeconds ||
              at > until + 2 * samePlaySeconds) {
            continue;
          }
          local.add((row['track_id'] as String, at, row['title'] as String));
        }
      }
      for (final row in await db.rawQuery(
        'SELECT track_id,at,artist,title FROM outside_plays WHERE at BETWEEN ? AND ?',
        [from, until],
      )) {
        known.add(
          outsideKey(
            row['track_id'] as String,
            row['at'] as int,
            row['artist'] as String,
            row['title'] as String,
          ),
        );
      }
    }
    await _recognize(tracks, [for (final row in reported) row.play], names);
    final used = names.values.toSet();
    final input = (
      library: [
        for (final track in tracks)
          if (used.contains(track.id)) track,
      ],
      local: local,
      reported: reported,
      known: known,
    );
    final change = reported.length < 400
        ? outsidePlays(input, names: names)
        : await compute(_outsideWithNames, (input, names));
    return (
      added: change.added,
      removed: change.removed,
      names: [
        for (final MapEntry(:key, :value) in names.entries)
          if (key.split('\u0000') case [final artist, final title, final album])
            (artist, title, album, value),
      ],
    );
  }

  /// Puts together spans less than [near] seconds apart.
  static List<(int, int)> _merged(List<(int, int)> spans, int near) {
    final order = List.of(spans)..sort((a, b) => a.$1.compareTo(b.$1));
    final result = <(int, int)>[];
    for (final (from, until) in order) {
      if (result.isNotEmpty && from - result.last.$2 <= near) {
        final (first, last) = result.removeLast();
        result.add((first, math.max(last, until)));
      } else {
        result.add((from, until));
      }
    }
    return result;
  }

  /// Plays close to each other are decided together: the span grows until
  /// nothing else is near its ends.
  Future<(int, int)> _alone(
    List<Map<String, Object?>> kept,
    int from,
    int until,
  ) async {
    const near = 2 * samePlaySeconds + 1;
    final db = store.database;
    Future<int?> edge(String which, int a, int b) async =>
        (await db.rawQuery(
              'SELECT $which(a.at) AS at FROM scrobble_archive a WHERE ${_these(kept, 'a')} AND a.at BETWEEN ? AND ?',
              [..._whose(kept), a, b],
            )).first['at']
            as int?;
    int? next;
    do {
      next = await edge('MIN', from - near, from - 1);
      from = next ?? from;
    } while (next != null);
    do {
      next = await edge('MAX', until + 1, until + near);
      until = next ?? until;
    } while (next != null);
    return (from, until);
  }

  /// Fills [names] with the song of each of [plays]: remembered, or found in
  /// the library when it is the first time.
  Future<void> _recognize(
    List<Track> tracks,
    List<Scrobble> plays,
    Map<String, String> names,
  ) async {
    final wanted = <String, Scrobble>{};
    for (final play in List.of(plays)
      ..sort((a, b) => a.playedAt!.compareTo(b.playedAt!))) {
      final key = _nameKey(play.artist, play.title, play.album);
      if (!names.containsKey(key)) wanted.putIfAbsent(key, () => play);
    }
    const part = 1000;
    final keys = wanted.keys.toList();
    for (var i = 0; i < keys.length; i += part) {
      final these = [for (final key in keys.skip(i).take(part)) wanted[key]!];
      for (final row in await store.database.rawQuery(
        'SELECT n.artist,n.title,n.album,n.track_id FROM json_each(?) j CROSS JOIN outside_names n'
        r" WHERE n.artist=json_extract(j.value,'$[0]') AND n.title=json_extract(j.value,'$[1]') AND n.album=json_extract(j.value,'$[2]')",
        [
          jsonEncode([
            for (final play in these) [play.artist, play.title, play.album],
          ]),
        ],
      )) {
        names[_nameKey(
              row['artist'] as String,
              row['title'] as String,
              row['album'] as String,
            )] =
            row['track_id'] as String;
      }
    }
    final unknown = [for (final key in keys) if (!names.containsKey(key)) key];
    for (var i = 0; i < unknown.length; i += part) {
      final these = unknown.skip(i).take(part).toList();
      final found = await desk.askTracks(tracks, _songsOf, [
        for (final key in these) wanted[key]!,
      ]);
      for (final (n, key) in these.indexed) {
        names[key] = found[n];
      }
    }
  }

  /// After a change in the library: the times of the plays whose names are of
  /// another song now, which go to [names]. Null when they are too many.
  Future<List<int>?> _renamed(
    List<Track> tracks,
    List<Map<String, Object?>> kept,
    Map<String, String> names,
  ) async {
    final db = store.database;
    await db.execute('DROP TABLE IF EXISTS temp.outside_look');
    try {
      // The first play of each name decides, as when all is done at once.
      await db.execute(
        'CREATE TEMP TABLE outside_look AS SELECT a.artist,a.title,a.album,MIN(a.at) AS at,a.duration_ms,a.mapped_title,a.mapped_artist FROM scrobble_archive a WHERE ${_these(kept, 'a')} GROUP BY a.artist,a.title,a.album',
        _whose(kept),
      );
      const part = 1500;
      final moved = <Scrobble>[];
      var after = 0;
      while (true) {
        final rows = await db.rawQuery(
          'SELECT l.rowid AS place,l.*,n.track_id AS song FROM temp.outside_look l LEFT JOIN outside_names n ON n.artist=l.artist AND n.title=l.title AND n.album=l.album WHERE l.rowid>? ORDER BY l.rowid LIMIT $part',
          [after],
        );
        if (rows.isEmpty) break;
        after = rows.last['place'] as int;
        final plays = [
          for (final row in rows)
            Scrobble(
              row['title'] as String,
              row['artist'] as String,
              row['album'] as String,
              null,
              duration: Duration(milliseconds: row['duration_ms'] as int),
              mappedTitle: row['mapped_title'] as String,
              mappedArtist: row['mapped_artist'] as String,
            ),
        ];
        final found = await desk.askTracks(tracks, _songsOf, plays);
        for (final (i, play) in plays.indexed) {
          final song = rows[i]['song'];
          if (song == found[i]) continue;
          names[_nameKey(play.artist, play.title, play.album)] = found[i];
          // A name never seen is of a play that just came, or of one that the
          // other service told better.
          if (song != null) moved.add(play);
        }
        if (moved.length > 3000) return null;
      }
      if (moved.isEmpty) return const [];
      return [
        for (final row in await db.rawQuery(
          'SELECT DISTINCT a.at AS at FROM scrobble_archive a WHERE ${_these(kept, 'a')} AND (a.artist,a.title,a.album) IN'
          r" (SELECT json_extract(value,'$[0]'),json_extract(value,'$[1]'),json_extract(value,'$[2]') FROM json_each(?))",
          [
            ..._whose(kept),
            jsonEncode([
              for (final play in moved) [play.artist, play.title, play.album],
            ]),
          ],
        ))
          row['at'] as int,
      ];
    } finally {
      await db.execute('DROP TABLE IF EXISTS temp.outside_look');
    }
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

  /// The accounts that count and what changed in them since the last time,
  /// seen at the same moment.
  Future<(List<Map<String, Object?>>, List<Map<String, Object?>>)>
  _sources() async {
    for (final statement in ScrobbleArchive.createStatements) {
      await store.database.execute(statement);
    }
    final wanted = accounts();
    return store.database.transaction((txn) async {
      final rows = await txn.rawQuery(
        'SELECT source,user,COUNT(*) AS plays,MAX(at) AS last,SUM(at%1000003) AS mark FROM scrobble_archive GROUP BY source,user ORDER BY source,user',
      );
      final news = await txn.query('scrobble_changes', orderBy: 'id');
      return (
        [
          for (final row in rows)
            if (wanted[row['source']] case final user
                when user == null || user.toLowerCase() == row['user'])
              row,
        ],
        news,
      );
    });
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

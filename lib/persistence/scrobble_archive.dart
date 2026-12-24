import 'dart:math' as math;

import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../infrastructure/lastfm.dart';

/// A play reported by an online service, with what helps to find the song.
class Scrobble extends LastFmTrack {
  const Scrobble(
    super.title,
    super.artist,
    super.album,
    super.playedAt, {
    this.duration = Duration.zero,
    this.mappedTitle = '',
    this.mappedArtist = '',
  });
  final Duration duration;

  /// Names the service itself recognized, when they differ from the sent ones.
  final String mappedTitle, mappedArtist;
}

/// Seconds since 1970; [from] is included and [until] is not.
typedef ScrobbleGap = ({int from, int until});

/// Plays already read from a service, kept on this computer. Old plays do not
/// change, so each period is read once and later updates ask only for what is
/// missing. An interrupted read continues where it stopped.
class ScrobbleArchive {
  ScrobbleArchive(this.database, {DateTime Function()? now})
    : now = now ?? DateTime.now;
  final Database database;
  final DateTime Function() now;

  /// Players may send plays late, so the most recent days are read again.
  static const unsettled = Duration(days: 14);

  static const dropStatements = [
    'DROP TABLE IF EXISTS scrobble_archive',
    'DROP TABLE IF EXISTS scrobble_ranges',
    'DROP TABLE IF EXISTS scrobble_changes',
    'DROP TABLE IF EXISTS scrobble_reads',
  ];

  static const createStatements = [
    'CREATE TABLE IF NOT EXISTS scrobble_archive(source TEXT NOT NULL,user TEXT NOT NULL,at INTEGER NOT NULL,artist TEXT NOT NULL,title TEXT NOT NULL,album TEXT NOT NULL,duration_ms INTEGER NOT NULL DEFAULT 0,mapped_title TEXT NOT NULL DEFAULT \'\',mapped_artist TEXT NOT NULL DEFAULT \'\',PRIMARY KEY(source,user,at,artist,title)) WITHOUT ROWID',
    'CREATE TABLE IF NOT EXISTS scrobble_ranges(source TEXT NOT NULL,user TEXT NOT NULL,start INTEGER NOT NULL,stop INTEGER NOT NULL,PRIMARY KEY(source,user,start))',
    // What each page changed, until the history takes it (5.1): how many
    // plays more or less, and the difference in the sum that tells whether
    // the archive is the one that was already put together.
    'CREATE TABLE IF NOT EXISTS scrobble_changes(id INTEGER PRIMARY KEY AUTOINCREMENT,source TEXT NOT NULL,user TEXT NOT NULL,start INTEGER NOT NULL,stop INTEGER NOT NULL,plays INTEGER NOT NULL,mark INTEGER NOT NULL)',
    // When each account was last read, and last read with two weeks to spare.
    'CREATE TABLE IF NOT EXISTS scrobble_reads(source TEXT NOT NULL,user TEXT NOT NULL,at INTEGER NOT NULL,deep INTEGER NOT NULL,PRIMARY KEY(source,user))',
  ];

  /// Part of the sum of the plays of an account, as the history adds it up.
  static int mark(int at) => at % 1000003;

  Future<void> _schema() async {
    for (final statement in createStatements) {
      await database.execute(statement);
    }
  }

  Future<List<ScrobbleGap>> _ranges(
    DatabaseExecutor db,
    String source,
    String user,
  ) async => [
    for (final row in await db.query(
      'scrobble_ranges',
      where: 'source=? AND user=?',
      whereArgs: [source, user.toLowerCase()],
      orderBy: 'start',
    ))
      (from: row['start'] as int, until: row['stop'] as int),
  ];

  /// Parts of the period not read yet, newest first.
  Future<List<ScrobbleGap>> gaps(
    String source,
    String user,
    int from,
    int until,
  ) async {
    await _schema();
    final result = <ScrobbleGap>[];
    var cursor = from;
    for (final range in await _ranges(database, source, user)) {
      if (range.until <= cursor) continue;
      if (range.from >= until) break;
      if (range.from > cursor) {
        result.add((from: cursor, until: range.from));
      }
      cursor = math.max(cursor, range.until);
    }
    if (cursor < until) result.add((from: cursor, until: until));
    return result.reversed.toList();
  }

  /// Stores a page and marks its interval as read. What was stored for the
  /// interval is replaced, so plays removed from the service disappear too.
  Future<void> save(
    String source,
    String user,
    ScrobbleGap interval,
    List<Scrobble> plays,
  ) async {
    await _schema();
    final account = user.toLowerCase();
    final settled =
        now().toUtc().subtract(unsettled).millisecondsSinceEpoch ~/ 1000;
    await database.transaction((txn) async {
      final batch = txn.batch();
      // Most pages bring what is already here: only the difference is written.
      final kept = {
        for (final row in await txn.query(
          'scrobble_archive',
          where: 'source=? AND user=? AND at>=? AND at<?',
          whereArgs: [source, account, interval.from, interval.until],
        ))
          (row['at'] as int, row['artist'] as String, row['title'] as String): (
            row['album'] as String,
            row['duration_ms'] as int,
            row['mapped_title'] as String,
            row['mapped_artist'] as String,
          ),
      };
      final told = {
        for (final play in plays)
          if (play.playedAt!.millisecondsSinceEpoch ~/ 1000 case final at
              when at >= interval.from && at < interval.until)
            (at, play.artist, play.title): (
              play.album,
              play.duration.inMilliseconds,
              play.mappedTitle,
              play.mappedArtist,
            ),
      };
      int? first, last;
      var more = 0, difference = 0;
      void changed(int at) {
        first = math.min(first ?? at, at);
        last = math.max(last ?? at, at);
      }

      for (final (at, artist, title) in kept.keys) {
        if (told.containsKey((at, artist, title))) continue;
        changed(at);
        more--;
        difference -= mark(at);
        batch.delete(
          'scrobble_archive',
          where: 'source=? AND user=? AND at=? AND artist=? AND title=?',
          whereArgs: [source, account, at, artist, title],
        );
      }
      for (final MapEntry(:key, :value) in told.entries) {
        final before = kept[key];
        if (before == value) continue;
        final (at, artist, title) = key;
        changed(at);
        if (before == null) {
          more++;
          difference += mark(at);
        }
        final (album, duration, mappedTitle, mappedArtist) = value;
        batch.insert('scrobble_archive', {
          'source': source,
          'user': account,
          'at': at,
          'artist': artist,
          'title': title,
          'album': album,
          'duration_ms': duration,
          'mapped_title': mappedTitle,
          'mapped_artist': mappedArtist,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      if (first != null) {
        batch.insert('scrobble_changes', {
          'source': source,
          'user': account,
          'start': first,
          'stop': last,
          'plays': more,
          'mark': difference,
        });
      }
      var start = interval.from, stop = math.min(interval.until, settled);
      if (stop > start) {
        for (final range in await _ranges(txn, source, user)) {
          if (range.until < start || range.from > stop) continue;
          start = math.min(start, range.from);
          stop = math.max(stop, range.until);
          batch.delete(
            'scrobble_ranges',
            where: 'source=? AND user=? AND start=?',
            whereArgs: [source, account, range.from],
          );
        }
        batch.insert('scrobble_ranges', {
          'source': source,
          'user': account,
          'start': start,
          'stop': stop,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      await batch.commit(noResult: true);
    });
  }

  Future<List<Scrobble>> plays(
    String source,
    String user,
    int from,
    int until,
  ) async {
    await _schema();
    return [
      for (final row in await database.query(
        'scrobble_archive',
        where: 'source=? AND user=? AND at>=? AND at<?',
        whereArgs: [source, user.toLowerCase(), from, until],
        orderBy: 'at',
      ))
        Scrobble(
          row['title'] as String,
          row['artist'] as String,
          row['album'] as String,
          DateTime.fromMillisecondsSinceEpoch(
            (row['at'] as int) * 1000,
            isUtc: true,
          ),
          duration: Duration(milliseconds: row['duration_ms'] as int),
          mappedTitle: row['mapped_title'] as String,
          mappedArtist: row['mapped_artist'] as String,
        ),
    ];
  }

  /// Artists heard before a moment, by the names the service gave.
  Future<Set<String>> artistsBefore(String source, String user, int at) async {
    await _schema();
    return {
      for (final row in await database.rawQuery(
        'SELECT DISTINCT artist FROM scrobble_archive WHERE source=? AND user=? AND at<?',
        [source, user.toLowerCase(), at],
      ))
        row['artist'] as String,
    };
  }

  /// How many plays are kept, to notice when there are new ones.
  Future<int> size(String source) async {
    await _schema();
    final rows = await database.rawQuery(
      'SELECT COUNT(*) AS plays FROM scrobble_archive WHERE source=?',
      [source],
    );
    return rows.single['plays'] as int;
  }

  /// Years with something read.
  Future<List<int>> years(String source, String user) async {
    await _schema();
    return [
      for (final row in await database.rawQuery(
        "SELECT DISTINCT CAST(strftime('%Y',at,'unixepoch','localtime') AS INTEGER) AS year FROM scrobble_archive WHERE source=? AND user=? ORDER BY year DESC",
        [source, user.toLowerCase()],
      ))
        row['year'] as int,
    ];
  }

  /// Forgets what was read, so the next update reads the service again.
  Future<void> clear(String source) async {
    await _schema();
    for (final table in [
      'scrobble_archive',
      'scrobble_ranges',
      'scrobble_changes',
      'scrobble_reads',
    ]) {
      await database.delete(table, where: 'source=?', whereArgs: [source]);
    }
  }
}

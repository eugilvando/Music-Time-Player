import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/infrastructure/lastfm.dart';
import 'package:music_time/library/catalog.dart';
import 'package:music_time/library/play_history.dart';
import 'package:music_time/library/scrobble_match.dart';
import 'package:music_time/persistence/scrobble_archive.dart';

import 'memory_check.dart' show write;

List<Scrobble> plays(int count) {
  final now = DateTime.now();
  return [
    for (var i = 0; i < count; i++)
      () {
        final n = (i * 7919) % 28000, own = i % 5 != 0;
        return Scrobble(
          own ? 'Música inventada número $n' : 'Outra $n',
          own ? 'Artista Fictício ${n ~/ 36}' : 'Fora $n',
          own ? 'Álbum inventado ${n ~/ 12}' : '',
          now.subtract(Duration(minutes: 15 * i)),
          duration: const Duration(seconds: 200),
        );
      }(),
  ];
}

List<String> steps(List<Track> tracks) {
  final out = <String>[];
  final clock = Stopwatch()..start();
  void done(String name) {
    out.add('  bench $name: ${clock.elapsedMilliseconds} ms');
    clock.reset();
  }
  final all = plays(100000);
  done('make plays');
  for (final t in tracks) { matchKey(t.title); }
  done('matchKey of ${tracks.length}');
  for (final t in tracks) { looseTitle(t.title); }
  done('looseTitle of ${tracks.length}');
  for (final t in tracks) { t.artistNames; }
  done('artistNames');
  final matcher = LibraryMatcher(tracks);
  matcher.find(all[1]);
  done('names of the matcher');
  matcher.find(all[0]);
  done('titles of the matcher');
  for (var i = 1; i < 20000; i++) { if (i % 5 != 0) matcher.find(all[i]); }
  done('16000 exact');
  for (var i = 0; i < 25000; i += 5) { matcher.find(all[i]); }
  done('5000 not found');
  outsidePlays((library: tracks, local: const [], reported: [for (final p in all) (source: 'listenbrainz', play: p)], known: const {}));
  done('outsidePlays whole');
  return out;
}

Future<void> benchDb(LibraryStore store, List<Track> tracks) async {
  final db = store.database;
  final clock = Stopwatch()..start();
  void done(String name) {
    write('  db $name: ${clock.elapsedMilliseconds} ms');
    clock.reset();
  }
  await db.rawQuery('SELECT COUNT(*) FROM history');
  done('nothing');
  await store.catalogVersion();
  done('catalog version');
  await db.rawQuery('SELECT source,user,COUNT(*) AS plays,MAX(at) AS last,SUM(at%1000003) AS mark FROM scrobble_archive GROUP BY source,user ORDER BY source,user');
  done('sources');
  var after = -1, n = 0;
  while (true) {
    final rows = await db.rawQuery('SELECT h.id AS place, h.track_id,h.started_at,t.title FROM history h JOIN tracks t ON t.id=h.track_id WHERE 1 AND h.id>? ORDER BY h.id LIMIT 5000', [after]);
    n += rows.length;
    if (rows.length < 5000) break;
    after = rows.last['place'] as int;
  }
  done('history $n');
  final archive = ScrobbleArchive(db);
  final span = (await db.rawQuery("SELECT MIN(at) a, MAX(at) b FROM scrobble_archive")).first;
  var count = 0;
  for (var at = span['a'] as int; at <= (span['b'] as int); at += 120 * 86400) {
    count += (await archive.plays('listenbrainz', 'probe', at, at + 120 * 86400)).length;
  }
  done('plays $count');
  final change = await outsidePlaysInParts((library: tracks, local: const [], reported: [for (final p in plays(20000)) (source: 'listenbrainz', play: p)], known: const {}));
  done('match 20000');
  Future<void> put(String table) async {
    for (var i = 0; i < change.added.length; i += 2000) {
      await db.rawInsert('INSERT OR IGNORE INTO $table(track_id,at,started_at,listened_ms,title,artist,album)'
          r" SELECT json_extract(value,'$[0]'),json_extract(value,'$[1]'),json_extract(value,'$[2]'),json_extract(value,'$[3]'),json_extract(value,'$[4]'),json_extract(value,'$[5]'),json_extract(value,'$[6]') FROM json_each(?)",
        [jsonEncode([for (final p in change.added.skip(i).take(2000)) [p.id, p.at, DateTime.fromMillisecondsSinceEpoch(p.at * 1000, isUtc: true).toIso8601String(), p.listened, p.title, p.artist, p.album]])]);
    }
  }
  await db.execute("CREATE TABLE plain(track_id TEXT, at INTEGER, started_at TEXT, listened_ms INTEGER, title TEXT, artist TEXT, album TEXT)");
  done('made');
  await put('plain');
  done('20000 in a plain table');
  await put('outside_plays');
  done('20000 in outside_plays');
  write('  ${(await db.rawQuery("SELECT sqlite_version() v")).first} ${await db.rawQuery("SELECT name, tbl_name FROM sqlite_master WHERE type='trigger' AND tbl_name IN ('outside_plays','track_stats','history')")}');
  write('  ${await db.rawQuery("EXPLAIN QUERY PLAN UPDATE track_stats SET play_count=1 WHERE track_id='a'")}');
  await db.delete('outside_plays');
  done('deleted');
  await db.execute('DROP TRIGGER outside_stats_insert');
  await put('outside_plays');
  done('20000 without the trigger');
}

Future<void> bench(List<Track> tracks) async {
  (await compute(steps, tracks)).forEach(write);
  final clock = Stopwatch()..start();
  final change = await outsidePlaysInParts((library: tracks, local: const [], reported: [for (final p in plays(100000)) (source: 'listenbrainz', play: p)], known: const {}));
  write('  bench in parts: ${clock.elapsedMilliseconds} ms, ${change.added.length}');
}

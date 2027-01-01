import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/library/alternative_insights.dart';
import 'package:music_time/library/library_desk.dart';
import 'package:music_time/library/play_history.dart';
import 'package:music_time/library/scrobble_match.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/persistence/scrobble_archive.dart';

final today = DateTime.utc(2026, 12, 20, 15);
int seconds(DateTime at) => at.millisecondsSinceEpoch ~/ 1000;
DateTime moment(int at) =>
    DateTime.fromMillisecondsSinceEpoch(at * 1000, isUtc: true);

List<Track> songs(int count) => [
  for (var i = 0; i < count; i++)
    Track(
      id: 's$i',
      localPath: 's$i.mp3',
      title: 'Song $i',
      artist: 'Artist ${i % 20}',
      album: 'Album ${i ~/ 10}',
      duration: Duration(seconds: 200 + i % 40),
    ),
];

Scrobble play(int song, int at) => Scrobble(
  'Song $song',
  'Artist ${song % 20}',
  'Album ${song ~/ 10}',
  moment(at),
  duration: Duration(seconds: 200 + song % 40),
);

void main() {
  late LibraryDesk desk;
  setUp(() => desk = LibraryDesk());
  tearDown(() => desk.close());

  PlayHistory historyOf(
    LibraryStore store,
    List<Track> Function() library, {
    DateTime Function()? now,
    List<OutsideReader> Function()? readers,
  }) => PlayHistory(
    store,
    library: library,
    enabled: () => true,
    now: now ?? () => today,
    readers: readers ?? () => const [],
    desk: desk,
  );

  /// Every play of elsewhere, and what they add to the counts.
  Future<List<String>> state(LibraryStore store) async => [
    for (final row in await store.database.rawQuery(
      'SELECT at,track_id,artist,title,album,listened_ms FROM outside_plays ORDER BY at,track_id,artist,title',
    ))
      '${row.values}',
    for (final row in await store.database.rawQuery(
      'SELECT track_id,play_count,last_played FROM track_stats ORDER BY track_id',
    ))
      '${row.values}',
  ];

  /// What working out everything again would give.
  Future<List<String>> again(
    LibraryStore store,
    List<Track> Function() library,
  ) async {
    await store.database.delete('outside_state');
    await store.database.delete('outside_plays');
    final history = historyOf(store, library);
    await history.fold();
    expect(history.worked, 'whole');
    history.dispose();
    return state(store);
  }

  test('only what changed is worked out, and equals all of it', () async {
    for (var seed = 0; seed < 12; seed++) {
      final random = Random(seed);
      final store = await LibraryStore.open(':memory:');
      var library = songs(60);
      await store.addTracks(library);
      final archive = ScrobbleArchive(store.database, now: () => today);
      final history = historyOf(store, () => library);
      final start = seconds(DateTime.utc(2026, 10)), end = seconds(today);
      // Two services, plays a few seconds or minutes apart, some twice and
      // some of songs that are not here.
      final told = {
        'listenbrainz': <Scrobble>[],
        'lastfm': <Scrobble>[],
      };
      int time() => start + random.nextInt(end - start) ~/ 30 * 30;
      void more(int count) {
        for (var i = 0; i < count; i++) {
          var at = time();
          for (var n = 0; n <= random.nextInt(4); n++) {
            final song = random.nextInt(80);
            at += 20 + random.nextInt(90);
            if (at >= end) break;
            told['listenbrainz']!.add(play(song, at));
            if (random.nextBool()) {
              told['lastfm']!.add(play(song, at + random.nextInt(80)));
            }
          }
        }
      }

      Future<void> read(int from) async {
        for (final MapEntry(key: source, value: plays) in told.entries) {
          await archive.save(source, 'gil', (from: from, until: end + 200), [
            for (final p in plays)
              if (seconds(p.playedAt!) >= from) p,
          ]);
        }
      }

      more(60);
      await read(start);
      await history.fold();
      expect(history.worked, 'whole', reason: 'seed $seed');
      for (var round = 0; round < 6; round++) {
        final what = random.nextInt(4);
        if (what == 0) {
          // Forgotten in the service.
          for (final plays in told.values) {
            plays.removeWhere((_) => random.nextInt(25) == 0);
          }
        } else if (what == 1) {
          // Heard here, and told to the services too.
          final song = random.nextInt(60), at = time();
          await store.recordHistory(
            's$song',
            moment(at),
            const Duration(minutes: 3),
          );
          told['listenbrainz']!.add(play(song, at + random.nextInt(20)));
        } else if (what == 2) {
          // Another library: some songs go and others come.
          library = [
            for (final (i, track) in songs(80).indexed)
              if (i % 80 != seed && random.nextInt(12) != 0) track,
          ];
          await store.addTracks(library);
          // Taking songs out of the list alone does not tell the store.
          await store.database.execute('UPDATE catalog_version SET n=n+1');
        }
        more(3);
        await read(start);
        history.worked = '';
        await history.fold();
        expect(history.worked, isNot('whole'), reason: 'seed $seed.$round');
        expect(await store.database.query('scrobble_changes'), isEmpty);
        final mine = await state(store);
        final whole = await again(store, () => library);
        expect(mine, whole, reason: 'seed $seed, round $round, what $what');
      }
      history.dispose();
      await store.close();
    }
  });

  test('what played here comes back and changes nothing', () async {
    final store = await LibraryStore.open(':memory:');
    addTearDown(store.close);
    final library = songs(30);
    await store.addTracks(library);
    final archive = ScrobbleArchive(store.database, now: () => today);
    final until = seconds(today);
    final plays = [for (var i = 0; i < 200; i++) play(i % 30, until - 90000 - i * 700)];
    await archive.save('listenbrainz', 'gil', (from: 1, until: until), plays);
    final history = historyOf(store, () => library);
    addTearDown(history.dispose);
    expect(await history.fold(), isTrue);
    final arrived = history.arrived, copies = desk.copies;
    await store.recordHistory('s3', moment(until - 600), const Duration(minutes: 3));
    await archive.save('listenbrainz', 'gil', (from: 1, until: until), [
      ...plays,
      play(3, until - 598),
    ]);
    expect(await history.fold(), isFalse);
    expect(history.worked, 'part');
    expect(history.arrived, arrived);
    // The name was known: the library was not even needed.
    expect(desk.copies, copies);
    // The same page again is no change at all.
    await archive.save('listenbrainz', 'gil', (from: 1, until: until), [
      ...plays,
      play(3, until - 598),
    ]);
    expect(await store.database.query('scrobble_changes'), isEmpty);
  });

  test('something else in the archive makes it all again', () async {
    final store = await LibraryStore.open(':memory:');
    addTearDown(store.close);
    final library = songs(30);
    await store.addTracks(library);
    final archive = ScrobbleArchive(store.database, now: () => today);
    await archive.save('listenbrainz', 'gil', (from: 1, until: 9000), [play(1, 5000)]);
    final history = historyOf(store, () => library);
    addTearDown(history.dispose);
    await history.fold();
    // A backup writes by itself.
    await store.database.insert('scrobble_archive', {
      'source': 'listenbrainz',
      'user': 'gil',
      'at': 7000,
      'artist': 'Artist 2',
      'title': 'Song 2',
      'album': '',
    });
    history.worked = '';
    expect(await history.fold(), isTrue);
    expect(history.worked, 'whole');
    expect(history.plays, 2);
    // And what 5.0.1 left.
    await store.database.update('outside_state', {'signature': '1|7|x'});
    history.worked = '';
    await history.fold();
    expect(history.worked, 'whole');
    expect(history.plays, 2);
  });

  for (final source in ['listenbrainz', 'lastfm']) {
    test('$source is asked on opening and with the statistics', () async {
      final store = await LibraryStore.open(':memory:');
      addTearDown(store.close);
      final library = songs(30);
      await store.addTracks(library);
      var now = today, down = false;
      final asked = <(DateTime, DateTime)>[];
      final archive = ScrobbleArchive(store.database, now: () => now);
      final history = historyOf(
        store,
        () => library,
        now: () => now,
        readers: () => [
          OutsideReader(
            source: source,
            user: 'gil',
            first: (_) async => DateTime.utc(2026, 11),
            read: (from, until, request) async {
              asked.add((from.toUtc(), until.toUtc()));
              if (down) throw StateError('offline');
              await archive.save(source, 'gil', (
                from: seconds(from),
                until: seconds(until),
              ), const []);
            },
          ),
        ],
      );
      addTearDown(history.dispose);
      await history.update();
      expect(asked.first.$1, today.subtract(const Duration(days: 45)));
      asked.clear();
      // In and out of the statistics.
      for (var i = 0; i < 10; i++) {
        await history.visit();
      }
      await history.wake();
      await history.libraryChanged();
      expect(asked, isEmpty);
      now = now.add(const Duration(minutes: 20));
      await history.visit();
      // Only what is missing, with two days to spare.
      expect(asked, [(today.subtract(const Duration(days: 2)), now)]);
      asked.clear();
      // Without a connection there is no insisting.
      down = true;
      now = now.add(const Duration(hours: 13));
      await history.wake();
      expect(asked, hasLength(1));
      expect(history.failed, isTrue);
      await history.visit();
      await history.wake();
      expect(asked, hasLength(1));
      asked.clear();
      // Two weeks to spare once a week.
      down = false;
      now = now.add(const Duration(days: 8));
      await history.visit();
      expect(asked.first.$1, now.subtract(const Duration(days: 45)));
    });
  }

  test('an old year imported later arrives by itself', () async {
    final store = await LibraryStore.open(':memory:');
    addTearDown(store.close);
    final library = songs(30);
    await store.addTracks(library);
    final archive = ScrobbleArchive(store.database, now: () => today);
    int in2025(int i) => seconds(DateTime.utc(2025, 3)) + i * 3600;
    // 2025 is empty the first time, and read.
    var account = [
      for (var i = 0; i < 30; i++)
        play(i, seconds(DateTime.utc(2024, 6)) + i * 3600),
      for (var i = 0; i < 30; i++)
        play(i, seconds(DateTime.utc(2026, 6)) + i * 3600),
    ];
    final asked = <int>[];
    final history = historyOf(
      store,
      () => library,
      readers: () => [
        OutsideReader(
          source: 'listenbrainz',
          user: 'gil',
          first: (_) async => account.first.playedAt,
          count: (_) async => account.length,
          read: (from, until, request) async {
            for (final gap in await archive.gaps(
              'listenbrainz',
              'gil',
              seconds(from),
              seconds(until),
            )) {
              asked.add(moment(gap.from).year);
              await archive.save('listenbrainz', 'gil', gap, [
                for (final p in account)
                  if (seconds(p.playedAt!) case final at
                      when at >= gap.from && at < gap.until)
                    p,
              ]);
            }
          },
        ),
      ],
    );
    addTearDown(history.dispose);
    Future<int> of2025() async =>
        (await store.database.rawQuery(
              "SELECT COUNT(*) AS n FROM outside_plays WHERE started_at LIKE '2025%'",
            )).single['n']
            as int;
    await history.update();
    expect(history.plays, 60);
    asked.clear();
    await history.update();
    expect(asked, isNot(contains(2025)));

    account = [...account, for (var i = 0; i < 200; i++) play(i % 30, in2025(i))]
      ..sort((a, b) => a.playedAt!.compareTo(b.playedAt!));
    await history.update();
    expect(await of2025(), 200);
    expect(history.plays, 260);
    expect(await state(store), await again(store, () => library));
    // Once is enough.
    asked.clear();
    await history.update();
    expect(asked, isNot(contains(2025)));
  });

  test('a service that counts more than it gives is not read forever', () async {
    final store = await LibraryStore.open(':memory:');
    addTearDown(store.close);
    final library = songs(30);
    await store.addTracks(library);
    final archive = ScrobbleArchive(store.database, now: () => today);
    var old = 0;
    final history = historyOf(
      store,
      () => library,
      readers: () => [
        OutsideReader(
          source: 'listenbrainz',
          user: 'gil',
          first: (_) async => DateTime.utc(2025),
          count: (_) async => 500,
          read: (from, until, request) async {
            for (final gap in await archive.gaps(
              'listenbrainz',
              'gil',
              seconds(from),
              seconds(until),
            )) {
              if (moment(gap.from).year == 2025) old++;
              await archive.save('listenbrainz', 'gil', gap, const []);
            }
          },
        ),
      ],
    );
    addTearDown(history.dispose);
    for (var i = 0; i < 4; i++) {
      await history.update();
    }
    expect(old, 2);
  });

  test('what a report read joins the rest without asking anyone', () async {
    final store = await LibraryStore.open(':memory:');
    addTearDown(store.close);
    final library = songs(30);
    await store.addTracks(library);
    var reads = 0;
    final history = historyOf(
      store,
      () => library,
      readers: () => [
        OutsideReader(
          source: 'listenbrainz',
          user: 'gil',
          first: (_) async => null,
          read: (_, _, _) async => reads++,
        ),
      ],
    );
    addTearDown(history.dispose);
    await ScrobbleArchive(store.database, now: () => today).save(
      'listenbrainz',
      'gil',
      (from: 1, until: 9000),
      [play(1, 5000)],
    );
    await history.gathered();
    expect((history.plays, reads), (1, 0));
  });

  test('names for the reports are the same, asked once each', () async {
    final library = songs(40);
    final plays = [
      for (var i = 0; i < 500; i++)
        i % 7 == 0
            ? Scrobble('Song ${i % 50} (Remastered 2011)', 'Artist ${i % 50 % 20}', '', moment(1000 + i))
            : play(i % 60, 1000 + i),
    ];
    final here = playsWithLibraryNames((plays, library));
    final there = await namedByLibrary(plays, library, desk: desk);
    expect(there, hasLength(here.length));
    for (var i = 0; i < here.length; i++) {
      expect(
        (there[i].title, there[i].artist, there[i].album, there[i].credit, there[i].playedAt),
        (here[i].title, here[i].artist, here[i].album, here[i].credit, here[i].playedAt),
      );
    }
  });

  test('the first report is ready before the page opens', () async {
    final store = await LibraryStore.open(':memory:');
    addTearDown(store.close);
    await store.addTracks(songs(5));
    await store.recordHistory(
      's1',
      DateTime.now().subtract(const Duration(days: 1)),
      const Duration(minutes: 3),
    );
    final insights = AlternativeInsights(
      store,
      () async => throw StateError('not used'),
      source: 'all',
    );
    await insights.warm();
    final zone = DateTime.now().timeZoneOffset.inMinutes;
    final report = insights.peekCached('Music Time', '30:zone:$zone');
    expect(report?.scrobbles, 1);
    // The page has nothing left to do until something plays.
    expect(insights.beginAutomaticRefresh('Music Time', '30:zone:$zone'), isFalse);
    await store.recordHistory('s2', DateTime.now(), const Duration(minutes: 3));
    expect(insights.beginAutomaticRefresh('Music Time', '30:zone:$zone'), isTrue);
  });

  test('50 new plays among 100,000 take little', () async {
    final store = await LibraryStore.open(':memory:');
    addTearDown(store.close);
    final library = songs(28000);
    await store.addTracks(library);
    final archive = ScrobbleArchive(store.database, now: () => today);
    final until = seconds(today);
    final plays = [
      for (var i = 0; i < 100000; i++) play(i * 7919 % 30000, until - 90000 - i * 900),
    ];
    await archive.save('listenbrainz', 'gil', (from: 1, until: until), plays);
    final history = historyOf(store, () => library);
    addTearDown(history.dispose);
    final clock = Stopwatch()..start();
    await history.fold();
    final whole = clock.elapsedMilliseconds;
    final late = until - 2 * 86400;
    await archive.save('listenbrainz', 'gil', (from: late, until: until), [
      for (final p in plays)
        if (seconds(p.playedAt!) >= late) p,
      for (var i = 0; i < 50; i++) play(i * 13, until - 80000 + i * 700),
    ]);
    clock.reset();
    expect(await history.fold(), isTrue);
    final part = clock.elapsedMilliseconds;
    expect(history.worked, 'part');
    // ignore: avoid_print
    print('100000 plays: all of it $whole ms, 50 new ones $part ms');
    expect(part, lessThan(whole ~/ 3));
  }, timeout: const Timeout(Duration(minutes: 4)));
}

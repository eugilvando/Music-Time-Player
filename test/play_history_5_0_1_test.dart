import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/infrastructure/lastfm.dart';
import 'package:music_time/library/alternative_insights.dart';
import 'package:music_time/library/discover.dart';
import 'package:music_time/library/listening_insights.dart';
import 'package:music_time/library/play_history.dart';
import 'package:music_time/library/year_reviews.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/persistence/scrobble_archive.dart';
import 'package:music_time/presentation/history_page.dart';
import 'package:music_time/presentation/insights_sources_page.dart';

const songs = [
  Track(
    id: 'a',
    localPath: 'a.mp3',
    title: 'Construção',
    artist: 'Chico Buarque',
    album: 'Construção',
    duration: Duration(minutes: 6),
  ),
  Track(
    id: 'b',
    localPath: 'b.mp3',
    title: 'Creep',
    artist: 'Radiohead',
    album: 'Pablo Honey',
    duration: Duration(minutes: 4),
  ),
  Track(
    id: 'c',
    localPath: 'c.mp3',
    title: 'Baba O\'Riley',
    artist: 'The Who',
    album: 'Who\'s Next',
    duration: Duration(minutes: 5),
  ),
];

final today = DateTime.utc(2026, 12, 20, 15);

Scrobble told(String title, String artist, DateTime at) =>
    Scrobble(title, artist, '', at, duration: const Duration(minutes: 3));

Future<LibraryStore> library() async {
  final store = await LibraryStore.open(':memory:');
  await store.addTracks(songs);
  return store;
}

Future<void> keep(
  LibraryStore store,
  List<Scrobble> plays, {
  String source = 'listenbrainz',
}) => ScrobbleArchive(store.database, now: () => today).save(
  source,
  'gil',
  (from: 1, until: today.millisecondsSinceEpoch ~/ 1000),
  plays,
);

Future<LastFmClient> noApi() async => throw StateError('not used');

void main() {
  int seconds(DateTime at) => at.millisecondsSinceEpoch ~/ 1000;

  test('a history of years in parts is the same as at once', () async {
    final many = [
      for (var i = 0; i < 9000; i++)
        Track(
          id: 'big$i',
          localPath: 'big$i.mp3',
          title: 'Song $i',
          artist: 'Artist ${i % 700}',
          album: 'Album ${i ~/ 12}',
          duration: const Duration(minutes: 3),
        ),
    ];
    final start = today.subtract(const Duration(days: 900));
    final plays = [
      for (var i = 0; i < 12000; i++)
        i % 4 == 0
            ? told('Elsewhere $i', 'Nobody', start.add(Duration(hours: i)))
            : told(
                'Song ${i % 9000}',
                'Artist ${i % 9000 % 700}',
                start.add(Duration(hours: i)),
              ),
    ];
    final input = (
      library: many,
      local: [
        for (var i = 1; i < 2000; i += 2)
          ('big$i', seconds(start.add(Duration(hours: i))) + 5, 'Song $i'),
      ],
      reported: [for (final play in plays) (source: 'listenbrainz', play: play)],
      known: {for (var i = 0; i < 5000; i++) outsideKey('gone$i', i, '', '')},
    );
    final whole = outsidePlays(input);
    final parts = await outsidePlaysInParts(input);
    expect(parts.added, whole.added);
    expect(parts.removed, whole.removed);
    expect(whole.added.length, greaterThan(9000));
    expect(whole.removed, hasLength(5000));

    // And in the database: put, counted once, and taken out again.
    final store = await LibraryStore.open(':memory:');
    await store.addTracks(many);
    await keep(store, plays);
    var on = true;
    final history = PlayHistory(
      store,
      library: () => many,
      enabled: () => on,
      now: () => today,
    );
    expect(await history.fold(), isTrue);
    Future<int> number(String sql) async =>
        (await store.database.rawQuery(sql)).first.values.first! as int;
    expect(await number('SELECT COUNT(*) FROM outside_plays'), 12000);
    expect(await number('SELECT SUM(play_count) FROM track_stats'), 9000);
    // Counted at once, but as if one by one, and the trigger is there again.
    const wrong =
        "SELECT COUNT(*) FROM (SELECT track_id,play_count,last_played FROM track_stats EXCEPT SELECT track_id,COUNT(*),MAX(started_at) FROM all_plays GROUP BY track_id)";
    expect(await number(wrong), 0);
    expect(
      await number(
        "SELECT COUNT(*) FROM sqlite_master WHERE type='trigger' AND name='outside_stats_insert'",
      ),
      1,
    );
    expect(await history.fold(), isFalse);
    // The service forgot the plays of a month.
    final month = (
      from: seconds(start),
      until: seconds(start.add(const Duration(days: 30))),
    );
    await ScrobbleArchive(
      store.database,
      now: () => today,
    ).save('listenbrainz', 'gil', month, const []);
    expect(await history.fold(), isTrue);
    expect(await number('SELECT COUNT(*) FROM outside_plays'), 12000 - 720);
    expect(await number('SELECT SUM(play_count) FROM track_stats'), 9000 - 540);
    expect(await number(wrong), 0);
    on = false;
    await history.fold();
    expect(await number('SELECT COUNT(*) FROM outside_plays'), 0);
    history.dispose();
    await store.close();
  });

  test('what played here and was also sent counts once', () {
    final at = DateTime.utc(2026, 12, 1, 10);
    final change = outsidePlays((
      library: songs,
      local: [('b', seconds(at), 'Creep')],
      reported: [
        // Sent by this app, with a small difference of time.
        (
          source: 'listenbrainz',
          play: told('Creep', 'Radiohead', at.add(const Duration(seconds: 2))),
        ),
        // Another song right after it, in another player.
        (
          source: 'listenbrainz',
          play: told(
            'Construcao',
            'Chico Buarque',
            at.add(const Duration(seconds: 40)),
          ),
        ),
        // The same play in the two services.
        (
          source: 'lastfm',
          play: told(
            'Construção',
            'Chico Buarque',
            at.add(const Duration(seconds: 41)),
          ),
        ),
        (
          source: 'lastfm',
          play: told('Outra', 'Fora', at.add(const Duration(hours: 1))),
        ),
      ],
      known: {},
    ));
    expect(change.removed, isEmpty);
    expect(
      [for (final play in change.added) (play.id, play.title)],
      [('a', ''), ('', 'Outra')],
    );
    // How long comes from the file, or else from what was sent.
    expect(change.added.first.listened, 360000);
    expect(change.added.last.listened, 180000);
  });

  test('only the difference is written', () {
    final at = DateTime.utc(2026, 12, 1, 10);
    final change = outsidePlays((
      library: songs,
      local: [],
      reported: [
        (source: 'listenbrainz', play: told('Creep', 'Radiohead', at)),
      ],
      known: {
        outsideKey('b', seconds(at), '', ''),
        outsideKey('a', 5, '', ''),
      },
    ));
    expect(change.added, isEmpty);
    expect(change.removed, [outsideKey('a', 5, '', '')]);
  });

  test('every count of the library follows the whole history', () async {
    final store = await library();
    addTearDown(store.close);
    final here = DateTime.utc(2026, 12, 18, 9);
    await store.recordHistory('b', here, const Duration(minutes: 4));
    await keep(store, [
      told('Creep', 'Radiohead', here),
      told('Creep', 'Radiohead', DateTime.utc(2024, 3, 1)),
      told('Construção', 'Chico Buarque', DateTime.utc(2023, 5, 1)),
      told('Construção', 'Chico Buarque', DateTime.utc(2026, 12, 19)),
      told('Fora daqui', 'Alguém', DateTime.utc(2025, 1, 1)),
    ]);
    var on = true, changes = 0;
    final history = PlayHistory(
      store,
      library: () => songs,
      enabled: () => on,
      changed: () => changes++,
      now: () => today,
    );
    await history.update();
    expect((history.plays, history.missing), (4, 1));
    expect(history.since!.toUtc().year, 2023);
    expect(changes, 1);

    final stats = await store.listeningStats();
    expect(stats['a']!['play_count'], 2);
    expect(stats['b']!['play_count'], 2);
    expect(stats['c'], isNull);
    expect(stats['a']!['last_played'], startsWith('2026-12-19'));
    final all = await store.playsSince(DateTime.utc(2020));
    expect(
      [for (final play in all) (play.track.id, play.outside)],
      [('a', true), ('b', false), ('b', true), ('a', true)],
    );
    expect((await store.history()).length, 4);

    // Discover counts the same.
    final (local, online) = await readPlays(store);
    expect(online, isEmpty);
    expect(local.fold(0, (sum, row) => sum + row.count), 4);

    // Nothing new: nothing is worked out again.
    await history.update();
    expect(changes, 1);

    on = false;
    await history.restart();
    expect(history.plays, 0);
    expect((await store.listeningStats())['b']!['play_count'], 1);
    expect((await store.listeningStats())['a'], isNull);
    history.dispose();
  });

  test('a play told before it ended is not counted twice', () async {
    final store = await library();
    addTearDown(store.close);
    final at = DateTime.utc(2026, 12, 18, 9);
    await keep(store, [told('Creep', 'Radiohead', at)]);
    final history = PlayHistory(
      store,
      library: () => songs,
      enabled: () => true,
      now: () => today,
    );
    await history.update();
    expect((await store.listeningStats())['b']!['play_count'], 1);
    await store.recordHistory('b', at, const Duration(minutes: 4));
    expect((await store.listeningStats())['b']!['play_count'], 1);
    expect((await store.history()).single['outside'], 0);
    history.dispose();
  });

  test('the old history arrives year by year and goes on after a failure', () async {
    final store = await library();
    addTearDown(store.close);
    final asked = <int>[];
    var broken = true;
    final archive = ScrobbleArchive(store.database, now: () => today);
    final account = {
      2026: told('Creep', 'Radiohead', DateTime.utc(2026, 2, 1)),
      2025: told('Creep', 'Radiohead', DateTime.utc(2025, 2, 1)),
      2024: told('Construção', 'Chico Buarque', DateTime.utc(2024, 7, 1)),
    };
    final history = PlayHistory(
      store,
      library: () => songs,
      enabled: () => true,
      now: () => today,
      readers: () => [
        OutsideReader(
          source: 'listenbrainz',
          user: 'gil',
          first: (_) async => DateTime.utc(2024, 6, 1),
          read: (from, until, request) async {
            if (broken && until.year < 2026) throw StateError('offline');
            asked.add(until.year);
            await archive.save(
              'listenbrainz',
              'gil',
              (from: seconds(from), until: seconds(until)),
              [
                for (final play in account.values)
                  if (!play.playedAt!.isBefore(from) &&
                      play.playedAt!.isBefore(until))
                    play,
              ],
            );
          },
        ),
      ],
    );
    await history.update();
    expect(history.failed, isTrue);
    expect(history.working, isFalse);
    expect(history.plays, 2);
    asked.clear();
    broken = false;
    await history.update();
    expect(history.failed, isFalse);
    expect(history.plays, 3);
    // The years already read are not asked for again.
    expect(asked, [2026, 2025]);
    history.dispose();
  });

  test('statistics and the year with everything together', () async {
    final store = await library();
    addTearDown(store.close);
    final here = DateTime.utc(2026, 12, 18, 9);
    await store.recordHistory('b', here, const Duration(minutes: 4));
    await keep(store, [
      told('Creep', 'Radiohead', here),
      told('Construção', 'Chico Buarque', DateTime.utc(2026, 12, 17)),
      told('Fora daqui', 'Alguém', DateTime.utc(2026, 12, 16)),
      told('Antiga', 'Conhecido', DateTime.utc(2023, 12, 16)),
    ]);
    final history = PlayHistory(
      store,
      library: () => songs,
      enabled: () => true,
      now: () => today,
    );
    await history.update();
    Future<int> plays(String source) async => (await AlternativeInsights(
      store,
      noApi,
      source: source,
    ).load(
      user: 'Music Time',
      period: '30',
      from: DateTime.utc(2026, 12),
      until: today,
      request: ListeningRequest(),
    )).scrobbles;
    expect(await plays('local'), 1);
    expect(await plays('all'), 3);

    final years = YearReviews(
      AlternativeInsights(store, noApi, source: 'all'),
      now: () => today,
    );
    expect(await years.years('Music Time'), [2026, 2023]);
    final review = (await years.read('Music Time', 2026, songs))!;
    expect(review.plays, 3);
    history.dispose();
  });

  test('a report is made again only when something played', () async {
    final store = await library();
    addTearDown(store.close);
    final all = AlternativeInsights(store, noApi, source: 'all');
    expect(all.beginAutomaticRefresh('x', '30'), isTrue);
    expect(all.beginAutomaticRefresh('x', '30'), isFalse);
    await store.recordHistory('b', today, const Duration(minutes: 4));
    expect(all.beginAutomaticRefresh('x', '30'), isTrue);
  });

  test('everything together opens the list of sources', () {
    expect(
      availableInsightSources(
        lastfm: false,
        listenbrainz: true,
        together: true,
      ).keys,
      ['all', 'listenbrainz', 'local'],
    );
    expect(
      availableInsightSources(lastfm: false, listenbrainz: false).keys,
      ['local'],
    );
  });

  testWidgets('the history shows what played in another player', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = (await tester.runAsync(library))!;
    addTearDown(() => tester.runAsync(store.close));
    final now = DateTime.now();
    await tester.runAsync(() async {
      await store.recordHistory(
        'b',
        now.subtract(const Duration(minutes: 30)),
        const Duration(minutes: 4),
      );
      await ScrobbleArchive(store.database).save(
        'listenbrainz',
        'gil',
        (from: 1, until: seconds(now)),
        [
          told(
            'Construção',
            'Chico Buarque',
            now.subtract(const Duration(hours: 26)),
          ),
        ],
      );
      final history = PlayHistory(
        store,
        library: () => songs,
        enabled: () => true,
      );
      await history.fold();
      history.dispose();
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HistoryPage(
            store: store,
            onPlay: (_, _) async {},
            trackActions: (_) => const SizedBox(),
          ),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Creep'), findsWidgets);
    expect(find.text('Construção'), findsWidgets);
    expect(find.byTooltip('Em outro player'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

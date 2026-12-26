import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/infrastructure/lastfm.dart';
import 'package:music_time/library/alternative_insights.dart';
import 'package:music_time/library/artist_similarity.dart';
import 'package:music_time/library/catalog.dart';
import 'package:music_time/library/catalog_query.dart';
import 'package:music_time/library/community_data.dart';
import 'package:music_time/library/listening_insights.dart';
import 'package:music_time/library/ranked_radio.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/presentation/library_maintenance.dart';
import 'package:music_time/presentation/page_wait.dart';
import 'package:music_time/presentation/palette.dart';

Track song(String artist, int n, {String genre = 'Rock', String? title}) =>
    Track(
      id: '$artist$n',
      title: title ?? '$artist song $n',
      artist: artist,
      genre: genre,
      localPath: 'C:/music/$artist/$n.mp3',
    );

class _Related implements RelatedArtistsSource {
  _Related(this.names);
  final List<String> names;
  @override
  DataSource get source => DataSource.listenbrainz;
  @override
  bool get enabled => true;
  @override
  Future<List<String>> relatedArtists(
    String artist, {
    bool offline = false,
    bool refresh = false,
  }) async => names;
}

Future<LastFmClient> noApi() async => throw StateError('not used');

void main() {
  group('radio', () {
    final library = [
      for (final artist in ['Main', 'Near', 'Far', 'Apart'])
        for (var n = 0; n < 20; n++)
          song(artist, n, genre: artist == 'Apart' ? 'Jazz' : 'Rock'),
    ];
    final RadioKnown known = (
      rankings: {
        'main': ['Main song 7', 'Main song 3', 'Main song 11', 'Main song 1'],
        'near': ['Near song 5', 'Near song 9', 'Near song 2'],
      },
      stats: {
        'Far4': {'play_count': 9, 'last_played': '2026-01-01T00:00:00Z'},
        'Far8': {'play_count': 5, 'last_played': '2026-01-01T00:00:00Z'},
      },
      favorites: {'Far15'},
    );
    List<Track> radio({
      int count = 12,
      List<String> similar = const ['Near', 'Far', 'Nobody'],
      List<Track> seeds = const [],
      int seed = 1,
    }) => prepareRankedRadio((
      work: (
        tracks: library,
        artist: 'Main',
        count: count,
        radio: true,
        local: false,
        similar: similar,
      ),
      seeds: seeds,
      known: known,
      seed: seed,
    )).tracks;

    test('has the most popular songs of the artist and of the similar ones', () {
      for (var seed = 0; seed < 20; seed++) {
        final ids = {for (final t in radio(count: 9, seed: seed)) t.id};
        expect(ids, hasLength(9));
        // The ranking first; without one, what was heard. The third one is
        // drawn among the next, so that two radios are not equal.
        expect(ids, containsAll(['Main7', 'Main3', 'Near5', 'Near9']));
        expect(ids, containsAll(['Far4', 'Far8']));
        for (final artist in ['Near', 'Far']) {
          expect(ids.where((id) => id.startsWith(artist)), hasLength(3));
        }
        expect(ids.any((id) => id.startsWith('Apart')), isFalse);
      }
      final artists = [for (final t in radio(count: 9)) t.artist];
      expect(artists.take(3).toSet(), {'Main', 'Near', 'Far'});
    });

    test('starts with the song asked for and repeats nothing', () {
      final first = song('Main', 15);
      final list = radio(count: 30, seeds: [first]);
      expect(list.first.id, 'Main15');
      expect(list, hasLength(30));
      expect({for (final t in list) t.id}, hasLength(30));
    });

    test('a long one goes on with the same artists', () {
      final list = radio(count: 55);
      expect(list, hasLength(55));
      expect({for (final t in list) t.artist}, {'Main', 'Near', 'Far'});
    });

    test('the similar ones of the services come before the ones by genre', () async {
      final store = await LibraryStore.open(':memory:');
      addTearDown(store.close);
      await store.addTracks(library);
      final similarity = ArtistSimilarity(
        store,
        noApi,
        community: CommunityData(
          priority: () => DataSource.listenbrainz,
          related: [_Related(['Nobody', 'APART'])],
        ),
      );
      final names = (await similarity.nearest('Main')).names;
      expect(artistNameKey(names.first), 'apart');
      expect(names.map(artistNameKey).skip(1).take(2).toSet(), {'near', 'far'});
      expect(names.last, 'Nobody');
      // Discover and the page of the artist keep the ones of the library.
      expect(
        (await similarity.names('Main')).map(artistNameKey).toSet(),
        {'near', 'far'},
      );
    });
  });

  test('the first songs are the same ones without counting', () async {
    final store = await LibraryStore.open(':memory:');
    addTearDown(store.close);
    await store.addTracks([
      for (var i = 0; i < 260; i++)
        song('Band ${i % 7}', i, title: 'Título ${(i * 37) % 90}'),
    ]);
    await store.setLibraryHidden(['Band 33', 'Band 440'], true);
    for (final sort in ['title', 'artist', 'plays']) {
      for (final descending in [false, true]) {
        for (final visibility in ['visible', 'all', 'hidden']) {
          final query = CatalogSqlQuery(
            filters: CatalogFilters()..visibility = visibility,
            sort: sort,
            descending: descending,
          );
          expect(query.byTitle, sort == 'title');
          final page = await store.catalogPage(query, includeCovers: false);
          final start = await store.catalogStart(query);
          expect(
            [for (final t in start) t.id],
            [for (final t in page.tracks) t.id],
            reason: '$sort $descending $visibility',
          );
        }
      }
    }
    expect(
      CatalogSqlQuery(filters: CatalogFilters(), text: 'a').byTitle,
      isFalse,
    );
  });

  test('a report being prepared is shared, and told before it is kept', () async {
    final store = await LibraryStore.open(':memory:');
    addTearDown(store.close);
    await store.addTracks([song('Main', 1)]);
    await store.recordHistory(
      'Main1',
      DateTime.now().subtract(const Duration(days: 1)),
      const Duration(minutes: 3),
    );
    final insights = AlternativeInsights(store, noApi, source: 'local');
    final key = '30:zone:${DateTime.now().timeZoneOffset.inMinutes}';
    final made = insights.warm();
    final underway = insights.underway('Music Time', key);
    expect(underway, isNotNull);
    expect(await underway, same(await made));
    expect(insights.underway('Music Time', key), isNull);

    Object? told;
    final now = DateTime.now().toUtc();
    final report = await insights.load(
      user: 'Music Time',
      period: 'custom:test',
      from: now.subtract(const Duration(days: 3)),
      until: now,
      request: ListeningRequest(onReport: (report) => told = report),
    );
    expect(told, same(report));
    expect(report.scrobbles, 1);
  });

  testWidgets('what is right is green with "Make it pop" on and off', (
    tester,
  ) async {
    addTearDown(() => Palette.follow(null));
    for (final accent in [null, const Color(0xff2f7bff)]) {
      Palette.follow(accent);
      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey(accent),
          home: const Material(
            child: Row(children: [RightTag('Tudo certo')]),
          ),
        ),
      );
      final box = tester.widget<DecoratedBox>(
        find.descendant(
          of: find.byType(RightTag),
          matching: find.byType(DecoratedBox),
        ),
      );
      expect(
        (box.decoration as BoxDecoration).color,
        const Color(0xffb7e07a),
      );
      expect(find.text('Tudo certo'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  group('waiting', () {
    Future<void> show(
      WidgetTester tester,
      Widget page, {
      bool still = false,
    }) => tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: still),
          child: Scaffold(
            body: Stack(
              children: [
                Positioned.fill(child: page),
                const Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: 4,
                  child: TopWaitLine(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final line = find.byType(LinearProgressIndicator);

    testWidgets('nothing at first, then the shape and one line, and both go', (
      tester,
    ) async {
      for (final page in const [
        PageWait.rows(),
        PageWait.cards(),
        PageWait.cards(tall: false),
        PageWait.blocks(),
      ]) {
        await show(tester, page);
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.byType(WaitBlock), findsNothing);
        expect(line, findsNothing);
        await tester.pump(const Duration(milliseconds: 60));
        await tester.pump();
        expect(find.byType(WaitBlock), findsWidgets);
        expect(line, findsOneWidget);
        expect(tester.getTopLeft(line), Offset.zero);
        expect(tester.takeException(), isNull);
        await show(tester, const Text('ready'));
        await tester.pump();
        expect(line, findsNothing);
      }
      // What was quick never showed anything.
      await show(tester, const PageWait.rows());
      await tester.pump(const Duration(milliseconds: 100));
      await show(tester, const Text('ready'));
      await tester.pump(const Duration(seconds: 1));
      expect(line, findsNothing);
    });

    testWidgets('fits narrow windows and stays still when asked', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(320, 480)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      for (final page in const [
        PageWait.rows(),
        PageWait.cards(),
        PageWait.blocks(height: 300),
      ]) {
        await show(tester, page, still: true);
        await tester.pump(const Duration(milliseconds: 320));
        await tester.pumpAndSettle();
        expect(find.byType(WaitBlock), findsWidgets);
        expect(tester.takeException(), isNull);
        await show(tester, const SizedBox(), still: true);
        await tester.pump();
      }
    });
  });
}

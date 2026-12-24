import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/library/catalog.dart';
import 'package:music_time/library/home_catalog.dart';
import 'package:music_time/presentation/catalog_browser.dart';
import 'package:music_time/presentation/category_artwork.dart';
import 'package:music_time/presentation/home_page.dart';
import 'package:music_time/settings/app_settings.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/sources/provider_connections.dart';
import 'package:music_time/offline/download_manager.dart';

import 'catalog_widget_test.dart' show waitForCatalog, drainCatalog;
import 'provider_auth_test.dart' show MemoryVault;

void main() {
  test('Disabled Home collections are not prepared; lightweight result preserves filters', () {
    final tracks = List.generate(
      2000,
      (i) => Track(
        id: '$i',
        title: 'Demo $i',
        artist: 'Artist ${i % 40}',
        album: 'Album ${i % 100}',
      ),
    );
    final index = CatalogIndex(
      tracks: tracks,
      favorites: {'0'},
      offline: {'0'},
      stats: {},
      sources: {},
    );
    final work = (
      index: index,
      tracks: tracks,
      quick: 'offline',
      limit: 20,
      lastfm: false,
    );
    final initial = prepareHome(
      work,
      sections: {'favorite_tracks'},
      lightweight: true,
    );
    expect(initial.lists['values']!.map((t) => t.id), ['0']);
    expect(initial.mixes, isEmpty);
    final result = prepareSelectedHome((work, {'favorite_tracks'}));
    expect(result.collections.values.every((v) => v.isEmpty), isTrue);
    expect(result.mixes, isEmpty);
  });

  test('Home worked out in the background keeps the songs of the app', () async {
    final songs = [
      for (var i = 0; i < 600; i++)
        Track(
          id: 'h$i',
          title: 'Song $i',
          artist: 'Artist ${i % 40}',
          album: 'Album ${i ~/ 10}',
          albumArtist: i % 3 == 0 ? 'Owner ${i % 7}' : null,
          addedAt: DateTime(2026).add(Duration(minutes: i)),
        ),
    ];
    final HomeWork work = (
      index: CatalogIndex(
        tracks: songs,
        favorites: {'h3', 'h9'},
        offline: {},
        stats: {
          for (var i = 0; i < 100; i++)
            'h$i': {
              'play_count': i,
              'last_played': DateTime(2026, 2).add(Duration(hours: i)).toIso8601String(),
            },
        },
        sources: {},
        collectionFavorites: {'artist:Artist 3', 'artist:Owner 2'},
      ),
      tracks: songs,
      quick: 'all',
      limit: 20,
      lastfm: true,
    );
    final sections = homeSectionLabels.keys.toSet();
    final here = prepareSelectedHome((work, sections));
    final there = await homeInBackground(work, sections);
    List<String> ids(List<Track> tracks) => [for (final t in tracks) t.id];
    expect(there.lists.keys, here.lists.keys);
    for (final name in here.lists.keys) {
      expect(ids(there.lists[name]!), ids(here.lists[name]!), reason: name);
    }
    expect(there.collections.keys, here.collections.keys);
    for (final name in here.collections.keys) {
      final mine = here.collections[name]!, other = there.collections[name]!;
      // The ones to discover are drawn.
      final drawn = name.startsWith('discover');
      expect(
        other.map((g) => '${g.id} ${g.name} ${ids(g.tracks)}'),
        (drawn ? unorderedEquals : orderedEquals)(
          mine.map((g) => '${g.id} ${g.name} ${ids(g.tracks)}'),
        ),
        reason: name,
      );
    }
    expect(there.mixes.keys, hasLength(here.mixes.length));
    final own = Set<Track>.identity()..addAll(songs);
    for (final tracks in [
      ...there.lists.values,
      ...there.mixes.values,
      for (final groups in there.collections.values)
        for (final group in groups) group.tracks,
    ]) {
      expect(tracks.every(own.contains), isTrue);
    }
  });

  testWidgets('Large Home shows usable content on its first frame', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'visual.home_sections': ['favorite_tracks'],
    });
    final settings = AppSettings(await SharedPreferences.getInstance());
    final tracks = List.generate(
      1100,
      (i) => Track(id: '$i', title: 'Demo $i', artist: 'Artist'),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HomePage(
            index: CatalogIndex(
              tracks: tracks,
              favorites: {'0'},
              offline: {},
              stats: {},
              sources: {},
            ),
            tracks: tracks,
            settings: settings,
            onAction: (_, _) async {},
            onPlay: (_, _) async {},
            trackActions: (_) => const SizedBox(),
            onExplore: (_, _) {},
            onAddSource: () {},
            library: const SizedBox(),
          ),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('home.skeleton')), findsNothing);
    expect(find.text('Demo 0'), findsWidgets);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 250));
    await drainCatalog(tester);
    settings.dispose();
  });

  testWidgets(
    'Catalog shell opens unfiltered Home without a full catalog sort',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'visual.home_sections': ['favorite_tracks'],
        'visual.artist_photos': false,
      });
      final settings = AppSettings(await SharedPreferences.getInstance());
      final store = (await tester.runAsync(
        () => LibraryStore.open(':memory:'),
      ))!;
      final providers = ProviderConnections(
        settings.preferences,
        store,
        vault: MemoryVault(),
      );
      final downloads = DownloadManager(store, providers);
      final tracks = List.generate(
        1100,
        (i) => Track(id: '$i', title: 'Demo $i', artist: 'Artist'),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CatalogBrowser(
              memory: CatalogMemory()
                ..ready = true
                ..catalogRevision = 0,
              tracks: tracks,
              favorites: {'0'},
              store: store,
              settings: settings,
              downloads: downloads,
              query: '',
              home: true,
              onPlay: (_, _) async {},
              onAction: (_, _) async {},
              trackActions: (_) => const SizedBox(),
              onAddSource: () {},
              onPlaylist: (_) {},
            ),
          ),
        ),
      );
      expect(find.text('Demo 0'), findsWidgets);
      expect(
        tester
            .state<CatalogBrowserState>(find.byType(CatalogBrowser))
            .derivingCatalog,
        isFalse,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 250));
      await drainCatalog(tester);
      downloads.dispose();
      providers.dispose();
      settings.dispose();
      await tester.runAsync(store.close);
    },
  );

  testWidgets(
    'Favorites snapshot survives navigation and invalidates after a favorite changes',
    (tester) async {
      SharedPreferences.setMockInitialValues({'visual.artist_photos': false});
      final settings = AppSettings(await SharedPreferences.getInstance());
      final store = (await tester.runAsync(
        () => LibraryStore.open(':memory:'),
      ))!;
      final tracks = [
        Track(
          id: 'a',
          title: 'Demo favorite',
          artist: 'Artist',
          album: 'Album',
        ),
      ];
      final providers = ProviderConnections(
        settings.preferences,
        store,
        vault: MemoryVault(),
      );
      final downloads = DownloadManager(store, providers);
      final memory = CatalogMemory()
        ..ready = true
        ..catalogRevision = 0;
      Widget page(Set<String> favorites) => MaterialApp(
        home: Scaffold(
          body: CatalogBrowser(
            memory: memory,
            tracks: tracks,
            favorites: favorites,
            store: store,
            settings: settings,
            downloads: downloads,
            query: '',
            initialCategory: 'favorites',
            onPlay: (_, _) async {},
            onAction: (_, _) async {},
            trackActions: (_) => const SizedBox(),
            onAddSource: () {},
            onPlaylist: (_) {},
          ),
        ),
      );
      await tester.pumpWidget(page({'a'}));
      await waitForCatalog(tester, () => memory.favorites.isNotEmpty);
      final first = memory.favorites.values.last;
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 250));
      await drainCatalog(tester);
      await tester.pumpWidget(page({'a'}));
      expect(identical(memory.favorites.values.last, first), isTrue);
      expect(
        tester
            .state<CatalogBrowserState>(find.byType(CatalogBrowser))
            .preparingFavorites,
        isFalse,
      );
      await tester.pumpWidget(page({}));
      await tester.pump();
      expect(
        tester
            .state<CatalogBrowserState>(find.byType(CatalogBrowser))
            .favoriteData
            .tracks,
        isEmpty,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 250));
      await drainCatalog(tester);
      downloads.dispose();
      providers.dispose();
      settings.dispose();
      await tester.runAsync(store.close);
    },
  );

  testWidgets(
    'Category artwork fits small thumbnails and long names at enlarged text',
    (tester) async {
      for (final edge in [32.0, 64.0, 240.0]) {
        await tester.pumpWidget(
          MaterialApp(
            home: Center(
              child: MediaQuery(
                data: const MediaQueryData(textScaler: TextScaler.linear(2)),
                child: SizedBox.square(
                  dimension: edge,
                  child: const CategoryArtwork(
                    label: 'Alternative Progressive Rock',
                    kind: 'genres',
                  ),
                ),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
      }
    },
  );
}

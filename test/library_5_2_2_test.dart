import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/library/catalog.dart';
import 'package:music_time/offline/download_manager.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/presentation/alphabet_scrollbar.dart';
import 'package:music_time/presentation/catalog_browser.dart';
import 'package:music_time/presentation/ui_language.dart';
import 'package:music_time/settings/app_settings.dart';
import 'package:music_time/sources/provider_connections.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'catalog_widget_test.dart' show waitForCatalog;
import 'provider_auth_test.dart' show MemoryVault;

void main() {
  test('favorite albums and artists are read once, and again when they change', () async {
    SharedPreferences.setMockInitialValues({
      'collections.favorites': ['artist:Ana  Lima', 'artist:ANA LIMA', 'album:x'],
    });
    final settings = AppSettings(await SharedPreferences.getInstance());
    final first = settings.collectionFavorites;
    expect(identical(settings.collectionFavorites, first), isTrue);
    expect(settings.favoriteArtists, {
      'ana lima': ['artist:Ana  Lima', 'artist:ANA LIMA'],
    });
    await settings.favoriteCollection('artist:Bia');
    expect(first, hasLength(3));
    expect(settings.collectionFavorites, hasLength(4));
    expect(settings.favoriteArtists.keys, contains('bia'));
    await settings.favoriteCollection(
      'artist:Ana Lima',
      aliases: settings.favoriteArtists[artistNameKey('Ana Lima')]!,
    );
    expect(settings.favoriteArtists.keys, ['bia']);
    settings.dispose();
  });

  testWidgets('the heading leaves with the page, and the place comes back', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1200, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      'visual.artist_photos': false,
      'collections.favorites': [for (var i = 0; i < 400; i++) 'artist:Artist $i'],
    });
    final settings = AppSettings(await SharedPreferences.getInstance());
    final store = (await tester.runAsync(() => LibraryStore.open(':memory:')))!;
    final providers = ProviderConnections(
      settings.preferences,
      store,
      vault: MemoryVault(),
    );
    final downloads = DownloadManager(store, providers);
    final tracks = [
      for (var i = 0; i < 2400; i++)
        Track(
          id: '$i',
          title: 'Song $i',
          artist: '${String.fromCharCode(65 + i ~/ 12 % 26)} artist ${i ~/ 12}',
          album: '${String.fromCharCode(65 + i ~/ 12 % 26)} album ${i ~/ 12}',
          genre: 'Genre ${i % 60}',
          year: 1980 + i % 40,
        ),
    ];
    final key = GlobalKey<CatalogBrowserState>();
    final memory = CatalogMemory();
    final favorites = ValueNotifier<Set<String>>({'1'});
    final shown = ValueNotifier(true);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('pt'),
        supportedLocales: const [Locale('pt'), Locale('en')],
        localizationsDelegates: const [
          UiLanguageDelegate(),
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: Scaffold(
          body: ValueListenableBuilder(
            valueListenable: shown,
            builder: (context, here, _) => !here
                ? const SizedBox()
                : ValueListenableBuilder(
                    valueListenable: favorites,
                    builder: (context, loved, _) => CatalogBrowser(
                      key: key,
                      memory: memory,
                      tracks: tracks,
                      favorites: loved,
                      store: store,
                      settings: settings,
                      downloads: downloads,
                      query: '',
                      initialCategory: 'albumArtists',
                      onPlay: (_, _) async {},
                      onAction: (_, _) async {},
                      trackActions: (_) => const SizedBox(),
                      onAddSource: () {},
                      onPlaylist: (_) {},
                    ),
                  ),
          ),
        ),
      ),
    );
    CatalogBrowserState page() => key.currentState!;
    Future<void> settled() => waitForCatalog(
      tester,
      () => !page().refreshing && !page().derivingCatalog,
    );
    await settled();
    await tester.pump();
    final toggle = find.byKey(const ValueKey('catalog.controls.toggle'));
    for (final list in ['albumArtists', 'albums', 'genres', 'years']) {
      page().resetRoot(list);
      await tester.pump();
      await settled();
      await tester.pump();
      expect(page().headingInside, isTrue, reason: list);
      final top = tester.getTopLeft(toggle).dy;
      page().alphabetScroll.jumpTo(60);
      await tester.pump();
      expect(tester.getTopLeft(toggle).dy, closeTo(top - 60, 1), reason: list);
      expect(tester.takeException(), isNull, reason: list);
    }

    // The letter goes to its first item, whatever the height of the heading.
    page().resetRoot('albumArtists');
    await tester.pump();
    await settled();
    await tester.pump();
    final letter = find.byKey(const ValueKey('alphabet.M'));
    expect(find.byType(AlphabetScrollbar), findsOneWidget);
    await tester.ensureVisible(letter);
    await tester.tap(letter);
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 30));
    }
    final place = page().alphabetScroll.offset;
    expect(place, greaterThan(200));

    // Back from what was opened, in the same place.
    page().openGroup(page().shownGroups[5]);
    await tester.pump();
    expect(page().headingInside, isFalse);
    page().goBack(force: true);
    await tester.pump();
    expect(page().alphabetScroll.offset, closeTo(place, 1));
    // From the menu, from the top.
    page().resetRoot('albumArtists');
    page().openGroup(page().shownGroups[5]);
    await tester.pump();
    page().resetRoot('albumArtists');
    await tester.pump();
    expect(page().alphabetScroll.offset, 0);

    // A heart does not throw away what is ready.
    page().prewarm();
    await waitForCatalog(
      tester,
      () => memory.derived.length >= 6 && !memory.preparing,
    );
    final before = memory.derived.length;
    expect(before, greaterThanOrEqualTo(6));
    favorites.value = {'1', '2'};
    await tester.pump();
    expect(page().derivingCatalog, isFalse);
    expect(memory.derived, hasLength(before));
    expect(page().index.favorites, {'1', '2'});

    // Leaving at once does not stop what was being prepared.
    memory.derived.clear();
    page().prewarm();
    shown.value = false;
    await tester.pump();
    for (var i = 0; i < 60 && memory.derived.length < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(memory.derived, hasLength(6));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 250));
    downloads.dispose();
    providers.dispose();
    settings.dispose();
    await tester.runAsync(store.close);
  }, timeout: const Timeout(Duration(minutes: 3)));
}

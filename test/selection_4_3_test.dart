import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/offline/download_manager.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/presentation/catalog_browser.dart';
import 'package:music_time/presentation/playlists_dialog.dart';
import 'package:music_time/presentation/selection_tools.dart';
import 'package:music_time/settings/app_settings.dart';
import 'package:music_time/sources/provider_connections.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'catalog_widget_test.dart' show drainCatalog, waitForCatalog;
import 'provider_auth_test.dart' show MemoryVault;

final tracks = [
  for (var album = 0; album < 3; album++)
    for (var song = 1; song <= 2; song++)
      Track(
        id: '$album-$song',
        title: 'Song $album-$song',
        artist: 'Artist $album',
        albumArtist: 'Artist $album',
        album: 'Album $album',
        trackNumber: song,
        localPath: 'C:/m/$album-$song.mp3',
      ),
];

Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyEvent(key);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pump();
}

void main() {
  Finder tool(String id) => find.byKey(ValueKey('selection.$id'));
  Finder bar = find.byType(SelectionBar);

  // The letters of the tests are wide: the bar may need to scroll.
  Future<void> use(WidgetTester tester, String id) async {
    await tester.ensureVisible(tool(id));
    await tester.pump();
    await tester.tap(tool(id));
  }

  for (final view in ['grid', 'compact', 'compact_card', 'detailed']) {
    testWidgets('Ctrl+A favorites every playlist at once ($view)', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({'visual.playlists_view': view});
      final settings = AppSettings(await SharedPreferences.getInstance());
      addTearDown(settings.dispose);
      final store = (await tester.runAsync(
        () => LibraryStore.open(':memory:'),
      ))!;
      final ids = <int>[];
      await tester.runAsync(() async {
        await store.addTracks(tracks);
        for (final name in ['One', 'Two', 'Three']) {
          ids.add(await store.importPlaylist(name, ['0-1', '1-1']));
        }
      });
      final queued = <int>[], played = <int>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PlaylistsPage(
              store: store,
              settings: settings,
              tracks: tracks,
              onPlay: (values, _) => played.add(values.length),
              onQueue: (values) => queued.add(values.length),
            ),
          ),
        ),
      );
      await waitForCatalog(
        tester,
        () => find.text('Three').evaluate().isNotEmpty,
      );
      expect(bar, findsNothing);
      await press(tester, LogicalKeyboardKey.keyA);
      expect(bar, findsOneWidget);
      expect(find.text('3 playlists selecionadas'), findsOneWidget);
      await use(tester, 'favorite');
      await drainCatalog(tester);
      expect(settings.collectionFavorites, {
        for (final id in ids) 'playlist:$id',
      });
      await use(tester, 'unfavorite');
      await drainCatalog(tester);
      expect(settings.collectionFavorites, isEmpty);

      // A click lets one go; the rest stays.
      await tester.tap(find.text('Two'), warnIfMissed: false);
      await tester.pump();
      expect(find.text('2 playlists selecionadas'), findsOneWidget);
      await use(tester, 'queue');
      await drainCatalog(tester);
      expect(queued, [4]);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(bar, findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(store.close);
    });
  }

  testWidgets('Ctrl+A inside a playlist removes songs together', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = (await tester.runAsync(() => LibraryStore.open(':memory:')))!;
    final id = (await tester.runAsync(() async {
      await store.addTracks(tracks);
      return store.importPlaylist('One', ['0-1', '1-1', '2-1']);
    }))!;
    final done = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PlaylistsPage(
            store: store,
            tracks: tracks,
            initialPlaylist: id,
            onPlay: (_, _) {},
            onAction: (action, values) async =>
                done.add('$action:${values.length}'),
          ),
        ),
      ),
    );
    await waitForCatalog(
      tester,
      () => find.text('Song 2-1').evaluate().isNotEmpty,
    );
    await press(tester, LogicalKeyboardKey.keyA);
    expect(find.text('3 músicas selecionadas'), findsOneWidget);
    await use(tester, 'favorite');
    await tester.pump();
    expect(done, ['favorite:3']);
    await tester.tap(find.text('Song 0-1'), warnIfMissed: false);
    await tester.pump();
    await use(tester, 'remove');
    await waitForCatalog(
      tester,
      () => find.text('Song 2-1').evaluate().isEmpty,
    );
    expect(find.text('Song 0-1'), findsOneWidget);
    expect(find.text('Song 1-1'), findsNothing);
    expect(bar, findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(store.close);
  });

  for (final grid in [true, false]) {
    testWidgets('albums and songs answer to Ctrl+A (grid $grid)', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({'visual.albums_grid': grid});
      final settings = AppSettings(await SharedPreferences.getInstance());
      addTearDown(settings.dispose);
      final store = (await tester.runAsync(
        () => LibraryStore.open(':memory:'),
      ))!;
      await tester.runAsync(() => store.addTracks(tracks));
      final providers = ProviderConnections(
        settings.preferences,
        store,
        vault: MemoryVault(),
      );
      final downloads = DownloadManager(store, providers);
      final done = <String>[];
      Widget page(String category) => MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: settings,
            builder: (context, _) => CatalogBrowser(
              key: ValueKey(category),
              tracks: tracks,
              favorites: const {},
              store: store,
              settings: settings,
              downloads: downloads,
              query: '',
              initialCategory: category,
              onPlay: (_, _) async {},
              onAction: (action, values) async =>
                  done.add('$action:${values.length}'),
              trackActions: (_) => const SizedBox(),
              onAddSource: () {},
              onPlaylist: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpWidget(page('albums'));
      await waitForCatalog(
        tester,
        () => find.text('Album 2').evaluate().isNotEmpty,
      );
      await press(tester, LogicalKeyboardKey.keyA);
      expect(tester.widget<SelectionBar>(bar).label, '3 álbuns selecionados');
      await use(tester, 'favorite');
      await drainCatalog(tester);
      expect(settings.collectionFavorites, hasLength(3));
      await tester.tap(find.text('Album 1'), warnIfMissed: false);
      await tester.pump();
      expect(tester.widget<SelectionBar>(bar).label, '2 álbuns selecionados');
      await use(tester, 'queue');
      await tester.pump();
      expect(done, ['queue:4']);
      await use(tester, 'clear');
      await tester.pump();
      expect(bar, findsNothing);
      // Ctrl+click selects instead of opening.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.tap(find.text('Album 0'));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(tester.widget<SelectionBar>(bar).label, '1 álbum selecionado');

      await tester.pumpWidget(page('songs'));
      await waitForCatalog(
        tester,
        () => find.text('Song 2-2').evaluate().isNotEmpty,
      );
      expect(bar, findsNothing);
      await press(tester, LogicalKeyboardKey.keyA);
      await waitForCatalog(tester, () => bar.evaluate().isNotEmpty);
      expect(tester.widget<SelectionBar>(bar).label, '6 músicas selecionadas');
      await use(tester, 'favorite');
      await tester.pump();
      expect(done.last, 'favorite:6');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await drainCatalog(tester);
      downloads.dispose();
      providers.dispose();
      await tester.runAsync(store.close);
    });
  }

  testWidgets('a text field keeps Ctrl+A for its text', (tester) async {
    var asked = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SelectionKeys(
            onSelectAll: () {
              asked++;
              return true;
            },
            onClear: () => false,
            child: const TextField(autofocus: true),
          ),
        ),
      ),
    );
    await tester.pump();
    await press(tester, LogicalKeyboardKey.keyA);
    expect(asked, 0);
    FocusManager.instance.primaryFocus!.unfocus();
    await tester.pump();
    await press(tester, LogicalKeyboardKey.keyA);
    expect(asked, 1);
  });
}

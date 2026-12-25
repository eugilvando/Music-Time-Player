import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart' show MediaKit;
import 'package:music_time/application/player_controller.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/offline/download_manager.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/presentation/catalog_browser.dart';
import 'package:music_time/presentation/playback_shortcuts.dart';
import 'package:music_time/presentation/playlist_cover_dialog.dart';
import 'package:music_time/settings/app_settings.dart';
import 'package:music_time/sources/provider_connections.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'catalog_widget_test.dart' show drainCatalog, waitForCatalog;
import 'provider_auth_test.dart' show MemoryVault;

final _pixel = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

void main() {
  const limit = Timeout(Duration(minutes: 2));
  for (final window in const [
    Size(420, 700),
    Size(820, 1100),
    Size(1440, 1400),
    Size(1000, 420),
  ]) {
    testWidgets('the folder picture question fits its covers at $window', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(window);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: FolderPictureDialog(
                before: _pixel,
                after: const ColoredBox(color: Colors.teal),
                made: true,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      if (window.height < 600) return;
      final cover = tester.getRect(
        find.byWidgetPredicate(
          (w) => w is ColoredBox && w.color == Colors.teal,
        ),
      );
      final arrow = tester.getCenter(
        find.byKey(const ValueKey('cover.folder.arrow')),
      );
      expect(cover.width, closeTo(cover.height, 1));
      expect(arrow.dy, closeTo(cover.center.dy, 1));
      // The buttons come right after the covers and their names.
      final button = tester.getRect(
        find.byKey(const ValueKey('cover.folder.replace')),
      );
      expect(button.top - cover.bottom, lessThan(150));
    });
  }

  test('the numbers set the volume by the place of the key', () {
    expect(volumeKey(PhysicalKeyboardKey.numpad1), 10);
    expect(volumeKey(PhysicalKeyboardKey.numpad9), 90);
    expect(volumeKey(PhysicalKeyboardKey.numpadAdd), 100);
    expect(volumeKey(PhysicalKeyboardKey.numpad0), 0);
    expect(volumeKey(PhysicalKeyboardKey.digit1), 10);
    expect(volumeKey(PhysicalKeyboardKey.digit9), 90);
    expect(volumeKey(PhysicalKeyboardKey.digit0), 0);
    expect(
      volumeKey(PhysicalKeyboardKey.equal, LogicalKeyboardKey.equal),
      100,
    );
    expect(volumeKey(PhysicalKeyboardKey.keyA, LogicalKeyboardKey.keyA), isNull);
    expect(volumeKey(PhysicalKeyboardKey.numpadEnter), isNull);
  });

  testWidgets('Ctrl with a number works while typing and mutes', (
    tester,
  ) async {
    MediaKit.ensureInitialized(
      libmpv: Platform.environment['MUSIC_TIME_LIBMPV'],
    );
    final controller = (await tester.runAsync(() async => PlayerController()))!;
    await tester.pumpWidget(
      MaterialApp(
        home: PlaybackShortcuts(
          controller: controller,
          child: const Scaffold(body: TextField(autofocus: true)),
        ),
      ),
    );
    await tester.pump();
    Future<void> press(
      LogicalKeyboardKey key,
      PhysicalKeyboardKey place, {
      bool control = true,
    }) async {
      if (control) await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(key, physicalKey: place);
      if (control) await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
    }

    await press(LogicalKeyboardKey.numpad4, PhysicalKeyboardKey.numpad4);
    expect(controller.volume, 40);
    // Num Lock off: the system names the key by its other use.
    await press(LogicalKeyboardKey.end, PhysicalKeyboardKey.numpad1);
    expect(controller.volume, 10);
    await press(LogicalKeyboardKey.digit7, PhysicalKeyboardKey.digit7);
    expect(controller.volume, 70);
    await press(LogicalKeyboardKey.equal, PhysicalKeyboardKey.equal);
    expect(controller.volume, 100);
    await press(LogicalKeyboardKey.digit1, PhysicalKeyboardKey.digit1);
    expect(controller.volume, 10);
    await press(
      LogicalKeyboardKey.numpad7,
      PhysicalKeyboardKey.numpad7,
      control: false,
    );
    expect(controller.volume, 10);
    await press(LogicalKeyboardKey.numpad0, PhysicalKeyboardKey.numpad0);
    expect(controller.volume, 0);
    expect(controller.volumeToKeep, 10);
    await press(LogicalKeyboardKey.numpad0, PhysicalKeyboardKey.numpad0);
    expect(controller.volume, 10);
    await press(LogicalKeyboardKey.numpadAdd, PhysicalKeyboardKey.numpadAdd);
    expect(controller.volume, 100);
    // Taken down to zero on purpose, it stays there.
    unawaited(controller.setVolume(0));
    expect(controller.volumeToKeep, 0);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  }, timeout: limit);

  testWidgets('a page never shows the groups of another one while it loads', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'visual.artist_photos': false});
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
    final tracks = [
      for (var i = 0; i < 2400; i++)
        Track(
          id: '$i',
          title: 'Song $i',
          artist: 'Artist ${i ~/ 12 % 40}',
          // Named as the one of the print: it looked like a year.
          album: '${i ~/ 12}',
          genre: i.isEven ? 'Rock' : 'Jazz',
          year: 1980 + i % 30,
        ),
    ];
    final key = GlobalKey<CatalogBrowserState>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CatalogBrowser(
            key: key,
            tracks: tracks,
            favorites: const {},
            store: store,
            settings: settings,
            downloads: downloads,
            query: '',
            initialCategory: 'albums',
            onPlay: (_, _) async {},
            onAction: (_, _) async {},
            trackActions: (_) => const SizedBox(),
            onAddSource: () {},
            onPlaylist: (_) {},
          ),
        ),
      ),
    );
    CatalogBrowserState page() => key.currentState!;
    await waitForCatalog(
      tester,
      () => !page().refreshing && !page().derivingCatalog,
    );
    expect(page().shownGroups, isNotEmpty);
    for (final next in ['years', 'artists', 'genres', 'decades', 'albums']) {
      page().memory.derived.clear();
      page().chooseCategory(next);
      await tester.pump();
      expect(page().awaitingGroups, isTrue, reason: next);
      expect(page().shownGroups, isEmpty, reason: next);
      expect(find.byKey(const ValueKey('groups.skeleton')), findsOneWidget);
      await waitForCatalog(tester, () => !page().derivingCatalog);
      expect(page().shownGroups, isNotEmpty, reason: next);
      expect(page().shownGroupsType, next);
      expect(find.byKey(const ValueKey('groups.skeleton')), findsNothing);
    }
    // Years and decades are ready before they are opened.
    page().memory.derived.clear();
    var ready = false;
    unawaited(page().prewarm().then((_) => ready = true));
    await waitForCatalog(tester, () => ready);
    page().chooseCategory('years');
    await tester.pump();
    expect(page().awaitingGroups, isFalse);
    expect(page().shownGroups, hasLength(30));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 250));
    await drainCatalog(tester);
    downloads.dispose();
    providers.dispose();
    settings.dispose();
    await tester.runAsync(store.close);
  }, timeout: limit);
}

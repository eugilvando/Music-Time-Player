import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart' hide Track;
import 'package:music_time/main.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/presentation/catalog_browser.dart';
import 'package:music_time/presentation/design_preview.dart';
import 'package:music_time/presentation/design_tokens.dart';
import 'package:music_time/presentation/library_screen.dart';
import 'package:music_time/presentation/media_indicators.dart';
import 'package:music_time/presentation/navigation.dart';
import 'package:music_time/presentation/page_history.dart';
import 'package:music_time/presentation/page_scrollbar.dart';
import 'package:music_time/presentation/playback_shortcuts.dart';
import 'package:music_time/settings/app_settings.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('pages come back in the opposite order, with what was open', () {
    final history = PageHistory();
    var place = 'a list';
    history.capture = () => place;
    history.remember(AppSection.discover);
    place = 'an album';
    history.remember(AppSection.albums);
    final opened = <PageVisit>[];
    expect(history.back(opened.add), isTrue);
    expect(opened.last, (section: AppSection.albums, place: 'an album'));
    expect(history.back(opened.add), isTrue);
    expect(opened.last, (section: AppSection.discover, place: 'a list'));
    expect(history.back(opened.add), isFalse);
  });

  test('a step inside the page comes before the page', () {
    final history = PageHistory()..remember(AppSection.home);
    var steps = 1;
    history.inside = ({required force}) => steps-- > 0;
    var opened = 0;
    history.back((_) => opened++);
    expect(opened, 0);
    history.back((_) => opened++);
    expect(opened, 1);
  });

  test('what is held is kept only once', () {
    final history = PageHistory()..hold(AppSection.home);
    history.remember(AppSection.home);
    history.release();
    expect(history.visits, hasLength(1));
    history.remember(AppSection.albums);
    expect(history.visits, hasLength(2));
  });

  test('Backspace and Alt with the left arrow go back', () {
    expect(
      playbackShortcut(LogicalKeyboardKey.backspace, command: false),
      PlaybackShortcut.back,
    );
    expect(
      playbackShortcut(
        LogicalKeyboardKey.arrowLeft,
        command: false,
        alt: true,
      ),
      PlaybackShortcut.back,
    );
    expect(
      playbackShortcut(LogicalKeyboardKey.arrowLeft, command: true),
      PlaybackShortcut.previous,
    );
    expect(
      playbackShortcut(LogicalKeyboardKey.backspace, command: true),
      isNull,
    );
  });

  testWidgets('a note on a cover stays beside its marks', (tester) async {
    Future<void> pump(bool offline) => tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox.square(
            dimension: 320,
            child: CoverNote(
              note: const Text('Faltam 4', key: ValueKey('note')),
              child: MediaBadges(
                offline: offline,
                child: const ColoredBox(color: Colors.white),
              ),
            ),
          ),
        ),
      ),
    );
    await pump(true);
    final note = tester.getRect(find.byKey(const ValueKey('note')));
    expect(
      note.overlaps(tester.getRect(find.byType(CoverBadge))),
      isFalse,
    );
    await pump(false);
    expect(find.byType(CoverBadge), findsNothing);
    expect(
      tester.getRect(find.byKey(const ValueKey('note'))).left,
      lessThan(note.left),
    );
  });

  testWidgets('the scroll bar is in the margin of the page', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: PageScrollbar(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: ListView(
              controller: scroll,
              children: [
                for (var i = 0; i < 60; i++)
                  SizedBox(height: 50, child: Text('$i')),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // One bar only, and it takes the page with its margins.
    expect(find.byType(Scrollbar), findsOneWidget);
    expect(tester.getSize(find.byType(Scrollbar)).width, 800);
    scroll.jumpTo(10);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    // Dragging it moves the list.
    final gesture = await tester.startGesture(
      const Offset(794, 40),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump(const Duration(milliseconds: 50));
    await gesture.moveBy(const Offset(0, 120));
    await tester.pump(const Duration(milliseconds: 50));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(scroll.offset, greaterThan(200));
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('back goes through what was opened, and returns to the page', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final stale = File(
        '${Directory.systemTemp.path}/com.alexmercerind.media_kit.NativeReferenceHolder.$pid',
      );
      if (await stale.exists()) await stale.delete();
    });
    MediaKit.ensureInitialized(
      libmpv: Platform.environment['MUSIC_TIME_LIBMPV'],
    );
    PackageInfo.setMockInitialValues(
      appName: 'Music Time',
      packageName: 'music_time',
      version: '5.0.1',
      buildNumber: '88',
      buildSignature: '',
    );
    SharedPreferences.setMockInitialValues({'visual.language': 'pt'});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
          (call) async => call.method == 'readAll'
              ? <String, String>{}
              : call.method == 'containsKey'
              ? false
              : null,
        );
    final prefs = await SharedPreferences.getInstance();
    final directory = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('mt-back-test-'),
    ))!;
    final store = (await tester.runAsync(
      () => LibraryStore.open('${directory.path}/review.db'),
    ))!;
    await tester.runAsync(() => prepareDesignPreview(directory, store, prefs));
    final settings = AppSettings(prefs);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MusicTimeApp(settings: settings, store: store));
    Future<void> settle() async {
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await settle();
    final dynamic state = tester.state(find.byType(LibraryScreen));
    for (var attempt = 0; attempt < 15 && state.loading; attempt++) {
      await settle();
    }
    LibraryScreen screen() => tester.widget(find.byType(LibraryScreen));
    CatalogBrowserState catalog() => tester.state(find.byType(CatalogBrowser));
    Future<void> backspace() async {
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await settle();
    }

    Future<void> mouse() async {
      final gesture = await tester.startGesture(
        const Offset(700, 500),
        kind: PointerDeviceKind.mouse,
        buttons: kBackMouseButton,
      );
      await gesture.up();
      await settle();
    }

    // The bar is as wide as what the page shows.
    final bar = tester.getRect(find.byKey(const ValueKey('player.surface')));
    expect(bar.left, 48);
    expect(bar.right, 1440 - 48);

    screen().onNavigate(AppSection.discover);
    await settle();
    final track = state.tracks.first;
    // From Discover to an artist, and from there to an album.
    state.openCollection(track, false);
    await settle();
    expect(screen().section, AppSection.artists);
    expect(catalog().selectedGroup, isNotNull);
    final artist = catalog().selectedGroup!.name;
    final album = catalog().index.groups('albums', [track]).first;
    catalog().openGroup(album, type: 'albums');
    await settle();
    expect(catalog().selectedGroup!.name, album.name);
    await backspace();
    expect(catalog().selectedGroup!.name, artist);
    // Not to the list of artists, where the person has not been.
    await mouse();
    expect(screen().section, AppSection.discover);

    // An album left open is there on the way back.
    screen().onNavigate(AppSection.albums);
    await settle();
    catalog().openGroup(
      catalog().index.groups('albums', catalog().catalogItems).first,
    );
    await settle();
    final open = catalog().selectedGroup!.name;
    screen().onNavigate(AppSection.history);
    await settle();
    await backspace();
    expect(screen().section, AppSection.albums);
    expect(catalog().selectedGroup?.name, open);
    await backspace();
    expect(catalog().selectedGroup, isNull);
    await backspace();
    expect(screen().section, AppSection.discover);
    // The letters of the tests are wider than the real ones.
    tester.takeException();
    expect(DockInset.of(tester.element(find.byType(LibraryScreen))), 0);

    await tester.pumpWidget(const SizedBox());
    await settle();
    // What the player still waits for after it is closed.
    await tester.pump(const Duration(seconds: 6));
    settings.dispose();
    await tester.runAsync(store.close);
  }, skip: Platform.environment['MUSIC_TIME_LIBMPV'] == null);
}

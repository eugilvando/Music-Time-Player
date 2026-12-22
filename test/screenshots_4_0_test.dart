import 'support/flutter_sdk.dart';
import 'support/wide_library.dart';

import 'package:package_info_plus/package_info_plus.dart';

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart' hide Track;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:music_time/main.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/presentation/design_preview.dart';
import 'package:music_time/presentation/library_screen.dart';
import 'package:music_time/settings/app_settings.dart';

/// README screenshots of the 4.0 design, with the fictional demonstration
/// library. Runs only when MUSIC_TIME_SCREENSHOTS=1 (see screenshots.yml).
void main() {
  testWidgets(
    'README screenshots of the 4.0 design',
    (tester) async {
      await tester.runAsync(() async {
        final stale = File(
          '${Directory.systemTemp.path}/com.alexmercerind.media_kit.NativeReferenceHolder.$pid',
        );
        if (await stale.exists()) await stale.delete();
      });
      debugDisableShadows = false;
      MediaKit.ensureInitialized(
        libmpv: Platform.environment['MUSIC_TIME_LIBMPV'],
      );
      PackageInfo.setMockInitialValues(
        appName: 'Music Time',
        packageName: 'music_time',
        version: '4.0.0',
        buildNumber: '82',
        buildSignature: '',
      );
      SharedPreferences.setMockInitialValues({'theme': 'light'});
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
        () => Directory.systemTemp.createTemp('mt-screens-4-'),
      ))!;
      final store = (await tester.runAsync(
        () => LibraryStore.open('${directory.path}/review.db'),
      ))!;
      for (final font in {
        'Material Symbols Rounded': 'MaterialSymbolsRounded',
        'Inter': 'Inter',
        'Bricolage Grotesque': 'BricolageGrotesque',
        // Widgets without a family fall back to the platform font, which
        // flutter_test draws as blocks: show Inter there instead.
        'Roboto': 'Inter',
        'Segoe UI': 'Inter',
      }.entries) {
        await tester.runAsync(() async {
          final bytes = await File(
            'assets/fonts/${font.value}.ttf',
          ).readAsBytes();
          await (FontLoader(
            font.key,
          )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
        });
      }
      await tester.runAsync(
        () => prepareDesignPreview(directory, store, prefs),
      );
      await tester.runAsync(() async {
        final bytes = await File(materialIconFontPath()).readAsBytes();
        await (FontLoader(
          'MaterialIcons',
        )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
      });
      await tester.runAsync(() => widenLibrary(store));
      final settings = AppSettings(prefs);
      final boundary = GlobalKey();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1440, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundary,
          child: MusicTimeApp(settings: settings, store: store),
        ),
      );
      Future<void> settle() async {
        for (var i = 0; i < 6; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 120)),
          );
          await tester.pump(const Duration(milliseconds: 120));
        }
      }

      Future<void> capture(String name) async {
        await settle();
        tester.takeException();
        await tester.runAsync(() async {
          final render =
              boundary.currentContext!.findRenderObject()
                  as RenderRepaintBoundary;
          final image = await render.toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          final file = File('build/screenshots-4.0/$name.png');
          await file.parent.create(recursive: true);
          await file.writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }

      Future<void> tapKey(String key) async {
        final target = find.byKey(ValueKey(key));
        if (target.evaluate().isEmpty) return;
        await tester.tap(target.first);
        await settle();
      }

      Future<void> openLibrary(String section) async {
        await tapKey('navigation.library.menu');
        await tapKey('navigation.$section');
      }

      await settle();
      final dynamic state = tester.state(find.byType(LibraryScreen));
      for (var attempt = 0; attempt < 15 && state.loading; attempt++) {
        await settle();
      }
      await capture('home');
      await tapKey('navigation.discover');
      for (
        var attempt = 0;
        attempt < 20 &&
            find.byKey(const ValueKey('discover.hero')).evaluate().isEmpty;
        attempt++
      ) {
        await settle();
      }
      await capture('discover');
      await tapKey('navigation.library');
      await capture('library');
      await openLibrary('songs');
      await capture('songs');
      await openLibrary('albums');
      await capture('albums');
      await openLibrary('artists');
      await capture('artists');
      final artist = find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key as ValueKey<String>).value.startsWith('collection.'),
      );
      if (artist.evaluate().isNotEmpty) {
        await tester.tapAt(
          tester.getTopLeft(artist.first) + const Offset(40, 60),
        );
        await capture('artist');
      }
      await openLibrary('genres');
      await capture('genres');
      await tapKey('navigation.playlists');
      await capture('playlists');
      await tapKey('navigation.nowPlaying');
      await settings.updateVisual('style', 'vinyl');
      await settings.updateVisual('background', 'cover');
      final dynamic player = state.controller;
      player.playing = true;
      player.notifyListeners();
      await settle();
      await settle();
      await capture('now-playing');
      await settings.updateVisual('now_playing_content', 'side');
      await capture('lyrics');
      await settings.updateVisual('now_playing_content', 'cover');
      player.playing = false;
      player.notifyListeners();
      await settings.updateVisual('background', 'solid');
      await tapKey('navigation.insights');
      await capture('statistics');
      await tapKey('navigation.settings');
      await capture('settings');
      await tapKey('navigation.home');
      await settings.update(theme: ThemeMode.dark);
      await settings.updateVisual('background', 'cover');
      // The background takes its time to follow the theme.
      await settle();
      await settle();
      await capture('home-dark');
      await tester.pumpWidget(const SizedBox());
      await settle();
      await tester.pump(const Duration(seconds: 6));
      await settle();
      settings.dispose();
      await tester.runAsync(store.close);
      debugDisableShadows = true;
    },
    skip: Platform.environment['MUSIC_TIME_SCREENSHOTS'] != '1',
    tags: ['design-preview'],
  );
}

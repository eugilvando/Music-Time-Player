import 'support/flutter_sdk.dart';

import 'package:package_info_plus/package_info_plus.dart';

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart' hide Track;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/main.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/presentation/design_preview.dart';
import 'package:music_time/presentation/artist_portrait.dart';
import 'package:music_time/presentation/library_screen.dart';
import 'package:music_time/presentation/now_playing_artwork.dart';
import 'package:music_time/settings/app_settings.dart';

/// Pages, settings and options drawn in both themes to be looked at before a
/// release. Runs only when MUSIC_TIME_SCREENSHOTS=1.
void main() {
  testWidgets(
    'interface review of 4.2',
    (tester) async {
      await tester.runAsync(() async {
        final stale = File(
          '${Directory.systemTemp.path}/com.alexmercerind.media_kit.NativeReferenceHolder.$pid',
        );
        if (await stale.exists()) await stale.delete();
      });
      // Shadows as in the app, not the solid shapes of the test renderer.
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
      SharedPreferences.setMockInitialValues({
        'theme': 'dark',
        'visual.language': Platform.environment['MUSIC_TIME_REVIEW_LANGUAGE'] ?? 'pt',
      });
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
      await tester.runAsync(() => _widenLibrary(store));
      // The sample library comes in English.
      await prefs.setString(
        'visual.language',
        Platform.environment['MUSIC_TIME_REVIEW_LANGUAGE'] ?? 'pt',
      );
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
        final problem = tester.takeException();
        if (problem != null) debugPrint('REVIEW $name: $problem');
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
      await tester.runAsync(() async {
        final tracks = await store.loadTracks(includeCovers: false);
        final first = tracks.take(14).toList();
        await store.selectOffline('playlist:1', first);
        for (var i = 0; i < first.length; i++) {
          final file = File('${directory.path}/saved-$i.audio');
          await file.writeAsBytes(List.filled(300000 + i * 90000, 1));
          await store.updateDownload(
            first[i].id,
            i == 12 ? 'failed' : i == 13 ? 'paused' : 'complete',
            path: file.path,
            received: await file.length(),
            total: await file.length(),
          );
        }
      });
      final only = Platform.environment['MUSIC_TIME_REVIEW_ONLY'] ?? '';
      Future<void> shot(String name) async {
        if (only.isEmpty || RegExp(only).hasMatch(name)) await capture(name);
      }

      Future<void> visual(String key, Object value) async {
        await tester.runAsync(() => settings.updateVisual(key, value));
        await settle();
      }

      await shot('home');
      await tester.drag(find.byType(ListView).first, const Offset(0, -420));
      await shot('home-scrolled');
      await visual('background', 'cover');
      await shot('home-gradient');
      await visual('background_intensity', .45);
      await shot('home-gradient-strong');
      await visual('background', 'blur');
      await shot('home-blur');
      await visual('background', 'cover');
      await visual('background_intensity', .20);
      for (final style in ['full', 'compact', 'card', 'accent', 'minimal']) {
        await visual('bar_style', style);
        await shot('bar-$style');
      }
      await visual('bar_style', 'floating');
      await tapKey('navigation.library');
      await shot('library');
      for (final section in [
        'songs',
        'albums',
        'artists',
        'years',
        'genres',
        'favorites',
        'history',
        'downloads',
      ]) {
        await openLibrary(section);
        await shot(section);
        if (section == 'downloads') {
          await tapKey('downloads.group.albums');
          await shot('downloads-albums');
          await tapKey('downloads.tab.selections');
          await shot('downloads-selections');
          await tapKey('downloads.tab.cache');
          await shot('downloads-cache');
        }
        if (section == 'favorites') {
          await tapKey('favorites.albums');
          await tapKey('catalog.controls.toggle');
          await shot('favorites-albums-controls');
          await tapKey('catalog.controls.toggle');
        }
        if (section == 'albums') {
          await tapKey('catalog.controls.toggle');
          await tapKey('catalog.view');
          await shot('albums-view-dialog');
          await tester.tapAt(const Offset(5, 5));
          await settle();
          await tapKey('catalog.controls.toggle');
        }
      }
      for (final section in ['albums', 'artists']) {
        await openLibrary(section);
        final card = find.byType(TrackCover);
        final portrait = find.byType(ArtistPortrait);
        final target = section == 'artists' && portrait.evaluate().isNotEmpty
            ? portrait
            : card;
        await tester.tap(target.first, warnIfMissed: false);
        await shot('$section-open');
        final scroll = find.byType(CustomScrollView);
        if (scroll.evaluate().isNotEmpty) {
          await tester.drag(scroll.first, const Offset(0, -260));
          await shot('$section-open-scrolled');
        }
      }
      await tapKey('navigation.discover');
      for (
        var attempt = 0;
        attempt < 20 &&
            find.byKey(const ValueKey('discover.hero')).evaluate().isEmpty;
        attempt++
      ) {
        await settle();
      }
      await shot('discover');
      await tapKey('discover.hero.draw');
      await shot('discover-drawn');
      tester.view.physicalSize = const Size(1440, 4300);
      await tapKey('discover.blind');
      await shot('discover-whole');
      tester.view.physicalSize = const Size(1440, 900);
      await tapKey('navigation.playlists');
      await shot('playlists');
      await tapKey('navigation.insights');
      await shot('insights');
      await tapKey('navigation.nowPlaying');
      for (final style in ['vinyl', 'classic', 'minimal']) {
        await visual('style', style);
        await shot('now-$style');
      }
      await visual('style', 'vinyl');
      final dynamic player = state.controller;
      player.playing = true;
      player.notifyListeners();
      await settle();
      await settle();
      await shot('now-vinyl-playing');
      player.playing = false;
      player.notifyListeners();
      await tapKey('navigation.home');
      await visual('show_queue', true);
      await shot('home-queue');
      await visual('show_queue', false);
      tester.view.physicalSize = const Size(1440, 2400);
      await tapKey('navigation.settings');
      for (final category in [
        'appearance',
        'interface',
        'playback',
        'library',
        'storage',
        'integrations',
        'system',
        'about',
      ]) {
        await tapKey('settings.$category');
        if (category == 'playback') await visual('eq_enabled', true);
        await shot('settings-$category');
      }
      tester.view.physicalSize = const Size(1440, 900);
      await tester.runAsync(() => settings.update(theme: ThemeMode.light));
      await tapKey('navigation.home');
      await shot('light-home');
      for (final style in ['card', 'accent', 'minimal']) {
        await visual('bar_style', style);
        await shot('light-bar-$style');
      }
      await visual('bar_style', 'floating');
      await tapKey('navigation.nowPlaying');
      await shot('light-now-vinyl');
      tester.view.physicalSize = const Size(1440, 2400);
      await tapKey('navigation.settings');
      for (final category in ['appearance', 'interface', 'playback']) {
        await tapKey('settings.$category');
        await shot('light-settings-$category');
      }
      tester.view.physicalSize = const Size(1440, 4300);
      await tapKey('navigation.discover');
      await shot('light-discover');
      tester.view.physicalSize = const Size(1000, 5200);
      await shot('narrow-discover');
      tester.view.physicalSize = const Size(1000, 760);
      await tapKey('navigation.home');
      await shot('narrow-home');
      await openLibrary('downloads');
      await shot('narrow-downloads');
      await tapKey('navigation.settings');
      await tapKey('settings.interface');
      await shot('narrow-settings');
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

/// More albums, decades and genres than the sample library, some of them
/// heard, so the pages about the collection have what to show.
Future<void> _widenLibrary(LibraryStore store) async {
  final sample = await store.loadTracks();
  final covers = [
    for (final track in sample)
      if (track.trackNumber == 1) track,
  ];
  const names = [
    'Paper Boats', 'Low Tide', 'Neon Streets', 'Old Letters', 'Glass Houses',
    'Second Sun', 'Winter Road', 'Red Balloon', 'City Lights', 'Wild Honey',
    'Slow River', 'Night Shift', 'The Long Way Home', 'Silver Rain',
    'Echo Park', 'Marble', 'Small Hours', 'Tall Grass', 'Blue Paint', 'Harbor',
    'Fireworks', 'Letters Home', 'Moonwalkers', 'Daylight Saving', //
  ];
  const artists = [
    'Northbound', 'Lina Vale', 'Glass Harbor', 'Paper Satellites',
    'Os Vizinhos', 'Marina Prado', 'Sol & Mar', 'The Early Birds', //
  ];
  const genres = ['Rock', 'MPB', 'Electronic', 'Hip-Hop', 'Alternative'];
  final added = <Track>[];
  for (final (i, name) in names.indexed) {
    final base = covers[(i * 5 + 3) % covers.length];
    final artist = i < 6 ? 'Lina Vale' : artists[i % artists.length];
    for (var song = 0; song < 8 + i % 4; song++) {
      added.add(
        Track(
          id: 'wide:$i:$song',
          title: '$name, part ${song + 1}',
          artist: artist,
          albumArtist: artist,
          album: name,
          albumId: 'wide:$i',
          year: 1968 + (i * 7) % 52,
          genre: genres[(i * 3 + i ~/ 5) % genres.length],
          trackNumber: song + 1,
          discNumber: 1,
          localPath: base.localPath,
          sourcePath: base.sourcePath,
          format: 'FLAC',
          cover: base.cover,
          duration: Duration(minutes: 3, seconds: song * 7),
          addedAt: DateTime(2024, 1 + i % 12, 3),
        ),
      );
    }
  }
  await store.addTracks(added);
  for (final track in added) {
    final album = int.parse(track.id.split(':')[1]);
    if (album % 3 != 0 && album % 7 != 1) continue;
    // Loved in 2023 and never again, or heard a few weeks ago.
    final old = album % 6 == 3;
    for (var play = 0; play < (old ? 4 : 1); play++) {
      await store.recordHistory(
        track.id,
        old
            ? DateTime(2023, 3 + play, 1 + track.trackNumber!)
            : DateTime.now().subtract(Duration(days: 20 + track.trackNumber!)),
        const Duration(minutes: 3),
      );
    }
  }
}

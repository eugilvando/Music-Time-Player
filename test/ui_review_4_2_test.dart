import 'dart:async';
import 'support/flutter_sdk.dart';
import 'support/wide_library.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/library/playlist_folder.dart';
import 'package:music_time/library/smart_playlist.dart';
import 'package:music_time/presentation/metadata_editor.dart';
import 'package:music_time/presentation/playlist_folder_panel.dart';
import 'package:music_time/presentation/smart_playlists_dialog.dart';
import 'package:music_time/library/local_metadata.dart' show albumKey;

import 'package:package_info_plus/package_info_plus.dart';

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart' hide Track;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:music_time/application/player_controller.dart' show LeftQueue;
import 'package:music_time/main.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/persistence/scrobble_archive.dart';
import 'package:music_time/presentation/playlists_dialog.dart';
import 'package:music_time/presentation/design_preview.dart';
import 'package:music_time/presentation/library_screen.dart';
import 'package:music_time/presentation/player_bar.dart' show barStyles;
import 'package:music_time/presentation/mini_player.dart';
import 'package:music_time/presentation/undo.dart';
import 'package:music_time/platform/incoming_files.dart';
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
      await tester.runAsync(() => widenLibrary(store));
      if ((Platform.environment['MUSIC_TIME_REVIEW_ONLY'] ?? '').contains(
        'together',
      )) {
        // What another player registered, some of it outside the library.
        await tester.runAsync(() async {
          final songs = await store.loadTracks(includeCovers: false);
          final now = DateTime.now();
          await ScrobbleArchive(store.database).save(
            'listenbrainz',
            'review',
            (from: 1, until: now.millisecondsSinceEpoch ~/ 1000),
            [
              for (var i = 1; i <= 1500; i++)
                () {
                  final song = songs[i * i % songs.length], known = i % 7 != 0;
                  return Scrobble(
                    known ? song.title : 'Elsewhere ${i % 9}',
                    known ? song.mainArtist : 'Somebody Else',
                    known ? song.album : '',
                    now.toUtc().subtract(Duration(minutes: 50 + i * 190)),
                  );
                }(),
            ],
          );
        });
      }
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
      String? lastShot;
      Future<void> shot(String name) async {
        if (only.isEmpty || RegExp(only).hasMatch(name)) await capture(name);
        lastShot = name;
      }


      final previous = FlutterError.onError;
      FlutterError.onError = (details) {
        final about = details.exceptionAsString().split('\n').first;
        if (about.contains('overflowed')) {
          final where = [
            for (final part
                in details.informationCollector?.call() ??
                    const <DiagnosticsNode>[])
              '$part',
          ].join(' ');
          debugPrint(
            'REVIEW after ${lastShot ?? '-'}: $about ${where.length > 1200 ? where.substring(0, 1200) : where}'
                .replaceAll('\n', ' '),
          );
        }
        previous?.call(details);
      };
      addTearDown(() => FlutterError.onError = previous);
      Future<void> visual(String key, Object value) async {
        await tester.runAsync(() => settings.updateVisual(key, value));
        await settle();
      }

      // Favorite albums and an artist, to see the hearts over the covers.
      final all = (await tester.runAsync(
        () => store.loadTracks(includeCovers: false),
      ))!;
      unawaited(
        settings.setCollectionFavorites({
          for (final (i, track)
              in all.where((track) => track.trackNumber == 1).indexed)
            if (i.isEven) 'album:${albumKey(track)}': const <String>[],
          'artist:Lina Vale': const <String>[],
          for (final i in [1, 2, 3]) 'playlist:$i': const <String>[],
        }, true),
      );
      await settle();
      await shot('home');
      tester.view.physicalSize = const Size(1440, 5600);
      await settle();
      await shot('home-whole');
      tester.view.physicalSize = const Size(1440, 900);
      await settle();
      final modes = settings.visualChoice('home_modes', '{}');
      await visual('home_modes', '{"quick_picks":"carousel"}');
      await shot('home-quick-cards');
      await tapKey('home.customize');
      await shot('home-customize');
      await tapKey('home.open.favorite_tracks');
      await shot('home-customize-open');
      final closeHome = find.byTooltip('Fechar').evaluate().isEmpty
          ? find.byTooltip('Close')
          : find.byTooltip('Fechar');
      await tester.tap(closeHome.last);
      await settle();
      await visual('home_modes', modes);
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
      for (final style in barStyles.keys) {
        await visual('bar_style', style);
        await shot('bar-$style');
      }
      await visual('bar_style', 'floating');
      for (final pack in ['solar', 'phosphor']) {
        await visual('icon_pack', pack);
        await shot('bar-icons-$pack');
      }
      await visual('icon_pack', 'current');
      await tapKey('player.more');
      await shot('bar-more');
      await tapKey('player.menu.organize');
      await shot('bar-organize');
      await tapKey('bar.done');
      tester.view.physicalSize = const Size(1000, 800);
      await settle();
      for (final style in barStyles.keys) {
        await visual('bar_style', style);
        await shot('narrow-bar-$style');
      }
      await visual('bar_style', 'floating');
      tester.view.physicalSize = const Size(1440, 900);
      await settle();
      await tapKey('navigation.library');
      await shot('library');
      if (only.isEmpty || RegExp(only).hasMatch('library-whole')) {
        tester.view.physicalSize = const Size(1440, 2200);
        await settle();
        await shot('library-whole');
        await visual('library_hub_order', [
          'artists',
          'songs',
          'downloads',
          'albums',
        ]);
        await shot('library-order');
        tester.view.physicalSize = const Size(1440, 900);
        await settle();
        await tapKey('library.organize');
        await shot('library-organize');
        await tapKey('library.organize.close');
        await visual('library_hub_order', <String>[]);
        await openLibrary('artists');
        await visual('albumArtists_view', 'compact_card');
        await shot('artists-compact');
        await tapKey('catalog.controls.toggle');
        await shot('artists-compact-open');
        await tapKey('catalog.controls.toggle');
        await visual('albumArtists_view', 'grid');
      }
      for (final section in [
        'songs',
        'albums',
        'artists',
        'years',
        'genres',
        'folders',
        'favorites',
        'history',
        'downloads',
      ]) {
        await openLibrary(section);
        await shot(section);
        tester.view.physicalSize = const Size(1440, 2000);
        await settle();
        await shot('$section-whole');
        tester.view.physicalSize = const Size(1440, 900);
        await settle();
        if (const {'songs', 'albums'}.contains(section)) {
          await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
          await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
          await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
          await settle();
          await shot('$section-selected');
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
          await settle();
        }
        if (section == 'folders') {
          // Down to a folder that has others, and to one with songs only.
          for (final (i, step) in ['source', 'open', 'songs'].indexed) {
            final card = i == 0
                ? find.byWidgetPredicate(
                    (w) =>
                        w.key is ValueKey<String> &&
                        (w.key! as ValueKey<String>).value.startsWith(
                          'folders.source.',
                        ),
                  )
                : find.byWidgetPredicate(
                    (w) =>
                        w.key is ValueKey<String> &&
                        (w.key! as ValueKey<String>).value.startsWith(
                          'folders.folder.',
                        ),
                  );
            if (card.evaluate().isEmpty) break;
            await tester.tap(card.first);
            await settle();
            await shot('folders-$step');
          }
          tester.view.physicalSize = const Size(700, 900);
          await settle();
          await shot('folders-narrow');
          tester.view.physicalSize = const Size(1440, 900);
          await settle();
        }
        if (section == 'downloads') {
          await tapKey('downloads.controls.toggle');
          await tapKey('downloads.group.albums');
          await shot('downloads-albums');
          await tapKey('downloads.tab.selections');
          await shot('downloads-selections');
          await tapKey('downloads.selection.open.playlist:1');
          await shot('downloads-selections-open');
          await tapKey('downloads.tab.cache');
          await shot('downloads-cache');
        }
        if (section == 'songs') {
          final menu = find.byWidgetPredicate(
            (w) =>
                w is Tooltip &&
                {'Ações da faixa', 'Track actions'}.contains(w.message),
          );
          if (menu.evaluate().length > 3) {
            await tester.tap(menu.at(2), warnIfMissed: false);
            await settle();
            await shot('menu-track');
            await tester.tapAt(const Offset(5, 5));
            await settle();
          }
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
      tester.view.physicalSize = const Size(1440, 2600);
      for (final section in ['albums', 'artists', 'genres', 'years']) {
        await openLibrary(section);
        final card = find.byWidgetPredicate(
          (w) => w.key is ValueKey<String> &&
              (w.key as ValueKey<String>).value.startsWith('collection.'),
        );
        if (card.evaluate().isEmpty) continue;
        await tester.tapAt(
          tester.getTopLeft(card.first) + const Offset(40, 60),
        );
        await settle();
        await shot('$section-open');
        if (section == 'genres' || section == 'artists') {
          await tapKey('detail.tab.${section == 'genres' ? 'artists' : 'tracks'}');
          await shot('$section-open-list');
        }
      }
      tester.view.physicalSize = const Size(1440, 900);
      await settle();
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
      tester.view.physicalSize = const Size(1440, 6800);
      await tapKey('discover.blind');
      await shot('discover-whole');
      await tapKey('discover.made.filter.radios');
      await tapKey('discover.selections.auto.true');
      await tapKey('discover.discography.next');
      await shot('discover-whole-other');
      tester.view.physicalSize = const Size(1440, 900);
      await tapKey('navigation.search');
      await shot('search');
      tester.view.physicalSize = const Size(1440, 1660);
      await tester.enterText(
        find.byKey(const ValueKey('search.dialog.field')),
        'lina',
      );
      await settle();
      await shot('search-results');
      await tapKey('search.global.tab.songs');
      await shot('search-songs');
      tester.view.physicalSize = const Size(1440, 900);
      await tapKey('search.close');
      await tapKey('navigation.home');
      await tapKey('navigation.filters');
      await shot('dialog-filters');
      await tester.tap(
        find
            .byWidgetPredicate(
              (w) => w is Tooltip && {'Fechar', 'Close'}.contains(w.message),
            )
            .last,
      );
      await settle();
      await tapKey('navigation.playlists');
      await shot('playlists');
      tester.view.physicalSize = const Size(1440, 1700);
      await settle();
      await shot('playlists-whole');
      final dynamic lists = tester.state(find.byType(PlaylistsPage));
      lists.openPlaylist((lists.playlists as List).first['id'] as int);
      await settle();
      await shot('playlists-open');
      await tester.tap(
        find.byTooltip('Todas as playlists').evaluate().isEmpty
            ? find.byTooltip('All playlists')
            : find.byTooltip('Todas as playlists'),
      );
      tester.view.physicalSize = const Size(1440, 900);
      await settle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await settle();
      await shot('playlists-selected');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle();
      if (only.isEmpty || RegExp(only).hasMatch('playlists-folder')) {
        final playlists = Directory('${directory.path}/OneDrive/Playlists');
        await tester.runAsync(() async {
          await playlists.create(recursive: true);
          final sample = await store.loadTracks(includeCovers: false);
          for (final name in ['Late night', 'Road trip', 'Sunday coffee']) {
            await File('${playlists.path}/$name.m3u8').writeAsString(
              '#EXTM3U\n${[for (final t in sample.skip(name.length * 5).take(12)) t.id].map((id) => 'musictime://track/$id').join('\n')}\n',
            );
          }
          await prefs.setString('playlists.folder', playlists.path);
        });
        await tapKey('playlists.folder');
        await tapKey('playlist_folder.sync');
        await settle();
        await settle();
        await shot('playlists-folder');
        await tester.tapAt(const Offset(5, 5));
        await settle();
        await shot('playlists-synced');
        await tapKey('playlists.delete_several');
        await tapKey('playlists.delete.all');
        await shot('playlists-delete');
        await tester.tapAt(const Offset(5, 5));
        await settle();
        await tester.runAsync(() => prefs.remove('playlists.folder'));
      }
      await tapKey('navigation.insights');
      await shot('insights');
      if (only.isEmpty || RegExp(only).hasMatch('period')) {
        // The panel of the period and the playlist made from it.
        final month = find.byWidgetPredicate(
          (w) => '${w.key}'.contains('period.month.'),
        );
        await tapKey('insights.period');
        await shot('period-days');
        await tester.tap(month.first);
        await settle();
        await shot('period-months');
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await settle();
        await tester.tap(
          find.byWidgetPredicate(
            (w) =>
                w is Text &&
                {'Criar playlist', 'Create playlist'}.contains(w.data),
          ).first,
        );
        for (var i = 0; i < 6; i++) {
          await settle();
        }
        await shot('period-generate');
        await tapKey('generate.pick.forgotten');
        await settle();
        await settle();
        await shot('period-generate-forgotten');
        await tester.tapAt(const Offset(5, 5));
        await settle();
        tester.view.physicalSize = const Size(480, 1060);
        await settle();
        await tapKey('insights.period');
        await shot('period-narrow');
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        tester.view.physicalSize = const Size(1440, 900);
        await settle();
        await tapKey('navigation.albums');
        await settle();
        await tester.drag(
          find.byType(CustomScrollView).first,
          const Offset(0, -260),
        );
        await shot('period-albums-scrolled');
        await tapKey('navigation.insights');
      }
      tester.view.physicalSize = const Size(1440, 3600);
      await settle();
      await shot('insights-whole');
      for (final tab in ['artists', 'albums', 'tracks', 'reports']) {
        await tapKey('insights.tab.$tab');
        await shot('insights-$tab');
      }
      await tapKey('insights.group.week');
      await shot('insights-reports-week');
      tester.view.physicalSize = const Size(1440, 900);
      await settle();
      if (only.isEmpty || RegExp(only).hasMatch('insights-year')) {
        await tester.runAsync(() async {
          final songs = await store.loadTracks(includeCovers: false);
          final now = DateTime.now(), batch = store.database.batch();
          for (var day = 1; day <= 700; day++) {
            final at = now.subtract(Duration(days: day));
            // Some songs only appear this year, and some months have more.
            final some = songs.take(at.year == now.year ? songs.length : 40);
            for (var i = 0; i < 10 + at.month * 7 % 11; i++) {
              final pick = (i * i * 3 + day * (i % 4)) % some.length;
              batch.insert('history', {
                'track_id': some.elementAt(pick).id,
                'started_at': at
                    .add(Duration(minutes: i * 5))
                    .toUtc()
                    .toIso8601String(),
                'listened_ms': 230000,
              });
            }
          }
          await batch.commit(noResult: true);
          store.historyVersion++;
        });
        await tapKey('navigation.home');
        await tapKey('navigation.insights');
        await tapKey('insights.tab.overview');
        await settle();
        await shot('insights-year-entry');
        await tapKey('insights.year.open');
        await settle();
        await shot('insights-year');
        tester.view.physicalSize = const Size(1440, 2000);
        await settle();
        await shot('insights-year-whole');
        tester.view.physicalSize = const Size(900, 2700);
        await settle();
        await shot('insights-year-narrow');
        tester.view.physicalSize = const Size(1440, 2000);
        await tester.runAsync(() => settings.update(theme: ThemeMode.light));
        await settle();
        await shot('insights-year-light');
        await tester.runAsync(() => settings.update(theme: ThemeMode.dark));
        tester.view.physicalSize = const Size(1440, 900);
        await settle();
        await tapKey('year.playlist');
        await shot('insights-year-playlist');
        await tester.tapAt(const Offset(5, 5));
        await settle();
        await tapKey('year.image');
        await settle();
        await shot('insights-year-image');
        await tapKey('year.image.tall.false');
        await tapKey('year.image.color.1');
        await settle();
        await shot('insights-year-image-square');
        await tester.tapAt(const Offset(5, 5));
        await settle();
        state.providers
          ..lastfmConnected = true
          ..listenBrainz.user = 'eugilvando';
        await tester.runAsync(() async {
          await prefs.setBool('lastfm.scrobbling', true);
          await prefs.setString('lastfm.profile_user', 'eugilvando');
        });
        state.openScrobblers();
        await settle();
        await shot('scrobblers');
        await tester.tapAt(const Offset(5, 5));
        await settle();
      }
      await tapKey('navigation.nowPlaying');
      for (final style in ['vinyl', 'classic', 'minimal']) {
        await visual('style', style);
        await shot('now-$style');
      }
      await visual('style', 'vinyl');
      if (only.isEmpty || RegExp(only).hasMatch('now-long')) {
        final dynamic now = state.controller;
        final playing = now.current as Track;
        now.current = Track(
          id: playing.id,
          title: 'The Sound of Silence (2015 Remastered Version)',
          artist: playing.artist,
          album: playing.album,
          genre: 'Rock',
          year: 2015,
          coverAvailable: playing.hasArtwork,
          localPath: playing.localPath,
        );
        for (final width in [1440.0, 1920.0, 1000.0]) {
          tester.view.physicalSize = Size(width, 900);
          now.notifyListeners();
          await settle();
          await shot('now-long-${width.round()}');
        }
        now.current = playing;
        tester.view.physicalSize = const Size(1440, 900);
      }
      final dynamic player = state.controller;
      player.playing = true;
      player.notifyListeners();
      await settle();
      await settle();
      await shot('now-vinyl-playing');
      await visual('now_playing_content', 'side');
      await shot('now-lyrics');
      await visual('show_queue', true);
      await shot('now-lyrics-queue');
      await visual('now_playing_content', 'cover');
      await shot('now-vinyl-queue');
      final looks = find.byTooltip('Personalizar');
      if (looks.evaluate().isNotEmpty) {
        await tester.tap(looks.first);
        await settle();
        await shot('now-customize');
        await tester.tapAt(const Offset(5, 5));
        await settle();
      }
      await visual('show_queue', false);
      player.playing = false;
      player.notifyListeners();
      await tapKey('navigation.home');
      final page = tester.element(find.byType(LibraryScreen));
      unawaited(
        Navigator.of(page).push(
          MaterialPageRoute<void>(
            builder: (_) => MiniPlayer(controller: state.controller, onExit: () {}),
          ),
        ),
      );
      tester.view.physicalSize = const Size(420, 160);
      await settle();
      await shot('mini-player');
      Navigator.of(page).pop();
      tester.view.physicalSize = const Size(1440, 900);
      await settle();
      for (final content in ['cover', 'side', 'lyrics']) {
        await visual('now_playing_content', content);
        unawaited(state.openFullscreen() as Future<void>);
        await settle();
        await shot('fullscreen-$content');
        await tapKey('fullscreen.exit');
      }
      await visual('now_playing_content', 'cover');
      await visual('show_queue', true);
      await shot('home-queue');
      for (final (from, count, at, name) in [
        (40, 64, 21, 'Mix de folk'),
        (90, 50, 13, 'Rádio de Lina Vale'),
        (20, 24, 8, 'Dias de chuva'),
        (0, 11, 2, 'After the Rain'),
        (60, 17, 4, 'Morning selection'),
      ]) {
        state.controller.onLeft(
          LeftQueue(
            tracks: (state.tracks as List<Track>).sublist(from, from + count),
            index: at,
            position: const Duration(seconds: 40),
            finished: false,
            title: name,
          ),
        );
        await settle();
      }
      await shot('queue-left');
      state.pastQueues.shown = true;
      await settle();
      await shot('queue-past');
      state.pastQueues.shown = false;
      await settle();
      await tapKey('queue.actions');
      await shot('queue-menu');
      await tester.tapAt(const Offset(400, 300));
      await settle();
      await visual('show_queue', false);
      await shot('home-unfinished');
      await state.widget.settings.update(theme: ThemeMode.light);
      await settle();
      await shot('light-unfinished');
      await visual('show_queue', true);
      state.pastQueues.shown = true;
      await settle();
      await shot('light-queue-past');
      state.pastQueues.shown = false;
      await visual('show_queue', false);
      await state.widget.settings.update(theme: ThemeMode.dark);
      tester.view.physicalSize = const Size(620, 900);
      await settle();
      await shot('narrow-unfinished');
      state.pastQueues.onShowAll!();
      await settle();
      await shot('narrow-queue-past');
      state.queueScaffoldKey.currentState?.closeEndDrawer();
      state.pastQueues.shown = false;
      tester.view.physicalSize = const Size(1440, 900);
      await settle();
      final card = find.byKey(
        ValueKey('home.unfinished.${state.pastQueues.items[1].id}'),
      );
      if (card.evaluate().isNotEmpty) {
        await tester.tap(card, buttons: kSecondaryButton);
        await settle();
        await shot('home-unfinished-menu');
        await tester.tapAt(const Offset(4, 400));
        await settle();
      }
      await visual('show_queue', true);
      for (final style in barStyles.keys) {
        await visual('bar_style', style);
        await shot('queue-bar-$style');
      }
      await visual('bar_style', 'full');
      await visual('show_queue', false);
      state.setState(() => state.lyricsOpen = true);
      await shot('lyrics-bar-full');
      state.setState(() => state.lyricsOpen = false);
      await visual('show_queue', true);
      await visual('bar_style', 'floating');
      await tapKey('navigation.albums');
      await shot('albums-queue');
      await tapKey('navigation.home');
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
        if (only.isEmpty || RegExp(only).hasMatch('settings-narrow')) {
          tester.view.physicalSize = const Size(820, 900);
          await settle();
          await shot('settings-narrow-$category');
          tester.view.physicalSize = const Size(1440, 900);
          await settle();
        }
        tester.view.physicalSize = const Size(1440, 2800);
        await settle();
        await shot('settings-$category-whole');
        if (category == 'library') {
          await tapKey('sources.own_cloud');
          await shot('settings-cloud-on');
          await tapKey('sources.add');
          await shot('settings-cloud-menu');
          await tester.tap(find.text('Google Drive').last);
          await shot('settings-cloud-google');
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
          await settle();
          final cancel = find.text('Cancelar').hitTestable();
          if (cancel.evaluate().isNotEmpty) await tester.tap(cancel.last);
          await settle();
          await tapKey('sources.own_cloud');
        }
        tester.view.physicalSize = const Size(1440, 900);
        await settle();
      }
      tester.view.physicalSize = const Size(1440, 900);
      await tester.runAsync(() => settings.update(theme: ThemeMode.light));
      await tapKey('navigation.home');
      await shot('light-home');
      for (final style in barStyles.keys) {
        await visual('bar_style', style);
        await shot('light-bar-$style');
      }
      await visual('bar_style', 'floating');
      await tapKey('navigation.nowPlaying');
      await shot('light-now-vinyl');
      await visual('now_playing_content', 'side');
      await shot('light-now-lyrics');
      await visual('now_playing_content', 'cover');
      tester.view.physicalSize = const Size(1440, 2400);
      await tapKey('navigation.settings');
      for (final category in ['appearance', 'interface', 'playback']) {
        await tapKey('settings.$category');
        await shot('light-settings-$category');
      }
      tester.view.physicalSize = const Size(1440, 6800);
      await tapKey('navigation.discover');
      await shot('light-discover');
      tester.view.physicalSize = const Size(1000, 8600);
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
      await tester.runAsync(() => settings.update(theme: ThemeMode.dark));
      for (final (name, size) in const [
        ('welcome', Size(1440, 1300)),
        ('narrow-welcome', Size(1000, 760)),
      ]) {
        tester.view.physicalSize = size;
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundary,
            child: MusicTimeApp(
              settings: settings,
              store: store,
              nativeIntegration: false,
              welcome: (returning: true),
            ),
          ),
        );
        await shot(name);
      }
      await tester.pumpWidget(const SizedBox());
      await settle();
      tester.view.physicalSize = const Size(1440, 900);
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundary,
          child: MusicTimeApp(
            settings: settings,
            store: store,
            designPreview: true,
          ),
        ),
      );
      await settle();
      await shot('window-buttons');
      // Music dragged over the window, and the notice with a way back.
      final records = Directory('build/Discos ao vivo')
        ..createSync(recursive: true);
      for (final (name, paths, x) in [
        ('drop-files', ['/tmp/a.mp3', '/tmp/b.flac', '/tmp/c.opus'], 200.0),
        ('drop-folder', [records.path], 1200.0),
      ]) {
        await IncomingFiles.instance.handle(
          MethodCall('dragEnter', {
            'paths': paths,
            'x': x,
            'y': 400,
            'logical': true,
          }),
        );
        await settle();
        await shot(name);
        await IncomingFiles.instance.handle(const MethodCall('dragLeave'));
      }
      Undo.offer(
        ScaffoldMessenger.of(tester.element(find.byType(LibraryScreen))),
        'Fila limpa.',
        () async {},
      );
      await settle();
      await shot('undo-notice');
      await visual('classic_navigation', true);
      await shot('side-home');
      await tapKey('navigation.albums');
      await shot('side-albums');
      await visual('show_queue', true);
      await shot('side-queue');
      await visual('show_queue', false);
      await tapKey('navigation.nowPlaying');
      await shot('side-now');
      await tapKey('navigation.collapse');
      await shot('side-now-collapsed');
      await tapKey('navigation.settings');
      await shot('side-settings-collapsed');
      await tapKey('navigation.collapse');
      await visual('nav_groups', [
        'Ouvir de novo|albums,artists,playlists,favorites',
        'Explorar|genres,years,insights',
      ]);
      await tapKey('navigation.playlists');
      await shot('side-groups');
      await tester.runAsync(() => prefs.remove('visual.nav_groups'));
      tester.view.physicalSize = const Size(760, 860);
      await tapKey('navigation.home');
      await shot('side-narrow');
      final menu = find.byTooltip('Menu');
      await tester.tap(menu.first);
      await settle();
      await shot('side-narrow-open');
      await tester.tapAt(const Offset(740, 500));
      await settle();
      tester.view.physicalSize = const Size(1440, 900);
      await tester.runAsync(() => settings.update(theme: ThemeMode.light));
      await tapKey('navigation.home');
      await shot('side-light');
      await tester.runAsync(() => settings.update(theme: ThemeMode.dark));
      await visual('classic_navigation', false);
      final here = tester.element(find.byType(LibraryScreen));
      final songs = (await tester.runAsync(
        () => store.loadTracks(includeCovers: false),
      ))!;
      final dynamic screen = tester.state(find.byType(LibraryScreen));
      Future<void> window(String name, void Function() open) async {
        if (only.isNotEmpty && !RegExp(only).hasMatch(name)) return;
        open();
        await settle();
        await settle();
        await shot(name);
      }

      Future<void> leave() async {
        Navigator.of(here, rootNavigator: true).popUntil((r) => r.isFirst);
        await settle();
      }

      for (final (suffix, size) in const [
        ('', Size(1440, 1000)),
        ('-narrow', Size(520, 860)),
      ]) {
        tester.view.physicalSize = size;
        await settle();
        await window(
          'edit-track$suffix',
          () => screen.performTrackAction(songs.first, 'edit'),
        );
        await leave();
        await window(
          'edit-details$suffix',
          () => screen.showTrackDetails(songs.first),
        );
        await leave();
        await window(
          'edit-playlist$suffix',
          () => screen.addToPlaylist([songs.first]),
        );
        await leave();
        await window(
          'edit-album$suffix',
          () => editAlbumMetadata(
            here,
            store,
            songs.where((t) => t.album == songs.first.album).toList(),
          ),
        );
        await leave();
        for (final album in [true, false]) {
          await window(
            'edit-merge-${album ? 'album' : 'artist'}$suffix',
            () => mergeCatalogCollection(
              here,
              store,
              songs
                  .where(
                    (t) => album
                        ? t.album == songs.first.album
                        : t.artist == songs.first.artist,
                  )
                  .toList(),
              album: album,
              originName: album ? null : songs.first.artist,
            ),
          );
          await leave();
        }
        if (only.isEmpty || RegExp(only).hasMatch('smart-list')) {
          await prefs.setString(
            'collections.smart_playlists',
            SmartPlaylist.encode(const [
              SmartPlaylist(
                id: '1',
                name: 'Rock que eu esqueci',
                rules: [
                  SmartRule(SmartField.genre, SmartOp.equals, 'Alternative'),
                  SmartRule(SmartField.played, SmartOp.notWithin, '180'),
                ],
              ),
              SmartPlaylist(
                id: '22',
                name: 'Favoritas',
                rules: [SmartRule(SmartField.favorite, SmartOp.yes)],
              ),
            ]),
          );
          await window(
            'smart-list$suffix',
            () => showDialog<void>(
              context: here,
              builder: (_) => screen.withCovers(
                SmartPlaylistsDialog(
                  store: store,
                  settings: settings,
                  tracks: songs,
                  onPlay: (_, _) {},
                  onShuffle: (_) {},
                ),
              ) as Widget,
            ),
          );
          await tester.tap(find.byKey(const ValueKey('smart.item.1')));
          await settle();
          await shot('smart-rules$suffix');
          await leave();
        }
      }
      tester.view.physicalSize = const Size(1440, 1000);
      final folder = PlaylistFolder(
        store: store,
        folder: () => prefs.getString('playlists.folder'),
        sendNew: () => true,
      );
      await window(
        'folder-first',
        () => showPlaylistFolder(here, folder, prefs),
      );
      await leave();
      await window('folder-problem', () {
        prefs.setString('playlists.folder', '${directory.path}/Gone');
        folder.sync();
        showPlaylistFolder(here, folder, prefs);
      });
      await leave();
      await prefs.remove('playlists.folder');
      tester.view.physicalSize = const Size(1440, 900);
      await settle();
      await tester.pump(const Duration(seconds: 6));
      await settle();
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

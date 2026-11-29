import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart' show MediaKit;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:music_time/main.dart';
import 'package:music_time/application/player_controller.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/presentation/library_screen.dart';
import 'package:music_time/presentation/mobile/mobile_layout.dart';
import 'package:music_time/settings/app_settings.dart';

import 'catalog_widget_test.dart' show drainCatalog;

final songs = [
  for (var i = 0; i < 12; i++)
    Track(
      id: 'phone-$i',
      title: i == 0 ? 'Uma faixa com um nome bem comprido para o celular' : 'Faixa $i',
      artist: 'Artista ${i % 3} e uma banda convidada',
      album: 'Álbum ${i % 4} em edição comemorativa',
      trackNumber: i + 1,
      duration: const Duration(minutes: 3, seconds: 20),
      localPath: 'C:/fixture/phone-$i.mp3',
      addedAt: DateTime(2026, 1, i + 1),
    ),
];

void main() {
  setUpAll(() async {
    MediaKit.ensureInitialized(
      libmpv: Platform.environment['MUSIC_TIME_LIBMPV'],
    );
    // The bundled fonts give the real text widths of the phone.
    for (final (family, file) in [
      ('Inter', 'Inter.ttf'),
      ('Bricolage Grotesque', 'BricolageGrotesque.ttf'),
      ('Material Symbols Rounded', 'MaterialSymbolsRounded.ttf'),
    ]) {
      final bytes = await File('assets/fonts/$file').readAsBytes();
      await (FontLoader(
        family,
      )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
    }
  });

  Future<(AppSettings, LibraryStore)> open(
    WidgetTester tester,
    String language,
    List<Track> tracks,
  ) async {
    debugMobileLayout = true;
    tester.view
      ..physicalSize = const Size(360, 760)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      'visual.language': language,
      'language_v6_migrated': true,
    });
    final settings = AppSettings(await SharedPreferences.getInstance());
    final store = (await tester.runAsync(() => LibraryStore.open(':memory:')))!;
    if (tracks.isNotEmpty) {
      await tester.runAsync(() => store.addTracks(tracks));
    }
    await tester.pumpWidget(MusicTimeApp(settings: settings, store: store));
    final dynamic state = tester.state(find.byType(LibraryScreen));
    for (var i = 0; i < 12 && state.loading == true; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await tester.pump(const Duration(milliseconds: 350));
    }
    // A second native player in the same test process may never finish
    // configuring. The screens only need the catalogue, which is read first.
    if (state.loading == true) {
      expect((state.tracks as List<Track>).length, tracks.length);
      state.loading = false;
      state.setState(() {});
      await tester.pump();
    }
    return (settings, store);
  }

  Future<void> settle(WidgetTester tester) async {
    await drainCatalog(tester);
    await tester.pump(const Duration(milliseconds: 400));
    await drainCatalog(tester);
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> waitFor(WidgetTester tester, Finder finder) async {
    for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(finder, findsWidgets);
  }

  Future<void> close(
    WidgetTester tester,
    AppSettings settings,
    LibraryStore store,
  ) async {
    await settle(tester);
    await tester.pumpWidget(const SizedBox());
    await drainCatalog(tester);
    // The native player releases its engine a few seconds after dispose.
    await tester.pump(const Duration(seconds: 6));
    await drainCatalog(tester);
    settings.dispose();
    await tester.runAsync(store.close);
    debugMobileLayout = null;
  }

  for (final language in ['pt', 'en']) {
    testWidgets('phone screens fit 360 px and navigate ($language)', (
      tester,
    ) async {
      final problems = <String>[];
      var step = 'start';
      final report = FlutterError.onError;
      FlutterError.onError = (details) => problems.add(
        '$step: ${details.toString().split('\n').take(24).join('\n')}',
      );
      addTearDown(() => debugMobileLayout = null);
      try {
        final (settings, store) = await open(tester, language, songs);
        Finder key(String value) => find.byKey(ValueKey(value));
        Future<void> tap(Finder finder) async {
          await tester.ensureVisible(finder);
          await tester.pump();
          await tester.tap(finder);
          await settle(tester);
        }

        Future<void> back() async {
          await tester.binding.handlePopRoute();
          await settle(tester);
        }

        await waitFor(tester, key('mobile.tabs'));
        await waitFor(tester, find.textContaining('comemorativa'));
        await settle(tester);
        expect(find.byType(Drawer), findsNothing);

        step = 'mini player';
        final dynamic state = tester.state(find.byType(LibraryScreen));
        final player = state.controller as PlayerController;
        player.queue.addAll(songs.take(4));
        player.queueKeys.addAll([9001, 9002, 9003, 9004]);
        player.queueIndex = 0;
        player.current = songs.first;
        state.setState(() {});
        await settle(tester);
        expect(key('mobile.mini'), findsOneWidget);
        expect(key('mobile.now'), findsOneWidget);

        step = 'library';
        await tap(key('mobile.tab.library'));
        for (final section in [
          'songs',
          'artists',
          'genres',
          'years',
          'playlists',
          'favorites',
          'history',
          'insights',
        ]) {
          step = 'section $section';
          await tap(key('mobile.category.$section'));
          expect(key('mobile.category.$section'), findsNothing, reason: step);
          await back();
          expect(key('mobile.category.$section'), findsOneWidget, reason: step);
        }

        step = 'album';
        await tester.drag(
          find.byType(CustomScrollView),
          const Offset(0, -400),
        );
        await settle(tester);
        await tap(find.textContaining('Álbum 2').first);
        expect(find.text(language == 'pt' ? 'Álbum' : 'Album'), findsOneWidget);
        await back();

        step = 'search';
        await tap(key('mobile.tab.search'));
        await tester.enterText(key('mobile.search.field'), 'faixa 3');
        await settle(tester);
        expect(find.text('Faixa 3'), findsOneWidget);
        await tap(
          find
              .byTooltip(language == 'pt' ? 'Ações da faixa' : 'Track actions')
              .first,
        );
        step = 'track actions';
        await back();

        step = 'queue sheet';
        await tap(find.byTooltip(language == 'pt' ? 'Fila' : 'Queue'));
        expect(key('mobile.queue'), findsOneWidget);
        await back();

        step = 'player';
        await tap(find.descendant(
          of: key('mobile.mini'),
          matching: find.byType(InkWell),
        ).first);
        expect(key('mobile.player'), findsOneWidget);
        expect(key('mobile.tabs'), findsNothing);
        for (final tool in ['Fila', 'Fluxos', 'Timer']) {
          step = 'player $tool';
          await tap(key('mobile.tool.$tool'));
          await back();
        }
        await back();
        expect(key('mobile.player'), findsNothing);

        await tap(key('mobile.tab.settings'));
        for (var i = 0; i < 10; i++) {
          step = 'settings row $i';
          await tester.scrollUntilVisible(
            key('mobile.settings.$i'),
            120,
            scrollable: find.byType(Scrollable).first,
          );
          await tap(key('mobile.settings.$i'));
          expect(key('mobile.settings.$i'), findsNothing, reason: step);
          await back();
        }

        step = 'home';
        await tap(key('mobile.tab.home'));
        await close(tester, settings, store);
      } catch (error) {
        problems.add('$step stopped: $error');
      } finally {
        FlutterError.onError = report;
      }
      expect(problems, isEmpty, reason: problems.join('\n\n'));
    });
  }

  testWidgets('an empty library starts with the three ways to add music', (
    tester,
  ) async {
    addTearDown(() => debugMobileLayout = null);
    final (settings, store) = await open(tester, 'pt', const []);
    await waitFor(tester, find.byKey(const ValueKey('mobile.setup')));
    expect(find.text('Importar backup do computador'), findsOneWidget);
    expect(find.text('Conectar o OneDrive'), findsOneWidget);
    expect(find.text('Músicas deste aparelho'), findsOneWidget);
    await tester.tap(find.text('Conectar o OneDrive'));
    await settle(tester);
    expect(find.byKey(const ValueKey('mobile.setup')), findsNothing);
    expect(find.byKey(const ValueKey('mobile.tabs')), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    await close(tester, settings, store);
  });
}

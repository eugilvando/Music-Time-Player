import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/library/alternative_insights.dart';
import 'package:music_time/library/catalog.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/presentation/ui_language.dart';
import 'package:music_time/presentation/year_image.dart';
import 'package:music_time/presentation/year_page.dart';
import 'package:music_time/settings/app_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final library = [
    for (var i = 0; i < 30; i++)
      Track(
        id: 't$i',
        title: 'Song $i',
        artist: 'Artist ${i % 6}',
        album: 'Album ${i % 6}',
        genre: 'Folk',
        localPath: 't$i.mp3',
        duration: const Duration(minutes: 4),
      ),
  ];

  Future<(LibraryStore, AppSettings)> open(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({'visual.artist_photos': false});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => '.',
        );
    final settings = AppSettings(await SharedPreferences.getInstance());
    final store = (await tester.runAsync(() async {
      final store = await LibraryStore.open(':memory:');
      await store.addTracks(library);
      final now = DateTime.now(), batch = store.database.batch();
      // Only this year, so nothing can be called a discovery; the first day
      // is far enough for a run on January 1st too.
      for (var i = 0; i < 300; i++) {
        batch.insert('history', {
          'track_id': 't${i * i % 30}',
          'started_at': now
              .subtract(Duration(minutes: 5 * i + 1))
              .toUtc()
              .toIso8601String(),
          'listened_ms': 240000,
        });
      }
      await batch.commit(noResult: true);
      return store;
    }))!;
    addTearDown(() => tester.runAsync(store.close));
    return (store, settings);
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 60)),
      );
      await tester.pump(const Duration(milliseconds: 60));
    }
  }

  Widget app(Widget child) => MaterialApp(
    localizationsDelegates: const [
      UiLanguageDelegate(),
      ...GlobalMaterialLocalizations.delegates,
    ],
    supportedLocales: const [Locale('pt'), Locale('en')],
    locale: const Locale('pt'),
    home: Scaffold(body: child),
  );

  testWidgets('the year fits every window and makes a playlist', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final (store, settings) = await open(tester);
    final played = <(String, int)>[];
    final opened = <CatalogGroup>[];
    var saved = 0;
    for (final width in [1440.0, 900.0, 560.0]) {
      tester.view.physicalSize = Size(width, 1000);
      await tester.pumpWidget(
        app(
          YearPage(
            key: ValueKey(width),
            repository: AlternativeInsights(
              store,
              () => throw StateError('offline'),
              source: 'local',
            ),
            user: 'Music Time',
            sourceLabel: 'Local',
            settings: settings,
            catalog: library,
            revision: 0,
            offline: false,
            year: DateTime.now().year,
            onYear: (_) {},
            onBack: () {},
            onPlay: (songs, index, title) async =>
                played.add((title, songs.length)),
            onOpen: (_, group) => opened.add(group),
            onSaved: () => saved++,
          ),
        ),
      );
      await settle(tester);
      expect(tester.takeException(), isNull, reason: '$width');
      expect(find.byKey(const ValueKey('year.hours')), findsOneWidget);
      expect(find.byKey(const ValueKey('year.months')), findsOneWidget);
    }
    tester.view.physicalSize = const Size(1440, 1000);
    await tester.pump();
    await tester.ensureVisible(find.byKey(const ValueKey('year.songs.all')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('year.songs.all')));
    expect(opened.single.tracks, isNotEmpty);
    await tester.ensureVisible(find.byKey(const ValueKey('year.playlist')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('year.playlist')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const ValueKey('year.playlist.create')));
    await settle(tester);
    expect(saved, 1);
    final lists = (await tester.runAsync(
      () => store.database.query('playlists'),
    ))!;
    expect(lists.single['name'], 'Meu ${DateTime.now().year}');
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  testWidgets('the picture has the size it says', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 1000);
    addTearDown(tester.view.reset);
    final (store, settings) = await open(tester);
    await tester.pumpWidget(
      app(
        YearPage(
          repository: AlternativeInsights(
            store,
            () => throw StateError('offline'),
            source: 'local',
          ),
          user: 'Music Time',
          sourceLabel: 'Local',
          settings: settings,
          catalog: library,
          revision: 0,
          offline: false,
          year: DateTime.now().year,
          onYear: (_) {},
          onBack: () {},
          onPlay: (_, _, _) async {},
          onOpen: (_, _) {},
          onSaved: () {},
        ),
      ),
    );
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('year.image')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    Future<Size> size() async {
      final key =
          tester
                  .widget<RepaintBoundary>(
                    find
                        .ancestor(
                          of: find.byType(YearPoster),
                          matching: find.byType(RepaintBoundary),
                        )
                        .first,
                  )
                  .key!
              as GlobalKey;
      return (await tester.runAsync(() async {
        final codec = await ui.instantiateImageCodec(await pictureOf(key));
        final frame = await codec.getNextFrame();
        return Size(
          frame.image.width.toDouble(),
          frame.image.height.toDouble(),
        );
      }))!;
    }

    expect(await size(), const Size(1080, 1920));
    await tester.tap(find.byKey(const ValueKey('year.image.tall.false')));
    await tester.pumpAndSettle();
    expect(await size(), const Size(1080, 1080));
    expect(tester.takeException(), isNull);
  });
}

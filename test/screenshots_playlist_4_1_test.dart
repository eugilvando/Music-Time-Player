import 'dart:async';
import 'support/flutter_sdk.dart';

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/infrastructure/lastfm.dart';
import 'package:music_time/library/listening_insights.dart';
import 'package:music_time/main.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/application/playlist_workshop.dart';
import 'package:music_time/library/artist_similarity.dart';
import 'package:music_time/library/insight_artist_templates.dart';
import 'package:music_time/library/playlist_maker.dart';
import 'package:music_time/presentation/playlist_generate.dart';
import 'package:music_time/presentation/catalog_filters_dialog.dart';
import 'package:music_time/library/catalog.dart';
import 'package:music_time/presentation/ui_language.dart';
import 'package:music_time/presentation/keyboard_navigation.dart';

Future<LastFmClient> noApi() async => throw StateError('offline');

/// Captures of the playlist builder. Runs only with MUSIC_TIME_SCREENSHOTS=1.
void main() {
  for (final dark in [false, true]) {
    testWidgets('playlist builder capture (${dark ? 'dark' : 'light'})', (
      tester,
    ) async {
      for (final font in {
        'Material Symbols Rounded': 'MaterialSymbolsRounded',
        'Inter': 'Inter',
        'Bricolage Grotesque': 'BricolageGrotesque',
        'Roboto': 'Inter',
      }.entries) {
        await tester.runAsync(() async {
          final bytes = await File('assets/fonts/${font.value}.ttf').readAsBytes();
          await (FontLoader(font.key)
                ..addFont(Future.value(ByteData.sublistView(bytes))))
              .load();
        });
      }
      await tester.runAsync(() async {
        final bytes = await File(materialIconFontPath()).readAsBytes();
        await (FontLoader('MaterialIcons')
              ..addFont(Future.value(ByteData.sublistView(bytes))))
            .load();
      });
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 860);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final from = DateTime.utc(2026, 11, 21), until = DateTime.utc(2026, 12, 21);
      final catalog = [
        for (var i = 0; i < 24; i++)
          Track(
            id: 't$i',
            title: ['Morning Light', 'Halo', 'Paper Boats', 'Northbound', 'Glass', 'Slow Motion'][i % 6] + (i < 6 ? '' : ' $i'),
            artist: ['Northbound', 'Lina Vale', 'Paper Satellites', 'Sol & Mar'][i % 4],
            album: ['After the Rain', 'Blue Horizon', 'Night Garden', 'Golden Hour'][i % 4],
            trackNumber: i ~/ 4 + 1,
            genre: ['Bossa Nova', 'Rock', 'Folk', 'Alternative & Indie'][i % 4],
          ),
      ];
      final events = [
        for (var i = 0; i < 60; i++)
          LastFmTrack(
            catalog[i % 10].title,
            catalog[i % 10].artist,
            catalog[i % 10].album,
            from.add(Duration(hours: i * 7)),
          ),
        for (var i = 0; i < 20; i++)
          LastFmTrack(
            catalog[12 + i % 6].title,
            catalog[12 + i % 6].artist,
            catalog[12 + i % 6].album,
            from.subtract(Duration(days: 1 + i)),
          ),
      ];
      final report = aggregateListening((
        base: null,
        user: 'demo',
        from: from,
        until: until,
        previousFrom: from.subtract(until.difference(from)),
        events: events,
        nextPage: 2,
        totalPages: 1,
        complete: true,
        invalid: 0,
      ));
      final store = (await tester.runAsync(() => LibraryStore.open(':memory:')))!;
      final boundary = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundary,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            locale: const Locale('pt'),
            localizationsDelegates: const [UiLanguageDelegate()],
            theme: musicTimeTheme(
              dark ? Brightness.dark : Brightness.light,
              const Color(0xffff5b4a),
            ),
            builder: (context, child) => KeyboardRing(child: child!),
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showGeneratePlaylist(
                    context,
                    workshop: PlaylistWorkshop(
                      store: store,
                      library: () => catalog,
                      favorites: () => const {},
                      templates: InsightArtistTemplates(store, noApi),
                      similarity: ArtistSimilarity(store, noApi),
                      offline: () => true,
                      unusable: () async => {},
                      here: () async => {},
                      listening: (_) async => report,
                    ),
                    recipe: const PlaylistRecipe(from: MadeFrom.mood, values: ['calm'], count: 30),
                    onPlay: (_, _) async {},
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      for (var i = 0; i < 12; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)),
        );
        await tester.pump(const Duration(milliseconds: 60));
      }
      for (var i = 0; i < 14; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump(const Duration(milliseconds: 60));
        await tester.pump(const Duration(milliseconds: 60));
      }
      await tester.runAsync(() async {
        final render =
            boundary.currentContext!.findRenderObject() as RenderRepaintBoundary;
        final image = await render.toImage();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        final file = File(
          'build/screenshots-4.0/playlist-builder-${dark ? 'dark' : 'light'}.png',
        );
        await file.parent.create(recursive: true);
        await file.writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
      Navigator.of(tester.element(find.text('Open'))).pop();
      await tester.pump(const Duration(milliseconds: 400));
      final filtersIndex = CatalogIndex(
        tracks: catalog,
        favorites: const {'t1'},
        offline: const {},
        stats: const {},
        sources: const {},
      );
      unawaited(
        showDialog<CatalogFilters>(
          context: tester.element(find.text('Open')),
          builder: (_) => CatalogFiltersDialog(
            index: filtersIndex,
            initial: CatalogFilters()..artist = 'Northbound',
            category: 'songs',
            categoryLabel: 'Músicas',
          ),
        ),
      );
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 60));
      }
      await tester.runAsync(() async {
        final render =
            boundary.currentContext!.findRenderObject() as RenderRepaintBoundary;
        final image = await render.toImage();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await File(
          'build/screenshots-4.0/filters-${dark ? 'dark' : 'light'}.png',
        ).writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(store.close);
    }, skip: Platform.environment['MUSIC_TIME_SCREENSHOTS'] != '1');
  }
}

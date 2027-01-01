import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/library/catalog.dart';
import 'package:music_time/library/home_catalog.dart';
import 'package:music_time/presentation/home_page.dart';
import 'package:music_time/settings/app_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'catalog_widget_test.dart' show waitForCatalog;

void main() {
  final tracks = [
    for (var i = 0; i < 1200; i++)
      Track(
        id: 't$i',
        title: 'Song $i',
        artist: 'Artist ${i % 40}',
        album: 'Album ${i ~/ 10}',
        genre: 'Genre ${i % 5}',
        year: 1980 + i % 40,
        addedAt: DateTime(2026).add(Duration(minutes: i)),
      ),
  ];
  Map<String, Object?> plays(String id, int count, DateTime last) => {
    'track_id': id,
    'plays': count,
    'play_count': count,
    'last_played': last.toIso8601String(),
  };

  testWidgets('the fast sections do not wait for the mixes', (tester) async {
    tester.view
      ..physicalSize = const Size(1280, 2400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      'visual.home_sections': ['mixes', 'history', 'recent_albums'],
      'visual.artist_photos': false,
      'visual.home_month': false,
      'visual.home_unfinished': false,
      'visual.home_quick_picks': false,
    });
    final settings = AppSettings(await SharedPreferences.getInstance());
    addTearDown(settings.dispose);
    final memory = <String, HomeData>{};
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HomePage(
            index: CatalogIndex(
              tracks: tracks,
              favorites: const {},
              offline: const {},
              stats: {'t1': plays('t1', 4, DateTime.utc(2026, 12))},
              sources: const {},
            ),
            tracks: tracks,
            settings: settings,
            memory: memory,
            dailyMixes: <String, HomeData>{},
            cacheKey: '1',
            playsKey: '0',
            onAction: (_, _) async {},
            onPlay: (_, _) async {},
            trackActions: (_) => const SizedBox(),
            onExplore: (_, _) {},
            onAddSource: () {},
            library: const SizedBox(),
          ),
        ),
      ),
    );
    final state = tester.state(find.byType(HomePage)) as dynamic;
    await waitForCatalog(tester, () => state.waitingMixes == true);
    expect(memory, isEmpty);
    expect(find.byKey(const ValueKey('home.updating')), findsNothing);
    expect((state.preparedCollections as Map)['recent_albums'], isNotEmpty);
    await waitForCatalog(tester, () => memory.isNotEmpty);
    await tester.pump();
    expect(state.waitingMixes, isFalse);
    expect(memory.values.single.mixes, isNotEmpty);
    expect(memory.values.single.collections['recent_albums'], isNotEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('songs played and other sections do not make Home again', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1280, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      'visual.home_sections': ['mixes', 'history'],
      'visual.artist_photos': false,
      'visual.home_month': false,
      'visual.home_unfinished': false,
      'visual.home_quick_picks': false,
    });
    final settings = AppSettings(await SharedPreferences.getInstance());
    addTearDown(settings.dispose);
    final memory = <String, HomeData>{}, kept = <String, HomeData>{};
    final stats = {
      't1': plays('t1', 4, DateTime.utc(2026, 12, 1)),
      't2': plays('t2', 2, DateTime.utc(2026, 12, 2)),
    };
    Widget page(String plays, {String library = '1', List<Track>? of}) =>
        MaterialApp(
          home: Scaffold(
            body: HomePage(
              index: CatalogIndex(
                tracks: of ?? tracks,
                favorites: const {},
                offline: const {},
                stats: Map.of(stats),
                sources: const {},
              ),
              tracks: of ?? tracks,
              settings: settings,
              memory: memory,
              dailyMixes: kept,
              cacheKey: library,
              playsKey: plays,
              onAction: (_, _) async {},
              onPlay: (_, _) async {},
              trackActions: (_) => const SizedBox(),
              onExplore: (_, _) {},
              onAddSource: () {},
              library: const SizedBox(),
            ),
          ),
        );
    final bar = find.byKey(const ValueKey('home.updating'));
    await tester.pumpWidget(page('0'));
    expect(bar, findsOneWidget);
    await waitForCatalog(tester, () => memory.isNotEmpty);
    await tester.pump();
    expect(bar, findsNothing);
    Map<String, List<String>> mixes() => {
      for (final MapEntry(:key, :value) in memory.values.last.mixes.entries)
        key: [for (final t in value) t.id],
    };
    final first = mixes();
    expect(first, isNotEmpty);

    // A song was played while another page was open.
    await tester.pumpWidget(const SizedBox());
    stats['t700'] = plays('t700', 1, DateTime.utc(2026, 12, 26));
    await tester.pumpWidget(page('1'));
    expect(bar, findsNothing);
    await waitForCatalog(tester, () => memory.length == 2);
    await tester.pump();
    expect(memory.values.last.lists['history']!.first.id, 't700');
    expect(mixes(), first);

    // The information of a song was read again.
    final corrected = [
      for (final t in tracks)
        t.id == first.values.firstWhere((m) => m.isNotEmpty).first
            ? Track(id: t.id, title: 'Corrected', artist: t.artist)
            : t,
    ];
    await tester.pumpWidget(page('1', library: '2', of: corrected));
    expect(bar, findsNothing);
    await waitForCatalog(tester, () => memory.length == 3);
    await tester.pump();
    expect(mixes(), first);
    expect(
      memory.values.last.mixes.values.expand((m) => m).map((t) => t.title),
      contains('Corrected'),
    );

    // Another section only brings what was missing.
    await tester.runAsync(
      () => settings.updateVisual('home_sections', [
        'mixes',
        'history',
        'recent',
      ]),
    );
    await tester.pumpWidget(page('1', library: '2', of: corrected));
    expect(find.byKey(const ValueKey('home.section.mixes')), findsOneWidget);
    await waitForCatalog(tester, () => memory.length == 4);
    await tester.pump();
    expect(mixes(), first);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}

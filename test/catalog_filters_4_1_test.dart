import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/library/catalog.dart';
import 'package:music_time/presentation/catalog_filters_dialog.dart';
import 'package:music_time/presentation/ui_language.dart';

void main() {
  testWidgets('filters dialog searches long lists, counts and applies', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final tracks = [
      for (var i = 0; i < 30; i++)
        Track(
          id: 't$i',
          title: 'Song $i',
          artist: i < 10 ? 'Northbound' : 'Artist $i',
          album: 'Album ${i % 3}',
          genres: [i.isEven ? 'Rock' : 'Jazz'],
          year: 2000 + i % 5,
          localPath: 'C:/Music/$i.mp3',
        ),
    ];
    final index = CatalogIndex(
      tracks: tracks,
      favorites: const {'t1', 't2'},
      offline: const {},
      stats: const {},
      sources: const {},
    );
    CatalogFilters? result;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: const [UiLanguageDelegate()],
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showDialog<CatalogFilters>(
                  context: context,
                  builder: (_) => CatalogFiltersDialog(
                    index: index,
                    initial: CatalogFilters(),
                    category: 'songs',
                    categoryLabel: 'Músicas',
                  ),
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('30 songs with these filters'), findsOneWidget);
    expect(find.text('Clear all'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('filters.artist')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('filters.search')), 'north');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Northbound').last);
    await tester.pumpAndSettle();
    expect(find.text('10 songs with these filters'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('filters.favorites')));
    await tester.pumpAndSettle();
    expect(find.text('2 songs with these filters'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('filters.artist.clear')));
    await tester.pumpAndSettle();
    expect(find.text('2 songs with these filters'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('filters.apply')));
    await tester.pumpAndSettle();
    expect(result!.favorites, isTrue);
    expect(result!.artist, isEmpty);
    expect(tester.takeException(), isNull);
  });

  test('the shared matcher counts like the list query', () {
    final tracks = [
      for (var i = 0; i < 8; i++)
        Track(id: 't$i', title: 'S$i', artist: 'A${i % 2}', year: 1990 + i),
    ];
    final index = CatalogIndex(
      tracks: tracks,
      favorites: const {},
      offline: const {},
      stats: const {},
      sources: const {},
    );
    final filters = CatalogFilters()..artist = 'A1';
    expect(index.count(filters), index.query(filters).length);
    expect(index.count(filters), 4);
  });
}

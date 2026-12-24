import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/library/catalog.dart';
import 'package:music_time/library/home_catalog.dart';
import 'package:music_time/presentation/artist_portrait.dart';
import 'package:music_time/presentation/home_page.dart';
import 'package:music_time/settings/app_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppSettings> settingsWith(Map<String, Object> values) async {
  SharedPreferences.setMockInitialValues(values);
  final settings = AppSettings(await SharedPreferences.getInstance());
  addTearDown(settings.dispose);
  return settings;
}

void main() {
  final tracks = [
    for (var album = 0; album < 12; album++)
      for (final number in [2, 1])
        Track(
          id: '$album-$number',
          title: 'Song $album-$number',
          artist: 'Artist $album',
          albumArtist: 'Artist $album',
          album: 'Album $album',
          trackNumber: number,
        ),
  ];
  // Album 11 was never heard; album 10 is the most recent.
  final index = CatalogIndex(
    tracks: tracks,
    favorites: {},
    offline: {},
    stats: {
      for (var album = 0; album < 11; album++)
        '$album-2': {
          'play_count': 1,
          'last_played': DateTime(2026, 12, album + 1).toIso8601String(),
        },
    },
    sources: {},
  );

  test('quick picks are the last albums heard, in album order', () {
    final picks = prepareHome((
      index: index,
      tracks: tracks,
      quick: '',
      limit: 20,
      lastfm: false,
    ), sections: {'quick_picks'}).collections['quick_picks']!;
    expect(picks.length, 11);
    expect(picks.first.name, 'Album 10');
    expect(picks.last.name, 'Album 0');
    expect(picks.first.tracks.map((t) => t.id), ['10-1', '10-2']);
  });

  test('an earlier order gets quick picks after Now listening', () async {
    final settings = await settingsWith({
      'visual.home_sections': ['history', 'continue', 'mixes'],
      'visual.home_numbers': false,
    });
    expect(homeSectionsShown(settings), [
      'month',
      'history',
      'continue',
      'unfinished',
      'quick_picks',
      'mixes',
    ]);
    await settings.updateVisual('home_sections', [
      'history',
      'continue',
      'mixes',
      'quick_picks',
    ]);
    expect(homeSectionsShown(settings).last, 'quick_picks');
    await settings.updateVisual('home_unfinished', false);
    await settings.updateVisual('home_quick_picks', false);
    await settings.updateVisual('home_month', false);
    expect(homeSectionsShown(settings), ['history', 'continue', 'mixes']);
    // Without Now listening it never showed, so it does not appear by itself.
    await settings.updateVisual('home_quick_picks', true);
    await settings.updateVisual('home_sections', ['history', 'mixes']);
    expect(homeSectionsShown(settings), ['history', 'mixes']);
    expect(homeSectionMode(settings, 'quick_picks'), 'compact_cards_grid');
    expect(homeSectionCount(settings, 'quick_picks'), 8);
  });

  testWidgets('quick picks change place, style and visibility', (tester) async {
    tester.view.physicalSize = const Size(1400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final settings = await settingsWith({
      'visual.home_sections': ['continue', 'quick_picks', 'history'],
      'visual.home_numbers': false,
    });
    var played = <String>[];
    CatalogGroup? opened;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: settings,
            builder: (context, _) => HomePage(
              index: index,
              tracks: tracks,
              settings: settings,
              onAction: (_, _) async {},
              onPlay: (values, i) async =>
                  played = [for (final t in values.skip(i)) t.id],
              trackActions: (_) => const SizedBox(),
              onExplore: (_, group) => opened = group,
              onAddSource: () {},
              library: const SizedBox(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final section = find.byKey(const ValueKey('home.section.quick_picks'));
    final history = find.byKey(const ValueKey('home.section.history'));
    Finder inside(String text) =>
        find.descendant(of: section, matching: find.text(text));
    expect(inside('Album 10'), findsOneWidget);
    expect(inside('Album 3'), findsOneWidget);
    expect(inside('Album 2'), findsNothing);
    expect(
      tester.getTopLeft(section).dy,
      lessThan(tester.getTopLeft(history).dy),
    );
    await tester.tap(inside('Album 9'));
    await tester.pumpAndSettle();
    expect(played, ['9-1', '9-2']);
    expect(opened, isNull);

    // As cards, a click opens the album and the button on the cover plays.
    await settings.updateVisual(
      'home_modes',
      jsonEncode({'quick_picks': 'carousel'}),
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: section, matching: find.byType(HomeCarousel)),
      findsOneWidget,
    );
    // Albums, not artists: square covers.
    expect(
      find.descendant(of: section, matching: find.byType(ArtistPortrait)),
      findsNothing,
    );

    await settings.updateVisual('home_sections', [
      'continue',
      'history',
      'quick_picks',
    ]);
    await tester.pumpAndSettle();
    expect(section, findsOneWidget);
    expect(
      tester.getTopLeft(section).dy,
      greaterThan(tester.getTopLeft(history).dy),
    );
    await settings.updateVisual('home_quick_picks', false);
    await tester.pumpAndSettle();
    expect(section, findsNothing);
    await settings.updateVisual('home_quick_picks', true);
    await tester.pumpAndSettle();
    await tester.ensureVisible(inside('Album 9'));
    await tester.pumpAndSettle();
    await tester.tap(inside('Album 9'));
    await tester.pump();
    expect(opened?.name, 'Album 9');
    expect(tester.takeException(), isNull);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/library/catalog.dart';
import 'package:music_time/presentation/catalog_browser.dart';
import 'package:music_time/presentation/home_page.dart';
import 'package:music_time/settings/app_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Counts how many times the page goes through the library.
class _Counted extends Track {
  _Counted(int i)
    : super(
        id: 'song$i',
        title: 'Song $i',
        artist: 'Artist ${i % 7}',
        album: 'Album ${i ~/ 10}',
        addedAt: DateTime(2026),
      );
  static int asked = 0;
  @override
  bool get libraryHidden {
    asked++;
    return false;
  }
}

void main() {
  test('equal favorites read again keep the key of Home', () {
    final memory = CatalogMemory();
    final first = memory.favoritesKey({'a', 'b'});
    expect(memory.favoritesKey({'b', 'a'}), first);
    final more = memory.favoritesKey({'a', 'b', 'c'});
    expect(more, isNot(first));
    // Another one in the place of one that left.
    expect(memory.favoritesKey({'a', 'b', 'd'}), isNot(more));
  });

  testWidgets('Home does not go through the library when a song pauses', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'visual.home_sections': ['favorite_tracks', 'mixes'],
      'visual.artist_photos': false,
    });
    final settings = AppSettings(await SharedPreferences.getInstance());
    final tracks = <Track>[for (var i = 0; i < 300; i++) _Counted(i)];
    var favorites = {'song1', 'song2'};
    Widget page(bool playing, String revision) => MaterialApp(
      home: Scaffold(
        body: HomePage(
          index: CatalogIndex(
            tracks: tracks,
            favorites: favorites,
            offline: {},
            stats: {},
            sources: {},
          ),
          tracks: tracks,
          settings: settings,
          memory: {},
          cacheKey: revision,
          resumePlaying: playing,
          onAction: (_, _) async {},
          onPlay: (_, _) async {},
          trackActions: (_) => const SizedBox(),
          onExplore: (_, _) {},
          onAddSource: () {},
          library: const SizedBox(),
        ),
      ),
    );
    await tester.pumpWidget(page(false, '1'));
    await tester.pumpAndSettle();
    expect(find.text('Song 1'), findsWidgets);
    _Counted.asked = 0;
    for (var i = 0; i < 4; i++) {
      await tester.pumpWidget(page(i.isEven, '1'));
    }
    expect(_Counted.asked, 0);
    // A favorite that changes still shows.
    favorites = {'song2', 'song3'};
    await tester.pumpWidget(page(false, '1'));
    await tester.pumpAndSettle();
    expect(find.text('Song 3'), findsWidgets);
    expect(find.text('Song 1'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 200));
    settings.dispose();
  });
}

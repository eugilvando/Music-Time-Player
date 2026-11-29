import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/presentation/catalog_search_field.dart';
import 'package:music_time/presentation/home_page.dart';
import 'package:music_time/settings/app_settings.dart';
import 'package:music_time/settings/sidebar_layout.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('sidebar groups cover every item in the default order', () {
    expect(sidebarGroups.values.expand((items) => items).toSet(), {
      ...sidebarItems,
    });
    expect(sidebarHeadings(sidebarItems), {
      'home': 'Ouvir',
      'library': 'Biblioteca',
      'favorites': 'Você',
    });
    expect(sidebarHeadings(['nowPlaying', 'history']), {
      'nowPlaying': 'Ouvir',
      'history': 'Você',
    });
  });

  test('a custom sidebar order is shown without group headings', () {
    final custom = ['albums', ...sidebarItems.where((id) => id != 'albums')];
    expect(sidebarHeadings(custom, saved: custom), isEmpty);
    expect(sidebarHeadings(sidebarItems, saved: sidebarItems), isNotEmpty);
  });

  test('only an untouched home order follows the new default', () async {
    const previous = [
      'mixes',
      'continue',
      'favorite_playlists',
      'favorite_tracks',
      'favorite_albums',
      'favorite_artists',
      'discover_albums',
      'discover_artists',
      'recent_artists',
      'recent_albums',
      'most_played_artists',
      'history',
    ];
    SharedPreferences.setMockInitialValues({'visual.home_sections': previous});
    final settings = AppSettings(await SharedPreferences.getInstance());
    addTearDown(settings.dispose);
    expect(selectedHomeSections(settings), homeSections.keys);
    // The saved preference is untouched, so a downgrade keeps its layout.
    expect(
      settings.preferences.getStringList('visual.home_sections'),
      previous,
    );
    await settings.updateVisual('home_sections', ['history', 'mixes']);
    expect(selectedHomeSections(settings), ['history', 'mixes']);
  });

  testWidgets('Ctrl+F focuses the search field', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: TargetPlatform.windows),
        home: Scaffold(
          body: CatalogSearchField(value: '', onChanged: (_) {}),
        ),
      ),
    );
    final field = find.byType(TextField);
    expect(tester.widget<TextField>(field).focusNode!.hasFocus, isFalse);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);
    await tester.pumpWidget(const SizedBox());
  });
}

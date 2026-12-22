import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/presentation/home_page.dart';
import 'package:music_time/presentation/navigation.dart';
import 'package:music_time/presentation/side_nav.dart';
import 'package:music_time/settings/app_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const pages = [
    AppSection.home,
    AppSection.library,
    AppSection.albums,
    AppSection.favorites,
    AppSection.history,
    AppSection.insights,
  ];

  test('the side menu comes in groups, with Downloads beside History', () {
    final groups = sideGroups(pages);
    expect(groups.map((g) => g.title), [null, 'Biblioteca', 'Você']);
    expect(groups.last.items, [
      AppSection.favorites,
      AppSection.history,
      AppSection.downloads,
      AppSection.insights,
    ]);
  });

  test('an own order is one list and own groups keep their names', () {
    final own = sideGroups(
      const [AppSection.albums, AppSection.home, AppSection.library],
      order: ['albums', 'home', 'library'],
    );
    expect(own.single.title, isNull);
    expect(own.single.items, [
      AppSection.albums,
      AppSection.home,
      AppSection.library,
      AppSection.downloads,
    ]);
    final made = sideGroups(pages, groups: ['Meus|albums,favorites']);
    expect(made.map((g) => g.title), [null, 'Meus', null]);
    expect(made[1].items, [AppSection.albums, AppSection.favorites]);
  });

  testWidgets('narrow, the menu shows icons that still say their names', (
    tester,
  ) async {
    AppSection? opened;
    var changed = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Row(
            children: [
              SizedBox(
                width: SideNav.compactWidth,
                child: SideNav(
                  groups: sideGroups(pages),
                  selected: AppSection.home,
                  compact: true,
                  onHome: () {},
                  onSelect: (section) => opened = section,
                  onCollapse: () => changed++,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.takeException(), isNull);
    expect(find.text('Home'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('navigation.downloads')));
    expect(opened, AppSection.downloads);
    await tester.tap(find.byKey(const ValueKey('navigation.collapse')));
    expect(changed, 1);
  });

  test('Home sections with a look of their own start with it, once', () async {
    SharedPreferences.setMockInitialValues({
      'visual.home_modes':
          '{"favorites":"carousel_lines","favorite_tracks":"carousel","recent":"carousel"}',
    });
    final settings = AppSettings(await SharedPreferences.getInstance());
    await settings.migrateHomeLayout();
    expect(homeSectionMode(settings, 'favorite_tracks'), 'grid');
    expect(homeSectionMode(settings, 'favorite_albums'), 'carousel_lines');
    expect(homeSectionMode(settings, 'recent'), 'carousel');
    await settings.updateVisual('home_modes', '{"favorite_tracks":"compact"}');
    await settings.migrateHomeLayout();
    expect(homeSectionMode(settings, 'favorite_tracks'), 'compact');
    settings.dispose();
  });
}

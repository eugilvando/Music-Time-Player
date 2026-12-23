import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/presentation/artist_portrait.dart';
import 'package:music_time/presentation/compact_media_card.dart';
import 'package:music_time/presentation/library_hub.dart';
import 'package:music_time/presentation/navigation.dart';
import 'package:music_time/presentation/now_playing_page.dart';
import 'package:music_time/presentation/vivid.dart';
import 'package:music_time/settings/app_settings.dart';

const track = Track(
  id: 'one',
  title: 'Trees',
  artist: 'Northbound',
  album: 'Hope',
  duration: Duration(minutes: 3),
);

void main() {
  Future<AppSettings> pumpHub(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1300, 2000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    SharedPreferences.setMockInitialValues({'visual.language': 'pt'});
    final settings = AppSettings(await SharedPreferences.getInstance());
    addTearDown(settings.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LibraryHub(
            settings: settings,
            tracks: const [track],
            favorites: const {},
            onNavigate: (_) {},
            recent: () async => const [track],
            trackActions: (t) => PopupMenuButton<String>(
              itemBuilder: (_) => [
                PopupMenuItem(value: 'x', child: Text('Menu de ${t.title}')),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return settings;
  }

  testWidgets('recent songs sit on a card and open their menu', (tester) async {
    await pumpHub(tester);
    expect(
      find.ancestor(of: find.text('Trees'), matching: find.byType(PaperPanel)),
      findsOneWidget,
    );
    await tester.tap(find.text('Trees'), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    expect(find.text('Menu de Trees'), findsOneWidget);
  });

  testWidgets('the cards of the library follow the chosen order', (
    tester,
  ) async {
    final settings = await pumpHub(tester);
    Offset at(AppSection s) =>
        tester.getTopLeft(find.byKey(ValueKey('library.card.${s.name}')));
    await settings.updateVisual('library_hub_order', [
      'downloads',
      'songs',
      'albums',
    ]);
    await tester.pumpAndSettle();
    final shown = LibraryHub.orderOf(['downloads', 'songs', 'albums']);
    expect(shown.take(3), [
      AppSection.downloads,
      AppSection.songs,
      AppSection.albums,
    ]);
    expect(shown.toSet(), LibraryHub.sections.toSet());
    for (var i = 1; i < shown.length; i++) {
      final a = at(shown[i - 1]), b = at(shown[i]);
      expect(b.dy > a.dy || b.dy == a.dy && b.dx > a.dx, isTrue);
    }
  });

  testWidgets('dragging in the organizer changes the order', (tester) async {
    final settings = await pumpHub(tester);
    tester.state(find.byType(Scaffold)); // the page is up
    final hub = tester.widget<LibraryHub>(find.byType(LibraryHub));
    hub.organize(tester.element(find.byType(LibraryHub)));
    await tester.pumpAndSettle();
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('library.drag.songs'))),
    );
    await tester.pump(const Duration(milliseconds: 50));
    final step =
        tester
            .getTopLeft(find.byKey(const ValueKey('library.drag.albums')))
            .dy -
        tester.getTopLeft(find.byKey(const ValueKey('library.drag.songs'))).dy;
    for (var i = 0; i < 6; i++) {
      await gesture.moveBy(Offset(0, step / 4));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await gesture.up();
    await tester.pumpAndSettle();
    final order = settings.visualList('library_hub_order', const []);
    expect(order.first, 'albums');
    expect(order.indexOf('songs'), greaterThan(0));
    await tester.tap(find.byKey(const ValueKey('library.organize.usual')));
    await tester.pumpAndSettle();
    expect(settings.visualList('library_hub_order', const []), isEmpty);
  });

  test('wide cards close the rows without changing the order', () {
    final shown = LibraryHub.sections.reversed.toList();
    for (final columns in [2, 4, 6]) {
      final spans = LibraryHub.spansInOrder(shown, columns);
      var x = 0;
      for (final span in spans) {
        expect(x + span, lessThanOrEqualTo(columns));
        x = (x + span) % columns;
      }
      expect(x, 0);
    }
  });

  testWidgets('only cards of artists end in a circle', (tester) async {
    Widget card(bool round) => MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 400,
          height: 80,
          child: CompactMediaCard(
            artwork: const ColoredBox(color: Colors.red),
            title: 'Bishop',
            subtitle: '1 faixa',
            actions: const SizedBox.shrink(),
            onTap: () {},
            round: round,
          ),
        ),
      ),
    );
    ShapeBorder? shape() => tester
        .widget<Material>(
          find
              .descendant(
                of: find.byType(CompactMediaCard),
                matching: find.byType(Material),
              )
              .first,
        )
        .shape;
    await tester.pumpWidget(card(true));
    expect(shape(), isA<StadiumBorder>());
    await tester.pumpWidget(card(false));
    expect(shape(), isNot(isA<StadiumBorder>()));
    expect(find.byType(ArtistPortrait), findsNothing);
  });

  testWidgets('Customize opens and leads to all the options', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final settings = AppSettings(await SharedPreferences.getInstance());
    addTearDown(settings.dispose);
    var opened = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topRight,
            child: NowPlayingCustomize(
              settings: settings,
              compact: true,
              onSettings: () => opened++,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('nowPlaying.customize')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('nowPlaying.titleSize')), findsOneWidget);
    await tester.tap(
      find.byKey(const ValueKey('nowPlaying.customize.settings')),
    );
    await tester.pumpAndSettle();
    expect(opened, 1);
    expect(
      find.byKey(const ValueKey('nowPlaying.customize.panel')),
      findsNothing,
    );
  });
}

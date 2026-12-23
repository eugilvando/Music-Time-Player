import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart' hide Track;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:music_time/application/player_controller.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/presentation/player_bar.dart';
import 'package:music_time/presentation/player_bar_organizer.dart';
import 'package:music_time/settings/app_settings.dart';
import 'package:music_time/settings/player_bar_layout.dart';

/// Without a file to play, what matters is where it was asked to go.
class _Player extends PlayerController {
  Duration? asked;
  @override
  Future<void> seek(Duration target) async => asked = target;
}

void main() {
  late AppSettings settings;
  late _Player player;
  var details = 0, scrobblers = 0;

  Future<void> open(WidgetTester tester, Map<String, Object> saved) async {
    MediaKit.ensureInitialized(
      libmpv: Platform.environment['MUSIC_TIME_LIBMPV'],
    );
    SharedPreferences.setMockInitialValues({'visual.language': 'pt', ...saved});
    settings = AppSettings(await SharedPreferences.getInstance());
    player = _Player();
    player.queue.add(
      const Track(id: 'a', title: 'Song', artist: 'Band', album: 'Album'),
    );
    player.queueKeys.add(-1);
    player.queueIndex = 0;
    player.current = player.queue.first;
    player.duration = const Duration(seconds: 100);
    details = scrobblers = 0;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> pump(WidgetTester tester, double width) async {
    tester.view.physicalSize = Size(width, 800);
    await tester.pumpWidget(
      MaterialApp(
        home: AnimatedBuilder(
          animation: Listenable.merge([settings, player]),
          builder: (context, _) => Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: PlayerBar(
                controller: player,
                settings: settings,
                favorite: false,
                onFavorite: () {},
                onDetails: () => details++,
                onQueue: () {},
                onExpand: () {},
                onSave: () async {},
                onLyrics: () {},
                onMiniPlayer: () {},
                onScrobblers: () => scrobblers++,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    player.dispose();
    settings.dispose();
    await tester.pump(const Duration(seconds: 6));
  }

  Rect at(WidgetTester tester, String key) =>
      tester.getRect(find.byKey(ValueKey(key)));

  testWidgets('blocks follow the order of the person', (tester) async {
    await open(tester, {});
    await pump(tester, 1600);
    double x(BarBlock block) => at(
      tester,
      block == BarBlock.panels
          ? 'player.panelSelector'
          : 'player.block.${block.name}',
    ).left;
    List<double> places() => [for (final b in barBlocks(settings)) x(b)];
    expect(places(), [...places()]..sort());
    expect(find.text('Letra'), findsOneWidget);
    expect(at(tester, 'player.seekbar').width, greaterThan(200));
    await moveBarBlock(settings, BarBlock.controls, 0);
    await moveBarBlock(settings, BarBlock.panels, 1);
    await tester.pump();
    expect(barBlocks(settings).take(2), [BarBlock.controls, BarBlock.panels]);
    expect(places(), [...places()]..sort());
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  testWidgets('what does not fit goes to the button More, never to a second '
      'line', (tester) async {
    await open(tester, {});
    await pump(tester, 1600);
    final height = at(tester, 'player.surface').height;
    expect(find.byKey(const ValueKey('player.item.volume')), findsOneWidget);
    await pump(tester, 700);
    expect(at(tester, 'player.surface').height, height);
    expect(find.byKey(const ValueKey('player.item.volume')), findsNothing);
    expect(find.byKey(const ValueKey('player.item.play')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('player.more')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('player.menu.volume')), findsOneWidget);
    expect(find.byKey(const ValueKey('player.menu.shuffle')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const ValueKey('player.menu.shuffle')));
    await tester.pumpAndSettle();
    expect(player.shuffle, isTrue);
    await close(tester);
  });

  testWidgets('the button More has what is out and opens the organizer', (
    tester,
  ) async {
    await open(tester, {});
    await pump(tester, 1600);
    // From anywhere in the bar with the other button of the mouse.
    await tester.tapAt(
      at(tester, 'player.item.info').center,
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('player.menu.favorite')), findsNothing);
    final menu = tester.getRect(
      find.byKey(const ValueKey('player.menu.actions')),
    );
    expect(menu.bottom, lessThan(at(tester, 'player.surface').top));
    await tester.tap(find.byKey(const ValueKey('player.menu.actions')));
    await tester.pumpAndSettle();
    expect(details, 1);
    await tester.tap(find.byKey(const ValueKey('player.more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('player.menu.scrobblers')));
    await tester.pumpAndSettle();
    expect(scrobblers, 1);
    await showBarItem(settings, 'scrobblers', true);
    await tester.pump();
    expect(find.byKey(const ValueKey('player.scrobblers')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('player.more')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('player.menu.scrobblers')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('player.menu.organize')));
    await tester.pumpAndSettle();
    expect(find.byType(BarOrganizer), findsOneWidget);
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  testWidgets('the looks with the controls in the middle keep them there', (
    tester,
  ) async {
    await open(tester, {});
    for (final style in ['minimal', 'line', 'stacked']) {
      await settings.updateVisual('bar_style', style);
      for (final width in [1920.0, 1440.0, 900.0, 640.0]) {
        await pump(tester, width);
        final start = at(tester, 'player.part.start');
        final middle = at(tester, 'player.part.middle');
        final end = at(tester, 'player.part.end');
        final reason = '$style at $width';
        if (width >= 1440) {
          expect(middle.center.dx, closeTo(width / 2, 1), reason: reason);
        }
        expect(start.right, lessThanOrEqualTo(middle.left), reason: reason);
        expect(middle.right, lessThanOrEqualTo(end.left), reason: reason);
        expect(end.right, lessThanOrEqualTo(width), reason: reason);
        expect(tester.takeException(), isNull, reason: reason);
      }
    }
    await close(tester);
  });

  testWidgets('the bar that fills up goes to where it is clicked', (
    tester,
  ) async {
    await open(tester, {'visual.bar_style': 'accent'});
    await pump(tester, 1600);
    final bar = at(tester, 'player.seekbar');
    expect(bar.width, at(tester, 'player.surface').width);
    // Between the controls and the times there is nothing else.
    final gap =
        (at(tester, 'player.part.middle').right +
            at(tester, 'player.part.end').left) /
        2;
    await tester.tapAt(Offset(gap, bar.center.dy));
    await tester.pump();
    expect(
      player.asked!.inSeconds,
      closeTo((gap - bar.left) / bar.width * 100, 2),
    );
    await close(tester);
  });

  testWidgets('the progress is an edge of the bar with a line and of the minimal one', (
    tester,
  ) async {
    await open(tester, {});
    for (final style in ['line', 'minimal']) {
      await settings.updateVisual('bar_style', style);
      await pump(tester, 1600);
      final surface = at(tester, 'player.surface');
      final edge = at(tester, 'player.seekbar');
      // Below in the one that floats, above in the one that holds to the
      // bottom of the window.
      style == 'line'
          ? expect(edge.bottom, surface.bottom, reason: style)
          : expect(edge.top, surface.top, reason: style);
      expect(edge.width, surface.width, reason: style);
      expect(edge.height, lessThan(14), reason: style);
      expect(find.byKey(const ValueKey('player.item.cover')), findsOneWidget);
    }
    await settings.updateVisual('bar_style', 'line');
    await pump(tester, 1600);
    // The times are beside the controls, which do not leave the middle.
    final controls = at(tester, 'player.block.controls');
    expect(controls.center.dx, closeTo(800, 1));
    expect(
      at(tester, 'player.item.times').left - controls.right,
      inInclusiveRange(0, 24),
    );
    await showBarItem(settings, 'line', false);
    await tester.pump();
    expect(find.byKey(const ValueKey('player.seekbar')), findsNothing);
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  test('a transparência da barra se nota nos dois temas', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = AppSettings(await SharedPreferences.getInstance());
    for (final theme in [ThemeData.light(), ThemeData.dark()]) {
      for (final style in barStyles.keys.where(
        // Of one color, and with the cover behind.
        (s) => s != 'accent' && s != 'backdrop',
      )) {
        await settings.updateVisual('dock_blur', true);
        expect(
          BarLook.resolve(settings, style, theme).color.a,
          lessThan(.8),
          reason: style,
        );
        await settings.updateVisual('dock_blur', false);
        expect(BarLook.resolve(settings, style, theme).color.a, 1);
      }
    }
    settings.dispose();
  });
}

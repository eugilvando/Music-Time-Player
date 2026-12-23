import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:music_time/application/player_controller.dart';
import 'package:music_time/settings/app_settings.dart';
import 'package:music_time/presentation/player_bar.dart';

void main() {
  testWidgets(
    'barra mantém ordem offline contínuo letras e Last.fm junto às ações',
    (tester) async {
      MediaKit.ensureInitialized(
        libmpv: Platform.environment['MUSIC_TIME_LIBMPV'],
      );
      SharedPreferences.setMockInitialValues({'visual.bar_style': 'full'});
      final settings = AppSettings(await SharedPreferences.getInstance());
      final controller = PlayerController();
      tester.view.physicalSize = const Size(1600, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: AnimatedBuilder(
            animation: settings,
            builder: (context, _) => Scaffold(
              bottomNavigationBar: PlayerBar(
                controller: controller,
                settings: settings,
                favorite: false,
                onFavorite: () {},
                onDetails: () {},
                onQueue: () {},
                onExpand: () {},
                onSave: () async {},
                onLyrics: () {},
                scrobblerStatus: 'Scrobblers: enviando',
              ),
            ),
          ),
        ),
      );
      const items = ['lyrics', 'queue', 'continuous'];
      final info = tester.getRect(
        find.byKey(const ValueKey('player.item.info')),
      );
      final previous = tester.getRect(
        find.byKey(const ValueKey('player.item.previous')),
      );
      expect(previous.left - info.right, 4 + barGroupGap);
      expect(previous.left, greaterThan(info.left));
      final positions = items
          .map(
            (id) => tester.getCenter(find.byKey(ValueKey('player.item.$id'))),
          )
          .toList();
      expect(positions[0].dx, lessThan(positions[1].dx));
      expect(positions[1].dx, lessThan(positions[2].dx));
      expect(positions.map((p) => p.dy).toSet().length, 1);
      expect(find.text('Letra'), findsOneWidget);
      expect(find.text('Fila'), findsOneWidget);
      final actions = tester.getCenter(find.byIcon(Icons.more_horiz));
      final lastfm = tester.getCenter(
        find.byKey(const ValueKey('player.scrobblers')),
      );
      expect(lastfm.dx, greaterThan(actions.dx));
      expect(lastfm.dx - actions.dx, lessThan(40));
      expect(lastfm.dy, actions.dy);
      final seekbar = find.byKey(const ValueKey('player.seekbar'));
      final wideWidth = tester.getSize(seekbar).width;
      expect(wideWidth, greaterThan(200));
      tester.view.physicalSize = const Size(2000, 800);
      await tester.pump();
      expect(
        tester.getSize(seekbar).width,
        inInclusiveRange(wideWidth + 320, wideWidth + 400),
      );
      expect(
        tester.getSize(find.byKey(const ValueKey('player.item.info'))).width,
        lessThanOrEqualTo(310),
      );
      expect(
        tester.getSize(find.byKey(const ValueKey('player.single-line'))).width,
        1952,
      );
      tester.view.physicalSize = const Size(480, 600);
      await tester.pump();
      // In one line, without the controls that matter less.
      expect(tester.getSize(seekbar).width, greaterThanOrEqualTo(100));
      expect(find.byIcon(Icons.offline_pin), findsNothing);
      expect(tester.takeException(), isNull);
      await settings.updateVisual('bar_item_order', [
        'play',
        'info',
        'progress',
      ]);
      await settings.updateVisual('bar_items', ['play', 'info', 'progress']);
      await tester.pump();
      expect(find.byIcon(Icons.offline_pin), findsNothing);
      expect(find.byIcon(Icons.favorite), findsNothing);
      expect(find.text('Letra'), findsNothing);
      expect(
        tester.getCenter(find.byKey(const ValueKey('player.item.play'))).dx,
        lessThan(
          tester.getCenter(find.byKey(const ValueKey('player.item.info'))).dx,
        ),
      );
      await settings.updateVisual('bar_items', <String>[]);
      await tester.pump();
      expect(find.byType(Slider), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
      settings.dispose();
    },
  );

  testWidgets('o minimalista centraliza os controles', (tester) async {
    MediaKit.ensureInitialized(
      libmpv: Platform.environment['MUSIC_TIME_LIBMPV'],
    );
    SharedPreferences.setMockInitialValues({'visual.bar_style': 'minimal'});
    final settings = AppSettings(await SharedPreferences.getInstance());
    final controller = PlayerController();
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final width in [1920.0, 1280.0, 900.0, 640.0]) {
      tester.view.physicalSize = Size(width, 800);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            bottomNavigationBar: PlayerBar(
              controller: controller,
              settings: settings,
              favorite: false,
              onFavorite: () {},
              onDetails: () {},
              onQueue: () {},
              onExpand: () {},
              onSave: () async {},
              onLyrics: () {},
            ),
          ),
        ),
      );
      Rect part(String id) =>
          tester.getRect(find.byKey(ValueKey('player.part.$id')));
      final start = part('start'), middle = part('middle'), end = part('end');
      if (width >= 1280) expect(middle.center.dx, closeTo(width / 2, 1));
      expect(start.right, lessThanOrEqualTo(middle.left));
      expect(middle.right, lessThanOrEqualTo(end.left));
      expect(end.right, lessThanOrEqualTo(width));
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
    settings.dispose();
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

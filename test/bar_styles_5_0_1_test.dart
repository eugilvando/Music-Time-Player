import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart' hide Track;
import 'dart:io';
import 'package:music_time/application/player_controller.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/presentation/now_playing_artwork.dart';
import 'package:music_time/presentation/now_playing_page.dart';
import 'package:music_time/presentation/player_bar.dart';
import 'package:music_time/settings/app_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('there are ten bars to choose from', () {
    expect(barStyles, hasLength(10));
    expect(barStyles.values.toSet(), hasLength(10));
  });

  testWidgets('every bar fits narrow and wide windows, on one line', (
    tester,
  ) async {
    MediaKit.ensureInitialized(
      libmpv: Platform.environment['MUSIC_TIME_LIBMPV'],
    );
    SharedPreferences.setMockInitialValues({'visual.language': 'pt'});
    final settings = AppSettings(await SharedPreferences.getInstance());
    final controller = PlayerController();
    controller.queue.add(
      const Track(id: 'a', title: 'A long name for a song', artist: 'Band'),
    );
    controller.queueKeys.add(-1);
    controller.queueIndex = 0;
    controller.current = controller.queue.first;
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final style in barStyles.keys) {
      await settings.updateVisual('bar_style', style);
      // A panel that is closing can leave almost nothing to the bar.
      for (final width in [100.0, 130.0, 170.0, 220.0, 300.0, 420.0, 600.0, 900.0, 1280.0, 1600.0, 1920.0]) {
        await tester.binding.setSurfaceSize(Size(width, 500));
        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey('$style.$width'),
            home: Scaffold(
              body: Align(
                alignment: Alignment.bottomCenter,
                child: PlayerBar(
                  controller: controller,
                  settings: settings,
                  favorite: false,
                  onFavorite: () {},
                  onDetails: () {},
                  onQueue: () {},
                  onLyrics: () {},
                  onExpand: () {},
                  onSave: () async {},
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull, reason: '$style at $width');
        if (width < 600) continue;
        final surface = find.byKey(const ValueKey('player.surface')).first;
        final area = tester.getRect(surface);
        final reason = '$style at $width: $area';
        expect(area.height, lessThanOrEqualTo(112), reason: reason);
        if (!barAttached(settings)) {
          expect(area.left, greaterThanOrEqualTo(48), reason: reason);
          expect(area.right, lessThanOrEqualTo(width - 48), reason: reason);
        }
        if (style == 'compact') {
          expect(find.byKey(const ValueKey('player.ring')), findsOneWidget);
          continue;
        }
        // The progress is there, inside the bar.
        final line = tester.getRect(
          find.byKey(const ValueKey('player.seekbar')),
        );
        expect(line.width, greaterThanOrEqualTo(100), reason: reason);
        expect(line.left, greaterThanOrEqualTo(area.left), reason: reason);
        expect(line.right, lessThanOrEqualTo(area.right), reason: reason);
      }
    }
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
    settings.dispose();
  });

  testWidgets('the size of the texts has its own controls', (tester) async {
    SharedPreferences.setMockInitialValues({'visual.language': 'pt'});
    final settings = AppSettings(await SharedPreferences.getInstance());
    expect(titleScale(settings), 1);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AnimatedBuilder(
            animation: settings,
            builder: (_, _) => Column(
              children: [
                TitleSizeSlider(settings),
                TitleSizeSlider(settings, detail: true),
              ],
            ),
          ),
        ),
      ),
    );
    final slider = find.byKey(const ValueKey('nowPlaying.titleSize'));
    await tester.drag(slider, const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(titleScale(settings), closeTo(1.6, .001));
    expect(detailScale(settings), 1);
    settings.dispose();
  });

  testWidgets('the classic cover is slightly turned and keeps its place', (
    tester,
  ) async {
    Future<void> pump({bool tilt = true, String shape = 'rounded'}) =>
        tester.pumpWidget(
          MaterialApp(
            home: Center(
              child: SizedBox.square(
                dimension: 400,
                child: NowPlayingArtwork(
                  style: 'classic',
                  coverShape: shape,
                  tilt: tilt,
                ),
              ),
            ),
          ),
        );
    await pump();
    expect(find.byKey(const ValueKey('classic.cover')), findsOneWidget);
    final corner = tester.getTopRight(find.byType(TrackCover));
    expect(corner.dy, lessThan(tester.getTopLeft(find.byType(TrackCover)).dy));
    expect(corner.dy, greaterThanOrEqualTo(100 - 1));
    await pump(tilt: false);
    expect(find.byKey(const ValueKey('classic.cover')), findsNothing);
    await pump(shape: 'circle');
    expect(find.byKey(const ValueKey('classic.cover')), findsNothing);
  });
}

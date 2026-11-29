import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart' hide Track;
import 'package:music_time/application/player_controller.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/platform/mini_window.dart';
import 'package:music_time/presentation/mini_player.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('mini player fits the small window', (tester) async {
    MediaKit.ensureInitialized(
      libmpv: Platform.environment['MUSIC_TIME_LIBMPV'],
    );
    final controller = PlayerController();
    var exits = 0;
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final size in [miniWindowSize, const Size(320, 150)]) {
      await tester.binding.setSurfaceSize(size);
      for (final track in [
        null,
        Track(id: 'one', title: 'Um título muito longo ' * 8, artist: 'A'),
      ]) {
        controller.current = track;
        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            home: MiniPlayer(controller: controller, onExit: () => exits++),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
      }
    }
    await tester.tap(find.byKey(const ValueKey('mini.exit')));
    expect(exits, 1);
    await tester.pumpWidget(const SizedBox());
    controller.current = null;
    controller.dispose();
  });
}

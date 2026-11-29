import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart' hide Track;
import 'package:music_time/application/player_controller.dart';
import 'package:music_time/presentation/sleep_timer_control.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('sleep timer choices replace each other', (tester) async {
    MediaKit.ensureInitialized(
      libmpv: Platform.environment['MUSIC_TIME_LIBMPV'],
    );
    final controller = PlayerController();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SleepTimerOptions(controller: controller)),
      ),
    );
    expect(controller.sleeping, isFalse);
    await tester.tap(find.byKey(const ValueKey('sleep.30')));
    await tester.pump();
    expect(controller.sleepDelay, const Duration(minutes: 30));
    expect(controller.sleepAt, isNotNull);
    await tester.tap(find.byKey(const ValueKey('sleep.track')));
    await tester.pump();
    expect(controller.sleepAt, isNull);
    expect(controller.sleepAfterTrack, isTrue);
    await tester.tap(find.byKey(const ValueKey('sleep.off')));
    await tester.pump();
    expect(controller.sleeping, isFalse);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });
}

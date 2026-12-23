import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart' hide Track;
import 'package:music_time/application/loudness.dart';
import 'package:music_time/application/player_controller.dart';
import 'package:music_time/domain/queue_navigation.dart';
import 'package:music_time/domain/scrobble_policy.dart';
import 'package:music_time/domain/track.dart';

import 'support/native_wait.dart';
import 'update_5_0_1_test.dart' show wave;

void main() {
  final library = Platform.environment['MUSIC_TIME_LIBMPV'];
  late Directory folder;

  setUpAll(() async {
    if (library == null) return;
    MediaKit.ensureInitialized(libmpv: library);
    folder = await Directory.systemTemp.createTemp('music-time-gapless-');
  });
  tearDownAll(() async {
    if (library == null) return;
    // The native players are only gone five seconds after they are closed.
    await Future<void>.delayed(const Duration(seconds: 7));
    await folder.delete(recursive: true);
  });

  Track track(String id, {double amplitude = .1, int seconds = 3}) {
    final file = File('${folder.path}/$id.wav')
      ..writeAsBytesSync(wave(seconds: seconds, amplitude: amplitude));
    return Track(
      id: id,
      title: id,
      artist: 'Ana',
      localPath: file.path,
      duration: Duration(seconds: seconds),
    );
  }

  test('the next track follows with no new opening', () async {
    final heard = <String, Duration>{};
    final controller = PlayerController(
      onListening: (ListeningSession s) => heard[s.track.id] = s.listened,
    );
    final clock = Stopwatch();
    try {
      final player = controller.player;
      await (player.platform as NativePlayer).setProperty('ao', 'null');
      await controller.playQueue([track('a'), track('b'), track('c')], 0);
      await waitForNative(
        () => controller.position > Duration.zero,
        reason: 'playing',
      );
      clock.start();
      await waitForNative(
        () => controller.current?.id == 'b' && controller.playing,
        reason: 'the second track must start by itself',
      );
      expect(identical(controller.player, player), isTrue);
      expect(controller.queueIndex, 1);
      expect(controller.error, isNull);
      expect(heard['a']!.inMilliseconds, greaterThan(2000));
      await waitForNative(
        () => controller.position > const Duration(milliseconds: 500),
        reason: 'the clock of the second track runs',
      );
      expect(controller.position.inMilliseconds, lessThan(3000));
      await waitForNative(
        () => controller.current?.id == 'c' && controller.playing,
        reason: 'and the third one',
      );
      await waitForNative(
        () => controller.completed && !controller.playing,
        reason: 'the queue ends at its last track',
      );
      expect(controller.queueIndex, 2);
      // Nine seconds of music take nine seconds: nothing in between.
      expect(clock.elapsedMilliseconds, inInclusiveRange(8000, 9500));
    } finally {
      controller.dispose();
    }
  }, skip: library == null);

  test('a queue changed at the last moment wins', () async {
    final controller = PlayerController();
    try {
      await (controller.player.platform as NativePlayer).setProperty(
        'ao',
        'null',
      );
      await controller.playQueue([track('a'), track('b')], 0);
      await waitForNative(
        () => controller.position > const Duration(milliseconds: 600),
        reason: 'playing',
      );
      // "b" is already waiting: now "d" comes first.
      await controller.enqueue(track('d'), asNext: true);
      await waitForNative(
        () => controller.current?.id == 'd' && controller.playing,
        reason: 'the new next one plays',
      );
      controller.repeat = PlaybackRepeat.track;
      controller.setSleepTimer(afterTrack: true);
      await waitForNative(
        () => controller.completed && !controller.playing,
        reason: 'the sleep timer stops at the end of the track',
      );
      expect(controller.current?.id, 'd');
    } finally {
      controller.dispose();
    }
  }, skip: library == null);

  test('short, silent and broken files are not measured', () async {
    for (var round = 0; round < 6; round++) {
      final level = await measureLoudness(
        track('again$round', amplitude: .1, seconds: 2 + round).localPath!,
      );
      expect(level?.lufs, closeTo(-20, .8), reason: 'round $round');
    }
    expect(
      await measureLoudness(track('mute', amplitude: 0).localPath!),
      isNull,
    );
    final broken = File('${folder.path}/broken.mp3')
      ..writeAsBytesSync(List.filled(4096, 7));
    expect(
      await measureLoudness(broken.path, limit: const Duration(seconds: 3)),
      isNull,
    );
    expect(
      await measureLoudness(
        '${folder.path}/none.flac',
        limit: const Duration(seconds: 3),
      ),
      isNull,
    );
  }, skip: library == null, timeout: const Timeout(Duration(minutes: 1)));

  test('measures a file and applies it to the volume', () async {
    final quiet = track('quiet', amplitude: .1, seconds: 6);
    final level = await measureLoudness(quiet.localPath!);
    expect(level, isNotNull, reason: 'libmpv needs the ebur128 filter');
    // A tone of 1 kHz at -20 dBFS in both channels is -20 LUFS.
    expect(level!.lufs, closeTo(-20, .6));
    expect(level.peak, closeTo(-20, .6));

    final controller = PlayerController()
      ..loudness = (track, _) async => track.id == 'a' ? -5.0 : 2.0;
    try {
      final native = controller.player.platform as NativePlayer;
      await native.setProperty('ao', 'null');
      Future<double> gain() async =>
          double.parse(await native.getProperty('replaygain-fallback'));
      await controller.configureLeveling('track');
      await controller.playQueue([track('a'), track('b')], 0);
      await waitForNative(
        () => controller.playing && controller.position > Duration.zero,
        reason: 'playing',
      );
      expect(await gain(), closeTo(-5, .01));
      expect(await native.getProperty('replaygain'), 'track');
      // The equalizer keeps its own room on top of it.
      await controller.setEqualizer(true, [2, 3, 0, -2, 3]);
      expect(await gain(), closeTo(-5 - 3.41, .03));
      await controller.setEqualizer(false, [0, 0, 0, 0, 0]);
      expect(await gain(), closeTo(-5, .01));
      await waitForNative(
        () => controller.current?.id == 'b' && controller.playing,
        reason: 'next',
      );
      await waitForNative(
        () => controller.position > Duration.zero,
        reason: 'the next one sounds',
      );
      expect(await gain(), closeTo(2, .01));
      await controller.configureLeveling('off');
      expect(await gain(), 0);
      expect(await native.getProperty('replaygain'), 'no');
    } finally {
      controller.dispose();
    }
  }, skip: library == null);
}

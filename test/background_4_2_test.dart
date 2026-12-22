import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart' hide Track;
import 'package:music_time/application/player_controller.dart';
import 'package:music_time/domain/ports.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/main.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/platform/background_mode.dart';
import 'package:music_time/presentation/artwork_image.dart';
import 'package:music_time/presentation/cover_grid.dart';
import 'package:music_time/presentation/cover_scope.dart';
import 'package:music_time/presentation/design_tokens.dart';

import 'finalization_native_test.dart' show wave;

class _Stream implements MediaSourceResolver {
  _Stream(this.uri);
  final Uri uri;
  @override
  Future<Uri> resolve(Track track) async =>
      track.localPath == null ? uri : Uri.file(track.localPath!);
}

Future<Uint8List> picture(Color color, {int size = 600}) async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawRect(
    Rect.fromLTWH(0, 0, size.toDouble(), size / 2),
    Paint()..color = color,
  );
  final image = await recorder.endRecording().toImage(size, size ~/ 2);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return bytes!.buffer.asUint8List();
}

void engine(AppLifecycleState state) => ui.channelBuffers.push(
  SystemChannels.lifecycle.name,
  const StringCodec().encodeMessage('$state'),
  (_) {},
);

void main() {
  testWidgets('hidden window stops frames, releases memory once and returns', (
    tester,
  ) async {
    // Engine messages are handled outside the fake clock of the test.
    Future<void> settle() => tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    final mode = BackgroundMode(trimDelay: const Duration(seconds: 5));
    var shown = false, trims = 0;
    mode
      ..windowShown = (() async => shown)
      ..addTrim(() async => trims++);
    final binding = SchedulerBinding.instance;
    mode.enter();
    await settle();
    expect(binding.lifecycleState, AppLifecycleState.hidden);
    expect(binding.framesEnabled, isFalse);

    // Focus messages of a window that is still hidden change nothing.
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      engine(state);
      await settle();
      expect(mode.active, isTrue);
      expect(binding.framesEnabled, isFalse);
    }
    await tester.pump(const Duration(seconds: 6));
    await tester.pump(const Duration(seconds: 6));
    expect(trims, 1);

    // Another launch shows the window without passing through the app.
    shown = true;
    engine(AppLifecycleState.resumed);
    await settle();
    expect(mode.active, isFalse);
    expect(binding.framesEnabled, isTrue);

    mode
      ..enter()
      ..leave();
    await settle();
    expect(binding.lifecycleState, AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 6));
    expect(trims, 1);
    WidgetsBinding.instance.removeObserver(mode);
    mode.dispose();
  });

  testWidgets('equal covers share one decoded thumbnail', (tester) async {
    await tester.runAsync(() async {
      final cache = PaintingBinding.instance.imageCache..clear();
      final bytes = await picture(Colors.teal);
      final copy = Uint8List.fromList(bytes);
      final other = await picture(Colors.orange);
      expect(artworkPrint(bytes), artworkPrint(copy));
      expect(artworkPrint(bytes), isNot(artworkPrint(other)));
      expect(
        ArtworkImage(bytes, edge: 128),
        ArtworkImage(copy, edge: 128),
      );
      Future<ui.Image> decode(Uint8List value, int edge) {
        final done = Completer<ui.Image>();
        ArtworkImage(value, edge: edge)
            .resolve(ImageConfiguration.empty)
            .addListener(
              ImageStreamListener((info, _) => done.complete(info.image)),
            );
        return done.future;
      }

      final small = await decode(bytes, 128);
      expect((small.width, small.height), (128, 64));
      await decode(copy, 128);
      expect(cache.currentSize, 1);
      // Never enlarged.
      expect((await decode(other, 2048)).width, 600);
      expect(cache.currentSize, 2);
      cache.clear();
    });
  });

  test('tracks of an album keep a single copy of the cover', () async {
    final store = await LibraryStore.open(':memory:');
    addTearDown(store.close);
    final cover = Uint8List.fromList([
      0xff, 0xd8, 0xff, //
      for (var i = 0; i < 5000; i++) i % 251,
    ]);
    await store.addTracks([
      for (var i = 0; i < 3; i++)
        Track(
          id: 't$i',
          title: 'Faixa $i',
          artist: 'Artista',
          localPath: 'C:/$i.mp3',
          cover: cover,
        ),
    ]);
    final cache = CatalogCoverCache(store);
    final values = [for (var i = 0; i < 3; i++) await cache.load('t$i')];
    expect(cache.bytes, cover.length);
    expect(identical(values[0], values[2]), isTrue);
    cache.clear();
    expect(cache.bytes, 0);
    expect((await cache.load('t1'))!.length, cover.length);
    expect(cache.bytes, cover.length);
  });

  test('accent text and icons reach the WCAG contrast', () {
    const coral = Color(0xffff5b4a);
    for (final brightness in Brightness.values) {
      final scheme = musicTimeTheme(brightness, coral).colorScheme;
      expect(
        contrastRatio(scheme.onPrimary, scheme.primary),
        greaterThanOrEqualTo(4.5),
      );
    }
    for (final accent in [
      coral,
      const Color(0xff2255cc),
      const Color(0xffffd54f),
      const Color(0xff7e57c2),
      const Color(0xff222222),
    ]) {
      expect(contrastRatio(onAccentColor(accent), accent), greaterThan(4.2));
      for (final surface in [
        const Color(0xfff4f0e8),
        const Color(0xff121617),
      ]) {
        expect(
          contrastRatio(readableAccent(accent, surface), surface),
          greaterThanOrEqualTo(4.5),
        );
      }
    }
    // The player bar over the light page.
    final bar = Color.alphaBlend(
      const Color(0xeb16140f),
      const Color(0xfff4f0e8),
    );
    expect(contrastRatio(coral, bar), greaterThanOrEqualTo(4.5));
  });

  test('cover grid keeps the artwork square at any width', () {
    for (final width in [500.0, 777.0, 1440.0, 1920.0]) {
      final layout = const CoverGridDelegate(
        maxCrossAxisExtent: 230,
        textExtent: 50,
        crossAxisSpacing: 20,
        mainAxisSpacing: 28,
      ).getLayout(
        SliverConstraints(
          axisDirection: AxisDirection.down,
          growthDirection: GrowthDirection.forward,
          userScrollDirection: ScrollDirection.idle,
          scrollOffset: 0,
          precedingScrollExtent: 0,
          overlap: 0,
          remainingPaintExtent: 800,
          crossAxisExtent: width,
          crossAxisDirection: AxisDirection.right,
          viewportMainAxisExtent: 800,
          remainingCacheExtent: 800,
          cacheOrigin: 0,
        ),
      );
      final tile = layout.getGeometryForChildIndex(0);
      expect(tile.mainAxisExtent - 50, closeTo(tile.crossAxisExtent, .01));
      expect(tile.crossAxisExtent, lessThanOrEqualTo(250));
    }
  });

  test(
    'cloud track plays through a slow connection with the full read-ahead',
    () async {
      MediaKit.ensureInitialized(
        libmpv: Platform.environment['MUSIC_TIME_LIBMPV'],
      );
      // Two minutes of 16-bit mono, sent at about four times real time.
      final bytes = Uint8List(44 + 44100 * 2 * 120)..setRange(0, 44, wave());
      final header = ByteData.sublistView(bytes);
      header.setUint32(4, bytes.length - 8, Endian.little);
      header.setUint32(40, bytes.length - 44, Endian.little);
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        final range = RegExp(r'bytes=(\d+)-(\d*)').firstMatch(
          request.headers.value('range') ?? '',
        );
        final start = int.parse(range?[1] ?? '0');
        final end = (range?[2] ?? '').isEmpty
            ? bytes.length - 1
            : math.min(int.parse(range![2]!), bytes.length - 1);
        final response = request.response
          ..statusCode = range == null ? 200 : 206
          ..contentLength = end - start + 1;
        response.headers
          ..set('accept-ranges', 'bytes')
          ..set('content-type', 'audio/wav');
        if (range != null) {
          response.headers.set('content-range', 'bytes $start-$end/${bytes.length}');
        }
        try {
          for (var at = start; at <= end; at += 36000) {
            response.add(
              Uint8List.sublistView(bytes, at, math.min(at + 36000, end + 1)),
            );
            await response.flush();
            await Future<void>.delayed(const Duration(milliseconds: 100));
          }
          await response.close();
        } catch (_) {
          // The player closed the connection to seek.
        }
      });
      final dir = await Directory.systemTemp.createTemp('music-time-cloud-');
      final file = await File('${dir.path}/local.wav').writeAsBytes(bytes);
      final controller = PlayerController(
        resolver: _Stream(Uri.parse('http://127.0.0.1:${server.port}/a.wav')),
      );
      Future<String> property(String name) =>
          (controller.player.platform as NativePlayer).getProperty(name);
      try {
        await controller.playQueue([
          const Track(id: 'cloud', title: 'Nuvem', artist: 'A', driveId: 'd'),
          Track(id: 'local', title: 'Local', artist: 'A', localPath: file.path),
        ], 0);
        await Future<void>.delayed(const Duration(seconds: 2));
        expect(controller.error, isNull);
        expect(controller.streaming, isTrue);
        expect(await property('demuxer-max-bytes'), '${32 << 20}');
        expect(await property('demuxer-max-back-bytes'), '${8 << 20}');
        var stalls = 0;
        final buffering = controller.player.stream.buffering.listen((value) {
          if (value) stalls++;
        });
        var updates = 0;
        void count() => updates++;
        controller.progress.addListener(count);
        final from = controller.position;
        await Future<void>.delayed(const Duration(seconds: 8));
        controller.progress.removeListener(count);
        await buffering.cancel();
        expect(stalls, 0);
        expect(
          (controller.position - from).inMilliseconds,
          closeTo(8000, 1500),
        );
        expect(updates, inInclusiveRange(16, 44));
        await controller.seek(const Duration(seconds: 1));
        await Future<void>.delayed(const Duration(seconds: 2));
        expect(controller.position.inSeconds, inInclusiveRange(1, 5));
        expect(controller.playing, isTrue);

        await controller.next();
        await Future<void>.delayed(const Duration(seconds: 1));
        expect(controller.streaming, isFalse);
        expect(await property('demuxer-max-bytes'), '${8 << 20}');
        expect(controller.error, isNull);
      } finally {
        controller.dispose();
        await Future<void>.delayed(const Duration(milliseconds: 500));
        await server.close(force: true);
        await dir.delete(recursive: true).catchError((Object _) => dir);
      }
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:media_kit/media_kit.dart' hide Track;
import 'package:music_time/application/auto_offline.dart';
import 'package:music_time/application/player_controller.dart';
import 'package:music_time/domain/ports.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/offline/download_manager.dart';
import 'package:music_time/offline/media_cache.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/presentation/vivid_rows.dart';
import 'package:music_time/sources/source_health.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/native_wait.dart';
import 'update_5_0_1_test.dart' show wave;

Track cloud(String id, {String source = 'home'}) => Track(
  id: id,
  title: 'Song $id',
  artist: 'Ana',
  sourceProvider: 'webdav',
  sourceAccount: source,
  driveId: source,
  itemId: '$id.flac',
);

class _Server implements MediaSourceResolver {
  @override
  Future<Uri> resolve(Track track) async =>
      Uri.parse('https://${track.sourceAccount}.example/${track.id}');
}

Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 60));

void main() {
  group('the state of a source', () {
    test('one failed answer is enough, and calls share the question', () async {
      var asked = 0;
      final health = SourceHealth((_) async {
        asked++;
        await settle();
        return false;
      });
      addTearDown(health.dispose);
      final down = <String>[];
      health.onDown = down.add;
      final answers = await Future.wait([
        for (var i = 0; i < 20; i++) health.confirm('source:home'),
      ]);
      expect(answers, everyElement(isFalse));
      expect(asked, 1);
      expect(down, ['source:home']);
      expect(health.trackDown(cloud('1')), isTrue);
      expect(health.trackDown(cloud('1', source: 'other')), isFalse);
      // Known to be down: not asked again by whoever uses it.
      expect(await health.confirm('source:home'), isFalse);
      expect(asked, 1);
    });

    testWidgets('is asked further and further apart until it returns', (
      tester,
    ) async {
      var there = false;
      final times = <Duration>[];
      final clock = tester.binding.clock;
      final start = clock.now();
      final health = SourceHealth((_) async {
        times.add(clock.now().difference(start));
        return there;
      }, now: clock.now);
      final up = <String>[];
      health.onUp = up.add;
      await health.confirm('onedrive');
      await tester.pump(const Duration(hours: 1));
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(minutes: 1));
      }
      // 30 s, 1, 2, 5 and 15 min: in two hours, less than a dozen questions.
      expect(times.length, inInclusiveRange(5, 12));
      there = true;
      await tester.pump(const Duration(minutes: 16));
      await tester.pump();
      expect(up, ['onedrive']);
      expect(health.outages, isEmpty);
      final before = times.length;
      await tester.pump(const Duration(hours: 1));
      expect(times.length, before, reason: 'nothing to wait for');
      health.dispose();
    });

    test('a source that comes and goes is told once and not asked more', () async {
      var now = DateTime(2026, 12, 24, 9), there = false;
      final health = SourceHealth((_) async => there, now: () => now);
      addTearDown(health.dispose);
      const key = 'source:home';
      final told = <String>[];
      health
        ..onDown = ((k) {
          if (health.steady(k)) told.add('down');
        })
        ..onUp = ((k) {
          if (health.steady(k)) told.add('up');
        });
      final waits = <Duration>[];
      for (var i = 0; i < 6; i++) {
        there = false;
        await health.confirm(key);
        waits.add(health.outage(key)!.next!.difference(now));
        now = now.add(const Duration(seconds: 40));
        there = true;
        await health.check(key);
        now = now.add(const Duration(seconds: 40));
      }
      expect(told, ['down', 'up']);
      // It does not start over at 30 seconds each time.
      expect(waits.first, const Duration(seconds: 30));
      expect(waits.last, const Duration(minutes: 15));
      // After some time in peace it is an ordinary outage again.
      now = now.add(const Duration(hours: 1));
      there = false;
      await health.confirm(key);
      expect(told, ['down', 'up', 'down']);
      expect(
        health.outage(key)!.next!.difference(now),
        const Duration(seconds: 30),
      );
    });

    test('keys: a local file has none, a shared folder has its share', () {
      Track file(String path) =>
          Track(id: path, title: 'T', artist: 'A', localPath: path);
      expect(sourceKeyOf(file(r'C:\Music\a.mp3')), isNull);
      expect(sourceKeyOf(file('/home/ana/a.mp3')), isNull);
      expect(
        sourceKeyOf(file(r'\\NAS\Music\Rock\a.mp3')),
        r'share:\\nas\music',
      );
      expect(sourceKeyOf(cloud('1')), 'source:home');
      expect(
        sourceKeyOf(
          const Track(id: 'onedrive:d:1', title: 'T', artist: 'A'),
        ),
        'onedrive',
      );
    });

    test('a refusal is not an outage', () {
      expect(connectionFailure(const SocketException('x')), isTrue);
      expect(connectionFailure(TimeoutException('x')), isTrue);
      expect(connectionFailure(http.ClientException('x')), isTrue);
      expect(connectionFailure(const MediaSourceUnreachable()), isTrue);
      expect(
        connectionFailure(const MediaSourceFailure('Access denied.')),
        isFalse,
      );
      expect(connectionFailure(StateError('disk')), isFalse);
      expect(serverIsDown(401), isFalse);
      expect(serverIsDown(503), isTrue);
    });

    test('any answer means the server is there', () async {
      for (final (status, there) in [(200, true), (401, true), (405, true), (503, false)]) {
        final client = MockClient((_) async => http.Response('', status));
        expect(
          await answers(client, Uri.parse('https://home.example/')),
          there,
          reason: '$status',
        );
        client.close();
      }
      final slow = MockClient((_) => Completer<http.Response>().future);
      expect(
        await answers(
          slow,
          Uri.parse('https://home.example/'),
          limit: const Duration(milliseconds: 50),
        ),
        isFalse,
      );
      slow.close();
    });

    test('a folder that Windows does not answer for is asked once', () async {
      final patience = SharePatience();
      final stuck = Completer<bool>();
      var looks = 0;
      Future<bool> look(String _) {
        looks++;
        return stuck.future;
      }

      const limit = Duration(milliseconds: 30);
      for (var i = 0; i < 5; i++) {
        expect(
          await patience.exists(r'\\nas\music', limit: limit, look: look),
          isFalse,
        );
      }
      expect(looks, 1);
      stuck.complete(true);
      await settle();
      expect(
        await patience.exists(
          r'\\nas\music',
          limit: limit,
          look: (_) async => true,
        ),
        isTrue,
      );
    });
  });

  group('downloads and cache', () {
    late Directory folder;
    late LibraryStore store;
    late SourceHealth health;
    var there = true;
    final requests = <String>[];

    http.Client client() => MockClient((request) async {
      requests.add(request.url.host);
      if (request.url.host == 'home.example' && !there) {
        throw const SocketException('No route to host');
      }
      return http.Response.bytes(
        List.filled(64, 1),
        200,
        headers: {'content-type': 'audio/flac'},
      );
    });

    setUp(() async {
      there = true;
      requests.clear();
      folder = await Directory.systemTemp.createTemp('music-time-health-');
      store = await LibraryStore.open(':memory:');
      health = SourceHealth((key) async => key != 'source:home' || there);
    });
    tearDown(() async {
      health.dispose();
      await store.close();
      await folder.delete(recursive: true);
    });

    DownloadManager manager() => DownloadManager(
      store,
      _Server(),
      client: client(),
      directory: () async => folder,
    )..health = health;

    test('500 songs wait after one attempt and go on by themselves', () async {
      final songs = [for (var i = 0; i < 500; i++) cloud('$i')];
      await store.addTracks(songs);
      final downloads = manager();
      addTearDown(downloads.dispose);
      health.onUp = (_) => unawaited(downloads.process());
      there = false;
      await downloads.select('album:all', songs);
      expect(requests, hasLength(1));
      expect(await downloads.waiting(), {'source:home': 500});
      var states = await store.database.rawQuery(
        'SELECT status, COUNT(*) n FROM downloads GROUP BY status',
      );
      expect(states.single, {'status': 'pending', 'n': 500});
      // Asking for more does not start the attempts again.
      await downloads.process();
      expect(requests, hasLength(1));
      there = true;
      expect(await health.check('source:home'), isTrue);
      while (downloads.running) {
        await settle();
      }
      states = await store.database.rawQuery(
        'SELECT status, COUNT(*) n FROM downloads GROUP BY status',
      );
      expect(states.single, {'status': 'complete', 'n': 500});
    }, timeout: const Timeout(Duration(minutes: 3)));

    test('5,000 waiting songs do not hold the interface', () async {
      final songs = [for (var i = 0; i < 5000; i++) cloud('$i')];
      await store.addTracks(songs);
      await store.selectOffline('album:all', songs);
      final downloads = manager();
      addTearDown(downloads.dispose);
      there = false;
      await health.confirm('source:home');
      final clock = Stopwatch()..start();
      var done = false, worst = 0;
      Future<void> watch() async {
        while (!done) {
          final before = clock.elapsedMilliseconds;
          await Future<void>.delayed(const Duration(milliseconds: 1));
          worst = math.max(worst, clock.elapsedMilliseconds - before);
        }
      }

      final watching = watch();
      for (var i = 0; i < 3; i++) {
        await downloads.process();
      }
      final took = clock.elapsedMilliseconds;
      done = true;
      await watching;
      debugPrint('3 passes over 5000 waiting: $took ms, held $worst ms');
      expect(requests, isEmpty);
      // A debug build in a shared machine: the limit is loose on purpose.
      expect(worst, lessThan(400));
    });

    test('looking up the source of 100,000 local songs is quick', () {
      const song = Track(
        id: 'a',
        title: 'T',
        artist: 'A',
        localPath: r'C:\Users\ana\Music\Rock\Album\01 Song.flac',
      );
      final clock = Stopwatch()..start();
      for (var i = 0; i < 100000; i++) {
        if (sourceKeyOf(song) != null) fail('local');
      }
      expect(clock.elapsedMilliseconds, lessThan(500));
    });

    test('another source goes on meanwhile', () async {
      final songs = [
        cloud('a'),
        cloud('b'),
        cloud('c', source: 'work'),
        cloud('d', source: 'work'),
      ];
      await store.addTracks(songs);
      final downloads = manager();
      addTearDown(downloads.dispose);
      there = false;
      await downloads.select('album:all', songs);
      final rows = await store.database.query('downloads', orderBy: 'track_id');
      expect([for (final row in rows) row['status']], [
        'pending',
        'pending',
        'complete',
        'complete',
      ]);
      expect(await downloads.playable(cloud('a')), isFalse);
      expect(await downloads.playable(cloud('c', source: 'work')), isTrue);
    });

    test('a file that fails with the server there is a failure', () async {
      final songs = [cloud('a')];
      await store.addTracks(songs);
      final downloads = DownloadManager(
        store,
        _Server(),
        client: MockClient((_) async => throw http.ClientException('cut')),
        directory: () async => folder,
      )..health = health;
      addTearDown(downloads.dispose);
      await downloads.select('album:all', songs);
      final row = (await store.database.query('downloads')).single;
      expect(row['status'], 'failed');
      expect(health.outages, isEmpty);
    });

    test('the cache asks nothing of a source that is down', () async {
      final songs = [for (var i = 0; i < 8; i++) cloud('$i')];
      await store.addTracks(songs);
      final cache = MediaCache(
        store,
        _Server(),
        client: client(),
        directory: () async => folder,
      )..health = health;
      addTearDown(cache.dispose);
      there = false;
      for (final song in songs) {
        cache.request(song);
      }
      await cache.idle;
      expect(requests, hasLength(1));
      expect(await cache.rows(), isEmpty);
    });

    test('opening a song of a source that is down answers at once', () async {
      final downloads = manager();
      addTearDown(downloads.dispose);
      there = false;
      await health.confirm('source:home');
      final clock = Stopwatch()..start();
      await expectLater(
        downloads.resolve(cloud('a')),
        throwsA(isA<MediaSourceUnreachable>()),
      );
      expect(clock.elapsedMilliseconds, lessThan(1000));
      expect(requests, isEmpty);
    });
  });

  group('automatic offline mode', () {
    late SourceHealth health;
    late SharedPreferences preferences;
    late AutoOffline auto;
    final there = <String>{};
    var internet = true, offline = false, enabled = true;
    var sources = <String>[];
    final told = <bool>[];

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      preferences = await SharedPreferences.getInstance();
      there.clear();
      told.clear();
      internet = true;
      offline = false;
      enabled = true;
      sources = ['onedrive', 'source:home'];
      health = SourceHealth((key) async => there.contains(key));
      auto = AutoOffline(
        health,
        preferences,
        sources: () => sources,
        internet: () async => internet,
        enabled: () => enabled,
        offline: () => offline,
        setOffline: (value) async => offline = value,
        onChanged: told.add,
      );
    });
    tearDown(() => health.dispose());

    Future<void> ask() async {
      for (final key in sources) {
        await health.check(key);
      }
      await auto.update();
    }

    test('turns on without any connection and off when it returns', () async {
      internet = false;
      await ask();
      expect(offline, isTrue);
      expect(auto.active, isTrue);
      there.add('onedrive');
      internet = true;
      await ask();
      expect(offline, isFalse);
      expect(auto.active, isFalse);
      expect(told, [true, false]);
    });

    test('a server at home that answers keeps the app online', () async {
      internet = false;
      there.add('source:home');
      await ask();
      expect(offline, isFalse);
    });

    test('servers down with internet are not a lack of connection', () async {
      await ask();
      expect(offline, isFalse);
    });

    test('what the person turned on stays on', () async {
      offline = true;
      there.addAll(sources);
      await ask();
      expect(offline, isTrue);
      expect(told, isEmpty);
    });

    test('turned off by hand, it is not turned on again', () async {
      internet = false;
      await ask();
      offline = false;
      await ask();
      await ask();
      expect(offline, isFalse);
      expect(auto.active, isFalse);
      // It may come back after some source answered.
      there.add('onedrive');
      await ask();
      there.clear();
      await ask();
      expect(offline, isTrue);
    });

    test('switched off in Settings it does nothing, and lets go', () async {
      internet = false;
      enabled = false;
      await ask();
      expect(offline, isFalse);
      enabled = true;
      await ask();
      expect(offline, isTrue);
      enabled = false;
      await auto.update();
      expect(offline, isFalse);
    });

    test('left on by the last session, it ends when connected', () async {
      await preferences.setBool(AutoOffline.key, true);
      offline = true;
      there.addAll(sources);
      await ask();
      expect(offline, isFalse);
    });

    test('only local music never needs it', () async {
      sources = [];
      internet = false;
      await ask();
      expect(offline, isFalse);
    });
  });

  testWidgets('a row says that the song is not available now', (tester) async {
    final health = SourceHealth((_) async => false);
    SourceHealth.shared = health;
    addTearDown(() {
      SourceHealth.shared = null;
      health.dispose();
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SongLine(
            track: cloud('1'),
            columns: SongColumns(900),
            cover: false,
            onTap: () {},
          ),
        ),
      ),
    );
    expect(find.textContaining('Indisponível agora'), findsNothing);
    await tester.runAsync(() => health.confirm('source:home'));
    await tester.pump();
    expect(find.textContaining('Indisponível agora'), findsOneWidget);
    health.keepCopies({'1'});
    await tester.pump();
    expect(find.textContaining('Indisponível agora'), findsNothing);
  });

  group('playing', () {
    final library = Platform.environment['MUSIC_TIME_LIBMPV'];
    late Directory folder;
    setUpAll(() async {
      if (library == null) return;
      MediaKit.ensureInitialized(libmpv: library);
      folder = await Directory.systemTemp.createTemp('music-time-lost-');
    });
    tearDownAll(() async {
      if (library == null) return;
      await Future<void>.delayed(const Duration(seconds: 7));
      await folder.delete(recursive: true);
    });

    test('goes on with the next song that plays', () async {
      final file = File('${folder.path}/here.wav')
        ..writeAsBytesSync(wave(seconds: 3, amplitude: .1));
      final here = Track(
        id: 'here',
        title: 'Here',
        artist: 'Ana',
        localPath: file.path,
        duration: const Duration(seconds: 3),
      );
      final controller = PlayerController(resolver: _Lost())
        ..sourceLost = ((track) async => track.localPath == null)
        ..playable = ((track) async => track.localPath != null);
      try {
        await (controller.player.platform as NativePlayer).setProperty(
          'ao',
          'null',
        );
        await controller.playQueue([cloud('a'), cloud('b'), here], 0);
        await waitForNative(
          () => controller.current?.id == 'here' && controller.playing,
          reason: 'the unavailable ones are left behind',
        );
        expect(controller.queueIndex, 2);
        expect(controller.error, isNull);
      } finally {
        controller.dispose();
      }
    }, skip: library == null);

    test('stops with a message when nothing else plays', () async {
      final controller = PlayerController(resolver: _Lost())
        ..sourceLost = ((_) async => true)
        ..playable = ((_) async => false);
      try {
        await controller.playQueue([
          for (var i = 0; i < 400; i++) cloud('$i'),
        ], 0);
        await settle();
        expect(controller.queueIndex, 0);
        expect(controller.playing, isFalse);
        expect(controller.error, const MediaSourceUnreachable().message);
      } finally {
        controller.dispose();
      }
    }, skip: library == null);
  });
}

class _Lost implements MediaSourceResolver {
  @override
  Future<Uri> resolve(Track track) async => track.localPath == null
      ? throw const MediaSourceUnreachable()
      : Uri.file(track.localPath!);
}

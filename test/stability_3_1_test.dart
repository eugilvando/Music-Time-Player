import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:music_time/application/playback_diagnostics.dart';
import 'package:music_time/domain/ports.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/offline/media_cache.dart';
import 'package:music_time/offline/prefetch_scheduler.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/platform/media_artwork.dart';
import 'package:music_time/sources/additional_sources.dart';

import 'provider_auth_test.dart' show MemoryVault;

Track cloud(String id) => Track(
  id: id,
  title: id,
  artist: 'Fixture',
  driveId: 'drive',
  itemId: id,
);

class _Remote implements MediaSourceResolver {
  @override
  Future<Uri> resolve(Track track) async =>
      Uri.parse('https://fixture.invalid/${track.id}');
}

class _RecordingCache extends MediaCache {
  _RecordingCache(super.store, super.remote);
  final requested = <String>[];
  bool paused = false;
  @override
  void request(Track track) => requested.add(track.id);
  @override
  Future<void> markPlayed(Track track, {bool download = true}) async {
    expect(download, isFalse);
    pinned = track.id;
  }

  @override
  void hold(bool value) => paused = value;
}

Future<void> wait(int milliseconds) =>
    Future<void>.delayed(Duration(milliseconds: milliseconds));

Future<Directory> temporary(String name) async {
  final directory = await Directory.systemTemp.createTemp(name);
  addTearDown(() => directory.delete(recursive: true));
  return directory;
}

Future<LibraryStore> memoryStore(List<Track> tracks) async {
  final store = await LibraryStore.open(':memory:');
  addTearDown(store.close);
  await store.addTracks(tracks);
  return store;
}

http.Response audio() => http.Response.bytes(
  [1, 2, 3, 4],
  200,
  headers: {'content-type': 'audio/mpeg'},
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('removing one cached track keeps the other queued downloads', () async {
    final directory = await temporary('music-time-queue-');
    final tracks = [cloud('kept'), cloud('a'), cloud('b')];
    final store = await memoryStore(tracks);
    Completer<void>? gate;
    final cache = MediaCache(
      store,
      _Remote(),
      directory: () async => directory,
      client: MockClient((_) async {
        await gate?.future;
        return audio();
      }),
    );
    addTearDown(cache.dispose);
    cache.request(tracks[0]);
    await cache.idle;
    gate = Completer<void>();
    cache.request(tracks[1]);
    cache.request(tracks[2]);
    await cache.remove('kept').timeout(const Duration(seconds: 5));
    gate.complete();
    await cache.idle.timeout(const Duration(seconds: 5));
    expect((await cache.rows()).map((r) => r['track_id']).toSet(), {'a', 'b'});
  });

  test('held downloads wait, resume and can still be cleared', () async {
    final directory = await temporary('music-time-hold-');
    final tracks = [cloud('a'), cloud('b')];
    final store = await memoryStore(tracks);
    var requests = 0;
    final cache = MediaCache(
      store,
      _Remote(),
      directory: () async => directory,
      client: MockClient((_) async {
        requests++;
        return audio();
      }),
    );
    addTearDown(cache.dispose);
    cache.hold(true);
    cache.request(tracks[0]);
    await wait(100);
    expect(requests, 0);
    cache.hold(false);
    await cache.idle.timeout(const Duration(seconds: 5));
    expect(requests, 1);
    cache.hold(true);
    cache.request(tracks[1]);
    await wait(50);
    await cache.clear().timeout(const Duration(seconds: 5));
    expect(requests, 1);
    expect(await cache.rows(), isEmpty);
  });

  test('local playback prefetches the whole look-ahead at once', () async {
    final store = await memoryStore([]);
    final cache = _RecordingCache(store, _Remote());
    addTearDown(cache.dispose);
    final scheduler = PrefetchScheduler(cache);
    addTearDown(scheduler.dispose);
    scheduler.update(
      current: cloud('a'),
      upcoming: [cloud('b'), cloud('c'), cloud('d')],
      playing: true,
      buffering: false,
      opening: false,
      streaming: false,
    );
    expect(cache.requested, ['b', 'c', 'd']);
    expect(cache.paused, isFalse);
  });

  test('network playback delays, limits and pauses the look-ahead', () async {
    final store = await memoryStore([]);
    final cache = _RecordingCache(store, _Remote());
    addTearDown(cache.dispose);
    final scheduler = PrefetchScheduler(
      cache,
      healthyDelay: const Duration(milliseconds: 200),
      recoveryDelay: const Duration(milliseconds: 100),
    );
    addTearDown(scheduler.dispose);
    void play(
      String current,
      List<String> upcoming, {
      bool buffering = false,
      bool opening = false,
    }) => scheduler.update(
      current: cloud(current),
      upcoming: upcoming.map(cloud).toList(),
      playing: true,
      buffering: buffering,
      opening: opening,
      streaming: true,
    );

    play('a', ['b', 'c', 'd']);
    expect(cache.requested, isEmpty);
    expect(cache.paused, isTrue);
    await wait(500);
    expect(cache.requested, ['b', 'c']);
    expect(cache.paused, isFalse);
    play('a', ['b', 'c', 'd'], buffering: true);
    expect(cache.paused, isTrue);
    play('a', ['b', 'c', 'd']);
    expect(cache.paused, isTrue);
    await wait(400);
    expect(cache.paused, isFalse);
    expect(cache.requested, ['b', 'c']);
    play('b', ['c', 'd'], opening: true);
    expect(cache.paused, isTrue);
    play('b', ['c', 'd']);
    await wait(500);
    // The finished track is cached only after the look-ahead.
    expect(cache.requested, ['b', 'c', 'c', 'd', 'a']);
  });

  test('saving the position keeps the stored queue', () async {
    final tracks = [cloud('a'), cloud('b')];
    final store = await memoryStore(tracks);
    await store.savePlayback(tracks, 0, const Duration(seconds: 1));
    await store.savePlaybackPosition(
      1,
      const Duration(seconds: 5),
      title: 'Fila',
    );
    final saved = await store.loadPlayback();
    expect(saved.queue.map((t) => t.id), ['a', 'b']);
    expect(saved.index, 1);
    expect(saved.position, const Duration(seconds: 5));
    expect(saved.title, 'Fila');
  });

  test('media control covers do not accumulate', () async {
    final directory = await temporary('music-time-artwork-');
    final legacy = '${'a' * 64}-${'b' * 64}.png';
    await File('${directory.path}/$legacy').writeAsBytes([1]);
    await File('${directory.path}/music_time.db').writeAsBytes([2]);
    final files = MediaArtworkFiles();
    final bytes = Uint8List.fromList([137, 80, 78, 71]);
    for (final letter in ['c', 'd', 'e']) {
      await files.write(directory, bytes, letter * 64);
    }
    final names = await directory
        .list()
        .map((file) => file.uri.pathSegments.last)
        .toSet();
    expect(names, {
      'music_time.db',
      'smtc-art-${'d' * 64}.png',
      'smtc-art-${'e' * 64}.png',
    });
  });

  test('diagnostics keep only event names and rotate', () async {
    final directory = await temporary('music-time-diagnostics-');
    final diagnostics = PlaybackDiagnostics(maxBytes: 60)..attach(directory);
    diagnostics.record('C:/Music/private.mp3');
    diagnostics.record('buffering_start');
    diagnostics.record('buffering_end', elapsed: const Duration(seconds: 1));
    diagnostics.record('audio_underrun');
    await diagnostics.idle;
    final current = File('${directory.path}/${PlaybackDiagnostics.fileName}');
    final previous = File('${current.path}.1');
    final text =
        '${await previous.readAsString()}${await current.readAsString()}';
    expect(text, isNot(contains('private')));
    expect(text, contains('buffering_end 1000ms'));
    expect(text, contains('audio_underrun'));
  });

  test('a changed file with unreadable tags is read again later', () async {
    final store = await memoryStore([]);
    var revision = 'rev1';
    var reads = 0;
    final client = MockClient((request) async {
      if (request.method != 'PROPFIND') {
        reads++;
        return http.Response('', 416);
      }
      return http.Response('''<multistatus xmlns="DAV:">
        <response><href>/music/Song.mp3</href><propstat><status>HTTP/1.1 200 OK</status><prop><getetag>$revision</getetag></prop></propstat></response>
      </multistatus>''', 207);
    });
    final sources = AdditionalSources(
      await SharedPreferences.getInstance(),
      store,
      MemoryVault(),
      client,
    );
    addTearDown(sources.dispose);
    final source = SourceConnection(
      id: 'dav',
      type: 'webdav',
      label: 'DAV',
      address: 'https://dav.example/music/',
      username: 'u',
    );
    await sources.add(source, password: 'p');
    await sources.sync(source);
    // Pretend the first revision had been read successfully.
    await store.database.rawUpdate(
      "UPDATE tracks SET title='Known title', metadata=json_set(metadata,'\$.cloudTagsVersion',3)",
    );
    revision = 'rev2';
    await sources.sync(source);
    var track = (await store.loadTracks()).single;
    expect(track.title, 'Known title');
    expect(track.revision, 'rev2');
    expect(track.cloudTagsVersion, 0);
    final before = reads;
    await sources.sync(source);
    expect(reads, greaterThan(before));
    track = (await store.loadTracks()).single;
    expect(track.title, 'Known title');
  });
}

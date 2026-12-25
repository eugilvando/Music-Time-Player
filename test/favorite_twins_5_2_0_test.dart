import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/infrastructure/brainz.dart';
import 'package:music_time/library/library_desk.dart';
import 'package:music_time/library/listenbrainz_favorite_sync.dart';
import 'package:music_time/library/listenbrainz_favorites.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A ListenBrainz with one account, in memory.
class FakeService {
  /// Newest first: recording → title.
  final loved = <String, String>{};
  int reads = 0, lookups = 0;
  bool down = false;

  http.Client get client => MockClient((request) async {
    if (down) return http.Response('', 503);
    final path = request.url.path;
    if (path.endsWith('/get-feedback')) {
      reads++;
      final offset = int.parse(request.url.queryParameters['offset']!);
      final all = loved.entries.toList();
      return answer({
        'total_count': all.length,
        'feedback': [
          for (final e in all.skip(offset).take(100))
            {
              'recording_mbid': e.key,
              'track_metadata': {'track_name': e.value, 'artist_name': 'Ana'},
            },
        ],
      });
    }
    if (path.contains('/metadata/lookup')) {
      lookups++;
      final title = request.url.queryParameters['recording_name']!;
      return answer({
        'recording_mbid': 'id-$title',
        'recording_name': title,
        'artist_credit_name': 'Ana',
      });
    }
    final body = jsonDecode(request.body) as Map;
    final id = body['recording_mbid'] as String;
    if (body['score'] == 0) {
      loved.remove(id);
    } else {
      final before = Map.of(loved);
      loved
        ..clear()
        ..[id] = id.substring(3)
        ..addAll(before);
    }
    return answer({'status': 'ok'});
  });

  http.Response answer(Object value) => http.Response(jsonEncode(value), 200);
}

void main() {
  late LibraryStore store;
  late FakeService service;
  late SharedPreferences preferences;
  late ListenBrainzFavorites favorites;
  late ListenBrainzFavoriteSync twins;
  var user = 'gil';
  var time = DateTime(2026, 12, 25, 10);

  Track song(int i) => Track(
    id: 't$i',
    title: 'Song $i',
    artist: 'Ana',
    localPath: '/m/$i.mp3',
  );
  Future<Set<String>> mine() => store.favoriteIds();
  Future<void> sendAll() async {
    for (var i = 0; i < 40; i++) {
      await favorites.flush();
    }
  }

  Future<void> join() async {
    final plan = await twins.compare();
    await twins.apply(plan!);
    await sendAll();
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
    store = await LibraryStore.open(':memory:');
    await store.addTracks([for (var i = 0; i < 60; i++) song(i)]);
    service = FakeService();
    user = 'gil';
    time = DateTime(2026, 12, 25, 10);
    favorites = ListenBrainzFavorites(
      store,
      BrainzTransport(service.client, 'example.org', spacing: Duration.zero),
      account: () => user,
      token: () async => 'x',
      enabled: () =>
          preferences.getBool('listenbrainz.sync_favorites') ?? false,
      online: () => true,
      changed: () {},
    );
    twins = ListenBrainzFavoriteSync(favorites, preferences, now: () => time);
  });
  tearDown(() async {
    LibraryDesk.shared.close();
    await store.close();
  });

  test('the first time joins both sides and nothing leaves', () async {
    await store.setFavorites(['t1', 't2'], true);
    service.loved.addAll({
      'id-Song 2': 'Song 2',
      'id-Song 3': 'Song 3',
      'id-Other': 'Not here',
    });
    final plan = (await twins.compare())!;
    expect(plan.first, isTrue);
    expect(plan.arrive, ['t3']);
    expect(plan.send, ['t1']);
    expect(plan.outside, 1);
    expect(plan.leaving, 0);
    // Only looking changes nothing.
    expect(await mine(), {'t1', 't2'});
    expect(twins.on, isFalse);
    await twins.apply(plan);
    await sendAll();
    expect(await mine(), {'t1', 't2', 't3'});
    expect(service.loved.keys, containsAll(['id-Song 1', 'id-Other']));
  });

  test('nothing new costs one reading, once a day', () async {
    await store.setFavorites(['t1'], true);
    for (var i = 0; i < 250; i++) {
      service.loved['far-$i'] = 'Far $i';
    }
    await join();
    await twins.run();
    service.reads = 0;
    bool rest() => true;
    expect(await twins.tick(rest: rest), isFalse);
    time = time.add(const Duration(hours: 25));
    expect(await twins.tick(rest: () => false), isFalse);
    expect(await twins.tick(rest: rest), isTrue);
    expect(service.reads, 1);
    expect(await mine(), {'t1'});
  });

  test('taking a favorite out applies to the other side', () async {
    await store.setFavorites(['t1', 't2', 't3'], true);
    await join();
    await twins.run();
    // Out in the app.
    await store.setFavorites(['t1'], false);
    await twins.removed([song(1)]);
    await sendAll();
    expect(service.loved.containsKey('id-Song 1'), isFalse);
    // Out in the service.
    service.loved.remove('id-Song 2');
    await twins.run();
    expect(await mine(), {'t3'});
    // And back in the app: it goes again.
    await store.setFavorites(['t2'], true);
    await favorites.enqueue([song(2)]);
    await sendAll();
    expect(service.loved.containsKey('id-Song 2'), isTrue);
    await twins.run();
    expect(await mine(), {'t2', 't3'});
  });

  test('a favorite the service has not listed yet does not leave', () async {
    await store.setFavorites(['t1'], true);
    await join();
    // Listed under the recording the service prefers.
    service.loved
      ..remove('id-Song 1')
      ..['other'] = 'Song 99';
    await twins.run();
    expect(await mine(), {'t1'});
  });

  test('many leaving wait for the answer', () async {
    await store.setFavorites([for (var i = 0; i < 40; i++) 't$i'], true);
    await join();
    await twins.run();
    for (var i = 0; i < 30; i++) {
      service.loved.remove('id-Song $i');
    }
    final plan = (await twins.run())!;
    expect(plan.asks, isTrue);
    expect(twins.waiting, same(plan));
    expect(await mine(), hasLength(40));
    await twins.later();
    expect(await mine(), hasLength(40));
    await twins.run();
    await twins.apply(twins.waiting!, keepAll: true);
    await sendAll();
    expect(await mine(), hasLength(40));
    expect(service.loved, hasLength(40));
  });

  test('an empty answer of the service never empties the app', () async {
    await store.setFavorites(['t1', 't2'], true);
    await join();
    await twins.run();
    service.loved.clear();
    expect((await twins.run())!.asks, isTrue);
    expect(await mine(), {'t1', 't2'});
  });

  test('two files of one song: the love stays while one is a favorite',
      () async {
    await store.addTracks([
      const Track(
        id: 'copy',
        title: 'Song 1',
        artist: 'Ana',
        localPath: '/m/copy.flac',
      ),
    ]);
    await store.setFavorites(['t1', 'copy'], true);
    await join();
    await store.setFavorites(['copy'], false);
    await twins.removed(await store.tracksOf(['copy']));
    await sendAll();
    expect(service.loved.containsKey('id-Song 1'), isTrue);
  });

  test('another account, a service that is down and turning off', () async {
    await store.setFavorites(['t1'], true);
    await join();
    user = 'ana';
    expect(twins.joined, isFalse);
    time = time.add(const Duration(days: 2));
    expect(await twins.tick(rest: () => true), isFalse);
    user = 'gil';
    service.down = true;
    expect(await twins.tick(rest: () => true), isTrue);
    expect(await mine(), {'t1'});
    // It waits an hour before asking again.
    expect(await twins.tick(rest: () => true), isFalse);
    service.down = false;
    time = time.add(const Duration(hours: 2));
    expect(await twins.tick(rest: () => true), isTrue);
    await twins.turnOff();
    expect(twins.on, isFalse);
    expect(await mine(), {'t1'});
    expect(service.loved, hasLength(1));
  });
}

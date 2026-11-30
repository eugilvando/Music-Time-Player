import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/infrastructure/lastfm.dart';
import 'package:music_time/library/artist_similarity.dart';
import 'package:music_time/library/lastfm_export.dart';
import 'package:music_time/library/lastfm_favorite_sync.dart';
import 'package:music_time/library/lastfm_profile_index.dart';
import 'package:music_time/persistence/app_data.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/sources/microsoft_auth.dart' show SecretVault;
import 'package:music_time/sources/provider_connections.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MemoryVault implements SecretVault {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}

const song = Track(
  id: 'one',
  title: 'Song',
  artist: 'Band',
  localPath: 'fixture.mp3',
  duration: Duration(minutes: 3),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late LibraryStore store;
  late List<http.Request> requests;
  late http.Response Function(http.Request) reply;
  late http.Client client;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = await LibraryStore.open(':memory:');
    requests = [];
    reply = (_) => http.Response(
      '{"token":"t","session":{"key":"s"},"scrobbles":{"@attr":{"accepted":1}}}',
      200,
    );
    client = MockClient((request) async {
      requests.add(request);
      return reply(request);
    });
  });
  tearDown(() async => store.close());

  LastFmClient api({required bool pro}) => LastFmClient(
    client,
    apiKey: 'key',
    apiSecret: 'secret',
    sessionKey: 'session',
    proEnabled: pro,
  );

  test('free mode makes no Pro request', () async {
    final free = api(pro: false);
    for (final call in <Future<dynamic> Function()>[
      () => free.readProfile('artist.getTopTracks', {'artist': 'Band'}),
      () => free.topTracks('user', 'overall'),
      () => free.profileTracks('user', loved: true),
      () => free.profileTracks('user', loved: false),
      () => free.love(song),
    ]) {
      await expectLater(call(), throwsA(isA<LastFmProRequired>()));
    }
    expect(requests, isEmpty);
  });

  test('free mode keeps authorization, now playing and scrobbling', () async {
    final free = api(pro: false);
    expect(await free.requestToken(), 't');
    expect(await free.exchangeToken('t'), 's');
    await free.nowPlaying(song);
    await free.submit(song, DateTime.utc(2026, 12, 2), song.duration);
    expect(requests.map((r) => r.bodyFields['method']), [
      'auth.getToken',
      'auth.getSession',
      'track.updateNowPlaying',
      'track.scrobble',
    ]);
  });

  test('the error code in the body wins over the HTTP status', () async {
    for (final code in [11, 16, 29]) {
      reply = (_) => http.Response(jsonEncode({'error': code}), 400);
      await expectLater(
        api(pro: false).submit(song, DateTime.utc(2026, 12, 2), song.duration),
        throwsA(
          isA<LastFmException>()
              .having((e) => e.code, 'code', code)
              .having((e) => e.retryable, 'retryable', true),
        ),
      );
    }
    reply = (_) => http.Response(jsonEncode({'error': 10}), 403);
    await expectLater(
      api(pro: true).readProfile('album.getInfo', {}),
      throwsA(isA<LastFmException>().having((e) => e.code, 'code', 10)),
    );
    // Without a readable body the result stays unknown.
    reply = (_) => http.Response('<html>', 502);
    await expectLater(
      api(pro: false).submit(song, DateTime.utc(2026, 12, 2), song.duration),
      throwsA(isA<StateError>()),
    );
    await expectLater(
      api(pro: true).readProfile('album.getInfo', {}),
      throwsA(isA<LastFmException>().having((e) => e.code, 'code', 16)),
    );
  });

  test('a temporary error returns the scrobble to the queue', () async {
    SharedPreferences.setMockInitialValues({'lastfm.scrobbling': true});
    final vault = MemoryVault();
    await vault.write('lastfm.api_key', 'key');
    await vault.write('lastfm.api_secret', 'secret');
    await vault.write('lastfm.session', 'session');
    reply = (_) => http.Response(jsonEncode({'error': 29}), 429);
    final providers = ProviderConnections(
      await SharedPreferences.getInstance(),
      store,
      vault: vault,
      client: client,
    );
    addTearDown(providers.dispose);
    expect(providers.lastfmPro, isFalse);
    await store.addTracks([song]);
    await store.enqueueScrobble(song, DateTime.utc(2026, 12, 2), song.duration);
    await providers.flushScrobbles();
    final row = (await store.scrobbleStatus()).single;
    expect(row['status'], 'pending');
    expect(row['next_attempt'], isNotNull);
  });

  test('pending favorites wait for Pro and nothing new is queued', () async {
    var pro = true;
    await store.addTracks([song]);
    await store.setFavorite(song.id, true);
    var online = false;
    final sync = LastFmFavoriteSync(
      store,
      api: () async => api(pro: pro),
      allowed: () => true,
      online: () => online,
      changed: () {},
    );
    await sync.enqueue([song]);
    pro = false;
    online = true;
    await sync.flush();
    await sync.enqueue([song]);
    expect(requests, isEmpty);
    expect(await store.database.query('lastfm_favorite_outbox'), hasLength(1));
    expect(await store.favoriteIds(), {song.id});
    pro = true;
    await sync.flush();
    expect(requests.single.bodyFields['method'], 'track.love');
    expect(await store.database.query('lastfm_favorite_outbox'), isEmpty);
  });

  Future<void> saveCache(String user, String kind, Object payload) async {
    await store.database.execute(
      'CREATE TABLE IF NOT EXISTS lastfm_profile_cache (user TEXT NOT NULL, kind TEXT NOT NULL, payload TEXT NOT NULL, updated_at TEXT NOT NULL, PRIMARY KEY(user,kind))',
    );
    await store.database.insert('lastfm_profile_cache', {
      'user': user,
      'kind': kind,
      'payload': jsonEncode(payload),
      'updated_at': '2026-11-30T12:00:00.000Z',
    });
  }

  test('free mode reads saved indexes and never updates them', () async {
    SharedPreferences.setMockInitialValues({'lastfm.profile_user': 'Fixture'});
    final prefs = await SharedPreferences.getInstance();
    await saveCache('fixture', 'overall', [
      {'title': 'Saved', 'artist': 'Band', 'album': '', 'playedAt': null},
    ]);
    final index = LastFmProfileIndex(
      prefs,
      store,
      api: () async => api(pro: false),
    );
    addTearDown(index.dispose);
    index.schedule(delay: Duration.zero);
    await index.loadSaved();
    await index.refresh();
    expect(index.status, LastFmProfileIndex.freeStatus);
    expect(index.updatedAt, DateTime.utc(2026, 11, 30, 12));
    expect(index.counts['overall'], 1);
    expect((await index.tracks('overall')).single.title, 'Saved');
    await expectLater(
      index.tracks('1month'),
      throwsA(isA<LastFmProRequired>()),
    );
    expect(requests, isEmpty);
  });

  test('saved related artists of any age are used without an error', () async {
    final similarity = ArtistSimilarity(store, () async => api(pro: false));
    final empty = await similarity.lookup('Band');
    expect(empty.issue, SimilarityIssue.requiresPro);
    await store.database.insert('artist_similarity_cache', {
      'artist': 'band',
      'names': '["Guest"]',
      'updated_at': '2020-01-01T00:00:00.000Z',
    });
    final saved = await similarity.lookup('Band', refresh: true);
    expect(saved.names, ['Guest']);
    expect(saved.issue, SimilarityIssue.none);
    expect(requests, isEmpty);
  });

  test('export holds saved Last.fm data only, without secrets', () async {
    expect((await lastfmSavedData(store)).rows, 0);
    await saveCache('fixture', 'loved', [
      {'title': '=Formula', 'artist': 'Band, "A"', 'album': 'Record'},
    ]);
    await saveCache('band', 'artist.top.v1', {
      'toptracks': {
        'track': [
          {
            'name': 'Popular',
            'playcount': '42',
            'artist': {'name': 'Band'},
          },
        ],
      },
    });
    await saveCache('broken', 'tag.top.v1', 'not a ranking');
    await saveCache('fixture', 'insights.listenbrainz.v1:30', {});
    await ArtistSimilarity(store, () async => api(pro: false)).lookup('x');
    await store.database.insert('artist_similarity_cache', {
      'artist': 'band',
      'names': '["Guest"]',
      'updated_at': '2026-11-30T12:00:00.000Z',
    });
    final data = await lastfmSavedData(store);
    expect(data.rows, 3);
    expect(data.csv, contains('"\'=Formula"'));
    expect(data.csv, contains('"Band, ""A"""'));
    expect(data.csv, contains('"Popular"'));
    expect(data.csv, contains('"42"'));
    expect(data.csv, contains('"Guest"'));
    expect(data.csv, isNot(contains('listenbrainz')));
    expect(data.csv, isNot(contains('secret')));
    expect(data.csv, isNot(contains('session')));
  });

  test('the Pro choice defaults to off and stays out of backups', () async {
    final providers = ProviderConnections(
      await SharedPreferences.getInstance(),
      store,
      vault: MemoryVault(),
      client: client,
    );
    addTearDown(providers.dispose);
    expect((await providers.lastfm()).proEnabled, isFalse);
    await providers.setLastfmPro(true);
    expect((await providers.lastfm()).proEnabled, isTrue);
    await providers.setLastfmPro(false);
    expect((await providers.lastfm()).proEnabled, isFalse);
    expect(AppData.preferenceAllowed('lastfm.pro'), isFalse);
    expect(AppData.preferenceAllowed('lastfm.free_notice_seen'), isFalse);
  });
}

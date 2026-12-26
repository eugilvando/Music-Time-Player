import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/infrastructure/brainz.dart';
import 'package:music_time/infrastructure/lastfm.dart';
import 'package:music_time/library/artist_similarity.dart';
import 'package:music_time/library/catalog.dart';
import 'package:music_time/library/community_data.dart';
import 'package:music_time/library/insight_artist_templates.dart';
import 'package:music_time/library/listenbrainz_catalog.dart';
import 'package:music_time/library/listenbrainz_favorites.dart';
import 'package:music_time/library/musicbrainz_metadata.dart';
import 'package:music_time/library/personal_mix.dart';
import 'package:music_time/persistence/library_store.dart';

const seed = '11111111-1111-1111-1111-111111111111';
const other = '22222222-2222-2222-2222-222222222222';

http.Response json(Object? body, [int status = 200]) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late LibraryStore store;
  late List<http.Request> requests;
  late http.Response Function(http.Request) answer;
  var enabled = true, online = true;
  var priority = DataSource.listenbrainz;

  const tracks = [
    Track(id: 'a', title: "Don't Stop", artist: 'Band', localPath: 'a.mp3'),
    Track(id: 'b', title: 'Second', artist: 'Band', localPath: 'b.mp3'),
    Track(id: 'c', title: 'Third', artist: 'Band', localPath: 'c.mp3'),
    Track(id: 'd', title: 'Far', artist: "Guns N' Roses", localPath: 'd.mp3'),
  ];

  setUp(() async {
    store = await LibraryStore.open(':memory:');
    await store.addTracks(tracks);
    requests = [];
    enabled = true;
    online = true;
    priority = DataSource.listenbrainz;
    answer = (r) => json({}, 500);
  });
  tearDown(() => store.close());

  BrainzTransport transport() => BrainzTransport(
    MockClient((r) async {
      requests.add(r);
      return answer(r);
    }),
    'api.listenbrainz.org',
    spacing: Duration.zero,
  );

  ListenBrainzCatalog catalog({Future<String?> Function(String)? artistId}) =>
      ListenBrainzCatalog(
        store,
        transport(),
        account: () => 'alice',
        token: () async => 'fake-token',
        artistId: artistId ?? (_) async => seed,
        isEnabled: () => enabled,
        online: () => online,
      );

  Map<String, Object> top(String title, int plays, [String id = seed]) => {
    'artist_mbids': [id],
    'recording_name': title,
    'total_listen_count': plays,
  };

  LastFmClient freeLastfm() => LastFmClient(
    MockClient((r) async => throw StateError('No Last.fm reads in free mode')),
    apiKey: 'fixture',
    apiSecret: '',
    proEnabled: false,
  );

  Future<void> savedLastfmTop(String artist, List<String> titles) async {
    await store.database.execute(
      'CREATE TABLE IF NOT EXISTS lastfm_profile_cache(user TEXT NOT NULL,kind TEXT NOT NULL,payload TEXT NOT NULL,updated_at TEXT NOT NULL,PRIMARY KEY(user,kind))',
    );
    await store.database.insert('lastfm_profile_cache', {
      'user': artistNameKey(artist),
      'kind': 'artist.top.v1',
      'payload': jsonEncode({
        'toptracks': {
          'track': [
            for (final title in titles)
              {
                'name': title,
                'artist': {'name': artist},
              },
          ],
        },
      }),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    });
  }

  InsightArtistTemplates templates(ListenBrainzCatalog source) =>
      InsightArtistTemplates(
        store,
        () async => freeLastfm(),
        community: CommunityData(
          priority: () => priority,
          artistTop: [source],
          related: [source],
          tags: [source],
        ),
      );

  test('typographic punctuation matches keyboard characters', () {
    expect(matchKey('Don’t  Stop'), matchKey("Don't Stop"));
    expect(matchKey('Esqueça‐me… Se'), matchKey('Esqueca-me... se'));
  });

  test('prioritised ranking orders first and the other only adds', () async {
    await savedLastfmTop('Band', ['Third', 'Second']);
    answer = (r) {
      expect(r.url.path, '/1/popularity/top-recordings-for-artist/$seed');
      expect(r.headers['Authorization'], 'Token fake-token');
      return json([
        top('Second', 90),
        top('Not mine', 80, other),
        top('Don’t Stop', 70),
        top('Don’t Stop', 60),
      ]);
    };
    final service = templates(catalog());
    final first = await service.rankedArtist('Band', tracks, 10);
    expect(first.tracks.map((t) => t.id), ['b', 'a', 'c']);
    expect(first.remoteMatches, 3);
    expect(first.source, 'ListenBrainz + Last.fm');
    priority = DataSource.lastfm;
    final second = await service.rankedArtist('Band', tracks, 10);
    expect(second.tracks.map((t) => t.id), ['c', 'b', 'a']);
    expect(second.source, 'Last.fm + ListenBrainz');
    // The second ranking came from the saved copy.
    expect(requests, hasLength(1));
  });

  test('a failing source leaves the others and local plays working', () async {
    await savedLastfmTop('Band', ['Third']);
    final service = templates(catalog());
    answer = (r) => json({'error': 'no'}, 401);
    final result = await service.rankedArtist('Band', tracks, 10);
    expect(result.tracks.first.id, 'c');
    expect(result.source, 'Last.fm');
    final local = await service.rankedArtist("Guns N' Roses", tracks, 10);
    expect(local.tracks.map((t) => t.id), ['d']);
    expect(local.remoteMatches, 0);
    expect(local.source, '');
  });

  test('a disabled source is never queried', () async {
    enabled = false;
    final source = catalog();
    final result = await templates(source).rankedArtist('Band', tracks, 10);
    expect(result.remoteMatches, 0);
    expect(await source.relatedArtists('Band'), isEmpty);
    expect(await source.tagged('rock', {'rock'}), isEmpty);
    expect(await source.userTopTracks('month'), isEmpty);
    expect(await source.albumPopularity('Band', 'Album'), isNull);
    expect(requests, isEmpty);
  });

  test('saved answers serve offline and survive later failures', () async {
    answer = (r) => json([top('Second', 1)]);
    final source = catalog();
    expect((await source.artistTop('Band')).single.title, 'Second');
    online = false;
    expect((await source.artistTop('Band', refresh: true)), hasLength(1));
    expect(requests, hasLength(1));
    online = true;
    answer = (r) => json({}, 500);
    expect((await source.artistTop('Band', refresh: true)), hasLength(1));
    answer = (r) => json([]);
    expect((await source.artistTop('Band', refresh: true)), hasLength(1));
    expect(requests, hasLength(3));
  });

  test('an unknown artist is not sent to ListenBrainz', () async {
    final source = catalog(artistId: (_) async => null);
    expect(await source.artistTop('Band'), isEmpty);
    expect(requests, isEmpty);
  });

  test('artist identity retries a busy server and rejects homonyms', () async {
    var calls = 0;
    final busy = MusicBrainzMetadata(
      store,
      BrainzTransport(
        MockClient((r) async {
          calls++;
          if (calls < 3) return json({}, 503);
          return json({
            'artists': [
              {'id': seed, 'name': 'Guns N’ Roses', 'score': 100},
            ],
          });
        }),
        'musicbrainz.org',
        spacing: Duration.zero,
      ),
      () => false,
      idsEnabled: () => true,
      retryDelay: Duration.zero,
    );
    expect(await busy.artistMbid("Guns N' Roses"), seed);
    expect(await busy.artistMbid("Guns N' Roses"), seed);
    expect(calls, 3);
    var down = true;
    final metadata = MusicBrainzMetadata(
      store,
      BrainzTransport(
        MockClient((r) async {
          if (down) return json({}, 503);
          return json({
            'artists': [
              {'id': seed, 'name': 'Band', 'score': 100},
              {'id': other, 'name': 'Band', 'score': 100},
            ],
          });
        }),
        'musicbrainz.org',
        spacing: Duration.zero,
      ),
      () => true,
      retryDelay: Duration.zero,
    );
    await expectLater(
      metadata.artistMbid('Band'),
      throwsA(isA<BrainzFailure>()),
    );
    // The failure was not remembered; the homonyms are.
    down = false;
    expect(await metadata.artistMbid('Band'), isNull);
  });

  test('related artists exclude the seed and use library spelling', () async {
    answer = (r) {
      expect(r.url.queryParameters['mode'], 'easy');
      return json({
        seed: [
          {'similar_artist_name': 'Band'},
        ],
        other: [
          {'similar_artist_name': 'Guns N’ Roses'},
        ],
      });
    };
    final source = catalog();
    final similarity = ArtistSimilarity(
      store,
      () async => freeLastfm(),
      community: CommunityData(priority: () => priority, related: [source]),
    );
    final result = await similarity.lookup('Band');
    expect(result.names, ["guns n' roses"]);
    expect(result.issue, SimilarityIssue.none);
    final offline = await similarity.lookup('Band', offline: true);
    expect(offline.names, ["guns n' roses"]);
    expect(offline.issue, SimilarityIssue.offline);
    expect(requests, hasLength(1));
  });

  test('a mood reads names with a second query, of songs and artists', () async {
    answer = (r) {
      if (r.url.path == '/1/lb-radio/tags') {
        return json([
          {'recording_mbid': 'one', 'source': 'release-group'},
          {'recording_mbid': 'two', 'source': 'artist'},
          {'recording_mbid': 'gone', 'source': 'recording'},
        ]);
      }
      expect(r.url.queryParameters['recording_mbids'], 'one,two,gone');
      return json({
        'one': {
          'recording': {'name': 'Second'},
          'artist': {'name': 'Band'},
        },
        'two': {
          'recording': {'name': 'Any'},
          'artist': {'name': 'Singer'},
        },
      });
    };
    final source = catalog();
    final found = await source.tagged('calm', {'calm', 'chill'});
    expect(found, [
      (title: 'Second', artist: 'Band', ofArtist: false),
      (title: 'Any', artist: 'Singer', ofArtist: true),
    ]);
    expect(requests, hasLength(2));
    final asked = requests.first.url;
    expect(asked.queryParametersAll['tag'], ['calm', 'chill']);
    expect(asked.queryParameters['operator'], 'OR');
    // Kept for later, also without a connection.
    expect(await source.tagged('calm', {'calm'}, offline: true), found);
    expect(requests, hasLength(2));
  });

  test('album popularity matches the title or stays empty', () async {
    answer = (r) => json([
      {
        'release_group': {'name': 'The Album'},
        'total_listen_count': 12,
        'total_user_count': 3,
      },
      {'release_group': null},
    ]);
    final source = catalog();
    final found = await source.albumPopularity('Band', 'the album');
    expect(found?.plays, 12);
    expect(found?.listeners, 3);
    expect(await source.albumPopularity('Band', 'Another'), isNull);
    expect(requests, hasLength(1));
  });

  test('top mixes use one place at a time and fall back to local plays', () async {
    await store.recordHistory(
      'c',
      DateTime.now().subtract(const Duration(days: 1)),
      const Duration(minutes: 2),
    );
    await store.recordHistory(
      'b',
      DateTime.now().subtract(const Duration(days: 90)),
      const Duration(minutes: 2),
    );
    answer = (r) => http.Response('', 204);
    final source = catalog();
    Future<List<String>> mix(bool month, [List<LastFmTrack>? saved]) async => [
      for (final t in await personalTopMix(
        store: store,
        tracks: tracks,
        month: month,
        priority: DataSource.listenbrainz,
        sources: [
          if (saved != null)
            (source: DataSource.lastfm, load: () async => saved),
          (
            source: DataSource.listenbrainz,
            load: () => source.userTopTracks(month ? 'month' : 'all_time'),
          ),
        ],
      ))
        t.id,
    ];
    expect(await mix(true), ['c']);
    expect(await mix(false), ['c', 'b']);
    expect(await mix(false, [const LastFmTrack('Far', "Guns N' Roses", '', null)]), [
      'd',
    ]);
    answer = (r) => json({
      'payload': {
        'recordings': [
          {'track_name': 'Don’t Stop', 'artist_name': 'Band'},
        ],
      },
    });
    online = true;
    await store.database.delete('listenbrainz_cache');
    expect(await mix(false, [const LastFmTrack('Far', "Guns N' Roses", '', null)]), [
      'a',
    ]);
  });

  group('favorites', () {
    var account = 'alice', sync = true;
    ListenBrainzFavorites favorites() => ListenBrainzFavorites(
      store,
      transport(),
      account: () => account,
      token: () async => 'fake-token',
      enabled: () => sync,
      online: () => online,
      changed: () {},
    );
    http.Response service(http.Request r) {
      if (r.url.path == '/1/metadata/lookup/') {
        final title = r.url.queryParameters['recording_name']!;
        return json({
          'recording_mbid': 'id-$title',
          'recording_name': title == 'Third' ? 'Something else' : title,
          'artist_credit_name': 'Band',
        });
      }
      return json({'status': 'ok'});
    }

    setUp(() {
      account = 'alice';
      sync = true;
      answer = service;
    });

    test('are sent once and only when the recording is certain', () async {
      final queue = favorites();
      await queue.enqueue([tracks[1], tracks[2]]);
      await queue.enqueue([tracks[1]]);
      await queue.flush();
      final posts = requests.where((r) => r.method == 'POST').toList();
      expect(posts, hasLength(1));
      expect(jsonDecode(posts.single.body), {
        'recording_mbid': 'id-Second',
        'score': 1,
      });
      expect(await queue.counts(), {'sent': 1, 'unmatched': 1});
      await queue.enqueue([tracks[1]]);
      await queue.flush();
      expect(requests.where((r) => r.method == 'POST'), hasLength(1));
    });

    test('stay queued while disabled, offline or unauthorized', () async {
      final queue = favorites();
      sync = false;
      await queue.enqueue([tracks[1]]);
      sync = true;
      expect(await queue.counts(), isEmpty);
      await queue.enqueue([tracks[1]]);
      online = false;
      await queue.flush();
      expect(requests, isEmpty);
      online = true;
      answer = (r) => json({}, 401);
      await queue.flush();
      expect(await queue.counts(), {'auth_required': 1});
      answer = service;
      await queue.reconnected();
      account = 'bob';
      await queue.flush();
      expect(await queue.counts(), isEmpty);
      account = 'alice';
      await queue.flush();
      expect(await queue.counts(), {'sent': 1});
    });

    test('are read back page by page', () async {
      answer = (r) {
        final offset = int.parse(r.url.queryParameters['offset']!);
        expect(r.url.queryParameters['score'], '1');
        return json({
          'total_count': 2,
          'feedback': [
            {
              'track_metadata': {
                'track_name': 'Song $offset',
                'artist_name': 'Band',
              },
            },
          ],
        });
      };
      expect((await favorites().loved()).map((t) => t.title), [
        'Song 0',
        'Song 1',
      ]);
      expect(requests, hasLength(2));
    });
  });
}

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/infrastructure/lastfm.dart';
import 'package:music_time/library/alternative_insights.dart';
import 'package:music_time/library/discover.dart';
import 'package:music_time/library/listening_insights.dart';
import 'package:music_time/library/year_review.dart';
import 'package:music_time/library/year_reviews.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/persistence/scrobble_archive.dart';

const library = [
  Track(
    id: 'a',
    title: 'City Lights',
    artist: 'Northbound',
    album: 'Slow Motion',
    genre: 'Folk',
    localPath: 'a.mp3',
    duration: Duration(minutes: 4),
  ),
  Track(
    id: 'b',
    title: 'Paper Boats',
    artist: 'Lina Vale',
    album: 'Open Windows',
    genre: 'Pop, Folk',
    localPath: 'b.mp3',
    duration: Duration(minutes: 3),
  ),
  Track(
    id: 'c',
    title: 'Winter Road',
    artist: 'Os Vizinhos',
    album: 'Golden Hour',
    localPath: 'c.mp3',
    duration: Duration(minutes: 5),
  ),
];

YearPlay play(String id, DateTime at, {int minutes = 3}) {
  final track = library.firstWhere((t) => t.id == id);
  return (
    title: track.title,
    artist: track.artist,
    album: track.album,
    at: at,
    listened: Duration(minutes: minutes),
    id: id,
  );
}

YearReview? review(
  List<YearPlay> plays, {
  Set<String> known = const {},
  DateTime? now,
}) => reviewYear((
  year: 2026,
  now: now ?? DateTime(2026, 12, 23, 12),
  plays: plays,
  known: known,
  sinceEver: true,
  library: library,
));

void main() {
  test('a year counts hours, months, days and rankings', () {
    final found = review([
      // The year before: only the same days count for the comparison.
      play('a', DateTime(2025, 3, 1), minutes: 300),
      play('a', DateTime(2025, 12, 30), minutes: 999),
      for (var day = 1; day <= 5; day++)
        play('a', DateTime(2026, 3, day, 10), minutes: 60),
      play('b', DateTime(2026, 3, 5, 12), minutes: 60),
      play('b', DateTime(2026, 7, 1), minutes: 90),
      play('b', DateTime(2026, 7, 2), minutes: 90),
    ])!;
    expect(found.plays, 8);
    expect(found.hours, 9);
    expect(found.enough, isFalse);
    expect(found.growth, closeTo(.8, .001));
    expect(found.months[2], const Duration(hours: 6));
    expect(found.months[6], const Duration(hours: 3));
    expect(found.months[0], Duration.zero);
    expect(found.tracks.map((row) => row.id), ['a', 'b']);
    expect(found.artists.first.title, 'Northbound');
    expect(found.albums.first.title, 'Slow Motion');
    expect(found.bestDay, DateTime(2026, 3, 5));
    expect(found.bestDayListened, const Duration(hours: 2));
    expect(found.streak, 5);
    expect(found.streakFrom, DateTime(2026, 3, 1));
    expect(found.streakUntil, DateTime(2026, 3, 5));
    expect(found.genre, 'Folk');
    expect(found.genreShare, 1);
    expect(found.monthTracks[2]!.id, 'a');
    expect(found.monthTracks[6]!.id, 'b');
    expect(found.monthTracks[0], isNull);
    expect(found.differentArtists, 2);
  });

  test('an artist is new only when there is something from before', () {
    final alone = review([play('b', DateTime(2026, 2, 1))])!;
    expect(alone.newTo, NewTo.nothing);
    expect(alone.discoveries, isEmpty);
    final since = review(
      [
        play('a', DateTime(2025, 2, 1)),
        play('a', DateTime(2026, 2, 1)),
        play('b', DateTime(2026, 2, 1)),
        play('c', DateTime(2026, 2, 1)),
      ],
      known: {'OS VIZINHOS'},
    )!;
    expect(since.newTo, NewTo.ever);
    expect(since.discoveries.map((row) => row.artist), ['Lina Vale']);
    expect(yearPlaylist(since, 'discoveries', 25), ['b']);
    expect(yearPlaylist(since, 'top', 2), hasLength(2));
    expect(yearPlaylist(since, 'months', 25), hasLength(1));
  });

  test('without a length the one of the library counts', () {
    final found = review([
      (
        title: 'city lights',
        artist: 'northbound',
        album: '',
        at: DateTime(2026, 5, 1),
        listened: Duration.zero,
        id: '',
      ),
    ])!;
    expect(found.estimated, isTrue);
    expect(found.listened, const Duration(minutes: 4));
    expect(found.tracks.single.id, 'a');
    expect(review(const []), isNull);
  });

  group('sources', () {
    late LibraryStore store;
    setUp(() async {
      store = await LibraryStore.open(':memory:');
      await store.addTracks(library);
    });
    tearDown(() => store.close());

    test('local plays come from the history, without a limit', () async {
      final batch = store.database.batch();
      for (var i = 0; i < 6000; i++) {
        batch.insert('history', {
          'track_id': i.isEven ? 'a' : 'b',
          'started_at': DateTime(
            2026,
            1,
            1,
            0,
            i * 5,
          ).toUtc().toIso8601String(),
          'listened_ms': 60000,
        });
      }
      batch.insert('history', {
        'track_id': 'b',
        'started_at': DateTime(2024, 6).toUtc().toIso8601String(),
        'listened_ms': 60000,
      });
      await batch.commit(noResult: true);
      final years = YearReviews(
        AlternativeInsights(store, () => throw StateError('offline'),
            source: 'local'),
        now: () => DateTime(2026, 12, 23),
      );
      expect(await years.years(''), [2026, 2024]);
      expect(await years.complete('', 2026), isTrue);
      final found = (await years.read('', 2026, library))!;
      expect(found.plays, 6000);
      expect(found.hours, 100);
      expect(found.discoveries.map((row) => row.id), ['a']);
      expect(await years.read('', 2023, library), isNull);
    });

    test('a play sent to both services counts once', () async {
      final archive = ScrobbleArchive(store.database);
      final at = DateTime.utc(2026, 5, 1);
      final seconds = at.millisecondsSinceEpoch ~/ 1000;
      for (final (source, late) in [('listenbrainz', 0), ('lastfm', 20)]) {
        await archive.save(source, 'gil', (
          from: seconds - 100,
          until: seconds + 9000,
        ), [
          Scrobble(
            'City Lights',
            'Northbound',
            '',
            at.add(Duration(seconds: late)),
          ),
          if (source == 'lastfm')
            Scrobble(
              'City Lights',
              'Northbound',
              '',
              at.add(const Duration(hours: 1)),
            ),
        ]);
      }
      final (_, online) = await readPlays(store);
      expect(online.fold(0, (sum, row) => sum + row.count), 2);
    });

    test('Last.fm plays are read once and kept', () async {
      final asked = <Uri>[];
      final client = LastFmClient(
        MockClient((request) async {
          asked.add(request.url);
          final page = int.parse(request.url.queryParameters['page']!);
          return http.Response(
            jsonEncode({
              'recenttracks': {
                '@attr': {'page': '$page', 'totalPages': '2'},
                'track': [
                  {
                    'name': page == 1 ? 'Paper Boats' : 'City Lights',
                    'artist': {'#text': page == 1 ? 'Lina Vale' : 'Northbound'},
                    'album': {'#text': ''},
                    'date': {
                      'uts':
                          '${DateTime(page == 1 ? 2025 : 2024, 5).millisecondsSinceEpoch ~/ 1000}',
                    },
                  },
                ],
              },
            }),
            200,
          );
        }),
        apiKey: 'key',
        apiSecret: '',
      );
      final years = YearReviews(
        ListeningInsightsRepository(store, () async => client),
        now: () => DateTime(2026, 12, 23),
      );
      expect(await years.complete('gil', 2025), isFalse);
      final steps = <int>[];
      await years.update('gil', 2025, ListeningRequest(), onProgress: steps.add);
      expect(asked, hasLength(2));
      expect(steps, [50, 100]);
      expect(await years.complete('gil', 2025), isTrue);
      await years.update('gil', 2025, ListeningRequest());
      expect(asked, hasLength(2));
      final found = (await years.read('gil', 2025, library))!;
      expect(found.tracks.single.id, 'b');
      expect(found.newTo, NewTo.yearBefore);
      expect(await years.years('gil'), [2026, 2025, 2024]);
    });
  });
}

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/infrastructure/brainz.dart';
import 'package:music_time/infrastructure/lastfm.dart';
import 'package:music_time/library/alternative_insights.dart';
import 'package:music_time/library/listening_insights.dart';
import 'package:music_time/library/scrobble_match.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/persistence/remembered_reads.dart';
import 'package:music_time/persistence/scrobble_archive.dart';

Track track(
  String id,
  String title,
  String artist, {
  String album = '',
  int seconds = 0,
  int? year,
}) => Track(
  id: id,
  title: title,
  artist: artist,
  album: album,
  year: year,
  duration: Duration(seconds: seconds),
);

Scrobble play(
  String title,
  String artist, {
  String album = '',
  int seconds = 0,
  String mappedTitle = '',
  String mappedArtist = '',
}) => Scrobble(
  title,
  artist,
  album,
  DateTime.utc(2026, 11, 2),
  duration: Duration(seconds: seconds),
  mappedTitle: mappedTitle,
  mappedArtist: mappedArtist,
);

void main() {
  group('matching with the library', () {
    final matcher = LibraryMatcher([
      track('1', 'Só É Gente Quem se Diz', 'Siba', album: 'Coruja Muda'),
      track('2', 'Daydreaming', 'Radiohead', album: 'A Moon Shaped Pool'),
      track('3', 'Velha Infância', 'Tribalistas; Marisa Monte'),
      track('4', 'Come Together', 'The Beatles', album: 'Abbey Road', seconds: 259),
      track('5', 'Creep', 'Radiohead', album: 'Pablo Honey', seconds: 238),
      track('6', 'Creep (Acoustic)', 'Radiohead', album: 'My Iron Lung', seconds: 259),
      track('7', 'Thunderstruck', 'AC/DC'),
      track('8', 'Hits', 'Banda', album: 'Um', seconds: 200, year: 2001),
      track('9', 'Hits', 'Banda', album: 'Dois', seconds: 201, year: 1999),
      track('10', "Love Story (Taylor's Version)", 'Taylor Swift'),
      track('11', 'Part 2', 'Banda'),
      track('12', 'Lanterna dos Afogados (feat. Gal Costa)', 'Os Paralamas do Sucesso'),
    ]);
    List<String> find(Scrobble value) =>
        matcher.find(value).map((t) => t.id).toList();

    test('edition notes, guests and punctuation do not matter', () {
      expect(find(play('Come Together - Remastered 2009', 'The Beatles')), ['4']);
      expect(find(play('Come Together (2019 Mix)', 'Beatles')), isEmpty);
      expect(find(play('Come Together (Remastered)', 'Beatles')), ['4']);
      expect(find(play('So e gente quem se diz', 'SIBA')), ['1']);
      expect(find(play('Lanterna dos Afogados', 'Os Paralamas do Sucesso')), ['12']);
      expect(find(play('Thunderstruck', 'ACDC')), ['7']);
    });
    test('artists listed in another way', () {
      expect(find(play('Velha Infância', 'Tribalistas')), ['3']);
      expect(
        find(play('Velha Infância', 'Marisa Monte, Arnaldo Antunes & Carlinhos Brown')),
        ['3'],
      );
      expect(find(play('Siba - Só É Gente Quem se Diz', 'Siba')), ['1']);
    });
    test('another recording needs the album or the duration', () {
      expect(find(play('Creep', 'Radiohead')), ['5']);
      expect(find(play('Creep - Acoustic', 'Radiohead')), ['6']);
      expect(find(play('Creep (Live)', 'Radiohead')), isEmpty);
      expect(
        find(play('Creep (Live)', 'Radiohead', album: 'Pablo Honey')),
        ['5'],
      );
      expect(find(play('Love Story', 'Taylor Swift')), isEmpty);
      expect(find(play('Part 3', 'Banda')), isEmpty);
    });
    test('copies of one recording resolve to the oldest album', () {
      expect(find(play('Hits', 'Banda')), ['9']);
      expect(find(play('Hits', 'Banda', album: 'Um')), ['8']);
    });
    test('names recognized by the service are a second chance', () {
      expect(
        find(
          play(
            'Daydream (rádio)',
            'RH',
            mappedTitle: 'Daydreaming',
            mappedArtist: 'Radiohead',
          ),
        ),
        ['2'],
      );
      expect(find(play('Outra', 'Ninguém')), isEmpty);
    });
    test('variations of a title count as one song', () {
      final named = playsWithLibraryNames((
        [
          play('Come Together', 'The Beatles'),
          play('Come Together - Remastered 2009', 'Beatles', album: '1'),
          play('Fora da biblioteca', 'Outro'),
        ],
        matcher.tracks,
      ));
      expect(named.map((e) => '${e.artist}|${e.title}').toSet(), {
        'The Beatles|Come Together',
        'Outro|Fora da biblioteca',
      });
    });
  });

  test('ListenBrainz reads everything alone, once, and then only what is new', () async {
    final store = await LibraryStore.open(':memory:');
    addTearDown(store.close);
    final until = DateTime.utc(2026, 11, 8), from = DateTime.utc(2026, 11, 1);
    final end = until.millisecondsSinceEpoch ~/ 1000;
    // One listen every 200 seconds for 20 days: more than 8,000.
    final listens = [
      for (var at = end - 200; at > end - 20 * 86400; at -= 200) at,
    ];
    final requests = <int>[];
    var failures = 0, breakAfter = -1;
    final client = MockClient((request) async {
      final cursor = int.parse(request.url.queryParameters['max_ts']!);
      final count = int.parse(request.url.queryParameters['count']!);
      if (requests.length == breakAfter) {
        failures++;
        if (failures <= 2) return http.Response('busy', 503);
        breakAfter = -1;
      }
      requests.add(cursor);
      final page = listens.where((at) => at < cursor).take(count);
      return http.Response(
        jsonEncode({
          'payload': {
            'listens': [
              for (final at in page)
                {
                  'listened_at': at,
                  'track_metadata': {
                    'artist_name': 'Artista',
                    'track_name': 'Faixa (Remastered)',
                    'release_name': 'Disco',
                    'additional_info': {'duration_ms': 200000},
                  },
                },
            ],
          },
        }),
        200,
      );
    });
    AlternativeInsights repository() => AlternativeInsights(
      store,
      () async => LastFmClient(client, apiKey: '', apiSecret: ''),
      source: 'listenbrainz',
      transport: BrainzTransport(
        client,
        'api.listenbrainz.org',
        spacing: Duration.zero,
      ),
      allowed: () => true,
      catalog: () => [track('a', 'Faixa', 'Artista', album: 'Disco')],
      retryDelays: const [Duration.zero, Duration.zero, Duration.zero],
    );
    Future<ListeningReport> load(
      DateTime until, {
      ListeningRequest? request,
      void Function(int, int)? onProgress,
    }) => repository().load(
      user: 'Alice',
      period: '7',
      from: from,
      until: until,
      request: request ?? ListeningRequest(),
      onProgress: onProgress,
    );

    // Leaving the page in the middle keeps what was read.
    final leaving = ListeningRequest();
    await expectLater(
      load(until, request: leaving, onProgress: (_, _) => leaving.cancelled = true),
      throwsA(isA<ListeningCancelled>()),
    );
    expect(requests, hasLength(1));

    breakAfter = 3;
    final progress = <int>[];
    final report = await load(until, onProgress: (done, _) => progress.add(done));
    expect(report.complete, isTrue);
    expect(report.scrobbles, listens.where((at) => at >= end - 7 * 86400).length);
    expect(report.previousScrobbles, greaterThan(3000));
    expect(report.tracks.single.title, 'Faixa');
    expect(progress.last, 100);
    // 14 days, 432 a day, 1,000 per request; the first page was not repeated.
    expect(requests.toSet(), hasLength(requests.length));
    expect(requests.length, inInclusiveRange(7, 8));
    expect(failures, greaterThan(2));

    // Everything is older than two weeks from now: nothing to ask again.
    final before = requests.length;
    expect((await load(until)).scrobbles, report.scrobbles);
    expect(requests, hasLength(before));
    // A later update only asks for the new hours at each end of the period.
    listens.insert(0, end + 3600);
    final later = await load(until.add(const Duration(hours: 2)));
    expect(requests, hasLength(before + 2));
    expect(later.scrobbles, report.scrobbles + 1);
    expect(await store.database.query('scrobble_ranges'), hasLength(1));
  });

  test('recent days are read again, because plays can arrive late', () async {
    final store = await LibraryStore.open(':memory:');
    addTearDown(store.close);
    final now = DateTime.utc(2026, 12, 21);
    final archive = ScrobbleArchive(store.database, now: () => now);
    final end = now.millisecondsSinceEpoch ~/ 1000, start = end - 60 * 86400;
    await archive.save('listenbrainz', 'Alice', (from: start, until: end), [
      Scrobble('A', 'B', '', now.subtract(const Duration(days: 40))),
      Scrobble('C', 'B', '', now.subtract(const Duration(days: 1))),
    ]);
    expect(await archive.gaps('listenbrainz', 'alice', start, end), [
      (from: end - 14 * 86400, until: end),
    ]);
    expect(await archive.plays('listenbrainz', 'ALICE', start, end), hasLength(2));
    expect(
      await archive.gaps('listenbrainz', 'alice', start - 100, start + 50),
      [(from: start - 100, until: start)],
    );
    await archive.clear('listenbrainz');
    expect(await archive.plays('listenbrainz', 'alice', start, end), isEmpty);
  });

  test('catalog version only changes with the library', () async {
    final store = await LibraryStore.open(':memory:');
    addTearDown(store.close);
    final song = track('a', 'Faixa', 'Artista');
    final values = [
      Track(id: 'a', title: song.title, artist: song.artist, localPath: 'C:/a.mp3'),
    ];
    await store.addTracks(values);
    final first = await store.catalogVersion();
    expect(first, greaterThan(0));
    await store.addTracks(values);
    await store.setFavorite('a', true);
    await store.recordHistory('a', DateTime.utc(2026), const Duration(minutes: 3));
    expect(await store.catalogVersion(), first);
    await store.setLibraryHidden(['a'], true);
    expect(await store.catalogVersion(), greaterThan(first));
    // The history does not carry the pictures.
    expect((await store.history()).single.containsKey('cover'), isFalse);
  });

  test('remembered reads answer from memory while the version is the same', () async {
    final reads = RememberedReads(limit: 2);
    var loads = 0;
    Future<List<int>> load() async => [++loads];
    expect(reads.peek<List<int>>('a'), isNull);
    expect(await reads.read('a', load, version: 1), [1]);
    expect(await reads.read('a', load, version: 1), [1]);
    expect(await reads.read('a', load, version: 2), [2]);
    expect(await reads.read('a', load), [3]);
    expect(reads.peek<List<int>>('a'), [3]);
    reads
      ..put('b', [0])
      ..put('c', [0]);
    expect(reads.has('a'), isFalse);
  });
}

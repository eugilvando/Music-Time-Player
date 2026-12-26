import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:music_time/infrastructure/lastfm.dart';
import 'package:music_time/library/insight_artist_templates.dart';
import 'package:music_time/persistence/library_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('a mood asks Last.fm for its words and keeps them offline', () async {
    final store = await LibraryStore.open(':memory:');
    addTearDown(store.close);
    final asked = <String>[];
    final api = LastFmClient(
      MockClient((r) async {
        expect(r.url.queryParameters['method'], 'tag.getTopTracks');
        final tag = r.url.queryParameters['tag']!;
        asked.add(tag);
        if (tag == 'relaxing') return http.Response('no', 500);
        return http.Response(
          jsonEncode({
            'tracks': {
              'track': [
                {
                  'name': 'Song $tag',
                  'artist': {'name': 'Band'},
                },
              ],
            },
          }),
          200,
        );
      }),
      apiKey: 'test',
      apiSecret: 'test',
    );
    final service = InsightArtistTemplates(store, () async => api);
    expect(await service.moodTags('calm', offline: true), isEmpty);
    expect(asked, isEmpty);
    // One word that fails does not take the others away.
    final found = await service.moodTags('calm', offline: false);
    expect(found.map((t) => t.title), ['Song calm', 'Song chill']);
    expect(found.every((t) => t.artist == 'Band' && !t.ofArtist), isTrue);
    // A mood of before asks for the one that received it.
    expect(await service.moodTags('sleep', offline: true), found);
    expect(await service.artistGenres(), isEmpty);
  });
}

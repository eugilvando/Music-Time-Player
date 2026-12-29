import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/library/artist_selection.dart';
import 'package:music_time/library/library_desk.dart';
import 'package:music_time/library/library_totals.dart';
import 'package:music_time/library/ranked_radio.dart';

List<Track> songs(int count) => [
  for (var i = 0; i < count; i++)
    Track(
      id: 't$i',
      title: 'Song $i',
      artist: 'Artist ${i % 9}',
      album: i % 5 == 0 ? '' : 'Album ${i % 20}',
      genres: ['Genre ${i % 4}'],
      year: 1990 + i % 3,
      duration: const Duration(seconds: 90),
    ),
];

void main() {
  tearDown(LibraryDesk.shared.close);

  test('counts the library once for each list', () async {
    final tracks = songs(1300);
    await LibraryTotals.prepare(tracks);
    final sums = LibraryTotals.of(tracks);
    expect(sums, sumLibrary(tracks));
    expect(identical(sums, LibraryTotals.of(tracks)), isTrue);
    expect((sums.artists, sums.genres, sums.years), (9, 4, 3));
    expect(sums.time, const Duration(seconds: 90 * 1300));
    // One more song in the same list.
    tracks.add(const Track(id: 'x', title: 'X', artist: 'New', album: 'New'));
    expect(LibraryTotals.of(tracks).artists, 10);
  });

  test('a mix comes the same from the worker', () async {
    final tracks = songs(1300);
    final ArtistPreviewWork work = (
      tracks: tracks,
      artist: 'Artist 3',
      count: 500,
      radio: false,
      local: false,
      similar: const ['Artist 4'],
    );
    final here = prepareArtistPreview(work);
    final there = await previewAway(work, const []);
    // There is room for all the songs of the two: only their order is drawn.
    expect(here.tracks, hasLength(289));
    expect(there.tracks.map((t) => t.id).toSet(), {
      for (final track in tracks)
        if (track.artist == 'Artist 3' || track.artist == 'Artist 4') track.id,
    });
    expect(there.similar, here.similar);
  });
}

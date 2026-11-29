import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/library/library_health.dart';

void main() {
  const a = Track(
    id: 'a',
    title: 'Canção',
    artist: 'Banda',
    album: 'Disco',
    duration: Duration(seconds: 200),
    coverAvailable: true,
    localPath: 'a.mp3',
  );
  const copy = Track(
    id: 'b',
    title: 'cancao ',
    artist: 'BANDA',
    duration: Duration(seconds: 202),
    localPath: 'b.mp3',
  );
  const live = Track(
    id: 'c',
    title: 'Canção',
    artist: 'Banda',
    album: 'Ao vivo',
    duration: Duration(seconds: 320),
    coverAvailable: true,
    localPath: 'c.mp3',
  );
  const hidden = Track(id: 'd', title: 'x', artist: '', libraryHidden: true);

  test('health lists missing information and likely copies only', () {
    final health = libraryHealth([a, copy, live, hidden]);
    expect(health.total, 3);
    expect(health.untagged.map((t) => t.id), ['b']);
    expect(health.noArtwork.map((t) => t.id), ['b']);
    expect(health.duplicates.single.map((t) => t.id), ['a', 'b']);
  });

  test('catalog export quotes text and neutralizes formulas', () {
    final csv = libraryCsv((
      [
        const Track(
          id: 'f',
          title: '=1+1',
          artist: 'The "Band", Inc.',
          localPath: 'f.mp3',
        ),
      ],
      true,
    ));
    expect(csv.startsWith('﻿"Title","Artist"'), isTrue);
    expect(csv, contains('"\'=1+1","The ""Band"", Inc."'));
  });
}

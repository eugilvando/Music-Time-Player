import 'package:music_time/domain/track.dart';
import 'package:music_time/persistence/library_store.dart';

/// More albums, decades and genres than the sample library, some of them
/// heard, so the pages about the collection have what to show.
Future<void> widenLibrary(LibraryStore store) async {
  final sample = await store.loadTracks();
  final covers = [
    for (final track in sample)
      if (track.trackNumber == 1) track,
  ];
  const names = [
    'Paper Boats', 'Low Tide', 'Neon Streets', 'Old Letters', 'Glass Houses',
    'Second Sun', 'Winter Road', 'Red Balloon', 'City Lights', 'Wild Honey',
    'Slow River', 'Night Shift', 'The Long Way Home', 'Silver Rain',
    'Echo Park', 'Marble', 'Small Hours', 'Tall Grass', 'Blue Paint', 'Harbor',
    'Fireworks', 'Letters Home', 'Moonwalkers', 'Daylight Saving', //
  ];
  const artists = [
    'Northbound', 'Lina Vale', 'Glass Harbor', 'Paper Satellites',
    'Os Vizinhos', 'Marina Prado', 'Sol & Mar', 'The Early Birds', //
  ];
  const genres = ['Rock', 'MPB', 'Electronic', 'Hip-Hop', 'Alternative'];
  final added = <Track>[];
  for (final (i, name) in names.indexed) {
    final base = covers[(i * 5 + 3) % covers.length];
    final artist = i < 6 ? 'Lina Vale' : artists[i % artists.length];
    for (var song = 0; song < 8 + i % 4; song++) {
      added.add(
        Track(
          id: 'wide:$i:$song',
          title: '$name, part ${song + 1}',
          artist: artist,
          albumArtist: artist,
          album: name,
          albumId: 'wide:$i',
          year: 1968 + (i * 7) % 52,
          genre: genres[(i * 3 + i ~/ 5) % genres.length],
          trackNumber: song + 1,
          discNumber: 1,
          localPath: base.localPath,
          sourcePath: base.sourcePath,
          format: 'FLAC',
          cover: base.cover,
          duration: Duration(minutes: 3, seconds: song * 7),
          addedAt: DateTime(2024, 1 + i % 12, 3),
        ),
      );
    }
  }
  await store.addTracks(added);
  for (final track in added) {
    final album = int.parse(track.id.split(':')[1]);
    if (album % 3 != 0 && album % 7 != 1) continue;
    // Loved in 2023 and never again, or heard a few weeks ago.
    final old = album % 6 == 3;
    for (var play = 0; play < (old ? 4 : 1); play++) {
      await store.recordHistory(
        track.id,
        old
            ? DateTime(2023, 3 + play, 1 + track.trackNumber!)
            : DateTime.now().subtract(Duration(days: 20 + track.trackNumber!)),
        const Duration(minutes: 3),
      );
    }
  }
}

import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/library/catalog.dart';
import 'package:music_time/library/library_desk.dart';
import 'package:music_time/library/local_metadata.dart';

String _name(CatalogIndex index, String name) => name;

void main() {
  CatalogIndex of(List<Track> tracks) => CatalogIndex(
    tracks: tracks,
    favorites: const {},
    offline: const {},
    stats: const {},
    sources: const {},
  );

  test('the page that is open passes in front of what is prepared', () async {
    final desk = LibraryDesk();
    addTearDown(desk.close);
    final index = of(const [
      Track(id: '1', localPath: '1.mp3', title: 'A', artist: 'B', album: 'C'),
    ]);
    final done = <String>[];
    Future<void> ask(String name, {bool ahead = false}) => desk
        .ask(index, _name, name, ahead: ahead, name: name)
        .then(done.add);
    final all = [
      ask('running'),
      ask('asked'),
      ask('list', ahead: true),
      ask('favorites', ahead: true),
    ];
    desk.hurry('favorites');
    desk.hurry('nothing');
    // It already runs.
    desk.hurry('running');
    await Future.wait(all);
    expect(done, ['running', 'favorites', 'asked', 'list']);
  });

  test('favorite albums are the same with the quick question before', () {
    Track of(
      String id,
      String album, {
      String albumId = '',
      String edition = '',
      String folder = 'x',
    }) => Track(
      id: id,
      localPath: '/music/$folder/$id.mp3',
      title: 'Song $id',
      artist: 'Artist',
      album: album,
      albumId: albumId,
      edition: edition,
    );
    final tracks = [
      of('1', 'Blue'),
      of('2', ' BLUE '),
      of('3', 'Live | At home'),
      of('4', ''),
      of('5', 'Red', albumId: '77', edition: 'Deluxe'),
      of('6', 'Green', albumId: '78'),
      of('7', 'Other'),
      of('8', 'Two discs', folder: 'CD 1'),
    ];
    for (final chosen in [
      <Track>[],
      tracks.take(1),
      tracks.skip(2).take(1),
      tracks.skip(3).take(1),
      tracks.skip(4).take(2),
      tracks.skip(7),
      tracks,
    ]) {
      for (final key in [
        (Track t) => 'album:${albumKey(t)}',
        (Track t) => 'album:${albumKey(t, combineDiscs: false)}',
        (Track t) => 'album:${legacyAlbumKey(t)}',
      ]) {
        final favorites = {for (final t in chosen) key(t), 'artist:artist'};
        expect(canonicalAlbumFavorites(tracks, favorites), {
          for (final t in tracks)
            if (albumFavoriteAliases(t).any(favorites.contains))
              'album:${albumKey(t)}',
        });
      }
    }
  });
}

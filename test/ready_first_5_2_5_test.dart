import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/library/catalog.dart';
import 'package:music_time/library/favorite_catalog.dart';
import 'package:music_time/library/library_desk.dart';
import 'package:music_time/library/local_metadata.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/persistence/ready_lists.dart';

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

  test('favorites are kept until the library or a heart changes', () async {
    final store = await LibraryStore.open(':memory:');
    addTearDown(store.close);
    await store.addTracks([
      for (var i = 0; i < 60; i++)
        Track(
          id: 's$i',
          localPath: '/m/$i.mp3',
          title: 'Song $i',
          artist: 'Artist ${i % 6}; Guest ${i % 4}',
          album: 'Album ${i % 12}',
        ),
    ]);
    final lists = ReadyLists(store);
    Future<CatalogIndex> read(Set<String> hearts) async => CatalogIndex(
      tracks: await store.loadTracks(includeCovers: false),
      favorites: const {'s1', 's2'},
      offline: const {},
      stats: const {},
      sources: const {},
      collectionFavorites: hearts,
    );
    final job = (
      filters: CatalogFilters(),
      text: '',
      sort: 'title',
      descending: false,
    );
    var index = await read({'artist:Guest 2'});
    index = await read({
      'artist:Guest 2',
      'album:${albumKey(index.tracks[7])}',
    });
    final stamp = (await lists.stamp(
      index.tracks,
      favoriteMarks(index, job)!,
    ))!;
    final places = favoritePlaces(index, job);
    await lists.save('favorites', stamp, favoritesKept(places));
    // Another opening.
    final next = await read(index.collectionFavorites);
    final same = await lists.stamp(next.tracks, favoriteMarks(next, job)!);
    expect(same, stamp);
    final kept = favoritesAt(
      next,
      favoritesFrom((await lists.read('favorites', same!))!),
    );
    final made = favoriteCatalog(next, job);
    expect(made.tracks, isNotEmpty);
    expect(made.artists.single.name, 'Guest 2');
    expect(kept.tracks.map((t) => t.id), made.tracks.map((t) => t.id));
    for (final (a, b) in [
      (kept.artists, made.artists),
      (kept.albums, made.albums),
    ]) {
      expect(a.map((g) => (g.id, g.name)), b.map((g) => (g.id, g.name)));
      expect(
        [for (final g in a) ...g.tracks.map((t) => t.id)],
        [for (final g in b) ...g.tracks.map((t) => t.id)],
      );
    }
    // A heart that came from a service.
    final loved = await read({...index.collectionFavorites, 'artist:Artist 3'});
    expect(
      await lists.read(
        'favorites',
        (await lists.stamp(loved.tracks, favoriteMarks(loved, job)!))!,
      ),
      isNull,
    );
    // The library changed, and these songs are the ones of before.
    await store.addTracks(const [
      Track(id: 'new', localPath: '/m/n.mp3', title: 'N', artist: 'Artist 1'),
    ]);
    expect(await lists.stamp(next.tracks), isNull);
    final after = await read(index.collectionFavorites);
    final other = await lists.stamp(after.tracks, favoriteMarks(after, job)!);
    expect(other, isNot(stamp));
    // By what was heard, it is worked out each time.
    expect(
      favoriteMarks(after, (
        filters: CatalogFilters(),
        text: '',
        sort: 'plays',
        descending: true,
      )),
      isNull,
    );
  });
}

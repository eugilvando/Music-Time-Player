import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/library/artist_book.dart';
import 'package:music_time/library/catalog.dart';
import 'package:music_time/library/favorite_catalog.dart';
import 'package:music_time/library/library_desk.dart';
import 'package:music_time/library/local_metadata.dart' show albumKey;
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/persistence/picture_memory.dart';

void main() {
  test('the favorites from another isolate are the same', () async {
    final tracks = [
      for (var i = 0; i < 1200; i++)
        Track(
          id: '$i',
          localPath: '$i.mp3',
          title: 'Song ${i % 97}',
          artist: 'Artist ${i % 40}',
          album: 'Album ${i ~/ 10}',
        ),
    ];
    final index = CatalogIndex(
      tracks: tracks,
      favorites: const {'3', '900', '17'},
      offline: const {},
      stats: const {},
      sources: const {},
      collectionFavorites: {
        'artist:ARTIST 7',
        'album:${albumKey(tracks[555])}',
      },
    );
    final job = (
      filters: CatalogFilters(),
      text: '',
      sort: 'title',
      descending: true,
    );
    final here = favoriteCatalog(index, job);
    expect(here.tracks.map((t) => t.id).toSet(), {'3', '900', '17'});
    expect(here.artists.single.tracks, hasLength(30));
    expect(here.albums, hasLength(1));
    final desk = LibraryDesk();
    final there = favoritesAt(
      index,
      await desk.ask(index, favoritePlaces, job),
    );
    desk.close();
    expect(there.tracks, here.tracks);
    for (final (a, b) in [
      (there.artists, here.artists),
      (there.albums, here.albums),
    ]) {
      expect(a.map((g) => (g.id, g.name)), b.map((g) => (g.id, g.name)));
      expect(a.first.tracks.toSet(), b.first.tracks.toSet());
    }
  });

  test('who is in each song, separated once', () async {
    final tracks = [
      const Track(
        id: 'a',
        localPath: 'a.mp3',
        title: 'A',
        artist: 'Lina Vale; Mar',
        albumArtist: 'Os Vizinhos',
      ),
      const Track(id: 'b', localPath: 'b.mp3', title: 'B', artist: 'LINA VALE'),
      const Track(id: 'c', localPath: 'c.mp3', title: 'C', artist: 'Açaí'),
    ];
    final index = CatalogIndex(
      tracks: tracks,
      favorites: const {},
      offline: const {},
      stats: const {},
      sources: const {},
    );
    final desk = LibraryDesk();
    final book = ArtistBook(
      tracks,
      await desk.ask(index, artistPlaces, null),
    );
    desk.close();
    List<String> ids(Iterable<Track> tracks) => [for (final t in tracks) t.id];
    expect(ids(book.credited('lina vale')), ['a', 'b']);
    expect(ids(book.credited('Os Vizinhos')), ['a']);
    // Of the album, and not in the song.
    expect(book.performed('Os Vizinhos'), isEmpty);
    expect(ids(book.performed('mar')), ['a']);
    expect(ids(book.performed('acai')), ['c']);
    expect(book.written('açaí'), 'Açaí');
    expect(book.written('Nobody'), 'Nobody');
    expect(book.credited('Nobody'), isEmpty);
  });

  test('the covers of playlists are kept within a limit', () {
    final memory = PictureMemory(limit: 10);
    final first = Uint8List.fromList([1, 2, 3, 4]);
    expect(memory.keep(1, first), same(first));
    // Read again and equal: nothing is drawn anew.
    expect(memory.keep(1, Uint8List.fromList([1, 2, 3, 4])), same(first));
    memory.keep(2, Uint8List(4));
    memory.peek(1);
    memory.keep(3, Uint8List(4));
    expect([for (final id in [1, 2, 3]) memory.has(id)], [true, false, true]);
    expect(memory.keep(1, null), isNull);
    expect(memory.has(1), isFalse);
    expect(memory.room, 6);
  });

  test('the page of playlists is read before it opens', () async {
    final store = await LibraryStore.open(':memory:');
    await store.addTracks(const [
      Track(id: 'a', localPath: 'a.mp3', title: 'A', artist: 'X'),
    ]);
    final one = await store.importPlaylist('One', ['a']);
    final two = await store.createPlaylist('Two');
    await store.database.update(
      'playlists',
      {'cover': Uint8List.fromList([9, 8])},
      where: 'id=?',
      whereArgs: [two],
    );
    await store.preparePlaylists();
    expect(store.remembered.has('playlists'), isTrue);
    expect(store.playlistPictures.peek(two), [9, 8]);
    expect(store.playlistCollages.peek<List<Track>>('$one'), hasLength(1));
    await store.close();
  });
}

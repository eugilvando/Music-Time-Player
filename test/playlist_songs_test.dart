import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/library/playlist_maker.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/persistence/playlist_songs.dart';

void main() {
  late LibraryStore store;
  setUp(() async {
    store = await LibraryStore.open(':memory:');
    await store.addTracks([
      for (var i = 0; i < 300; i++)
        Track(id: 't$i', title: 'Song $i', artist: 'A', localPath: '$i.mp3'),
    ]);
  });
  tearDown(() => store.close());

  Future<List<Map<String, Object?>>> entries(int id) => store.database.query(
    'playlist_entries',
    where: 'playlist_id=?',
    whereArgs: [id],
    orderBy: 'ordinal,id',
  );
  List<PlaylistPlace> places(List<String> ids) => [
    for (final id in ids) (id: id, row: null),
  ];
  const recipe = PlaylistRecipe(from: MadeFrom.genre, values: ['Rock']);

  test('made at once, in order, with how it was made', () async {
    final version = store.playlistsVersion.value;
    final id = await store.makePlaylistOf('Mix', [
      't5', 't1', 't5', 'gone', 't2', //
    ], recipe: recipe);
    expect((await entries(id)).map((e) => e['track_id']), ['t5', 't1', 't5', 't2']);
    expect((await store.playlistRecipes())[id]!.values, ['Rock']);
    expect(store.playlistsVersion.value, version + 1);
    await store.deletePlaylist(id);
    expect(await store.playlistRecipes(), isEmpty);
  });

  test('replaced and taken back exactly, with what is not here', () async {
    final id = await store.importPlaylist('Rádio', ['t1', 't2', 't3']);
    final other = await store.makePlaylistOf('Outra', ['t9'], recipe: recipe);
    await store.database.insert('playlist_entries', {
      'playlist_id': id,
      'track_id': null,
      'ordinal': 3,
      'original_reference': 'C:/gone.mp3',
      'import_title': 'Gone',
      'resolution_reason': 'missing',
    });
    final before = await entries(id), beforeOther = await entries(other);
    final undo = await store.replaceSongs(
      {
        id: [
          ...places(['t7', 't2']),
          (id: null, row: before.last),
          ...places(['t8']),
        ],
        other: places(['t10', 't11']),
      },
      recipes: {id: recipe, other: null},
    );
    final now = await entries(id);
    expect(now.map((e) => e['track_id']), ['t7', 't2', null, 't8']);
    expect(now[2]['original_reference'], 'C:/gone.mp3');
    expect((await store.playlistRecipes()).keys, [id]);
    await undo();
    expect(await entries(id), before);
    expect(await entries(other), beforeOther);
    expect((await store.playlistRecipes()).keys, [other]);
  });

  test('all or nothing', () async {
    final id = await store.importPlaylist('Rádio', ['t1', 't2']);
    final before = await entries(id);
    await expectLater(
      store.replaceSongs({id: places(['t3']), 999: places(['t4'])}),
      throwsStateError,
    );
    expect(await entries(id), before);
  });

  test('a hundred playlists at once', () async {
    final ids = [
      for (var i = 0; i < 100; i++)
        await store.importPlaylist('P$i', [for (var n = 0; n < 50; n++) 't$n']),
    ];
    final clock = Stopwatch()..start();
    final undo = await store.replaceSongs({
      for (final id in ids) id: places([for (var n = 100; n < 150; n++) 't$n']),
    });
    final took = clock.elapsedMilliseconds;
    clock.reset();
    await undo();
    // ignore: avoid_print
    print('100 playlists replaced in $took ms, back in ${clock.elapsedMilliseconds} ms');
    expect((await entries(ids.last)).first['track_id'], 't0');
    expect(took, lessThan(5000));
  });
}

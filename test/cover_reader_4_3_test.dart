import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory root;
  setUp(
    () async => root = await Directory.systemTemp.createTemp('mt-covers-'),
  );
  tearDown(() => root.delete(recursive: true));

  Future<LibraryStore> filled(String path) async {
    final store = await LibraryStore.open(path);
    for (final (hash, bytes) in [
      ('one', [1, 2, 3]),
      ('two', [4, 5]),
    ]) {
      await store.database.insert('artworks', {
        'hash': hash,
        'bytes': Uint8List.fromList(bytes),
        'byte_count': bytes.length,
      });
      await store.database.insert('tracks', {
        'id': hash,
        'title': hash,
        'artist': 'A',
        'album': 'B',
        'path': hash,
        'cover_hash': hash,
      });
    }
    return store;
  }

  test('covers do not wait for what the database is doing', () async {
    final store = await filled(p.join(root.path, 'library.db'));
    expect(await store.trackCover('one'), [1, 2, 3]);
    final order = <String>[];
    final work = store.database
        .rawQuery(
          'WITH RECURSIVE c(x) AS (SELECT 1 UNION ALL SELECT x+1 FROM c WHERE x<6000000) SELECT sum(x) FROM c',
        )
        .then((_) => order.add('work'));
    final cover = await store.trackCover('two');
    order.add('cover');
    await work;
    expect(cover, [4, 5]);
    expect(order, ['cover', 'work']);
    expect(await store.trackCover('missing'), isNull);

    // A change is seen by the next read.
    final id = await store.createPlaylist('Rock');
    expect(await store.playlistCover(id), isNull);
    await store.database.update('playlists', {
      'cover': Uint8List.fromList([9]),
    });
    expect(await store.playlistCover(id), [9]);
    await store.close();
    // The file is free to be moved.
    await File(p.join(root.path, 'library.db')).rename(
      p.join(root.path, 'moved.db'),
    );
  });

  test('a database without a file answers by itself', () async {
    final store = await filled(':memory:');
    expect(await store.trackCover('one'), [1, 2, 3]);
    await store.close();
  });
}

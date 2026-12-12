import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/persistence/library_store.dart';

Track cloud(String id, String file, {bool available = true}) => Track(
  id: id,
  title: 'Song $id',
  artist: 'Band',
  album: 'Album',
  driveId: 'drive',
  itemId: id,
  sourceProvider: 'onedrive',
  sourceAccount: 'drive',
  sourcePath: '/drive/root:/Music/Band/Album',
  fileName: file,
  available: available,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('finds cache and downloads only for files that left the catalog', () async {
    final folder = await Directory.systemTemp.createTemp('music-time-stale');
    final store = await LibraryStore.open('${folder.path}/library.db');
    addTearDown(() async {
      await store.close();
      await folder.delete(recursive: true);
    });
    await store.addTracks([
      cloud('gone', 'a.mp3'),
      cloud('linked', 'b.mp3'),
      cloud('current', 'c.opus'),
      cloud('quiet', 'd.mp3'),
    ]);
    await store.database.rawUpdate(
      r"UPDATE tracks SET metadata=json_set(metadata,'$.available',json('false'),'$.catalogExcluded',json('true')) WHERE id IN ('gone','quiet')",
    );
    await store.database.rawUpdate(
      r"UPDATE tracks SET metadata=json_set(metadata,'$.relinkedTo','current') WHERE id='linked'",
    );
    for (final id in ['gone', 'linked', 'current']) {
      await store.database.insert('media_cache', {
        'track_id': id,
        'revision': '1',
        'path': '$id.audio',
        'bytes': 1000,
        'cached_at': '2026-01-01T00:00:00.000Z',
      });
    }
    await store.database.insert('downloads', {
      'track_id': 'linked',
      'path': 'linked.audio',
      'status': 'complete',
      'received': 5000,
      'total': 5000,
    });
    await store.database.insert('downloads', {
      'track_id': 'current',
      'path': 'current.audio',
      'status': 'complete',
      'received': 7000,
      'total': 7000,
    });

    final stale = {for (final f in await store.staleOfflineFiles()) f.id: f};
    expect(stale.keys, unorderedEquals(['gone', 'linked']));
    expect(stale['gone']!.cached, isTrue);
    expect(stale['gone']!.downloaded, isFalse);
    expect(stale['gone']!.cacheBytes, 1000);
    expect(stale['linked']!.downloaded, isTrue);
    expect(stale['linked']!.downloadBytes, 5000);
    final counts = await store.repairCounts();
    expect(counts['tracks'], 4);
    expect(counts['unavailable'], 2);
    expect(counts['linked'], 1);
    expect(counts['staleOffline'], 2);
    await store.rebuildCatalogIndex();
  });

  test('lists the unavailable tracks with their source', () async {
    final folder = await Directory.systemTemp.createTemp('music-time-gone');
    final store = await LibraryStore.open('${folder.path}/library.db');
    addTearDown(() async {
      await store.close();
      await folder.delete(recursive: true);
    });
    await store.addTracks([cloud('a', 'a.mp3'), cloud('b', 'b.mp3', available: false)]);
    final gone = await store.unavailableTracks();
    expect(gone.map((track) => track.id), ['b']);
    expect(gone.single.provider, 'onedrive');
  });

  test('a full sync request clears the checkpoints and keeps the tracks', () async {
    final folder = await Directory.systemTemp.createTemp('music-time-full');
    final store = await LibraryStore.open('${folder.path}/library.db');
    addTearDown(() async {
      await store.close();
      await folder.delete(recursive: true);
    });
    await store.addTracks([cloud('a', 'a.mp3')]);
    await store.database.insert('sync_cursors', {
      'source': 'one',
      'cursor': 'https://example.test/next',
      'updated_at': '2026-01-01T00:00:00Z',
    });
    expect(await store.requestFullSync(), 1);
    expect(await store.database.query('sync_cursors'), isEmpty);
    expect((await store.repairCounts())['tracks'], 1);
  });
}

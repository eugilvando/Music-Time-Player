import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/library/repair_apply.dart';
import 'package:music_time/library/repair_pairs.dart';
import 'package:music_time/persistence/library_store.dart';

Track song(
  String id,
  String file, {
  String title = 'Song',
  bool available = true,
  int number = 1,
  Duration duration = const Duration(minutes: 3),
  DateTime? added,
}) => Track(
  id: id,
  title: title,
  artist: 'Band',
  album: 'Album',
  trackNumber: number,
  driveId: 'drive',
  itemId: id,
  sourceProvider: 'onedrive',
  sourceAccount: 'drive',
  sourcePath: '/drive/root:/Music/Band/Album',
  fileName: file,
  available: available,
  duration: duration,
  addedAt: added,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a missing file is paired with the same song under another name', () {
    final review = reviewMoved([
      song('old', 'a.mp3', available: false),
      song('new', 'renamed.mp3'),
      song('lonely', 'x.mp3', title: 'Other', available: false),
      song('gone', 'g.mp3', title: 'Twice', available: false),
      song('t1', 'h.mp3', title: 'Twice'),
      song('t2', 'i.mp3', title: 'Twice'),
    ]);
    expect(review.pairs.map((pair) => pair.previous.id), ['old']);
    expect(review.pairs.single.converted.id, 'new');
    expect(review.unmatched.map((track) => track.id), ['lonely']);
    expect(review.ambiguous.map((track) => track.id), ['gone']);
  });

  test('two copies of one song pair the older one to the newer one', () {
    final review = reviewDuplicates([
      song('b', 'b.mp3', added: DateTime.utc(2026, 2)),
      song('a', 'a.opus', added: DateTime.utc(2026, 1)),
      song('x', 'x.mp3', title: 'Far', duration: const Duration(minutes: 3)),
      song('y', 'y.mp3', title: 'Far', duration: const Duration(minutes: 5)),
    ]);
    expect(review.pairs.single.previous.id, 'a');
    expect(review.pairs.single.converted.id, 'b');
    expect(review.ambiguous.map((track) => track.id).toSet(), {'x', 'y'});
  });

  test('orphans are only tracks that left their source with no data', () async {
    final folder = await Directory.systemTemp.createTemp('music-time-orphan');
    final store = await LibraryStore.open('${folder.path}/library.db');
    addTearDown(() async {
      await store.close();
      await folder.delete(recursive: true);
    });
    await store.addTracks([
      song('free', 'a.mp3', title: 'A'),
      song('played', 'b.mp3', title: 'B'),
      song('here', 'c.mp3', title: 'C'),
    ]);
    await store.database.rawUpdate(
      r"UPDATE tracks SET metadata=json_set(metadata,'$.available',json('false'),'$.catalogExcluded',json('true')) WHERE id IN ('free','played')",
    );
    await store.database.insert('history', {
      'track_id': 'played',
      'started_at': '2026-01-01T00:00:00Z',
      'listened_ms': 1000,
    });
    expect(await store.orphanTrackIds(), ['free']);
    final done = await removeOrphans(store, copies: folder);
    expect(done.removed, 1);
    expect(File(done.backup).existsSync(), isTrue);
    expect((await store.repairCounts())['tracks'], 2);
  });

  test('archiving a source keeps its tracks and their plays', () async {
    final folder = await Directory.systemTemp.createTemp('music-time-archive');
    final store = await LibraryStore.open('${folder.path}/library.db');
    addTearDown(() async {
      await store.close();
      await folder.delete(recursive: true);
    });
    await store.saveCloudSource('root', 'drive', '/drive/root:', 'Tudo', true);
    await store.addTracks([song('a', 'a.mp3')]);
    await store.database.insert('history', {
      'track_id': 'a',
      'started_at': '2026-01-01T00:00:00Z',
      'listened_ms': 1000,
    });
    final sources = await store.repairSources();
    final root = sources.singleWhere((source) => source.id == 'root');
    final backup = await archiveSource(store, root, copies: folder);
    expect(File(backup).existsSync(), isTrue);
    expect(
      (await store.repairSources()).map((source) => source.id),
      isNot(contains('root')),
    );
    expect((await store.repairCounts())['tracks'], 1);
    expect((await store.repairCounts())['unavailable'], 1);
    expect(await store.database.query('history'), hasLength(1));
  });
}

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/library/converted_files.dart';
import 'package:music_time/library/converted_files_apply.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

Track cloud(
  String id,
  String file, {
  bool available = true,
  Duration duration = Duration.zero,
  String folder = '/drive/root:/Music/Band/Album',
}) => Track(
  id: id,
  title: 'Song',
  artist: 'Band',
  album: 'Album',
  driveId: 'drive',
  itemId: id,
  sourceProvider: 'onedrive',
  sourceAccount: 'drive',
  sourcePath: folder,
  fileName: file,
  available: available,
  duration: duration,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('pairs by folder and name, and reports what it cannot decide', () {
    final review = reviewConversion([
      cloud('old', '01 - Song.mp3', available: false),
      cloud('new', '01 - song.opus'),
      cloud('gone', '02 - Gone.mp3', available: false),
      cloud('elsewhere', '02 - Gone.opus', folder: '/drive/root:/Other'),
      cloud('twice', '03 - Two.mp3', available: false),
      cloud('twice-opus', '03 - Two.opus'),
      cloud('twice-flac', '03 - Two.flac'),
      cloud('both', '04 - Kept.mp3'),
      cloud('both-opus', '04 - Kept.opus'),
    ]);
    expect(
      review.pairs.map((p) => '${p.previous.id}>${p.converted.id}'),
      ['old>new'],
    );
    expect(review.unmatched.map((t) => t.id), ['gone']);
    expect(review.ambiguous.map((t) => t.id), ['twice']);
    expect(review.kept, 2);
  });

  test('moves plays, favorites, playlists and queue to the new file', () async {
    SharedPreferences.setMockInitialValues({'lyrics.offset.old': 400});
    final preferences = await SharedPreferences.getInstance();
    final folder = await Directory.systemTemp.createTemp('music-time-relink');
    final store = await LibraryStore.open('${folder.path}/library.db');
    addTearDown(() async {
      await store.close();
      await folder.delete(recursive: true);
    });
    await store.addTracks([
      cloud('old', '01 - Song.mp3', duration: const Duration(seconds: 200)),
      cloud('new', '01 - Song.opus'),
    ]);
    await store.database.rawUpdate(
      r"UPDATE tracks SET added_at='2020-01-01T00:00:00.000Z', metadata=json_set(metadata,'$.available',json('false'),'$.catalogExcluded',json('true')) WHERE id='old'",
    );
    await store.setFavorites(['old'], true);
    final playlist = await store.importPlaylist('List', ['old', 'old']);
    for (final day in ['01', '02']) {
      await store.database.insert('history', {
        'track_id': 'old',
        'started_at': '2026-01-${day}T10:00:00.000Z',
        'listened_ms': 1000,
      });
    }
    await store.database.insert('queue', {'ordinal': 0, 'track_id': 'old'});

    final review = await findConvertedFiles(store);
    expect(review.pairs, hasLength(1));
    final copy = await applyConversion(store, preferences, review.pairs);
    expect(await File(copy).exists(), isTrue);

    expect(await store.favoriteIds(), {'new'});
    expect((await store.listeningStats())['new']!['play_count'], 2);
    expect(
      (await store.playlistOccurrences(playlist)).map((r) => r['track_id']),
      ['new', 'new'],
    );
    expect((await store.database.query('queue')).single['track_id'], 'new');
    final moved = (await store.loadTracks()).singleWhere((t) => t.id == 'new');
    expect(moved.duration, const Duration(seconds: 200));
    expect(moved.addedAt, DateTime.utc(2020));
    expect(preferences.getInt('lyrics.offset.new'), 400);
    expect(await store.database.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    expect((await findConvertedFiles(store)).pairs, isEmpty);
  });
}

import 'dart:convert';

import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../library/playlist_maker.dart';
import 'library_store.dart';

/// How each playlist was made; it goes away with the playlist.
const playlistNotesTable =
    'CREATE TABLE IF NOT EXISTS playlist_notes(playlist_id INTEGER PRIMARY KEY REFERENCES playlists(id) ON DELETE CASCADE,recipe TEXT,cover TEXT)';

/// A place of a playlist: a song of the library, or [row] as it was, for what
/// has to be kept whole (a song that is not in the library, for example).
typedef PlaylistPlace = ({String? id, Map<String, Object?>? row});

/// The songs of a playlist changed at once, and how each one was made.
extension PlaylistSongs on LibraryStore {
  Future<Map<int, PlaylistRecipe>> playlistRecipes() async {
    await database.execute(playlistNotesTable);
    return {
      for (final row in await database.query(
        'playlist_notes',
        columns: ['playlist_id', 'recipe'],
        where: 'recipe IS NOT NULL',
      ))
        if (PlaylistRecipe.decode(row['recipe'] as String?) case final recipe?)
          row['playlist_id'] as int: recipe,
    };
  }

  static Future<void> _setRecipe(
    DatabaseExecutor txn,
    int id,
    PlaylistRecipe? recipe,
  ) => txn.rawInsert(
    'INSERT INTO playlist_notes(playlist_id,recipe) VALUES(?,?) ON CONFLICT(playlist_id) DO UPDATE SET recipe=excluded.recipe',
    [id, recipe?.encode()],
  );

  static Future<void> _fill(
    DatabaseExecutor txn,
    int id,
    List<PlaylistPlace> places,
  ) async {
    await txn.delete('playlist_entries', where: 'playlist_id=?', whereArgs: [id]);
    // Whole songs go in one statement; the others as they were.
    await txn.rawInsert(
      r"INSERT INTO playlist_entries(playlist_id,track_id,ordinal) SELECT ?,json_extract(j.value,'$[0]'),json_extract(j.value,'$[1]') FROM json_each(?) j JOIN tracks t ON t.id=json_extract(j.value,'$[0]') ORDER BY 3",
      [
        id,
        jsonEncode([
          for (final (i, place) in places.indexed)
            if (place.row == null) [place.id, i],
        ]),
      ],
    );
    final batch = txn.batch();
    for (final (i, place) in places.indexed) {
      if (place.row case final row?) {
        batch.insert('playlist_entries', {
          ...row,
          'playlist_id': id,
          'ordinal': i,
        }..remove('id'));
      }
    }
    await batch.commit(noResult: true);
  }

  /// A new playlist with [ids]. The screens hear of it once.
  Future<int> makePlaylistOf(
    String name,
    List<String> ids, {
    PlaylistRecipe? recipe,
  }) async {
    if (name.trim().isEmpty) throw ArgumentError('Nome obrigatório');
    await database.execute(playlistNotesTable);
    final id = await database.transaction((txn) async {
      final id = await txn.insert('playlists', {'name': name.trim()});
      await _fill(txn, id, [for (final song in ids) (id: song, row: null)]);
      if (recipe != null) await _setRecipe(txn, id, recipe);
      return id;
    });
    await playlistMade?.call(id);
    playlistsVersion.value++;
    return id;
  }

  /// Puts other songs in playlists that exist: all of them or none. Name,
  /// cover and the place among the favorites stay. The answer takes it back,
  /// with the very same entries.
  Future<Future<void> Function()> replaceSongs(
    Map<int, List<PlaylistPlace>> songs, {
    Map<int, PlaylistRecipe?> recipes = const {},
  }) async {
    await database.execute(playlistNotesTable);
    final before = await copyPlaylists(songs.keys);
    final notes = await database.rawQuery(
      'SELECT * FROM playlist_notes WHERE playlist_id IN (SELECT value FROM json_each(?))',
      [jsonEncode(songs.keys.toList())],
    );
    await database.transaction((txn) async {
      for (final MapEntry(:key, :value) in songs.entries) {
        final exists = await txn.query(
          'playlists',
          columns: ['id'],
          where: 'id=?',
          whereArgs: [key],
        );
        if (exists.isEmpty) throw StateError('Playlist não encontrada');
        await _fill(txn, key, value);
        if (recipes.containsKey(key)) await _setRecipe(txn, key, recipes[key]);
      }
    });
    playlistsVersion.value++;
    return () async {
      await database.transaction((txn) async {
        for (final id in songs.keys) {
          final exists = await txn.query(
            'playlists',
            columns: ['id'],
            where: 'id=?',
            whereArgs: [id],
          );
          if (exists.isEmpty) continue;
          await txn.delete(
            'playlist_entries',
            where: 'playlist_id=?',
            whereArgs: [id],
          );
          final batch = txn.batch();
          for (final row in before.entries) {
            if (row['playlist_id'] == id) batch.insert('playlist_entries', row);
          }
          await batch.commit(noResult: true);
          await txn.delete(
            'playlist_notes',
            where: 'playlist_id=?',
            whereArgs: [id],
          );
          for (final row in notes) {
            if (row['playlist_id'] == id) await txn.insert('playlist_notes', row);
          }
        }
      });
      playlistsVersion.value++;
    };
  }
}

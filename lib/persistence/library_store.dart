import 'dart:convert';

import 'artwork_storage.dart';
import 'cover_reader.dart';
import 'picture_memory.dart';
import 'remembered_reads.dart';

import 'package:flutter/foundation.dart';

import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../domain/track.dart';
import '../library/catalog_query.dart';
import '../library/artwork.dart';
import '../library/m3u8.dart';
import '../library/playlist_reference.dart';
import 'playlist_songs.dart';

class SavedPlayback {
  const SavedPlayback(
    this.queue,
    this.index,
    this.position, {
    this.shuffle = false,
    this.repeat = 'off',
    this.volume = 100,
    this.title,
  });
  final List<Track> queue;
  final int index;
  final Duration position;
  final bool shuffle;
  final String repeat;
  final double volume;
  final String? title;
}

/// Connection settings for speed (4.1). WAL lets reads continue while the app
/// writes (history, playback position, synchronization) and NORMAL syncs the
/// disk at checkpoints instead of at every commit; a power cut can lose only
/// the last commits, never corrupt the file. WAL is kept in the file, and
/// older versions of the app open it normally. In-memory databases ignore it.
Future<void> configureDatabase(Database db) async {
  await db.rawQuery('PRAGMA journal_mode=WAL');
  await db.execute('PRAGMA synchronous=NORMAL');
  await db.execute('PRAGMA temp_store=MEMORY');
  await db.execute('PRAGMA cache_size=-16384');
}

/// Rows kept while a deletion can still be undone.
typedef PlaylistCopy = ({
  List<Map<String, Object?>> playlists,
  List<Map<String, Object?>> entries,
});

typedef HeardPlay = ({Track track, DateTime at, Duration heard, bool outside});

class LibraryStore {
  LibraryStore._(this.database);
  final Database database;
  late final artwork = ArtworkStorage(database);
  late final covers = CoverReader(database.path);

  /// A picture that does not wait for what else the database is doing.
  Future<Uint8List?> _picture(String sql, Object id) async {
    final (usable, found) = await covers.read(sql, id);
    if (usable) return found;
    return (await database.rawQuery(sql, [id])).firstOrNull?.values.first
        as Uint8List?;
  }

  /// Last results shown by each page (see [RememberedReads]).
  final remembered = RememberedReads();

  /// Covers of playlists and, for the ones without, their first songs.
  final playlistPictures = PictureMemory();
  final playlistCollages = RememberedReads(limit: 200);

  /// The moods of Discover, online and offline, until the app closes.
  final moments = RememberedReads(limit: 2);

  /// Changes when a play is recorded; pages about the history follow it.
  int historyVersion = 0;

  /// Changes when a playlist is created, edited or removed, whoever did it.
  final playlistsVersion = ValueNotifier<int>(0);
  T _playlistsChanged<T>(T result) {
    playlistsVersion.value++;
    return result;
  }

  /// Changes when a favorite is added or removed.
  int favoritesVersion = 0;

  /// Counts the real changes in the library. Triggers keep it, so a
  /// synchronization that found nothing new leaves it as it was.
  Future<int> catalogVersion() async =>
      (await database.rawQuery('SELECT n FROM catalog_version')).single['n']
          as int;

  /// [catalogVersion] of the library as it was last read whole.
  int? listedVersion;

  static Future<LibraryStore> open(
    String path, {
    void Function(String)? onProgress,
  }) async {
    onProgress?.call('Abrindo o banco da biblioteca…');
    sqfliteFfiInit();
    final db = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        // Version18 installs protection for manual references. Older binaries
        // may still open the file; the trigger also guards their cleanup SQL.
        version: 18,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
          await configureDatabase(db);
        },
        onCreate: (db, version) async {
          await db.execute(
            'CREATE TABLE IF NOT EXISTS tracks (id TEXT PRIMARY KEY, title TEXT NOT NULL, artist TEXT NOT NULL, album TEXT NOT NULL, path TEXT NOT NULL)',
          );
          await db.execute(
            'CREATE TABLE IF NOT EXISTS queue (ordinal INTEGER PRIMARY KEY, track_id TEXT NOT NULL REFERENCES tracks(id))',
          );
          await db.execute(
            'CREATE TABLE IF NOT EXISTS playback (id INTEGER PRIMARY KEY CHECK(id=1), current_index INTEGER NOT NULL, position_ms INTEGER NOT NULL)',
          );
          await _createCollections(db);
          await _metadataSchema(db);
          await _localSourcesSchema(db);
          await _ensureColumn(db, 'tracks', 'added_at', 'TEXT');
          await _localSyncSchema(db);
          await _catalogSearchSchema(db);
          await _cloudSourcesSchema(db);
          await _mediaCacheSchema(db);
          await _ensureColumn(
            db,
            'local_sources',
            'visible',
            'INTEGER NOT NULL DEFAULT 1',
          );
          await _catalogReadIndex(db);
          await _ensureColumn(db, 'playlists', 'cover', 'BLOB');
          await _playlistReadIndex(db);
          await _ensureColumn(db, 'playback', 'title', 'TEXT');
          await ArtworkStorage.createSchema(db);
          await _playlistReferencesSchema(db);
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          onProgress?.call(
            'Atualizando o catálogo da versão $oldVersion para $newVersion…',
          );
          if (oldVersion < 10) await _mediaCacheSchema(db);
          if (oldVersion < 9) await _cloudSourcesSchema(db);
          if (oldVersion < 6) {
            await _ensureColumn(db, 'tracks', 'added_at', 'TEXT');
          }
          if (oldVersion < 5) await _localSourcesSchema(db);
          if (oldVersion < 2) {
            await _createCollections(db);
          }
          if (oldVersion < 4) {
            await _metadataSchema(db);
          }
          if (oldVersion < 7) await _localSyncSchema(db);
          if (oldVersion < 8) {
            await _catalogSearchSchema(db);
          }
          await _ensureColumn(
            db,
            'local_sources',
            'visible',
            'INTEGER NOT NULL DEFAULT 1',
          );
          onProgress?.call('Preparando leitura rápida de metadados sem capas…');
          await _catalogReadIndex(db);
          await _ensureColumn(db, 'playlists', 'cover', 'BLOB');
          await _playlistReadIndex(db);
          await _ensureColumn(db, 'playback', 'title', 'TEXT');
          await ArtworkStorage.createSchema(db);
          await _playlistReferencesSchema(db);
          if (oldVersion < 17) {
            await _catalogSearchSchema(db);
            await LibraryStore._(db)
                .rebuildCatalogIndex(executor: db, onProgress: onProgress);
          }
        },
      ),
    );
    await _statsSchema(db);
    // Measured by listening to the file: it can always be measured again.
    await db.execute(
      'CREATE TABLE IF NOT EXISTS loudness(track_id TEXT PRIMARY KEY, revision TEXT NOT NULL, lufs REAL NOT NULL, peak REAL NOT NULL, tagged INTEGER NOT NULL DEFAULT 0)',
    );
    await _catalogVersionSchema(db);
    return LibraryStore._(db);
  }

  static Future<void> _catalogVersionSchema(Database db) async {
    await db.execute(
      'CREATE TABLE IF NOT EXISTS catalog_version(id INTEGER PRIMARY KEY CHECK(id=1), n INTEGER NOT NULL)',
    );
    await db.execute('INSERT OR IGNORE INTO catalog_version VALUES(1,0)');
    const bump = 'BEGIN UPDATE catalog_version SET n=n+1; END';
    String changed(List<String> columns) =>
        columns.map((c) => 'old.$c IS NOT new.$c').join(' OR ');
    for (final (table, columns) in [
      (
        'tracks',
        ['title', 'artist', 'album', 'path', 'metadata', 'cover_hash'],
      ),
      ('local_sources', ['active', 'visible', 'label']),
      ('local_source_tracks', ['present']),
      ('cloud_sources', ['account', 'folder', 'label', 'active']),
    ]) {
      await db.execute(
        'CREATE TRIGGER IF NOT EXISTS catalog_version_${table}_insert AFTER INSERT ON $table $bump',
      );
      await db.execute(
        'CREATE TRIGGER IF NOT EXISTS catalog_version_${table}_delete AFTER DELETE ON $table $bump',
      );
      await db.execute(
        'CREATE TRIGGER IF NOT EXISTS catalog_version_${table}_update AFTER UPDATE ON $table WHEN ${changed(columns)} $bump',
      );
    }
  }

  /// Plays that other players registered in the connected services (5.0.1),
  /// already without what also played here, and `all_plays`, which puts them
  /// with the history of this app. Only plays of songs in the library have a
  /// track; the others keep their names for the statistics.
  static Future<void> _outsideSchema(Database db) async {
    await db.execute(
      "CREATE TABLE IF NOT EXISTS outside_plays(track_id TEXT NOT NULL DEFAULT '', at INTEGER NOT NULL, started_at TEXT NOT NULL, listened_ms INTEGER NOT NULL, title TEXT NOT NULL DEFAULT '', artist TEXT NOT NULL DEFAULT '', album TEXT NOT NULL DEFAULT '', UNIQUE(at, track_id, artist, title))",
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS outside_plays_track_idx ON outside_plays(track_id, started_at)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS outside_plays_started_idx ON outside_plays(started_at)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS outside_state(id INTEGER PRIMARY KEY CHECK(id=1), signature TEXT NOT NULL)',
    );
    await db.execute(
      "CREATE VIEW IF NOT EXISTS all_plays AS SELECT track_id, started_at, listened_ms, 0 AS outside FROM history UNION ALL SELECT track_id, started_at, listened_ms, 1 AS outside FROM outside_plays WHERE track_id<>''",
    );
  }

  /// Play counts kept up to date by triggers on the plays (4.1), so lists and
  /// statistics no longer aggregate the whole history on every read. Older
  /// versions of the app also fire the triggers, and the counts are checked
  /// against the plays at each start and rebuilt if they ever differ.
  static Future<void> _statsSchema(Database db) async {
    await _outsideSchema(db);
    // The last queues changed for another before their end (5.0.1).
    await db.execute(
      'CREATE TABLE IF NOT EXISTS past_queues(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, song TEXT NOT NULL, covers TEXT NOT NULL, current_index INTEGER NOT NULL, length INTEGER NOT NULL, position_ms INTEGER NOT NULL, at INTEGER NOT NULL, mark TEXT NOT NULL, tracks BLOB NOT NULL)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS history_started_idx ON history(started_at)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS track_stats(track_id TEXT PRIMARY KEY, play_count INTEGER NOT NULL, last_played TEXT)',
    );
    // The ones of the versions before 5.0.1 count only the history.
    for (final row in await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='trigger' AND name IN ('track_stats_delete','track_stats_update') AND sql NOT LIKE '%all_plays%'",
    )) {
      await db.execute('DROP TRIGGER ${row['name']}');
    }
    const recount =
        'INSERT INTO track_stats(track_id,play_count,last_played) SELECT track_id,COUNT(*),MAX(started_at) FROM all_plays';
    const played = '''
  INSERT OR IGNORE INTO track_stats(track_id,play_count,last_played) VALUES(new.track_id,0,NULL);
  UPDATE track_stats SET play_count=play_count+1,
    last_played=CASE WHEN last_played IS NULL OR new.started_at>last_played THEN new.started_at ELSE last_played END
  WHERE track_id=new.track_id;
END''';
    const forgotten =
        '''
  DELETE FROM track_stats WHERE track_id=old.track_id;
  $recount WHERE track_id=old.track_id GROUP BY track_id;
END''';
    const moved =
        '''
  DELETE FROM track_stats WHERE track_id IN (old.track_id,new.track_id);
  $recount WHERE track_id IN (old.track_id,new.track_id) GROUP BY track_id;
END''';
    for (final trigger in [
      'track_stats_insert AFTER INSERT ON history BEGIN$played',
      'track_stats_delete AFTER DELETE ON history BEGIN$forgotten',
      'track_stats_update AFTER UPDATE OF track_id, started_at ON history BEGIN$moved',
      "outside_stats_insert AFTER INSERT ON outside_plays WHEN new.track_id<>'' BEGIN$played",
      "outside_stats_delete AFTER DELETE ON outside_plays WHEN old.track_id<>'' BEGIN$forgotten",
    ]) {
      await db.execute('CREATE TRIGGER IF NOT EXISTS $trigger');
    }
    final check = await db.rawQuery(
      'SELECT (SELECT COUNT(*) FROM all_plays) AS plays, (SELECT COALESCE(SUM(play_count),0) FROM track_stats) AS counted, (SELECT COUNT(*) FROM track_stats WHERE play_count<=0) AS empty',
    );
    final row = check.single;
    if (row['plays'] != row['counted'] || row['empty'] != 0) {
      await db.transaction((txn) async {
        await txn.execute('DELETE FROM track_stats');
        await txn.execute('$recount GROUP BY track_id');
      });
    }
  }

  static Future<void> _catalogReadIndex(Database db) => db.execute(
    'CREATE INDEX IF NOT EXISTS tracks_catalog_read_idx ON tracks(id,title,artist,album,path,metadata,added_at,(cover IS NOT NULL))',
  );

  static Future<void> _playlistReadIndex(Database db) => db.execute(
    'CREATE INDEX IF NOT EXISTS playlist_entries_order_idx ON playlist_entries(playlist_id,ordinal,id,track_id)',
  );

  static Future<void> _playlistReferencesSchema(Database db) async {
    final columns = await db.rawQuery('PRAGMA table_info(playlist_entries)');
    if (columns.any((c) => c['name'] == 'original_reference')) return;
    final sequence =
        (await db.rawQuery(
              "SELECT seq FROM sqlite_sequence WHERE name='playlist_entries'",
            )).firstOrNull?['seq']
            as int? ??
        0;
    await db.execute(
      'ALTER TABLE playlist_entries RENAME TO playlist_entries_old',
    );
    await db.execute(
      'CREATE TABLE playlist_entries (id INTEGER PRIMARY KEY AUTOINCREMENT, playlist_id INTEGER NOT NULL REFERENCES playlists(id) ON DELETE CASCADE, track_id TEXT REFERENCES tracks(id), ordinal INTEGER NOT NULL, original_reference TEXT, reference_base TEXT, reference_drive TEXT, import_title TEXT, import_artist TEXT, import_duration INTEGER, resolution_reason TEXT)',
    );
    await db.execute(
      'INSERT INTO playlist_entries(id,playlist_id,track_id,ordinal) SELECT id,playlist_id,track_id,ordinal FROM playlist_entries_old',
    );
    await db.execute('DROP TABLE playlist_entries_old');
    await db.rawInsert(
      "INSERT INTO sqlite_sequence(name,seq) SELECT 'playlist_entries',? WHERE NOT EXISTS(SELECT 1 FROM sqlite_sequence WHERE name='playlist_entries')",
      [sequence],
    );
    await db.rawUpdate(
      "UPDATE sqlite_sequence SET seq=MAX(seq,?) WHERE name='playlist_entries'",
      [sequence],
    );
    await _playlistReadIndex(db);
  }

  Future<int> importReviewedPlaylist(
    String name,
    PlaylistImportReport report,
  ) => database.transaction((txn) async {
    final base = name.trim().isEmpty ? 'Playlist' : name.trim();
    var unique = base, suffix = 2;
    while ((await txn.query(
      'playlists',
      columns: ['id'],
      where: 'name=? COLLATE NOCASE',
      whereArgs: [unique],
      limit: 1,
    )).isNotEmpty) {
      unique = '$base (${suffix++})';
    }
    final id = await txn.insert('playlists', {'name': unique});
    await _insertReviewed(txn, id, report);
    return id;
  }).then(_playlistsChanged);

  /// In lower case, to know whether a playlist is already here.
  Future<Set<String>> playlistNames() async => {
    for (final row in await database.query('playlists', columns: ['name']))
      '${row['name']}'.trim().toLowerCase(),
  };

  static Future<void> _insertReviewed(
    Transaction txn,
    int id,
    PlaylistImportReport report,
  ) async {
    final batch = txn.batch();
    var ordinal = 0;
    for (final e in report.entries.where((e) => !e.removed)) {
      batch.insert('playlist_entries', {
        'playlist_id': id,
        'track_id': e.trackId,
        'ordinal': ordinal++,
        'original_reference': PlaylistReference.safe(e.reference),
        'reference_base': e.sourcePath,
        'reference_drive': e.driveId,
        'import_title': e.title,
        'import_artist': e.artist,
        'import_duration': e.durationSeconds,
        'resolution_reason': e.trackId == null ? e.reason ?? 'missing' : null,
      });
    }
    await batch.commit(noResult: true);
  }

  /// Puts the content of a playlist file in a playlist that already exists.
  /// Its cover and its place among the favorites stay.
  Future<void> replacePlaylist(
    int id,
    String name,
    PlaylistImportReport report,
  ) => database.transaction((txn) async {
    await txn.update(
      'playlists',
      {'name': name.trim()},
      where: 'id=?',
      whereArgs: [id],
    );
    await txn.delete(
      'playlist_entries',
      where: 'playlist_id=?',
      whereArgs: [id],
    );
    await _insertReviewed(txn, id, report);
  }).then(_playlistsChanged);

  /// A second playlist with the same songs and cover.
  Future<int> copyPlaylist(int id, String name) =>
      database.transaction((txn) async {
        var unique = name, suffix = 2;
        while ((await txn.query(
          'playlists',
          columns: ['id'],
          where: 'name=? COLLATE NOCASE',
          whereArgs: [unique],
          limit: 1,
        )).isNotEmpty) {
          unique = '$name (${suffix++})';
        }
        final copy = await txn.rawInsert(
          'INSERT INTO playlists(name,cover) SELECT ?,cover FROM playlists WHERE id=?',
          [unique, id],
        );
        const columns =
            'track_id,ordinal,original_reference,reference_base,reference_drive,import_title,import_artist,import_duration,resolution_reason';
        await txn.rawInsert(
          'INSERT INTO playlist_entries(playlist_id,$columns) SELECT ?,$columns FROM playlist_entries WHERE playlist_id=? ORDER BY ordinal,id',
          [copy, id],
        );
        return copy;
      }).then(_playlistsChanged);

  Future<List<Map<String, Object?>>> playlistOccurrences(int id) =>
      database.query(
        'playlist_entries',
        where: 'playlist_id=?',
        whereArgs: [id],
        orderBy: 'ordinal,id',
      );

  Future<void> linkPlaylistOccurrence(int entryId, String trackId) async {
    await database.update(
      'playlist_entries',
      {'track_id': trackId, 'resolution_reason': null},
      where: 'id=?',
      whereArgs: [entryId],
    );
    playlistsVersion.value++;
  }

  Future<void> retryPlaylistOccurrence(
    int entryId,
    String? trackId,
    String? reason,
  ) async {
    await database.update(
      'playlist_entries',
      {
        'track_id': trackId,
        'resolution_reason': trackId == null ? reason ?? 'missing' : null,
      },
      where: 'id=? AND track_id IS NULL',
      whereArgs: [entryId],
    );
    if (trackId != null) playlistsVersion.value++;
  }

  static Future<void> _localSourcesSchema(Database db) async {
    await db.execute(
      'CREATE TABLE IF NOT EXISTS local_sources (id TEXT PRIMARY KEY, label TEXT NOT NULL, active INTEGER NOT NULL DEFAULT 1)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS local_source_tracks (source_id TEXT NOT NULL REFERENCES local_sources(id), track_id TEXT NOT NULL REFERENCES tracks(id), PRIMARY KEY(source_id, track_id))',
    );
    await db.insert('local_sources', {
      'id': 'legacy',
      'label': 'Arquivos locais existentes',
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
    await db.execute(
      "INSERT OR IGNORE INTO local_source_tracks SELECT 'legacy', id FROM tracks WHERE path NOT LIKE 'onedrive:%'",
    );
  }

  static Future<void> _cloudSourcesSchema(Database db) async {
    await db.execute(
      'CREATE TABLE IF NOT EXISTS cloud_sync_seen(source TEXT NOT NULL, track_id TEXT NOT NULL, PRIMARY KEY(source,track_id))',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS cloud_sources(id TEXT PRIMARY KEY, account TEXT NOT NULL, folder TEXT NOT NULL, label TEXT NOT NULL, active INTEGER NOT NULL DEFAULT 1)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS cloud_source_account ON cloud_sources(account)',
    );
  }

  static Future<void> _mediaCacheSchema(Database db) async {
    await db.execute(
      'CREATE TABLE IF NOT EXISTS media_cache(track_id TEXT PRIMARY KEY REFERENCES tracks(id), revision TEXT NOT NULL, path TEXT NOT NULL, bytes INTEGER NOT NULL, last_played TEXT, cached_at TEXT NOT NULL)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS media_cache_access ON media_cache(last_played)',
    );
  }

  Future<void> saveCloudSource(
    String id,
    String account,
    String folder,
    String label,
    bool active,
  ) => database.rawInsert(
    '''
    INSERT INTO cloud_sources(id,account,folder,label,active) VALUES(?,?,?,?,?)
    ON CONFLICT(id) DO UPDATE SET account=excluded.account,folder=excluded.folder,
      label=excluded.label,active=excluded.active
    WHERE cloud_sources.account IS NOT excluded.account
      OR cloud_sources.folder IS NOT excluded.folder
      OR cloud_sources.label IS NOT excluded.label
      OR cloud_sources.active IS NOT excluded.active
    ''',
    [
      id,
      account,
      folder.isEmpty ? '/drive/root:' : folder,
      label,
      active ? 1 : 0,
    ],
  );
  Future<void> removeCloudSource(String id) async {
    final ids = await removableSourceTracks(id);
    await beforeSourceRemoval?.call(ids);
    await database.transaction((txn) async {
      await _deleteSourceTracks(txn, ids);
      await txn.delete('cloud_sources', where: 'id=?', whereArgs: [id]);
    });
  }

  /// Installed by the application so managed audio is removed before its rows.
  Future<void> Function(List<String>)? beforeSourceRemoval;

  Future<List<String>> removableSourceTracks(
    String id, {
    bool local = false,
  }) async {
    final rows = local
        ? await database.rawQuery(
            'SELECT track_id AS id FROM local_source_tracks m WHERE source_id=? AND NOT EXISTS(SELECT 1 FROM local_source_tracks other JOIN local_sources s ON s.id=other.source_id WHERE other.track_id=m.track_id AND other.source_id!=? AND s.active=1)',
            [id, id],
          )
        : await database.rawQuery(
            "SELECT c.track_id AS id FROM catalog_search c JOIN cloud_sources s ON s.id=? AND ${cloudAccountMatch('c.account', 's.account')} AND (c.folder=s.folder OR substr(c.folder,1,length(s.folder)+1)=s.folder||'/') WHERE NOT EXISTS(SELECT 1 FROM cloud_sources other WHERE other.id!=s.id AND ${cloudAccountMatch('other.account', 'c.account')} AND (c.folder=other.folder OR substr(c.folder,1,length(other.folder)+1)=other.folder||'/'))",
            [id],
          );
    return rows.map((r) => r['id'] as String).toList();
  }

  Future<void> _deleteSourceTracks(Transaction txn, List<String> ids) async {
    if (ids.isEmpty) return;
    final encoded = jsonEncode(ids);
    const matches = 'IN (SELECT value FROM json_each(?))';
    // Keep playlist occurrences as repairable references; never delete playlists.
    await txn.rawUpdate(
      "UPDATE playlist_entries SET original_reference=COALESCE(original_reference,(SELECT CASE WHEN json_extract(metadata,'\$.driveId') IS NULL THEN path ELSE COALESCE(json_extract(metadata,'\$.sourcePath'),'')||'/'||COALESCE(NULLIF(json_extract(metadata,'\$.fileName'),''),title) END FROM tracks WHERE tracks.id=playlist_entries.track_id)), reference_drive=COALESCE(reference_drive,(SELECT json_extract(metadata,'\$.driveId') FROM tracks WHERE id=track_id)), import_title=COALESCE(import_title,(SELECT title FROM tracks WHERE id=track_id)), import_artist=COALESCE(import_artist,(SELECT artist FROM tracks WHERE id=track_id)), resolution_reason='missing', track_id=NULL WHERE track_id $matches",
      [encoded],
    );
    final queue = await txn.query('queue', orderBy: 'ordinal');
    final playback = (await txn.query('playback')).firstOrNull;
    final removed = ids.toSet();
    final oldIndex = playback?['current_index'] as int? ?? 0;
    final retained = queue
        .where((r) => !removed.contains(r['track_id']))
        .toList();
    final index = queue
        .take(oldIndex)
        .where((r) => !removed.contains(r['track_id']))
        .length;
    await txn.delete('queue');
    for (var i = 0; i < retained.length; i++) {
      await txn.insert('queue', {
        'ordinal': i,
        'track_id': retained[i]['track_id'],
      });
    }
    if (playback != null) {
      await txn.update('playback', {
        'current_index': retained.isEmpty
            ? -1
            : index.clamp(0, retained.length - 1),
        if (oldIndex >= 0 &&
            oldIndex < queue.length &&
            removed.contains(queue[oldIndex]['track_id']))
          'position_ms': 0,
      });
    }
    for (final table in [
      'downloads',
      'media_cache',
      'offline_memberships',
      'history',
      'outside_plays',
      'favorites',
      'scrobble_outbox',
      'local_source_tracks',
      'cloud_sync_seen',
    ]) {
      await txn.delete(table, where: 'track_id $matches', whereArgs: [encoded]);
    }
    // Keep hidden local identities as protection for original files, including
    // originals deliberately stored inside a managed directory. Reset uses them.
    await txn.rawUpdate(
      "UPDATE tracks SET metadata=json_set(metadata,'\$.catalogExcluded',json('true')) WHERE id $matches AND json_extract(metadata,'\$.driveId') IS NULL",
      [encoded],
    );
    await txn.delete(
      'tracks',
      where: "id $matches AND json_extract(metadata,'\$.driveId') IS NOT NULL",
      whereArgs: [encoded],
    );
    await txn.rawDelete(
      "DELETE FROM artworks WHERE NOT EXISTS(SELECT 1 FROM tracks WHERE cover_hash=artworks.hash OR json_extract(metadata,'\$.userOverride.catalogCoverHash')=artworks.hash)",
    );
  }

  Future<Map<String, dynamic>?> cloudCheckpoint(String source) async {
    final rows = await database.query(
      'sync_cursors',
      where: 'source=?',
      whereArgs: ['scan:$source'],
    );
    if (rows.isEmpty) return null;
    return jsonDecode(rows.single['cursor'] as String) as Map<String, dynamic>;
  }

  Future<Set<String>> cloudSeen(String source) async => (await database.query(
    'cloud_sync_seen',
    columns: ['track_id'],
    where: 'source=?',
    whereArgs: [source],
  )).map((r) => r['track_id'] as String).toSet();
  Future<void> saveCloudCheckpoint(
    String source,
    Map<String, Object?> state,
    Iterable<String> seen,
  ) async {
    await database.transaction((txn) async {
      final batch = txn.batch();
      for (final id in seen) {
        batch.insert('cloud_sync_seen', {
          'source': source,
          'track_id': id,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
      batch.insert('sync_cursors', {
        'source': 'scan:$source',
        'cursor': jsonEncode(state),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await batch.commit(noResult: true);
    });
  }

  Future<void> clearCloudCheckpoint(String source) async {
    await database.transaction((txn) async {
      await txn.delete(
        'cloud_sync_seen',
        where: 'source=?',
        whereArgs: [source],
      );
      await txn.delete(
        'sync_cursors',
        where: 'source=?',
        whereArgs: ['scan:$source'],
      );
    });
  }

  Future<List<Map<String, Object?>>> localSources() => database.query(
    'local_sources',
    where: "active=1 AND (id != 'legacy' OR EXISTS (SELECT 1 FROM local_source_tracks WHERE source_id='legacy'))",
    orderBy: 'label',
  );
  static Future<void> _catalogSearchSchema(Database db) async {
    await db.execute(
      'CREATE TABLE IF NOT EXISTS catalog_search(track_id TEXT PRIMARY KEY REFERENCES tracks(id) ON DELETE CASCADE,title_key TEXT NOT NULL,artist_key TEXT NOT NULL,album_key TEXT NOT NULL,album_identity TEXT NOT NULL,album_legacy TEXT NOT NULL,searchable TEXT NOT NULL,provider TEXT NOT NULL,account TEXT NOT NULL,folder TEXT NOT NULL,artists TEXT NOT NULL,genres TEXT NOT NULL,year INTEGER,format TEXT NOT NULL,duration_ms INTEGER NOT NULL,added_us INTEGER NOT NULL)',
    );
    await _ensureColumn(db, 'catalog_search', 'disc_number', 'INTEGER');
    await _ensureColumn(db, 'catalog_search', 'track_number', 'INTEGER');
    await _ensureColumn(db, 'catalog_search', 'album_previous', 'TEXT');
    for (final field in [
      'title_key',
      'artist_key',
      'album_key',
      'duration_ms',
      'added_us',
      'provider',
      'account',
      'folder',
      'album_identity',
      'album_previous',
    ]) {
      await db.execute(
        'CREATE INDEX IF NOT EXISTS catalog_${field}_idx ON catalog_search($field,track_id)',
      );
    }
  }

  static const metadataColumns = [
    'id',
    'title',
    'artist',
    'album',
    'path',
    'metadata',
    'added_at',
  ];
  static String trackColumns(String alias, {bool includeCovers = false}) =>
      "${metadataColumns.map((c) => '$alias.$c').join(',')},${ArtworkStorage.hasCover(alias)} AS has_cover${includeCovers ? ',${ArtworkStorage.cover(alias)} AS cover' : ''}";
  Future<void> rebuildCatalogIndex({
    DatabaseExecutor? executor,
    void Function(String)? onProgress,
  }) async {
    Future<void> rebuild(DatabaseExecutor txn) async {
      await txn.delete('catalog_search');
      String? cursor;
      var processed = 0;
      while (true) {
        final rows = await txn.rawQuery(
          'SELECT ${metadataColumns.join(',')} FROM tracks INDEXED BY tracks_catalog_read_idx ${cursor == null ? '' : 'WHERE id>?'} ORDER BY id LIMIT 500',
          cursor == null ? [] : [cursor],
        );
        if (rows.isEmpty) break;
        final projections = await compute(projectCatalogRows, rows);
        final batch = txn is Database
            ? txn.batch()
            : (txn as Transaction).batch();
        for (final projection in projections) {
          batch.insert('catalog_search', projection);
        }
        await batch.commit(noResult: true);
        cursor = rows.last['id'] as String;
        processed += rows.length;
        onProgress?.call('Atualizando busca: $processed faixas processadas…');
      }
    }

    if (executor != null) {
      await rebuild(executor);
    } else {
      await database.transaction(rebuild);
    }
  }

  Future<CatalogPage> catalogPage(
    CatalogSqlQuery query, {
    int offset = 0,
    int limit = 100,
    bool includeCovers = true,
  }) async {
    if (offset < 0 || limit < 1 || limit > 200) {
      throw ArgumentError('Página inválida');
    }
    return database.transaction((txn) async {
      final total =
          (await txn.rawQuery(
                'SELECT COUNT(*) AS n ${CatalogSqlQuery.from} WHERE ${query.where}',
                query.arguments,
              )).single['n']
              as int;
      final columns = includeCovers
          ? trackColumns('t', includeCovers: true)
          : "${metadataColumns.map((c) => 't.$c').join(',')}, ${ArtworkStorage.hasCover('t')} AS has_cover";
      final rows = await txn.rawQuery(
        'SELECT $columns ${CatalogSqlQuery.from} WHERE ${query.where} ORDER BY ${query.order} LIMIT ? OFFSET ?',
        [...query.arguments, limit, offset],
      );
      return CatalogPage(rows.map(trackFromRow).toList(), total, offset);
    });
  }

  /// The songs of a page, without counting all of them: what a list shows
  /// first. In the order of the title they come straight from its index,
  /// instead of after sorting the whole library.
  Future<List<Track>> catalogStart(
    CatalogSqlQuery query, {
    int offset = 0,
    int limit = 100,
  }) async {
    final columns =
        "${metadataColumns.map((c) => 't.$c').join(',')}, ${ArtworkStorage.hasCover('t')} AS has_cover";
    Future<List<Track>> read(String from, String order) async =>
        (await database.rawQuery(
          'SELECT $columns $from WHERE ${query.where} ORDER BY $order LIMIT ? OFFSET ?',
          [...query.arguments, limit, offset],
        )).map(trackFromRow).toList();
    if (query.byTitle && offset < 1000) {
      try {
        return await read(CatalogSqlQuery.fromTitles, query.titleOrder);
      } on DatabaseException {
        // Without that index, the usual way.
      }
    }
    return read(CatalogSqlQuery.from, query.order);
  }

  Future<List<Track>> catalogResult(
    CatalogSqlQuery query,
  ) async => (await database.rawQuery(
    'SELECT ${metadataColumns.map((c) => 't.$c').join(',')}, ${ArtworkStorage.hasCover('t')} AS has_cover ${CatalogSqlQuery.from} WHERE ${query.where} ORDER BY ${query.order}',
    query.arguments,
  )).map(trackFromRow).toList();
  Future<Uint8List?> trackCover(String id) => _picture(
    'SELECT ${ArtworkStorage.cover('t')} AS cover FROM tracks t WHERE id=?',
    id,
  );

  Future<void> setMissingFolderCover(
    String drive,
    String folder,
    Uint8List bytes,
  ) async {
    final hash = (await compute(artworkHashes, [bytes])).single!;
    await database.transaction((txn) async {
      await txn.insert('artworks', {
        'hash': hash,
        'bytes': bytes,
        'byte_count': bytes.length,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
      await txn.update(
        'tracks',
        {'cover_hash': hash},
        where: "cover IS NULL AND cover_hash IS NULL AND json_extract(metadata, '\$.driveId')=? AND json_extract(metadata, '\$.sourcePath')=?",
        whereArgs: [drive, folder],
      );
    });
  }

  static Future<void> _localSyncSchema(Database db) async {
    await _ensureColumn(
      db,
      'local_source_tracks',
      'present',
      'INTEGER NOT NULL DEFAULT 1',
    );
    await _ensureColumn(db, 'local_sources', 'sync_summary', 'TEXT');
  }

  /// Local sources removed in this session. A synchronization that was
  /// already reading one of them must not bring it back.
  final removedLocalSources = <String>{};

  Future<void> registerLocalSource(
    String id,
    String label,
    List<String> ids, {
    bool fromSync = false,
  }) async {
    if (fromSync && removedLocalSources.contains(id)) return;
    removedLocalSources.remove(id);
    await database.transaction((txn) async {
        await txn.insert('local_sources', {
          'id': id,
          'label': label,
          'active': 1,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
        await txn.update(
          'local_sources',
          {'active': 1},
          where: 'id=?',
          whereArgs: [id],
        );
        for (final trackId in ids) {
          await txn.rawUpdate(
            "UPDATE tracks SET metadata=json_remove(metadata,'\$.catalogExcluded') WHERE id=?",
            [trackId],
          );
          await txn.insert('local_source_tracks', {
            'source_id': id,
            'track_id': trackId,
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
        }
      });
  }
  Future<void> removeLocalSource(String id) async {
    removedLocalSources.add(id);
    final ids = await removableSourceTracks(id, local: true);
    await beforeSourceRemoval?.call(ids);
    await database.transaction((txn) async {
      await _deleteSourceTracks(txn, ids);
      await txn.delete(
        'local_source_tracks',
        where: 'source_id=?',
        whereArgs: [id],
      );
      await txn.delete('local_sources', where: 'id=?', whereArgs: [id]);
    });
  }

  Future<int> importPlaylist(String name, List<String> trackIds) async {
    if (name.trim().isEmpty) throw ArgumentError('Nome obrigatório');
    return database.transaction((txn) async {
      final id = await txn.insert('playlists', {'name': name.trim()});
      for (var i = 0; i < trackIds.length; i++) {
        await txn.insert('playlist_entries', {
          'playlist_id': id,
          'track_id': trackIds[i],
          'ordinal': i,
        });
      }
      return id;
    }).then(_playlistsChanged);
  }

  Future<void> addTracks(
    List<Track> tracks, {
    bool preserveCovers = false,
    Set<String> fromFile = const {},
  }) async {
    final hashes = await compute(
      artworkHashes,
      tracks.map((t) => t.cover).toList(),
    );
    await database.transaction((txn) async {
      final previousOverrides = <String, Object?>{};
      final previousHidden = <String, bool>{};
      final previousDates = {
        for (final row in await txn.rawQuery(
          r"SELECT id,added_at,json_extract(metadata,'$.userOverride') AS user_override,json_extract(metadata,'$.libraryHidden') AS library_hidden FROM tracks WHERE id IN (SELECT value FROM json_each(?))",
          [jsonEncode(tracks.map((t) => t.id).toList())],
        ))
          row['id'] as String: (() {
            previousOverrides[row['id'] as String] = row['user_override'];
            previousHidden[row['id'] as String] = row['library_hidden'] == 1;
            return row['added_at'] as String?;
          })(),
      };
      final batch = txn.batch();
      for (var trackIndex = 0; trackIndex < tracks.length; trackIndex++) {
        final track = tracks[trackIndex];
        final hash = hashes[trackIndex];
        if (hash != null) {
          batch.insert('artworks', {
            'hash': hash,
            'bytes': track.cover,
            'byte_count': track.cover!.length,
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
        }
        if (track.localPath == null &&
            (track.driveId == null || track.itemId == null)) {
          throw ArgumentError('Arquivo local obrigatório');
        }
        final row = <String, Object?>{
          'id': track.id,
          'title': track.title,
          'artist': track.artist,
          'album': track.album,
          'path': track.localPath ?? 'onedrive:///',
          'metadata': jsonEncode({
            if (previousOverrides[track.id] is String)
              'userOverride': _ownOverride(
                jsonDecode(previousOverrides[track.id] as String) as Map,
                fromFile.contains(track.id) ? track : null,
              ),
            'libraryHidden': previousHidden[track.id] ?? track.libraryHidden,
            'duration': track.duration.inMilliseconds,
            'albumArtist': track.albumArtist,
            'genre': track.genre,
            'year': track.year,
            'trackNumber': track.trackNumber,
            'discNumber': track.discNumber,
            'sourcePath': track.sourcePath,
            'fileName': track.fileName,
            'cloudTagsVersion': track.cloudTagsVersion,
            'cloudCoverEmbedded': track.cloudCoverEmbedded,
            'revision': track.revision,
            'available': track.available,
            'driveId': track.driveId,
            'itemId': track.itemId,
            'artists': track.artists,
            'albumArtists': track.albumArtists,
            'genres': track.genres,
            'albumId': track.albumId,
            'edition': track.edition,
            'format': track.format,
            'sourceProvider': track.sourceProvider,
            'sourceAccount': track.sourceAccount,
          }),
          'cover': track.cover,
        };
        final added =
            previousDates[track.id] ??
            (track.addedAt ?? DateTime.now().toUtc()).toIso8601String();
        previousDates[track.id] = added;
        batch.rawInsert(
          'INSERT INTO tracks(id,title,artist,album,path,metadata,cover,added_at,cover_hash) VALUES(?,?,?,?,?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET title=excluded.title,artist=excluded.artist,album=excluded.album,path=excluded.path,metadata=excluded.metadata,cover=${preserveCovers ? 'CASE WHEN excluded.cover_hash IS NULL THEN tracks.cover ELSE NULL END' : 'NULL'},cover_hash=${preserveCovers ? 'COALESCE(excluded.cover_hash,tracks.cover_hash)' : 'excluded.cover_hash'}',
          [
            row['id'],
            row['title'],
            row['artist'],
            row['album'],
            row['path'],
            row['metadata'],
            null,
            added,
            hash,
          ],
        );
        batch.insert(
          'catalog_search',
          catalogProjection(trackFromRow({...row, 'added_at': added})),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Track trackFromRow(Map<String, Object?> row) => decodeTrackRow(row);

  /// What the person wrote in the app and still counts. What [read], just
  /// read from its file, says about the song always wins.
  static Map<String, dynamic> _ownOverride(Map own, Track? read) {
    final result = Map<String, dynamic>.from(own);
    if (read == null) return result;
    void drop(bool said, List<String> keys) {
      if (said) keys.forEach(result.remove);
    }

    final named = read.hasScrobbleMetadata;
    drop(named, ['title']);
    drop(named, ['artist', 'artists']);
    drop(read.album.trim().isNotEmpty, ['album', 'albumId', 'edition']);
    drop(
      read.albumArtist.trim().isNotEmpty || read.albumArtists.isNotEmpty,
      ['albumArtist', 'albumArtists'],
    );
    drop(
      read.genre.trim().isNotEmpty || read.genres.isNotEmpty,
      ['genre', 'genres'],
    );
    drop(read.year != null, ['year']);
    drop(read.trackNumber != null, ['trackNumber']);
    drop(read.discNumber != null, ['discNumber']);
    return result;
  }

  /// The next sync reads again the files of [ids], or of the whole library:
  /// what they say takes the place of what is in the app.
  Future<int> readFilesAgain([List<String>? ids]) async {
    var marked = 0;
    await database.transaction((txn) async {
      marked = await txn.rawUpdate(
        "UPDATE tracks SET metadata=json_set(metadata,'\$.cloudTagsVersion',0,'\$.revision','') WHERE COALESCE(json_extract(metadata,'\$.available'),1)<>0 AND COALESCE(json_extract(metadata,'\$.catalogExcluded'),0)<>1${ids == null ? '' : ' AND id IN (SELECT value FROM json_each(?))'}",
        [if (ids != null) jsonEncode(ids)],
      );
      await txn.delete('sync_cursors');
      await txn.delete('cloud_sync_seen');
    });
    return marked;
  }

  /// Songs that play without entering the library: the app knows them, so the
  /// queue and the history work, but no list shows them.
  Future<List<Track>> addForPlayback(List<Track> tracks) async {
    if (tracks.isEmpty) return const [];
    final paths = jsonEncode([for (final track in tracks) track.localPath]);
    Future<Map<String, String>> known() async => {
      for (final row in await database.rawQuery(
        'SELECT id, path FROM tracks WHERE path COLLATE NOCASE IN (SELECT value FROM json_each(?))',
        [paths],
      ))
        '${row['path']}'.toLowerCase(): row['id'] as String,
    };

    final before = await known();
    final fresh = [
      for (final track in tracks)
        if (!before.containsKey(track.localPath!.toLowerCase())) track,
    ];
    if (fresh.isNotEmpty) {
      await addTracks(fresh);
      await database.rawUpdate(
        "UPDATE tracks SET metadata=json_set(metadata,'\$.catalogExcluded',json('true')) WHERE id IN (SELECT value FROM json_each(?))",
        [jsonEncode([for (final track in fresh) track.id])],
      );
    }
    final ids = await known();
    final rows = {
      for (final row in await database.rawQuery(
        'SELECT ${trackColumns('t')} FROM tracks t WHERE t.id IN (SELECT value FROM json_each(?))',
        [jsonEncode(ids.values.toList())],
      ))
        row['id'] as String: trackFromRow(row),
    };
    return [
      for (final track in tracks)
        ?rows[ids[track.localPath!.toLowerCase()]],
    ];
  }

  /// Hides catalog items without changing files, playlists or favorites.
  Future<void> setLibraryHidden(Iterable<String> ids, bool hidden) async {
    await database.rawUpdate(
      "UPDATE tracks SET metadata=json_set(metadata,'\$.libraryHidden',json(?)) WHERE id IN (SELECT value FROM json_each(?))",
      [hidden ? 'true' : 'false', jsonEncode(ids.toSet().toList())],
    );
  }

  /// Keeps how long a song is when its file did not say it. False when the
  /// song already had a duration.
  Future<bool> learnDuration(String id, Duration duration) async {
    if (duration <= Duration.zero) return false;
    return database.transaction((txn) async {
      final changed = await txn.rawUpdate(
        "UPDATE tracks SET metadata=json_set(metadata,'\$.duration',?) WHERE id=? AND COALESCE(json_extract(metadata,'\$.duration'),0)<=0",
        [duration.inMilliseconds, id],
      );
      if (changed == 0) return false;
      await txn.rawUpdate(
        'UPDATE catalog_search SET duration_ms=? WHERE track_id=?',
        [duration.inMilliseconds, id],
      );
      return true;
    });
  }

  Future<void> setUserMetadata(
    List<String> ids,
    Map<String, Object?> fields, {
    bool clear = false,
  }) => _writeUserMetadata({for (final id in ids) id: fields}, clear: clear);

  /// A single shared image, with a separate manual reference per selected track.
  /// Source sync keeps userOverride; original tags and source covers are intact.
  Future<void> setCatalogAlbumCover(List<String> ids, Uint8List? bytes) async {
    if (bytes != null && validatedArtwork(bytes) == null) {
      throw const FormatException('Use uma imagem PNG ou JPEG de até 4 MB.');
    }
    final hash = bytes == null
        ? null
        : (await compute(artworkHashes, [bytes])).single;
    await database.transaction((txn) async {
      if (hash != null) {
        await txn.insert('artworks', {
          'hash': hash,
          'bytes': bytes,
          'byte_count': bytes!.length,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
      final rows = await txn.query(
        'tracks',
        columns: ['id', 'metadata'],
        where: 'id IN (SELECT value FROM json_each(?))',
        whereArgs: [jsonEncode(ids)],
      );
      final batch = txn.batch();
      for (final row in rows) {
        final metadata =
            jsonDecode(row['metadata'] as String) as Map<String, dynamic>;
        final override = Map<String, dynamic>.from(
          metadata['userOverride'] as Map? ?? {},
        );
        if (hash == null) {
          override.remove('catalogCoverHash');
        } else {
          override['catalogCoverHash'] = hash;
        }
        metadata['userOverride'] = override;
        batch.update(
          'tracks',
          {'metadata': jsonEncode(metadata)},
          where: 'id=?',
          whereArgs: [row['id']],
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<void> setUserMetadataBatch(
    Map<String, Map<String, Object?>> changes,
  ) => _writeUserMetadata(changes);

  Future<void> _writeUserMetadata(
    Map<String, Map<String, Object?>> changes, {
    bool clear = false,
  }) async {
    const allowed = {
      'title',
      'artist',
      'artists',
      'album',
      'albumArtist',
      'albumArtists',
      'genre',
      'genres',
      'year',
      'trackNumber',
      'discNumber',
      'edition',
      'albumId',
    };
    for (final fields in changes.values) {
      if (fields.keys.any((k) => !allowed.contains(k))) {
        throw ArgumentError('Campo não editável');
      }
      for (final entry in fields.entries) {
        if (entry.value == null) continue;
        if ({'year', 'trackNumber', 'discNumber'}.contains(entry.key)) {
          if (entry.value is! int ||
              (entry.value as int) < 1 ||
              (entry.value as int) > 9999) {
            throw ArgumentError('Número inválido');
          }
        } else if ({'artists', 'albumArtists', 'genres'}.contains(entry.key)) {
          if (entry.value is! List<String>) {
            throw ArgumentError('Lista inválida');
          }
        } else if (entry.value is! String) {
          throw ArgumentError('Texto inválido');
        }
      }
    }
    await database.transaction((txn) async {
      final rows = await txn.query(
        'tracks',
        columns: metadataColumns,
        where: 'id IN (SELECT value FROM json_each(?))',
        whereArgs: [jsonEncode(changes.keys.toList())],
      );
      final batch = txn.batch();
      for (final row in rows) {
        final metadata = jsonDecode(
          row['metadata'] as String? ?? '{}',
        ) as Map<String, dynamic>;
        final override = clear
            ? <String, dynamic>{
                if ((metadata['userOverride'] as Map?)?['catalogCoverHash'] !=
                    null)
                  'catalogCoverHash':
                      (metadata['userOverride'] as Map)['catalogCoverHash'],
              }
            : Map<String, dynamic>.from(metadata['userOverride'] as Map? ?? {});
        override.addAll(changes[row['id']]!);
        metadata['userOverride'] = override;
        final encoded = jsonEncode(metadata);
        batch.update(
          'tracks',
          {'metadata': encoded},
          where: 'id=?',
          whereArgs: [row['id']],
        );
        batch.insert(
          'catalog_search',
          catalogProjection(decodeTrackRow({...row, 'metadata': encoded})),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<bool> hasTracks() async =>
      (await database.rawQuery('SELECT 1 FROM tracks LIMIT 1')).isNotEmpty;

  Future<List<Track>> loadTracks({
    bool includeCovers = true,
    bool includeHidden = false,
  }) async {
    // Before the songs: a change in the meantime makes it an older one.
    final version = includeCovers || includeHidden
        ? null
        : await catalogVersion();
    final rows = includeCovers
        ? await database.rawQuery(
            "SELECT ${trackColumns('tracks', includeCovers: true)} FROM tracks ${includeHidden ? '' : 'WHERE ${catalogVisibility('tracks')}'} ORDER BY rowid",
          )
        : await database.rawQuery(
            'SELECT ${metadataColumns.join(',')},${ArtworkStorage.hasCover('tracks')} AS has_cover FROM tracks INDEXED BY tracks_catalog_read_idx ${includeHidden ? '' : 'WHERE ${catalogVisibility('tracks')}'} ORDER BY rowid',
          );
    final tracks = !includeCovers && rows.length > 1000
        ? await compute(decodeCatalogRows, rows)
        : decodeCatalogRows(rows);
    if (version != null) listedVersion = version;
    return tracks;
  }

  /// Only the songs of [ids] that are in the library, as [loadTracks].
  Future<List<Track>> tracksOf(Iterable<String> ids) async =>
      decodeCatalogRows(
        await database.rawQuery(
          "SELECT ${metadataColumns.join(',')},${ArtworkStorage.hasCover('tracks')} AS has_cover FROM tracks WHERE id IN (SELECT value FROM json_each(?)) AND ${catalogVisibility('tracks')} ORDER BY rowid",
          [jsonEncode(ids.toSet().toList())],
        ),
      );

  Future<void> savePlayback(
    List<Track> queue,
    int index,
    Duration position, {
    bool shuffle = false,
    String repeat = 'off',
    double volume = 100,
    String? title,
  }) async {
    await database.transaction((txn) async {
      final previous = (await txn.query(
        'queue',
        columns: ['track_id'],
        orderBy: 'ordinal',
      )).map((r) => r['track_id'] as String).toList();
      if (!listEquals(previous, queue.map((t) => t.id).toList())) {
        final batch = txn.batch();
        batch.delete('queue');
        for (var i = 0; i < queue.length; i++) {
          batch.insert('queue', {'ordinal': i, 'track_id': queue[i].id});
        }
        await batch.commit(noResult: true);
      }
      await _writePlaybackRow(
        txn,
        index,
        position,
        shuffle: shuffle,
        repeat: repeat,
        volume: volume,
        title: title,
      );
    });
  }

  /// Saves progress through an unchanged queue without reading or rewriting it.
  Future<void> savePlaybackPosition(
    int index,
    Duration position, {
    bool shuffle = false,
    String repeat = 'off',
    double volume = 100,
    String? title,
  }) => _writePlaybackRow(
    database,
    index,
    position,
    shuffle: shuffle,
    repeat: repeat,
    volume: volume,
    title: title,
  );

  Future<void> _writePlaybackRow(
    DatabaseExecutor executor,
    int index,
    Duration position, {
    required bool shuffle,
    required String repeat,
    required double volume,
    required String? title,
  }) async {
    await executor.insert('playback', {
      'id': 1,
      'current_index': index,
      'position_ms': position.inMilliseconds,
      'shuffle': shuffle ? 1 : 0,
      'repeat': repeat,
      'volume': volume,
      'title': title,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<SavedPlayback> loadPlayback({bool includeCovers = true}) async {
    final columns = includeCovers
        ? trackColumns('t', includeCovers: true)
        : "${metadataColumns.map((c) => 't.$c').join(',')}, ${ArtworkStorage.hasCover('t')} AS has_cover";
    final queue = (await database.rawQuery(
      'SELECT $columns FROM queue q JOIN tracks t ON t.id=q.track_id ORDER BY q.ordinal',
    )).map(trackFromRow).toList();
    final rows = await database.query('playback');
    if (rows.isEmpty || queue.isEmpty) {
      return const SavedPlayback([], -1, Duration.zero);
    }
    final index = rows.first['current_index'] as int;
    final ms = rows.first['position_ms'] as int;
    return SavedPlayback(
      queue,
      index.clamp(0, queue.length - 1),
      Duration(milliseconds: ms < 0 ? 0 : ms),
      shuffle: rows.first['shuffle'] == 1,
      repeat: rows.first['repeat'] as String? ?? 'off',
      title: rows.first['title'] as String?,
      volume: (rows.first['volume'] as num? ?? 100).toDouble().clamp(0, 100),
    );
  }

  static Future<void> _ensureColumn(
    Database db,
    String table,
    String column,
    String declaration,
  ) async {
    final fields = await db.rawQuery('PRAGMA table_info($table)');
    if (fields.any((field) => field['name'] == column)) return;
    await db.execute('ALTER TABLE $table ADD COLUMN $column $declaration');
  }

  static Future<void> _metadataSchema(Database db) async {
    await _ensureColumn(db, 'tracks', 'metadata', "TEXT NOT NULL DEFAULT '{}'");
    await _ensureColumn(db, 'tracks', 'cover', 'BLOB');
    await db.execute(
      'CREATE TABLE IF NOT EXISTS sync_cursors (source TEXT PRIMARY KEY, cursor TEXT NOT NULL, updated_at TEXT NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS downloads (track_id TEXT PRIMARY KEY REFERENCES tracks(id), path TEXT, status TEXT NOT NULL DEFAULT "pending", received INTEGER NOT NULL DEFAULT 0, total INTEGER, error TEXT)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS offline_memberships (selection TEXT NOT NULL, track_id TEXT NOT NULL REFERENCES tracks(id), PRIMARY KEY(selection, track_id))',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS scrobble_outbox (id TEXT PRIMARY KEY, track_id TEXT NOT NULL REFERENCES tracks(id), title TEXT NOT NULL, artist TEXT NOT NULL, album TEXT NOT NULL, started_at TEXT NOT NULL, duration_ms INTEGER NOT NULL, status TEXT NOT NULL DEFAULT "pending", attempts INTEGER NOT NULL DEFAULT 0, next_attempt TEXT, error TEXT)',
    );
    await _ensureColumn(
      db,
      'playback',
      'shuffle',
      'INTEGER NOT NULL DEFAULT 0',
    );
    await _ensureColumn(
      db,
      'playback',
      'repeat',
      "TEXT NOT NULL DEFAULT 'off'",
    );
    await _ensureColumn(db, 'playback', 'volume', 'REAL NOT NULL DEFAULT 100');
    await db.execute(
      'CREATE TABLE IF NOT EXISTS history (id INTEGER PRIMARY KEY AUTOINCREMENT, track_id TEXT NOT NULL REFERENCES tracks(id), started_at TEXT NOT NULL, listened_ms INTEGER NOT NULL, UNIQUE(track_id, started_at))',
    );
  }

  static Future<void> _createCollections(Database db) async {
    await db.execute(
      'CREATE TABLE IF NOT EXISTS favorites (track_id TEXT PRIMARY KEY REFERENCES tracks(id), added_at TEXT NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS playlists (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL CHECK(length(trim(name))>0))',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS playlist_entries (id INTEGER PRIMARY KEY AUTOINCREMENT, playlist_id INTEGER NOT NULL REFERENCES playlists(id) ON DELETE CASCADE, track_id TEXT NOT NULL REFERENCES tracks(id), ordinal INTEGER NOT NULL)',
    );
  }

  Future<Set<String>> favoriteIds() async =>
      (await database.query('favorites'))
          .map((row) => row['track_id'] as String)
          .toSet();

  Future<void> setFavorite(String trackId, bool favorite) async {
    favoritesVersion++;
    if (favorite) {
      await database.insert('favorites', {
        'track_id': trackId,
        'added_at': DateTime.now().toUtc().toIso8601String(),
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
    } else {
      await database.delete(
        'favorites',
        where: 'track_id = ?',
        whereArgs: [trackId],
      );
    }
  }

  Future<List<Map<String, Object?>>> playlists() => database.rawQuery(
    'SELECT p.id,p.name,(p.cover IS NOT NULL) AS has_cover,COUNT(e.id) AS track_count,COUNT(e.track_id) AS resolved_count,SUM(CASE WHEN e.id IS NOT NULL AND e.track_id IS NULL THEN 1 ELSE 0 END) AS pending_count FROM playlists p LEFT JOIN playlist_entries e ON e.playlist_id=p.id GROUP BY p.id ORDER BY p.name COLLATE NOCASE,p.id',
  );

  Future<Uint8List?> playlistCover(int id) =>
      _picture('SELECT cover FROM playlists WHERE id=?', id);

  /// The same, kept for the next time it is shown.
  Future<Uint8List?> playlistPicture(int id) async =>
      playlistPictures.keep(id, await playlistCover(id));

  /// The list of playlists and the pictures of the first ones, before the
  /// page is opened. One at a time; [go] false stops it.
  Future<void> preparePlaylists({bool Function()? go, int most = 40}) async {
    final lists = await remembered.read('playlists', playlists);
    for (final list in lists.take(most)) {
      if (!(go?.call() ?? true)) return;
      final id = list['id'] as int;
      if (list['has_cover'] == 1) {
        if (playlistPictures.has(id)) continue;
        if (playlistPictures.room < 2 * 1024 * 1024) continue;
        await playlistPicture(id);
      } else if (list['track_count'] != 0 && !playlistCollages.has('$id')) {
        await playlistCollages.read('$id', () => playlistArtworkTracks(id));
      }
      // Not in the way of what the person asks for.
      await Future<void>.delayed(const Duration(milliseconds: 4));
    }
  }

  /// Told of each playlist made in the app; not of the imported ones.
  Future<void> Function(int id)? playlistMade;

  /// [made] says how the app drew the cover. Without it the picture is of the
  /// person, and the app never changes it. With [onlyOver] nothing is done
  /// when the cover is not that one anymore.
  Future<void> setPlaylistCover(
    int id,
    Uint8List? cover, {
    String? made,
    String? onlyOver,
  }) async {
    if (cover != null && validatedArtwork(cover) == null) {
      throw const FormatException('Use uma imagem PNG ou JPEG de até 4 MB.');
    }
    await database.execute(playlistNotesTable);
    final count = await database.transaction((txn) async {
      if (onlyOver != null) {
        final now = await txn.query(
          'playlist_notes',
          columns: ['cover'],
          where: 'playlist_id=?',
          whereArgs: [id],
        );
        if (now.firstOrNull?['cover'] != onlyOver) return null;
      }
      final count = await txn.update(
        'playlists',
        {'cover': cover},
        where: 'id=?',
        whereArgs: [id],
      );
      if (count != 1) return count;
      if (made == null) {
        await txn.rawUpdate(
          'UPDATE playlist_notes SET cover=NULL WHERE playlist_id=?',
          [id],
        );
      } else {
        await txn.rawInsert(
          'INSERT INTO playlist_notes(playlist_id,cover) VALUES(?,?) ON CONFLICT(playlist_id) DO UPDATE SET cover=excluded.cover',
          [id, made],
        );
      }
      return count;
    });
    if (count == null) return;
    if (count != 1) throw StateError('Playlist não encontrada');
    playlistsVersion.value++;
  }

  Future<int> createPlaylist(String name) {
    if (name.trim().isEmpty) throw ArgumentError('Nome obrigatório');
    final created = database.insert('playlists', {'name': name.trim()}).then((
      id,
    ) async {
      await playlistMade?.call(id);
      return id;
    });
    // Whoever follows the playlists waits before reading them.
    playlistsVersion.value++;
    return created;
  }

  Future<void> renamePlaylist(int id, String name) async {
    if (name.trim().isEmpty) throw ArgumentError('Nome obrigatório');
    await database.update(
      'playlists',
      {'name': name.trim()},
      where: 'id = ?',
      whereArgs: [id],
    );
    playlistsVersion.value++;
  }

  Future<void> deletePlaylist(int id) async {
    await database.delete('playlists', where: 'id = ?', whereArgs: [id]);
    playlistsVersion.value++;
  }

  /// All or nothing, and the screens hear of it once.
  Future<void> deletePlaylists(Iterable<int> ids) async {
    await database.transaction((txn) async {
      for (final id in ids) {
        await txn.delete('playlists', where: 'id = ?', whereArgs: [id]);
      }
    });
    playlistsVersion.value++;
  }

  Future<void> appendToPlaylist(int id, String trackId) async {
    await database.transaction((txn) async {
      final rows = await txn.rawQuery(
        'SELECT COALESCE(MAX(ordinal), -1)+1 AS next FROM playlist_entries WHERE playlist_id = ?',
        [id],
      );
      await txn.insert('playlist_entries', {
        'playlist_id': id,
        'track_id': trackId,
        'ordinal': rows.single['next'],
      });
    });
    playlistsVersion.value++;
  }

  Future<List<Map<String, Object?>>> playlistEntries(
    int id,
  ) => database.rawQuery(
    "SELECT e.id AS entry_id, ${metadataColumns.map((c) => 't.$c').join(',')}, ${ArtworkStorage.hasCover('t')} AS has_cover, e.ordinal FROM playlist_entries e INDEXED BY playlist_entries_order_idx JOIN tracks t INDEXED BY tracks_catalog_read_idx ON t.id=e.track_id WHERE playlist_id=? ORDER BY e.ordinal, e.id",
    [id],
  );

  Future<List<Track>> playlistArtworkTracks(
    int id,
  ) async => (await database.rawQuery(
    "SELECT ${metadataColumns.map((c) => 't.$c').join(',')}, ${ArtworkStorage.hasCover('t')} AS has_cover FROM playlist_entries e JOIN tracks t ON t.id=e.track_id WHERE e.playlist_id=? ORDER BY e.ordinal,e.id LIMIT 4",
    [id],
  )).map(trackFromRow).toList();

  /// Which of [ids] each playlist already has.
  Future<Map<int, Set<String>>> playlistsHolding(List<String> ids) async {
    final result = <int, Set<String>>{};
    for (var i = 0; i < ids.length; i += 500) {
      final part = ids.skip(i).take(500).toList();
      for (final row in await database.rawQuery(
        'SELECT DISTINCT playlist_id,track_id FROM playlist_entries WHERE track_id IN (${List.filled(part.length, '?').join(',')})',
        part,
      )) {
        result
            .putIfAbsent(row['playlist_id'] as int, () => {})
            .add(row['track_id'] as String);
      }
    }
    return result;
  }

  Future<List<String>> playlistTrackIds(int id) async =>
      (await database.rawQuery(
        'SELECT track_id FROM playlist_entries WHERE playlist_id=? AND track_id IS NOT NULL ORDER BY ordinal,id',
        [id],
      )).map((row) => row['track_id'] as String).toList();

  /// What is about to be deleted, exactly as it is, to be put back.
  Future<PlaylistCopy> copyPlaylists(Iterable<int> ids) async {
    final list = jsonEncode(ids.toList());
    return (
      playlists: await database.rawQuery(
        'SELECT * FROM playlists WHERE id IN (SELECT value FROM json_each(?))',
        [list],
      ),
      entries: await database.rawQuery(
        'SELECT * FROM playlist_entries WHERE playlist_id IN (SELECT value FROM json_each(?))',
        [list],
      ),
    );
  }

  Future<PlaylistCopy> copyPlaylistEntries(Iterable<int> ids) async => (
    playlists: const <Map<String, Object?>>[],
    entries: await database.rawQuery(
      'SELECT * FROM playlist_entries WHERE id IN (SELECT value FROM json_each(?))',
      [jsonEncode(ids.toList())],
    ),
  );

  Future<void> restorePlaylists(PlaylistCopy copy) async {
    await database.transaction((txn) async {
      for (final row in copy.playlists) {
        await txn.insert(
          'playlists',
          row,
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
      for (final row in copy.entries) {
        // The song or the playlist may have left in the meantime.
        final playlist = await txn.query(
          'playlists',
          columns: ['id'],
          where: 'id=?',
          whereArgs: [row['playlist_id']],
        );
        final track = row['track_id'] == null
            ? const [<String, Object?>{}]
            : await txn.query(
                'tracks',
                columns: ['id'],
                where: 'id=?',
                whereArgs: [row['track_id']],
              );
        if (playlist.isEmpty || track.isEmpty) continue;
        await txn.insert(
          'playlist_entries',
          row,
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
    });
    playlistsVersion.value++;
  }

  Future<void> removePlaylistEntries(Iterable<int> entryIds) async {
    await database.transaction((txn) async {
      for (final id in entryIds) {
        await txn.delete('playlist_entries', where: 'id = ?', whereArgs: [id]);
      }
    });
    playlistsVersion.value++;
  }

  Future<void> removePlaylistEntry(int entryId) async {
    await database.delete(
      'playlist_entries',
      where: 'id = ?',
      whereArgs: [entryId],
    );
    playlistsVersion.value++;
  }

  Future<void> reorderPlaylist(int playlistId, List<int> entryIds) async {
    await database.transaction((txn) async {
      final current = await txn.query(
        'playlist_entries',
        columns: ['id'],
        where: 'playlist_id=?',
        whereArgs: [playlistId],
      );
      final existing = current.map((row) => row['id'] as int).toSet();
      if (entryIds.length != existing.length ||
          entryIds.toSet().length != existing.length ||
          !entryIds.toSet().containsAll(existing)) {
        throw ArgumentError(
          'Ordenação deve conter todas as ocorrências da playlist.',
        );
      }
      for (var index = 0; index < entryIds.length; index++) {
        await txn.update(
          'playlist_entries',
          {'ordinal': index},
          where: 'id=? AND playlist_id=?',
          whereArgs: [entryIds[index], playlistId],
        );
      }
    });
    playlistsVersion.value++;
  }

  /// How many times one track was played and when it last was.
  Future<({int plays, DateTime? last})> trackListening(String id) async {
    final rows = await database.rawQuery(
      'SELECT play_count, last_played FROM track_stats WHERE track_id=?',
      [id],
    );
    return (
      plays: rows.firstOrNull?['play_count'] as int? ?? 0,
      last: DateTime.tryParse(rows.firstOrNull?['last_played'] as String? ?? ''),
    );
  }

  Future<Map<String, Map<String, Object?>>> listeningStats() async {
    final rows = await database.rawQuery(
      'SELECT track_id, play_count, last_played FROM track_stats',
    );
    return {for (final row in rows) row['track_id'] as String: row};
  }

  /// The counts of some songs only: after a play, one line.
  Future<Map<String, Map<String, Object?>>> statsOf(
    Iterable<String> ids,
  ) async => {
    for (final row in await database.rawQuery(
      'SELECT track_id, play_count, last_played FROM track_stats WHERE track_id IN (SELECT value FROM json_each(?))',
      [jsonEncode(ids.toSet().toList())],
    ))
      row['track_id'] as String: row,
  };

  Future<Map<String, List<Map<String, Object?>>>> sourceMemberships() async {
    final rows = await database.rawQuery(
      'SELECT m.track_id, s.id, s.label FROM local_source_tracks m JOIN local_sources s ON s.id=m.source_id WHERE s.active=1 AND s.visible=1 AND m.present=1',
    );
    final result = <String, List<Map<String, Object?>>>{};
    for (final row in rows) {
      result.putIfAbsent(row['track_id'] as String, () => []).add(row);
    }
    for (final row in await database.rawQuery(
      "SELECT c.track_id, s.id, s.label FROM catalog_search c JOIN cloud_sources s ON ${cloudAccountMatch('c.account', 's.account')} AND (c.folder=s.folder OR substr(c.folder,1,length(s.folder)+1)=s.folder||'/') WHERE s.active=1",
    )) {
      result.putIfAbsent(row['track_id'] as String, () => []).add(row);
    }
    return result;
  }

  Future<void> setFavorites(List<String> ids, bool value) =>
      database.transaction((txn) async {
        favoritesVersion++;
        for (final id in ids.toSet()) {
          if (value) {
            await txn.insert('favorites', {
              'track_id': id,
              'added_at': DateTime.now().toUtc().toIso8601String(),
            }, conflictAlgorithm: ConflictAlgorithm.ignore);
          } else {
            await txn.delete('favorites', where: 'track_id=?', whereArgs: [id]);
          }
        }
      });
  Future<void> appendTracksToPlaylist(int id, List<String> ids) =>
      database.transaction((txn) async {
        final row = await txn.rawQuery(
          'SELECT COALESCE(MAX(ordinal), -1)+1 AS next FROM playlist_entries WHERE playlist_id=?',
          [id],
        );
        var ordinal = row.single['next'] as int;
        for (final trackId in ids) {
          await txn.insert('playlist_entries', {
            'playlist_id': id,
            'track_id': trackId,
            'ordinal': ordinal++,
          });
        }
      }).then(_playlistsChanged);
  Future<void> recordHistory(
    String trackId,
    DateTime started,
    Duration listened,
  ) async {
    historyVersion++;
    await database.insert('history', {
      'track_id': trackId,
      'started_at': started.toUtc().toIso8601String(),
      'listened_ms': listened.inMilliseconds,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
    // The service may have told of this play before it ended.
    final at = started.millisecondsSinceEpoch ~/ 1000;
    await database.delete(
      'outside_plays',
      where: 'track_id=? AND at BETWEEN ? AND ?',
      whereArgs: [trackId, at - 60, at + 60],
    );
  }

  /// How loud a track is, in LUFS, and its highest point, in dB. [tagged] when
  /// the file says it by itself.
  Future<void> saveLoudness(
    Track track,
    double lufs,
    double peak, {
    bool tagged = false,
  }) async {
    if (!lufs.isFinite || !peak.isFinite) return;
    await database.insert('loudness', {
      'track_id': track.id,
      'revision': track.revision,
      'lufs': lufs,
      'peak': peak,
      'tagged': tagged ? 1 : 0,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<({double lufs, double peak, bool tagged})?> loudness(
    Track track,
  ) async {
    final rows = await database.query(
      'loudness',
      where: 'track_id=? AND revision=?',
      whereArgs: [track.id, track.revision],
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    return (
      lufs: (row['lufs'] as num).toDouble(),
      peak: (row['peak'] as num).toDouble(),
      tagged: row['tagged'] == 1,
    );
  }

  /// What is known of the whole album of [track].
  Future<List<({double lufs, double peak, int ms})>> albumLoudness(
    Track track,
  ) async => [
    for (final row in await database.rawQuery(
      "SELECT l.lufs, l.peak, c.duration_ms FROM catalog_search a JOIN catalog_search c ON c.album_identity=a.album_identity JOIN loudness l ON l.track_id=c.track_id WHERE a.track_id=? AND a.album_key<>''",
      [track.id],
    ))
      (
        lufs: (row['lufs'] as num).toDouble(),
        peak: (row['peak'] as num).toDouble(),
        ms: (row['duration_ms'] as num?)?.toInt() ?? 0,
      ),
  ];

  /// Tracks of the library already measured, and how many there are.
  Future<({int known, int total})> loudnessProgress() async {
    final row = (await database.rawQuery(
      'SELECT (SELECT COUNT(*) FROM tracks) AS total, (SELECT COUNT(*) FROM loudness l JOIN tracks t ON t.id=l.track_id) AS known',
    )).single;
    return (known: row['known'] as int, total: row['total'] as int);
  }

  /// Figures for the Home's "This week in numbers": time listened in the
  /// last 7 days and the 7 before, this year's most played artist and the
  /// run of consecutive days with plays. Read only.
  Future<Map<String, Object?>> weekNumbers() async {
    final now = DateTime.now().toUtc();
    String at(DateTime d) => d.toIso8601String();
    final week = now.subtract(const Duration(days: 7));
    final before = now.subtract(const Duration(days: 14));
    int sum(List<Map<String, Object?>> rows) =>
        (rows.first['ms'] as num?)?.toInt() ?? 0;
    final thisWeek = sum(await database.rawQuery(
      'SELECT SUM(listened_ms) AS ms FROM all_plays WHERE started_at >= ?',
      [at(week)],
    ));
    final lastWeek = sum(await database.rawQuery(
      'SELECT SUM(listened_ms) AS ms FROM all_plays WHERE started_at >= ? AND started_at < ?',
      [at(before), at(week)],
    ));
    // The index already knows the main artist of each song; the name itself
    // comes from one of them.
    final top = await database.rawQuery(
      'SELECT MIN(h.track_id) AS sample, COUNT(*) AS plays FROM all_plays h JOIN catalog_search c ON c.track_id=h.track_id WHERE h.started_at >= ? AND c.artist_key <> \'\' GROUP BY c.artist_key ORDER BY plays DESC LIMIT 1',
      [at(DateTime.utc(now.year))],
    );
    final sample = top.isEmpty
        ? const <Map<String, Object?>>[]
        : await database.rawQuery(
            'SELECT ${trackColumns('t')} FROM tracks t WHERE t.id=?',
            [top.first['sample']],
          );
    final days = await database.rawQuery(
      'SELECT DISTINCT substr(started_at,1,10) AS day FROM all_plays ORDER BY day DESC LIMIT 400',
    );
    var streak = 0;
    var expected = DateTime.utc(now.year, now.month, now.day);
    for (final row in days) {
      final day = DateTime.tryParse('${row['day']}T00:00:00Z');
      if (day == null) break;
      if (streak == 0 && day == expected.subtract(const Duration(days: 1))) {
        expected = day;
      }
      if (day != expected) break;
      streak++;
      expected = expected.subtract(const Duration(days: 1));
    }
    // The last seven days here, the oldest first.
    final today = DateTime.now();
    final each = List.filled(7, 0);
    for (final row in await database.rawQuery(
      'SELECT started_at, listened_ms FROM all_plays WHERE started_at >= ?',
      [at(DateTime(today.year, today.month, today.day - 6).toUtc())],
    )) {
      final when = DateTime.tryParse('${row['started_at']}')?.toLocal();
      if (when == null) continue;
      final ago = DateTime(today.year, today.month, today.day)
          .difference(DateTime(when.year, when.month, when.day))
          .inHours;
      final place = 6 - (ago / 24).round();
      if (place >= 0 && place < 7) {
        each[place] += (row['listened_ms'] as num?)?.toInt() ?? 0;
      }
    }
    return {
      'days': each,
      'week_ms': thisWeek,
      'previous_ms': lastWeek,
      'top_artist': sample.isEmpty
          ? null
          : trackFromRow(sample.first).mainArtist,
      'top_plays': top.isEmpty ? 0 : top.first['plays'],
      'streak': streak,
    };
  }

  /// Without the covers: 200 pictures would be read each time.
  Future<List<Map<String, Object?>>> history() => database.rawQuery(
    'SELECT ${trackColumns('t', includeCovers: false)}, h.started_at, h.listened_ms, h.outside FROM all_plays h JOIN tracks t ON t.id=h.track_id ORDER BY h.started_at DESC LIMIT 200',
  );

  /// What was played since [since], the last first, here or, with `outside`,
  /// in another player. Without the covers too. Each song is read once.
  Future<List<HeardPlay>> playsSince(DateTime since) async {
    final from = [since.toUtc().toIso8601String()];
    final songs = {
      for (final row in await database.rawQuery(
        'SELECT ${trackColumns('t', includeCovers: false)} FROM tracks t WHERE t.id IN (SELECT track_id FROM all_plays WHERE started_at >= ?)',
        from,
      ))
        row['id'] as String: trackFromRow(row),
    };
    return [
      for (final row in await database.rawQuery(
        'SELECT track_id, started_at, listened_ms, outside FROM all_plays WHERE started_at >= ? ORDER BY started_at DESC LIMIT 40000',
        from,
      ))
        if ((songs[row['track_id']], DateTime.tryParse('${row['started_at']}'))
            case (final Track track, final DateTime at))
          (
            track: track,
            at: at.toLocal(),
            heard: Duration(milliseconds: (row['listened_ms'] as int?) ?? 0),
            outside: row['outside'] == 1,
          ),
    ];
  }

  Future<void> enqueueScrobble(
    Track track,
    DateTime started,
    Duration duration,
  ) async {
    await database.insert('scrobble_outbox', {
      'id': '${track.id}|${started.toUtc().toIso8601String()}',
      'track_id': track.id,
      'title': track.title,
      'artist': track.artist,
      'album': track.album,
      'started_at': started.toUtc().toIso8601String(),
      'duration_ms': duration.inMilliseconds,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  Future<List<Map<String, Object?>>> pendingScrobbles() => database.query(
    'scrobble_outbox',
    where: 'status=? AND (next_attempt IS NULL OR next_attempt <= ?)',
    whereArgs: ['pending', DateTime.now().toUtc().toIso8601String()],
    orderBy: 'started_at',
    limit: 25,
  );
  Future<List<Map<String, Object?>>> scrobbleStatus() =>
      database.query('scrobble_outbox', orderBy: 'started_at DESC', limit: 100);
  Future<void> updateScrobble(
    String id,
    String status,
    int attempts, {
    String? error,
    DateTime? nextAttempt,
  }) async {
    await database.update(
      'scrobble_outbox',
      {
        'status': status,
        'attempts': attempts,
        'error': error,
        'next_attempt': nextAttempt?.toUtc().toIso8601String(),
      },
      where: 'id=?',
      whereArgs: [id],
    );
  }

  Future<void> recoverScrobbles() async {
    await database.update(
      'scrobble_outbox',
      {
        'status': 'ambiguous',
        'error': 'Aplicativo interrompido durante envio.',
      },
      where: 'status=?',
      whereArgs: ['sending'],
    );
  }

  Future<void> reconnectScrobbles() async {
    await database.update(
      'scrobble_outbox',
      {'status': 'pending', 'error': null, 'next_attempt': null},
      where: 'status=?',
      whereArgs: ['auth_required'],
    );
  }

  Future<void> selectOffline(String selection, List<Track> tracks) async {
    await database.transaction((txn) async {
      for (final track in tracks) {
        await txn.insert('offline_memberships', {
          'selection': selection,
          'track_id': track.id,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
        await txn.insert('downloads', {
          'track_id': track.id,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
        await txn.update(
          'downloads',
          {'status': 'pending', 'error': null},
          where: 'track_id=? AND status=?',
          whereArgs: [track.id, 'removed'],
        );
      }
    });
  }

  Future<List<Map<String, Object?>>> downloadTasks({
    bool includeCovers = true,
  }) {
    final columns = includeCovers
        ? trackColumns('t', includeCovers: true)
        : "${metadataColumns.map((c) => 't.$c').join(',')}, ${ArtworkStorage.hasCover('t')} AS has_cover";
    return database.rawQuery(
      'SELECT $columns, d.path AS download_path, d.status, d.received, d.total, d.error FROM downloads d JOIN tracks t ON t.id=d.track_id ORDER BY t.title',
    );
  }

  /// Counts that describe the state of the catalog, for the repair report.
  Future<Map<String, int>> repairCounts() async {
    final row = (await database.rawQuery(r"""
      SELECT COUNT(*) AS total,
        SUM(json_extract(metadata,'$.available')=0) AS unavailable,
        SUM(json_extract(metadata,'$.catalogExcluded')=1) AS excluded,
        SUM(json_extract(metadata,'$.relinkedTo') IS NOT NULL) AS linked,
        SUM(json_extract(metadata,'$.driveId') IS NOT NULL) AS cloud
      FROM tracks
    """)).single;
    int number(String key) => (row[key] as num?)?.toInt() ?? 0;
    final stale = await staleOfflineFiles();
    return {
      'tracks': number('total'),
      'cloud': number('cloud'),
      'unavailable': number('unavailable'),
      'excluded': number('excluded'),
      'linked': number('linked'),
      'staleOffline': stale.length,
    };
  }

  /// Offline copies that belong to files that left the catalog: removed from
  /// their source or replaced by a converted file.
  Future<List<StaleOfflineFile>> staleOfflineFiles() async {
    final rows = await database.rawQuery(r"""
      SELECT t.id AS id, t.title AS title,
        COALESCE((SELECT c.bytes FROM media_cache c WHERE c.track_id=t.id),0) AS cache_bytes,
        EXISTS(SELECT 1 FROM media_cache c WHERE c.track_id=t.id) AS cached,
        COALESCE((SELECT d.received FROM downloads d WHERE d.track_id=t.id AND d.status!='removed'),0) AS download_bytes,
        EXISTS(SELECT 1 FROM downloads d WHERE d.track_id=t.id AND d.status!='removed') AS downloaded
      FROM tracks t
      WHERE (json_extract(t.metadata,'$.relinkedTo') IS NOT NULL
          OR (json_extract(t.metadata,'$.available')=0
              AND json_extract(t.metadata,'$.catalogExcluded')=1))
        AND (EXISTS(SELECT 1 FROM media_cache c WHERE c.track_id=t.id)
          OR EXISTS(SELECT 1 FROM downloads d WHERE d.track_id=t.id AND d.status!='removed'))
      ORDER BY t.title
    """);
    return [
      for (final row in rows)
        StaleOfflineFile(
          id: row['id'] as String,
          title: row['title'] as String,
          cacheBytes: (row['cache_bytes'] as num).toInt(),
          downloadBytes: (row['download_bytes'] as num).toInt(),
          cached: row['cached'] == 1,
          downloaded: row['downloaded'] == 1,
        ),
    ];
  }

  Future<Map<String, Object?>?> offlineFile(String trackId) async {
    final rows = await database.query(
      'downloads',
      where: 'track_id=? AND status=?',
      whereArgs: [trackId, 'complete'],
    );
    return rows.isEmpty ? null : rows.single;
  }

  Future<void> updateDownload(
    String id,
    String status, {
    String? path,
    int received = 0,
    int? total,
    String? error,
  }) async {
    await database.update(
      'downloads',
      {
        'status': status,
        'path': path,
        'received': received,
        'total': total,
        'error': error,
      },
      where: 'track_id=?',
      whereArgs: [id],
    );
  }

  /// Marks many downloads as removed and drops their offline memberships,
  /// in a few statements instead of two per track.
  Future<void> markDownloadsRemoved(List<String> ids) async {
    for (var i = 0; i < ids.length; i += 500) {
      final encoded = jsonEncode(ids.skip(i).take(500).toList());
      await database.transaction((txn) async {
        await txn.rawDelete(
          'DELETE FROM offline_memberships WHERE track_id IN (SELECT value FROM json_each(?))',
          [encoded],
        );
        await txn.rawUpdate(
          "UPDATE downloads SET status='removed',path=NULL,received=0,total=NULL,error=NULL WHERE track_id IN (SELECT value FROM json_each(?))",
          [encoded],
        );
      });
    }
  }

  Future<List<String>> removeOfflineSelection(String selection) async =>
      database.transaction((txn) async {
        final rows = await txn.query(
          'offline_memberships',
          where: 'selection=?',
          whereArgs: [selection],
        );
        await txn.delete(
          'offline_memberships',
          where: 'selection=?',
          whereArgs: [selection],
        );
        final unreferenced = <String>[];
        for (final row in rows) {
          final id = row['track_id'] as String;
          final refs = await txn.query(
            'offline_memberships',
            where: 'track_id=?',
            whereArgs: [id],
            limit: 1,
          );
          if (refs.isEmpty) unreferenced.add(id);
        }
        return unreferenced;
      });

  Future<void> removeOfflineTrackReferences(String trackId) async {
    await database.delete(
      'offline_memberships',
      where: 'track_id=?',
      whereArgs: [trackId],
    );
  }

  /// The tracks a selection keeps offline, in the order they were chosen.
  Future<List<String>> offlineSelectionTracks(String selection) async => [
    for (final row in await database.query(
      'offline_memberships',
      columns: ['track_id'],
      where: 'selection=?',
      whereArgs: [selection],
      orderBy: 'rowid',
    ))
      row['track_id'] as String,
  ];

  Future<List<Map<String, Object?>>> offlineSelections() => database.rawQuery(
    'SELECT selection, COUNT(*) AS count FROM offline_memberships GROUP BY selection',
  );

  Future<void> recoverDownloads() async {
    await database.update(
      'downloads',
      {'status': 'pending'},
      where: 'status=?',
      whereArgs: ['downloading'],
    );
  }

  Future<Uri?> syncCursor(String source) async {
    final rows = await database.query(
      'sync_cursors',
      where: 'source=?',
      whereArgs: [source],
    );
    return rows.isEmpty ? null : Uri.parse(rows.single['cursor'] as String);
  }

  Future<void> finishSync(
    String source,
    Uri cursor,
    List<String> deleted,
  ) async {
    await database.transaction((txn) async {
      for (final id in deleted) {
        final rows = await txn.query(
          'tracks',
          columns: ['metadata'],
          where: 'id=?',
          whereArgs: [id],
        );
        if (rows.isEmpty) continue;
        final data = jsonDecode(
          rows.single['metadata'] as String,
        ) as Map<String, dynamic>;
        data['available'] = false;
        data['catalogExcluded'] = true;
        await txn.update(
          'tracks',
          {'metadata': jsonEncode(data)},
          where: 'id=?',
          whereArgs: [id],
        );
      }
      await txn.insert('sync_cursors', {
        'source': source,
        'cursor': cursor.toString(),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  /// Tracks that left their source and hold nothing of the user's.
  Future<List<String>> orphanTrackIds() async {
    final tables = (await database.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table'",
    )).map((row) => row['name'] as String).toSet();
    final unused = [
      for (final table in [
        'history',
        'favorites',
        'playlist_entries',
        'queue',
        'scrobble_outbox',
        'offline_memberships',
        'media_cache',
        'lastfm_favorite_outbox',
        'listenbrainz_feedback_outbox',
        'listenbrainz_loved',
      ])
        if (tables.contains(table))
          'NOT EXISTS (SELECT 1 FROM $table x WHERE x.track_id=t.id)',
      if (tables.contains('downloads'))
        "NOT EXISTS (SELECT 1 FROM downloads d WHERE d.track_id=t.id AND d.status!='removed')",
    ].join(' AND ');
    final rows = await database.rawQuery("""
      SELECT t.id AS id FROM tracks t
      WHERE json_extract(t.metadata,'\$.available')=0
        AND json_extract(t.metadata,'\$.catalogExcluded')=1
        AND json_extract(t.metadata,'\$.relinkedTo') IS NULL
        AND $unused
    """);
    return [for (final row in rows) row['id'] as String];
  }

  Future<int> deleteOrphanTracks(List<String> ids) async {
    var removed = 0;
    await database.transaction((txn) async {
      for (var start = 0; start < ids.length; start += 500) {
        final chunk = jsonEncode(
          ids.sublist(start, (start + 500 > ids.length ? ids.length : start + 500)),
        );
        const matches = 'IN (SELECT value FROM json_each(?))';
        for (final table in [
          'local_source_tracks',
          'cloud_sync_seen',
          'downloads',
          'catalog_search',
        ]) {
          try {
            await txn.rawDelete(
              'DELETE FROM $table WHERE track_id $matches',
              [chunk],
            );
          } on DatabaseException {
            // A table that does not exist has nothing to remove.
          }
        }
        removed += await txn.rawDelete('DELETE FROM tracks WHERE id $matches', [
          chunk,
        ]);
      }
    });
    return removed;
  }

  /// What the person has with [ids]: plays, favorites and places in playlists.
  Future<({int plays, int favorites, int playlists})> usesOf(
    List<String> ids,
  ) async {
    final list = jsonEncode(ids);
    Future<int> count(String table) async =>
        (await database.rawQuery(
              'SELECT COUNT(*) AS n FROM $table WHERE track_id IN (SELECT value FROM json_each(?))',
              [list],
            )).single['n']
            as int;
    return (
      plays: await count('history'),
      favorites: await count('favorites'),
      playlists: await count('playlist_entries'),
    );
  }

  /// Takes songs that are not in their folder anymore out of the database,
  /// with their plays, favorites and places in playlists. One that is still
  /// available stays as it is. Returns how many left.
  Future<int> forgetTracks(List<String> ids) async {
    var removed = 0;
    await database.transaction((txn) async {
      final tables = (await txn.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table'",
      )).map((row) => row['name'] as String).toSet();
      final gone = {
        for (final row in await txn.rawQuery(
          "SELECT id FROM tracks WHERE json_extract(metadata,'\$.available')=0 AND id IN (SELECT value FROM json_each(?))",
          [jsonEncode(ids)],
        ))
          row['id'] as String,
      };
      if (gone.isEmpty) return;
      // The queue goes on from the same song.
      final queue = await txn.query('queue', orderBy: 'ordinal');
      if (queue.any((row) => gone.contains(row['track_id']))) {
        final playing =
            (await txn.query('playback')).firstOrNull?['current_index']
                as int? ??
            0;
        final kept = [
          for (final row in queue)
            if (!gone.contains(row['track_id'])) row['track_id'],
        ];
        final before = queue
            .take(playing.clamp(0, queue.length))
            .where((row) => !gone.contains(row['track_id']))
            .length;
        await txn.delete('queue');
        for (final (i, id) in kept.indexed) {
          await txn.insert('queue', {'ordinal': i, 'track_id': id});
        }
        await txn.update('playback', {
          'current_index': kept.isEmpty ? 0 : before.clamp(0, kept.length - 1),
        });
      }
      final all = gone.toList();
      const matches = 'IN (SELECT value FROM json_each(?))';
      for (var start = 0; start < all.length; start += 500) {
        final chunk = jsonEncode(all.skip(start).take(500).toList());
        if (tables.contains('outside_plays')) {
          // What other players reported stays, as a song out of the library.
          await txn.rawUpdate(
            "UPDATE OR REPLACE outside_plays SET track_id='' WHERE track_id $matches",
            [chunk],
          );
        }
        for (final table in [
          'history',
          'favorites',
          'playlist_entries',
          'scrobble_outbox',
          'offline_memberships',
          'media_cache',
          'loudness',
          'lastfm_favorite_outbox',
          'listenbrainz_feedback_outbox',
          'listenbrainz_loved',
          'local_source_tracks',
          'cloud_sync_seen',
          'downloads',
          'catalog_search',
          'track_stats',
        ]) {
          if (!tables.contains(table)) continue;
          await txn.rawDelete('DELETE FROM $table WHERE track_id $matches', [
            chunk,
          ]);
        }
        removed += await txn.rawDelete('DELETE FROM tracks WHERE id $matches', [
          chunk,
        ]);
      }
      favoritesVersion++;
    });
    return removed;
  }

  /// Sources that can be archived.
  Future<List<RepairSource>> repairSources() async {
    final cloud = await database.query('cloud_sources', orderBy: 'label');
    final local = await database.query('local_sources', orderBy: 'label');
    return [
      for (final row in cloud)
        RepairSource(
          id: row['id'] as String,
          label: row['label'] as String,
          local: false,
        ),
      for (final row in local)
        RepairSource(
          id: row['id'] as String,
          label: row['label'] as String,
          local: true,
        ),
    ];
  }

  /// Removes the source but keeps its tracks as files that are no longer
  /// available, so plays, favorites and playlists stay. Adding the source back
  /// and syncing finds the same tracks again.
  Future<int> archiveSource(RepairSource source) async {
    final ids = await removableSourceTracks(source.id, local: source.local);
    await database.transaction((txn) async {
      for (var start = 0; start < ids.length; start += 500) {
        await txn.rawUpdate(
          "UPDATE tracks SET metadata=json_set(metadata,'\$.available',json('false'),'\$.catalogExcluded',json('true')) WHERE id IN (SELECT value FROM json_each(?))",
          [jsonEncode(ids.sublist(start, (start + 500 > ids.length ? ids.length : start + 500)))],
        );
      }
      if (source.local) {
        await txn.delete(
          'local_source_tracks',
          where: 'source_id=?',
          whereArgs: [source.id],
        );
        await txn.delete(
          'local_sources',
          where: 'id=?',
          whereArgs: [source.id],
        );
      } else {
        await txn.delete(
          'cloud_sources',
          where: 'id=?',
          whereArgs: [source.id],
        );
      }
    });
    await rebuildCatalogIndex();
    return ids.length;
  }

  /// Makes the next sync of every source read all of its folders again.
  /// Plays, favorites and playlists are not touched.
  Future<int> requestFullSync() async {
    var removed = 0;
    await database.transaction((txn) async {
      removed = await txn.delete('sync_cursors');
      await txn.delete('cloud_sync_seen');
    });
    return removed;
  }

  Future<int> resetSyncCursor(String source) =>
      database.delete('sync_cursors', where: 'source=?', whereArgs: [source]);

  /// Writes the WAL back into the main file before closing, so the folder
  /// holds a complete music_time.db when the app is not running.
  Future<void> close() async {
    await covers.close();
    try {
      await database.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
    } catch (_) {
      /* Closing must not fail because of the checkpoint. */
    }
    await database.close();
  }

  Future<void> reconcileLocalSource(
    String source,
    Set<String> found,
    Set<String> missing,
    String summary,
  ) async {
    await database.transaction((txn) async {
      for (final membership in await txn.query(
        'local_source_tracks',
        where: 'source_id=?',
        whereArgs: [source],
      )) {
        final id = membership['track_id'] as String;
        await txn.update(
          'local_source_tracks',
          {'present': found.contains(id) ? 1 : 0},
          where: 'source_id=? AND track_id=?',
          whereArgs: [source, id],
        );
        if (found.contains(id) || missing.contains(id)) {
          final rows = await txn.query(
            'tracks',
            columns: ['metadata'],
            where: 'id=?',
            whereArgs: [id],
          );
          final metadata = jsonDecode(
            rows.single['metadata'] as String,
          ) as Map<String, dynamic>;
          metadata['available'] = found.contains(id);
          await txn.update(
            'tracks',
            {'metadata': jsonEncode(metadata)},
            where: 'id=?',
            whereArgs: [id],
          );
        }
      }
      await txn.update(
        'local_sources',
        {'sync_summary': summary},
        where: 'id=?',
        whereArgs: [source],
      );
    });
  }

  /// Tracks left out of a conversion review: excluded from the catalog, and
  /// the ones whose data already moved to a replacement. [archived] are the
  /// ones kept from a source that left the app: nothing is wrong with them.
  Future<({Set<String> excluded, Set<String> linked, Set<String> archived})>
  conversionState() async {
    Future<Set<String>> ids(String condition) async =>
        (await database.rawQuery('SELECT id FROM tracks WHERE $condition'))
            .map((row) => row['id'] as String)
            .toSet();
    return (
      excluded: await ids(r"json_extract(metadata,'$.catalogExcluded')=1"),
      linked: await ids(r"json_extract(metadata,'$.relinkedTo') IS NOT NULL"),
      archived: await ids(
        "json_extract(metadata,'\$.catalogExcluded')=1 AND CASE WHEN json_extract(metadata,'\$.driveId') IS NULL THEN id NOT IN (SELECT track_id FROM local_source_tracks) ELSE NOT EXISTS(SELECT 1 FROM cloud_sources s WHERE ${cloudAccountMatch('s.account', "json_extract(metadata,'\$.driveId')")} AND (json_extract(metadata,'\$.sourcePath')=s.folder OR substr(json_extract(metadata,'\$.sourcePath'),1,length(s.folder)+1)=s.folder||'/')) END",
      ),
    );
  }

  /// A compact copy of the whole database, taken before bulk changes.
  Future<void> copyDatabase(String target) =>
      database.execute('VACUUM INTO ?', [target]);

  /// Moves plays, favorites, playlists, the queue and manual edits from each
  /// key to its value, in one transaction. Audio files are not touched. With
  /// [hidePrevious], the keys leave the library in the same transaction.
  Future<void> relinkTracks(
    Map<String, String> replacements, {
    bool hidePrevious = false,
  }) async {
    await database.transaction((txn) async {
      final tables = (await txn.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table'",
      )).map((row) => row['name'] as String).toSet();
      for (final MapEntry(key: from, value: to) in replacements.entries) {
        final rows = await txn.query(
          'tracks',
          where: 'id IN (?,?)',
          whereArgs: [from, to],
        );
        final old = rows.where((row) => row['id'] == from).firstOrNull;
        final next = rows.where((row) => row['id'] == to).firstOrNull;
        if (old == null || next == null || from == to) continue;

        // Duplicated plays or memberships are dropped, never counted twice.
        for (final table in ['history', 'offline_memberships']) {
          final moved = await txn.rawUpdate(
            'UPDATE OR IGNORE $table SET track_id=? WHERE track_id=?',
            [to, from],
          );
          if (table == 'offline_memberships' && moved > 0) {
            await txn.insert('downloads', {
              'track_id': to,
            }, conflictAlgorithm: ConflictAlgorithm.ignore);
          }
          await txn.delete(table, where: 'track_id=?', whereArgs: [from]);
        }
        for (final table in [
          'favorites',
          'lastfm_favorite_outbox',
          'listenbrainz_feedback_outbox',
          'listenbrainz_loved',
        ]) {
          if (!tables.contains(table)) continue;
          await txn.rawUpdate(
            'UPDATE OR REPLACE $table SET track_id=? WHERE track_id=?',
            [to, from],
          );
        }
        for (final table in ['queue', 'scrobble_outbox']) {
          await txn.rawUpdate(
            'UPDATE $table SET track_id=? WHERE track_id=?',
            [to, from],
          );
        }
        await txn.rawUpdate(
          'UPDATE playlist_entries SET track_id=?, original_reference=NULL, reference_base=NULL, reference_drive=NULL, resolution_reason=NULL WHERE track_id=?',
          [to, from],
        );

        final before =
            jsonDecode(old['metadata'] as String) as Map<String, dynamic>;
        final after =
            jsonDecode(next['metadata'] as String) as Map<String, dynamic>;
        if (after['userOverride'] == null && before['userOverride'] != null) {
          after['userOverride'] = before['userOverride'];
        }
        if (before['libraryHidden'] == true) after['libraryHidden'] = true;
        if ((after['duration'] as num? ?? 0) <= 0) {
          after['duration'] = before['duration'] ?? 0;
        }
        before['relinkedTo'] = to;
        if (hidePrevious) before['libraryHidden'] = true;
        final keepCover = next['cover'] != null || next['cover_hash'] != null;
        final updated = <String, Object?>{
          'metadata': jsonEncode(after),
          'added_at': old['added_at'] ?? next['added_at'],
          if (!keepCover) 'cover': old['cover'],
          if (!keepCover) 'cover_hash': old['cover_hash'],
        };
        await txn.update('tracks', updated, where: 'id=?', whereArgs: [to]);
        await txn.update(
          'tracks',
          {'metadata': jsonEncode(before)},
          where: 'id=?',
          whereArgs: [from],
        );
        await txn.insert(
          'catalog_search',
          catalogProjection(decodeTrackRow({...next, ...updated})),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  Future<void> finishOneDriveFolder(
    String account,
    String folder,
    Set<String> seen,
  ) async {
    await database.rawUpdate(
      "UPDATE tracks SET metadata=json_set(metadata,'\$.catalogExcluded',json(CASE WHEN id IN (SELECT value FROM json_each(?)) THEN 'false' ELSE 'true' END),'\$.available',json(CASE WHEN id IN (SELECT value FROM json_each(?)) THEN 'true' ELSE 'false' END)) WHERE ${cloudAccountMatch("json_extract(metadata,'\$.driveId')", '?')} AND (?='' OR json_extract(metadata,'\$.sourcePath')=? OR substr(json_extract(metadata,'\$.sourcePath'),1,length(?)+1)=?||'/')",
      [
        jsonEncode(seen.toList()),
        jsonEncode(seen.toList()),
        account,
        account,
        folder,
        folder,
        folder,
        folder,
      ],
    );
  }
}

Track decodeTrackRow(Map<String, Object?> row, {bool applyUser = true}) {
  final metadata =
      jsonDecode(row['metadata'] as String? ?? '{}') as Map<String, dynamic>;
  final overrides = applyUser && metadata['userOverride'] is Map
      ? Map<String, dynamic>.from(metadata['userOverride'] as Map)
      : <String, dynamic>{};
  metadata.addAll(overrides);
  return Track(
    id: row['id'] as String,
    title: overrides['title'] as String? ?? row['title'] as String,
    artist: overrides['artist'] as String? ?? row['artist'] as String,
    album: overrides['album'] as String? ?? row['album'] as String,
    localPath: metadata['driveId'] == null ? row['path'] as String : null,
    driveId: metadata['driveId'] as String?,
    sourcePath: metadata['sourcePath'] as String? ?? '',
    fileName: metadata['fileName'] as String? ?? '',
    cloudTagsVersion: metadata['cloudTagsVersion'] as int? ?? 0,
    cloudCoverEmbedded: metadata['cloudCoverEmbedded'] as bool? ?? false,
    revision: metadata['revision'] as String? ?? '',
    available: metadata['available'] as bool? ?? true,
    libraryHidden: metadata['libraryHidden'] == true,
    itemId: metadata['itemId'] as String?,
    duration: Duration(milliseconds: metadata['duration'] as int? ?? 0),
    albumArtist: metadata['albumArtist'] as String? ?? '',
    genre: metadata['genre'] as String? ?? '',
    year: metadata['year'] as int?,
    trackNumber: metadata['trackNumber'] as int?,
    discNumber: metadata['discNumber'] as int?,
    cover: row['cover'] as Uint8List?,
    coverAvailable: row['has_cover'] == 1,
    artists: (metadata['artists'] as List? ?? []).cast<String>(),
    albumArtists: (metadata['albumArtists'] as List? ?? []).cast<String>(),
    genres: (metadata['genres'] as List? ?? []).cast<String>(),
    albumId: metadata['albumId'] as String? ?? '',
    edition: metadata['edition'] as String? ?? '',
    format: metadata['format'] as String? ?? '',
    sourceProvider: metadata['sourceProvider'] as String? ?? '',
    sourceAccount: metadata['sourceAccount'] as String? ?? '',
    addedAt: DateTime.tryParse(row['added_at'] as String? ?? ''),
  );
}

List<Track> decodeCatalogRows(List<Map<String, Object?>> rows) =>
    rows.map(decodeTrackRow).toList();

List<Map<String, Object?>> projectCatalogRows(
  List<Map<String, Object?>> rows,
) => rows.map((row) => catalogProjection(decodeTrackRow(row))).toList();

/// A cache or permanent copy left behind by a file that is no longer used.
class StaleOfflineFile {
  const StaleOfflineFile({
    required this.id,
    required this.title,
    required this.cacheBytes,
    required this.downloadBytes,
    required this.cached,
    required this.downloaded,
  });
  final String id, title;
  final int cacheBytes, downloadBytes;
  final bool cached, downloaded;
}

class RepairSource {
  const RepairSource({
    required this.id,
    required this.label,
    required this.local,
  });
  final String id;
  final String label;
  final bool local;
}

import 'dart:io';

import 'package:path/path.dart' as path;

import '../persistence/library_store.dart';

/// Saves a copy of the database beside it before a repair that removes or
/// hides data. Only the newest copy with this [prefix] is kept.
Future<String> backupBeforeRepair(
  LibraryStore store,
  String prefix, {
  Directory? copies,
  DateTime? at,
}) async {
  final folder = copies ?? Directory(path.dirname(store.database.path));
  final stamp = (at ?? DateTime.now()).millisecondsSinceEpoch;
  final target = path.join(folder.path, '$prefix$stamp.db');
  await store.copyDatabase(target);
  await for (final file in folder.list()) {
    final name = path.basename(file.path);
    if (file is File &&
        name.startsWith(prefix) &&
        name != path.basename(target)) {
      try {
        await file.delete();
      } on FileSystemException {
        // An older copy in use is only extra disk space.
      }
    }
  }
  return target;
}

const orphanCopyPrefix = 'music_time-antes-da-limpeza-';
const archiveCopyPrefix = 'music_time-antes-de-arquivar-';

/// Removes tracks that left their source and have no plays, favorites,
/// playlists, queue entry or offline copy. Returns the copy and the count.
Future<({String backup, int removed})> removeOrphans(
  LibraryStore store, {
  Directory? copies,
  DateTime? at,
}) async {
  final ids = await store.orphanTrackIds();
  if (ids.isEmpty) return (backup: '', removed: 0);
  final backup = await backupBeforeRepair(
    store,
    orphanCopyPrefix,
    copies: copies,
    at: at,
  );
  return (backup: backup, removed: await store.deleteOrphanTracks(ids));
}

const forgetCopyPrefix = 'music_time-antes-de-remover-musicas-';

/// Takes songs that were not found out of the database, with their data.
Future<({String backup, int removed})> forgetMissing(
  LibraryStore store,
  List<String> ids, {
  Directory? copies,
  DateTime? at,
}) async {
  if (ids.isEmpty) return (backup: '', removed: 0);
  final backup = await backupBeforeRepair(
    store,
    forgetCopyPrefix,
    copies: copies,
    at: at,
  );
  return (backup: backup, removed: await store.forgetTracks(ids));
}

/// Takes a source out of the app but keeps its tracks, plays and favorites.
Future<String> archiveSource(
  LibraryStore store,
  RepairSource source, {
  Directory? copies,
  DateTime? at,
}) async {
  final backup = await backupBeforeRepair(
    store,
    archiveCopyPrefix,
    copies: copies,
    at: at,
  );
  await store.archiveSource(source);
  return backup;
}

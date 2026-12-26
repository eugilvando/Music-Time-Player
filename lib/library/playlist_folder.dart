import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart' show ConflictAlgorithm;

import '../persistence/library_store.dart';
import 'm3u8.dart';
import 'playlist_batch_import.dart' show decodePlaylist;

/// What one synchronization did.
class PlaylistFolderReport {
  PlaylistFolderReport();
  int imported = 0, updated = 0, sent = 0, covers = 0, kept = 0;

  /// Playlists whose file left the folder: they stay in the app only.
  int detached = 0;

  /// File or playlist names that could not be read or written.
  final failed = <String>[];
  bool get changedLibrary =>
      imported + updated + covers + kept + detached > 0;
  bool get empty => !changedLibrary && sent == 0 && failed.isEmpty;
}

/// What a folder has, before anything is changed.
typedef PlaylistFolderPreview = ({
  int files,
  int alreadyHere,
  int covers,
  int onlyInApp,
});

class PlaylistFolderException implements Exception {
  const PlaylistFolderException(this.message);
  final String message;
}

/// Name of the file of a playlist: what Windows, OneDrive and Android accept.
String playlistFileName(String name) {
  var result = name
      .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1f]'), '_')
      .trim()
      .replaceFirst(RegExp(r'[. ]+$'), '');
  if (result.isEmpty) result = 'Playlist';
  if (RegExp(
    r'^(con|prn|aux|nul|com\d|lpt\d)$',
    caseSensitive: false,
  ).hasMatch(result)) {
    result = '_$result';
  }
  return result.length > 120 ? result.substring(0, 120).trim() : result;
}

class _FolderFile {
  _FolderFile(this.path, this.stamp);
  final String path;

  /// Size and date: an equal stamp means that the file was not touched.
  final String stamp;
  late final String base = p.basenameWithoutExtension(path);
  late final String key = p.basename(path).toLowerCase();
}

class _Playlist {
  _Playlist(this.id, this.name, this.cover);
  final int id;
  final String name;

  /// Changes with the cover; empty without one.
  final String cover;
  final items = <String>[];
  String get digest => _digest(name, items);
}

String _digest(String name, Iterable<String> items) =>
    sha256.convert(utf8.encode([name, ...items].join('\n'))).toString();

/// A playlist's file and its picture, taken from the folder.
class RemovedPlaylistFiles {
  const RemovedPlaylistFiles._(this._row, this._files, this.pictureLeft);
  final Map<String, Object?> _row;
  final List<(String, Uint8List, DateTime)> _files;

  /// The picture could not be deleted.
  final bool pictureLeft;
}

/// Keeps the playlists of the app and the M3U8 files of a folder equal, in
/// both directions. In a OneDrive folder, that is how they reach the phone:
/// the OneDrive app of the computer sends and receives the files.
///
/// Nothing is lost silently: a playlist changed on both sides keeps the
/// version of the folder and a copy of the one in the app, and a file that
/// left the folder never deletes a playlist.
class PlaylistFolder extends ChangeNotifier {
  PlaylistFolder({
    required this.store,
    required this.folder,
    required this.sendNew,
    this.shrinkCover,
    this.canRun,
    this.onChanged,
  });
  final LibraryStore store;

  /// The chosen folder, or null while there is none.
  final String? Function() folder;

  /// Playlists created in the app also go to the folder.
  final bool Function() sendNew;

  /// Turns a picture file into a cover small enough for the library.
  final Future<Uint8List?> Function(Uint8List bytes)? shrinkCover;
  final bool Function()? canRun;

  /// Called when playlists or covers of the app changed.
  final VoidCallback? onChanged;

  static const extensions = {'.m3u8', '.m3u'};
  static const pictures = ['.jpg', '.jpeg', '.png', '.webp'];

  bool running = false, _again = false, _closed = false;
  PlaylistFolderReport? last;

  /// What the panel says. A check made by itself seconds after a change finds
  /// nothing new, and must not erase what the change did.
  PlaylistFolderReport? shown;
  DateTime? shownAt;

  /// The current check was not asked for by the person.
  bool quiet = false;
  String? error;

  /// How both sides are since the last check: playlists with a file in the
  /// folder and playlists that are only in the app.
  ({int both, int onlyInApp})? totals;

  /// The file being read now, for a long check.
  final step = ValueNotifier<({int done, int total, String name})?>(null);
  Timer? _timer;
  StreamSubscription<FileSystemEvent>? _watch;
  String? _watched;

  /// Follows the folder and the playlists of the app from now on.
  void start() {
    store.playlistsVersion.addListener(_soon);
    _follow();
    schedule(const Duration(seconds: 6));
  }

  void _soon() {
    if (!running) schedule(const Duration(seconds: 3));
  }

  void schedule([Duration delay = const Duration(seconds: 3)]) {
    _timer?.cancel();
    if (_closed || folder() == null) return;
    _timer = Timer(delay, () => unawaited(sync(quiet: true)));
  }

  /// Follows changes made outside the app, such as a playlist that came from
  /// the phone. Where the system cannot tell, the next opening finds them.
  void _follow() {
    final path = folder();
    if (path == _watched) return;
    _watch?.cancel();
    _watch = null;
    _watched = path;
    if (path == null) return;
    try {
      _watch = Directory(path).watch().listen(
        (event) {
          final type = p.extension(event.path).toLowerCase();
          if (extensions.contains(type) || pictures.contains(type)) _soon();
        },
        onError: (_) => _watched = null,
        cancelOnError: true,
      );
    } catch (_) {
      _watched = null;
    }
  }

  @override
  void dispose() {
    _closed = true;
    _timer?.cancel();
    _watch?.cancel();
    store.playlistsVersion.removeListener(_soon);
    super.dispose();
  }

  Future<void> _table() => store.database.execute(
    'CREATE TABLE IF NOT EXISTS playlist_files(file TEXT PRIMARY KEY,path TEXT NOT NULL,playlist_id INTEGER,name TEXT NOT NULL DEFAULT \'\',stamp TEXT NOT NULL DEFAULT \'\',digest TEXT NOT NULL DEFAULT \'\',cover_stamp TEXT NOT NULL DEFAULT \'\',cover_app TEXT NOT NULL DEFAULT \'\',cover_ours INTEGER NOT NULL DEFAULT 0)',
  );
  /// Counts the changes of each cover. Comparing the pictures themselves read
  /// all of them from the disk, several times in each synchronization.
  Future<void> _marks() async {
    await store.database.execute(
      'CREATE TABLE IF NOT EXISTS playlist_cover_marks(playlist_id INTEGER PRIMARY KEY,n INTEGER NOT NULL)',
    );
    await store.database.execute(
      'CREATE TRIGGER IF NOT EXISTS playlist_cover_changed AFTER UPDATE OF cover ON playlists BEGIN '
      'INSERT OR REPLACE INTO playlist_cover_marks VALUES(new.id,COALESCE((SELECT n FROM playlist_cover_marks WHERE playlist_id=new.id),0)+1); END',
    );
  }

  static const _markColumn =
      "CASE WHEN p.cover IS NULL THEN '' ELSE 'v'||COALESCE(m.n,0)||':'||length(p.cover) END AS mark";
  static const _markFrom =
      'FROM playlists p LEFT JOIN playlist_cover_marks m ON m.playlist_id=p.id';

  Future<void> _skipTable() => store.database.execute(
    'CREATE TABLE IF NOT EXISTS playlist_files_skip(playlist_id INTEGER PRIMARY KEY)',
  );

  Future<List<_Playlist>> _playlists() async {
    await _marks();
    final result = <int, _Playlist>{};
    for (final row in await store.database.rawQuery(
      'SELECT p.id,p.name,$_markColumn $_markFrom ORDER BY p.id',
    )) {
      final id = row['id'] as int;
      result[id] = _Playlist(id, row['name'] as String, row['mark'] as String);
    }
    for (final row in await store.database.rawQuery(
      "SELECT playlist_id,COALESCE(track_id,'?'||original_reference) AS item FROM playlist_entries ORDER BY playlist_id,ordinal,id",
    )) {
      result[row['playlist_id']]?.items.add('${row['item']}');
    }
    return result.values.toList();
  }

  Future<(List<_FolderFile>, Map<String, _FolderFile>)> _files(
    String path,
  ) async {
    final directory = Directory(path);
    if (!await directory.exists()) {
      throw const PlaylistFolderException(
        'A pasta de playlists não foi encontrada.',
      );
    }
    final lists = <_FolderFile>[];
    final covers = <String, _FolderFile>{};
    await for (final entity in directory.list(followLinks: false)) {
      if (entity is! File) continue;
      final name = p.basename(entity.path);
      if (name.startsWith('.') || name.startsWith('~')) continue;
      final type = p.extension(name).toLowerCase();
      final list = extensions.contains(type);
      if (!list && !pictures.contains(type)) continue;
      final stat = await entity.stat();
      final file = _FolderFile(
        entity.path,
        '${stat.size}|${stat.modified.millisecondsSinceEpoch}',
      );
      if (list) {
        lists.add(file);
      } else {
        final key = file.base.toLowerCase();
        final known = covers[key];
        int rank(_FolderFile f) =>
            pictures.indexOf(p.extension(f.path).toLowerCase());
        if (known == null || rank(file) < rank(known)) covers[key] = file;
      }
    }
    lists.sort((a, b) => a.key.compareTo(b.key));
    return (lists, covers);
  }

  /// Compares without changing anything, for the first time.
  Future<PlaylistFolderPreview> preview(String path) async {
    final (files, covers) = await _files(path);
    final names = {
      for (final list in await _playlists())
        playlistFileName(list.name).toLowerCase(),
    };
    final bases = {for (final file in files) file.base.toLowerCase()};
    return (
      files: files.length,
      alreadyHere: bases.where(names.contains).length,
      covers: bases.where(covers.containsKey).length,
      onlyInApp: names.where((name) => !bases.contains(name)).length,
    );
  }

  /// Forgets the links with the previous folder. Neither the files nor the
  /// playlists are removed.
  Future<void> reset({bool sendExisting = true}) async {
    await _table();
    await _skipTable();
    await store.database.delete('playlist_files');
    await store.database.delete('playlist_files_skip');
    if (!sendExisting) {
      final path = folder();
      final bases = path == null
          ? const <String>{}
          : {
              for (final file in (await _files(path)).$1)
                file.base.toLowerCase(),
            };
      for (final list in await _playlists()) {
        if (!bases.contains(playlistFileName(list.name).toLowerCase())) {
          await _skip(list.id);
        }
      }
    }
    last = null;
    totals = null;
    shown = null;
    shownAt = null;
    error = null;
    _follow();
    notifyListeners();
  }

  Future<void> _skip(int id) => store.database.rawInsert(
    'INSERT OR IGNORE INTO playlist_files_skip(playlist_id) VALUES(?)',
    [id],
  );

  /// The files linked to playlists, by playlist.
  Future<Map<int, String>> linked() async {
    await _table();
    return {
      for (final row in await store.database.query(
        'playlist_files',
        where: 'playlist_id IS NOT NULL',
      ))
        row['playlist_id'] as int: row['path'] as String,
    };
  }

  /// Sends one playlist that stays only in the app.
  Future<void> send(int id) async {
    await _skipTable();
    await store.database.delete(
      'playlist_files_skip',
      where: 'playlist_id=?',
      whereArgs: [id],
    );
    _forced.add(id);
    await sync();
  }

  final _forced = <int>{};

  /// Removes a playlist's file and the picture with the same name beside it,
  /// whoever put it there, when the person asked for it together with the
  /// playlist. Returns what left, for [putBack].
  Future<RemovedPlaylistFiles?> removeFile(int id) async {
    await _table();
    final row = (await store.database.query(
      'playlist_files',
      where: 'playlist_id=?',
      whereArgs: [id],
    )).firstOrNull;
    if (row == null) return null;
    final file = File(row['path'] as String);
    final base = p.basenameWithoutExtension(file.path).toLowerCase();
    final beside = <File>[];
    var shared = false;
    if (await file.parent.exists()) {
      await for (final entity in file.parent.list(followLinks: false)) {
        if (entity is! File || p.equals(entity.path, file.path)) continue;
        if (p.basenameWithoutExtension(entity.path).toLowerCase() != base) {
          continue;
        }
        final type = p.extension(entity.path).toLowerCase();
        if (pictures.contains(type)) beside.add(entity);
        // Another playlist with this name still uses the picture.
        if (extensions.contains(type)) shared = true;
      }
    }
    final gone = <(String, Uint8List, DateTime)>[];
    Future<void> remove(File file) async {
      final kept = (
        file.path,
        await file.readAsBytes(),
        await file.lastModified(),
      );
      await file.delete();
      gone.add(kept);
    }

    if (await file.exists()) await remove(file);
    var left = false;
    if (!shared) {
      for (final cover in beside) {
        try {
          await remove(cover);
        } catch (_) {
          // In use or without permission: the playlist leaves all the same.
          left = true;
        }
      }
    }
    await store.database.delete(
      'playlist_files',
      where: 'playlist_id=?',
      whereArgs: [id],
    );
    return RemovedPlaylistFiles._(row, gone, left);
  }

  /// Brings back what [removeFile] took, as it was. A file made in the
  /// meantime with the same name is not replaced.
  Future<void> putBack(Iterable<RemovedPlaylistFiles> removed) async {
    await _table();
    for (final one in removed) {
      var whole = true;
      for (final (path, bytes, modified) in one._files) {
        final file = File(path);
        if (await file.exists()) {
          whole = false;
          continue;
        }
        await file.writeAsBytes(bytes, flush: true);
        await file.setLastModified(modified);
      }
      if (!whole) continue;
      await store.database.insert(
        'playlist_files',
        one._row,
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
  }

  Future<PlaylistFolderReport?> sync({bool quiet = false}) async {
    if (_closed || folder() == null) return null;
    if (running) {
      _again = true;
      return null;
    }
    if (canRun?.call() == false) {
      schedule(const Duration(seconds: 30));
      return null;
    }
    running = true;
    this.quiet = quiet;
    error = null;
    notifyListeners();
    PlaylistFolderReport? report;
    try {
      _follow();
      report = await _sync(folder()!);
      last = report;
      totals = await _count();
      final now = DateTime.now();
      final recent =
          shown?.empty == false &&
          now.difference(shownAt!) < const Duration(minutes: 2);
      if (!quiet || !report.empty || !recent) {
        shown = report;
        shownAt = now;
      }
    } on PlaylistFolderException catch (failure) {
      error = failure.message;
    } catch (_) {
      error = 'Não foi possível sincronizar as playlists.';
    } finally {
      running = false;
      if (!_closed) step.value = null;
    }
    if (_closed) return report;
    if (report?.changedLibrary == true) onChanged?.call();
    notifyListeners();
    if (_again) {
      _again = false;
      schedule();
    }
    return report;
  }

  Future<({int both, int onlyInApp})> _count() async {
    final ids = {for (final list in await _playlists()) list.id};
    final linked = {
      for (final row in await store.database.query(
        'playlist_files',
        columns: ['playlist_id'],
        where: 'playlist_id IS NOT NULL',
      ))
        if (ids.contains(row['playlist_id'])) row['playlist_id'] as int,
    };
    return (both: linked.length, onlyInApp: ids.length - linked.length);
  }

  Future<PlaylistFolderReport> _sync(String path) async {
    final report = PlaylistFolderReport();
    await _table();
    await _skipTable();
    final db = store.database;
    final (files, covers) = await _files(path);
    final lists = {for (final list in await _playlists()) list.id: list};
    final rows = {
      for (final row in await db.query('playlist_files'))
        row['file'] as String: row,
    };
    // A folder that went empty at once is a drive that is not ready, not the
    // person deleting every playlist.
    if (files.isEmpty &&
        rows.values.where((r) => r['playlist_id'] != null).length > 1) {
      throw const PlaylistFolderException(
        'A pasta de playlists está vazia. Confira se o OneDrive terminou de carregar.',
      );
    }
    final present = {for (final file in files) file.key: file};
    final taken = {
      for (final row in rows.values)
        if (present.containsKey(row['file']) &&
            lists.containsKey(row['playlist_id']))
          row['playlist_id'] as int,
    };
    /// What is new or changed is read together: preparing the library for
    /// each file took the memory of the whole library every time.
    final ready = <String, PlaylistImportReport>{};
    Future<void> prepare(Iterable<_FolderFile> wanted) async {
      final texts = <({String key, String content, String filePath})>[];
      for (final file in wanted) {
        try {
          final bytes = await File(file.path).readAsBytes();
          if (bytes.length > 16 * 1024 * 1024) continue;
          final text = p.extension(file.path).toLowerCase() == '.m3u'
              ? decodePlaylist(bytes)
              : utf8.decode(bytes, allowMalformed: true);
          if (_noEntries(text)) {
            ready[file.key] = PlaylistImportReport([], name: _label(text));
          } else {
            texts.add((key: file.key, content: text, filePath: file.path));
          }
        } on FileSystemException {
          // Still being downloaded or in use: reported when its turn comes.
        }
      }
      if (texts.isEmpty) return;
      final catalog = await store.loadTracks(
        includeCovers: false,
        includeHidden: true,
      );
      final drives = {
        for (final track in catalog)
          if (track.provider == 'onedrive') ?track.driveId,
      };
      final reports = await compute(parsePlaylistsInBackground, (
        files: [
          for (final t in texts) (content: t.content, filePath: t.filePath),
        ],
        tracks: catalog,
        drive: drives.length == 1 ? drives.single : null,
      ));
      for (var i = 0; i < texts.length; i++) {
        final report = reports[i];
        if (report != null) ready[texts[i].key] = report;
      }
    }

    await prepare([
      for (final file in files)
        if (rows[file.key]?['stamp'] != file.stamp) file,
    ]);
    Future<PlaylistImportReport> read(_FolderFile file) async {
      if (!ready.containsKey(file.key)) await prepare([file]);
      return ready[file.key] ??
          (throw const FormatException('Invalid or unsupported playlist'));
    }

    /// The name inside the file only wins when the file name is that same
    /// name with the characters that files do not accept replaced.
    String nameOf(_FolderFile file, PlaylistImportReport content) {
      final label = content.name?.trim() ?? '';
      return label.isNotEmpty &&
              playlistFileName(label).toLowerCase() == file.base.toLowerCase()
          ? label
          : file.base.trim();
    }

    List<String> itemsOf(PlaylistImportReport content) => [
      for (final entry in content.entries)
        entry.trackId ?? '?${entry.reference}',
    ];

    Future<void> remember(
      _FolderFile file,
      int? id,
      String name,
      String digest, {
      Map<String, Object?>? from,
    }) => db.rawInsert(
      'INSERT OR REPLACE INTO playlist_files(file,path,playlist_id,name,stamp,digest,cover_stamp,cover_app,cover_ours) VALUES(?,?,?,?,?,?,?,?,?)',
      [
        file.key,
        file.path,
        id,
        name,
        file.stamp,
        digest,
        from?['cover_stamp'] ?? '',
        from?['cover_app'] ?? '',
        from?['cover_ours'] ?? 0,
      ],
    );

    Future<void> write(_Playlist list, File target) async {
      final ids = {
        for (final track in await store.playlistEntries(list.id))
          track['id'] as String: store.trackFromRow(track),
      };
      final text = exportPlaylistOccurrences(
        list.name,
        await store.playlistOccurrences(list.id),
        ids,
        target.path,
      );
      // Whole or nothing: OneDrive never sees a file by half.
      final draft = File(
        p.join(p.dirname(target.path), '~${p.basename(target.path)}.tmp'),
      );
      await draft.writeAsString(text, flush: true);
      await draft.rename(target.path);
    }

    Future<_FolderFile> stamped(String path) async {
      final stat = await File(path).stat();
      return _FolderFile(
        path,
        '${stat.size}|${stat.modified.millisecondsSinceEpoch}',
      );
    }

    /// A file that still points to the songs from before a conversion gets
    /// the paths of now, so the phone finds them too.
    Future<void> renew(
      _FolderFile file,
      int id,
      String name,
      String digest,
      PlaylistImportReport content, {
      Map<String, Object?>? from,
    }) async {
      if (!content.entries.any((entry) => entry.converted)) return;
      await write(_Playlist(id, name, ''), File(file.path));
      await remember(await stamped(file.path), id, name, digest, from: from);
      report.sent++;
    }

    /// Puts the file in the playlist; when both changed, the one of the app
    /// stays as a copy that is not sent.
    Future<void> receive(
      _FolderFile file,
      _Playlist list,
      PlaylistImportReport content, {
      required bool conflict,
      Map<String, Object?>? from,
    }) async {
      final name = nameOf(file, content), items = itemsOf(content);
      final digest = _digest(name, items);
      if (digest != list.digest) {
        if (conflict && !listEquals(items, list.items)) {
          await _skip(await store.copyPlaylist(list.id, '${list.name} (app)'));
          report.kept++;
        }
        await store.replacePlaylist(list.id, name, content);
        report.updated++;
      }
      await remember(file, list.id, name, digest, from: from);
      await renew(file, list.id, name, digest, content, from: from);
    }

    /// A playlist with the name of the file that is not linked to another.
    _Playlist? twinOf(_FolderFile file) => lists.values
        .where(
          (l) =>
              !taken.contains(l.id) &&
              playlistFileName(l.name).toLowerCase() ==
                  file.base.toLowerCase(),
        )
        .firstOrNull;

    Future<void> bring(
      _FolderFile file,
      String name,
      PlaylistImportReport content,
    ) async {
      final id = await store.importReviewedPlaylist(name, content);
      // The app may have numbered it, when the name was already in use.
      final given =
          (await store.database.query(
                'playlists',
                columns: ['name'],
                where: 'id=?',
                whereArgs: [id],
              )).single['name']
              as String;
      taken.add(id);
      final digest = _digest(given, itemsOf(content));
      await remember(file, id, given, digest);
      await renew(file, id, given, digest, content);
      report.imported++;
    }

    final gone = [
      for (final row in rows.values)
        if (!present.containsKey(row['file'])) row,
    ];

    // Files: new, renamed or changed in the folder; playlists changed here.
    for (final (i, file) in files.indexed) {
      if (!_closed) {
        step.value = (done: i, total: files.length, name: file.base);
      }
      try {
        final row = rows[file.key];
        if (row == null) {
          final content = await read(file);
          final name = nameOf(file, content);
          // The same songs of a file that disappeared: it was renamed.
          final before = gone
              .where(
                (r) =>
                    r['playlist_id'] != null &&
                    lists.containsKey(r['playlist_id']) &&
                    _digest(r['name'] as String, itemsOf(content)) ==
                        r['digest'],
              )
              .firstOrNull;
          if (before != null) {
            gone.remove(before);
            await db.delete(
              'playlist_files',
              where: 'file=?',
              whereArgs: [before['file']],
            );
            final list = lists[before['playlist_id']]!;
            taken.add(list.id);
            await receive(
              file,
              list,
              content,
              conflict: list.digest != before['digest'],
              from: before,
            );
            continue;
          }
          final twin = twinOf(file);
          if (twin != null) {
            taken.add(twin.id);
            await receive(file, twin, content, conflict: true);
          } else {
            await bring(file, name, content);
          }
          continue;
        }
        final id = row['playlist_id'] as int?;
        final touched = row['stamp'] != file.stamp;
        if (id == null) {
          // Its playlist was removed from the app: only a new version of the
          // file brings it back.
          if (!touched) continue;
          final content = await read(file);
          final name = nameOf(file, content);
          final digest = _digest(name, itemsOf(content));
          if (digest == row['digest']) {
            await remember(file, null, name, digest);
          } else {
            await bring(file, name, content);
          }
          continue;
        }
        final list = lists[id];
        if (list == null) {
          // Restored from a backup, it has another number: found by its name.
          final twin = twinOf(file);
          if (twin != null) {
            taken.add(twin.id);
            await receive(
              file,
              twin,
              await read(file),
              conflict: true,
              from: row,
            );
            continue;
          }
          await remember(
            touched ? _FolderFile(file.path, '') : file,
            null,
            row['name'] as String,
            row['digest'] as String,
          );
          continue;
        }
        final mine = list.digest != row['digest'];
        if (touched) {
          final content = await read(file);
          final same =
              _digest(nameOf(file, content), itemsOf(content)) ==
              row['digest'];
          if (!same || !mine) {
            await receive(file, list, content, conflict: mine, from: row);
            continue;
          }
        }
        if (!mine) continue;
        // Changed in the app: the file follows it, with its name.
        var target = file.path;
        final wanted = playlistFileName(list.name);
        if (wanted != file.base) {
          target = p.join(path, '$wanted${p.extension(file.path)}');
          final key = p.basename(target).toLowerCase();
          if (key != file.key && present.containsKey(key)) {
            throw const FormatException('Two playlists with the same name');
          }
          await File(file.path).rename(target);
          final cover = covers.remove(file.base.toLowerCase());
          if (cover != null) {
            final moved = p.join(path, '$wanted${p.extension(cover.path)}');
            await File(cover.path).rename(moved);
            covers[wanted.toLowerCase()] = _FolderFile(moved, cover.stamp);
          }
          await db.delete(
            'playlist_files',
            where: 'file=?',
            whereArgs: [file.key],
          );
          present.remove(file.key);
        }
        await write(list, File(target));
        final written = await stamped(target);
        present[written.key] = written;
        await remember(written, list.id, list.name, list.digest, from: row);
        report.sent++;
      } catch (_) {
        report.failed.add(file.base);
      }
    }

    // A file that left the folder: its playlist stays in the app only.
    for (final row in gone) {
      await db.delete(
        'playlist_files',
        where: 'file=?',
        whereArgs: [row['file']],
      );
      final id = row['playlist_id'] as int?;
      if (id != null && lists.containsKey(id)) {
        await _skip(id);
        report.detached++;
      }
    }

    // Playlists that never went to the folder.
    final skipped = {
      for (final row in await db.query('playlist_files_skip'))
        row['playlist_id'] as int,
    };
    final sendAll = sendNew();
    final names = {
      for (final file in present.values) file.base.toLowerCase(),
    };
    for (final list in await _playlists()) {
      if (taken.contains(list.id) ||
          skipped.contains(list.id) ||
          !sendAll && !_forced.contains(list.id)) {
        continue;
      }
      try {
        final wanted = playlistFileName(list.name);
        var base = wanted, suffix = 2;
        while (names.contains(base.toLowerCase())) {
          base = '$wanted (${suffix++})';
        }
        final target = p.join(path, '$base.m3u8');
        await write(list, File(target));
        names.add(base.toLowerCase());
        // The name of the file is the name of the playlist on both sides.
        if (base != wanted) await store.renamePlaylist(list.id, base);
        final name = base == wanted ? list.name : base;
        final file = await stamped(target);
        await remember(file, list.id, name, _digest(name, list.items));
        report.sent++;
      } catch (_) {
        report.failed.add(list.name);
      }
    }
    _forced.clear();
    await _covers(path, covers, report);
    return report;
  }

  /// The picture with the name of the playlist, beside its file, is its
  /// cover. One chosen in the app is written there when there is none.
  Future<void> _covers(
    String path,
    Map<String, _FolderFile> covers,
    PlaylistFolderReport report,
  ) async {
    final db = store.database;
    final lists = {for (final list in await _playlists()) list.id: list};
    for (final row in await db.query(
      'playlist_files',
      where: 'playlist_id IS NOT NULL',
    )) {
      final list = lists[row['playlist_id']];
      if (list == null) continue;
      final base = p.basenameWithoutExtension(row['path'] as String);
      final picture = covers[base.toLowerCase()];
      final mine = list.cover != row['cover_app'];
      Future<void> keep(String stamp, String cover, bool ours) => db.update(
        'playlist_files',
        {
          'cover_stamp': stamp,
          'cover_app': cover,
          'cover_ours': ours ? 1 : 0,
        },
        where: 'file=?',
        whereArgs: [row['file']],
      );
      try {
        if (picture != null &&
            picture.stamp != row['cover_stamp'] &&
            shrinkCover != null) {
          final file = File(picture.path);
          if (await file.length() > 30 * 1024 * 1024) {
            throw const FormatException('Picture too large');
          }
          final bytes = await file.readAsBytes();
          // The one the app wrote, with another date.
          if (row['cover_ours'] == 1 &&
              listEquals(bytes, await store.playlistCover(list.id))) {
            await keep(picture.stamp, list.cover, true);
            continue;
          }
          final cover = await shrinkCover!(bytes);
          if (cover == null) throw const FormatException('Invalid picture');
          await store.setPlaylistCover(list.id, cover);
          await keep(picture.stamp, await _coverMark(list.id), false);
          report.covers++;
        } else if (mine &&
            list.cover.isNotEmpty &&
            (picture == null || row['cover_ours'] == 1)) {
          final target = File(p.join(path, '$base.png'));
          final bytes = await store.playlistCover(list.id);
          await target.writeAsBytes(bytes!, flush: true);
          if (picture != null && !p.equals(picture.path, target.path)) {
            await File(picture.path).delete();
          }
          final stat = await target.stat();
          await keep(
            '${stat.size}|${stat.modified.millisecondsSinceEpoch}',
            list.cover,
            true,
          );
        } else if (mine) {
          await keep(
            row['cover_stamp'] as String,
            list.cover,
            row['cover_ours'] == 1,
          );
        }
      } catch (_) {
        report.failed.add(p.basename(picture?.path ?? base));
        // Tried again only when the picture changes.
        if (picture != null) await keep(picture.stamp, list.cover, false);
      }
    }
  }

  Future<(File, String)?> _pictureOf(int id) async {
    final row = (await store.database.query(
      'playlist_files',
      where: 'playlist_id=?',
      whereArgs: [id],
      limit: 1,
    )).firstOrNull;
    if (row == null || row['cover_ours'] == 1) return null;
    final base = p.withoutExtension(row['path'] as String);
    for (final type in ['png', 'jpg', 'jpeg', 'webp']) {
      final file = File('$base.$type');
      final stat = await file.stat();
      if (stat.type == FileSystemEntityType.file) {
        return (file, '${stat.size}|${stat.modified.millisecondsSinceEpoch}');
      }
    }
    return null;
  }

  /// The picture the person put beside the file of a playlist.
  Future<Uint8List?> ownPicture(int id) async {
    try {
      return await (await _pictureOf(id))?.$1.readAsBytes();
    } catch (_) {
      return null;
    }
  }

  /// The person let the app write over that picture.
  Future<void> takePicture(int id) async {
    final found = await _pictureOf(id);
    if (found == null) return;
    await store.database.update(
      'playlist_files',
      {'cover_ours': 1, 'cover_stamp': found.$2},
      where: 'playlist_id=?',
      whereArgs: [id],
    );
  }

  Future<String> _coverMark(int id) async =>
      (await store.database.rawQuery(
            'SELECT $_markColumn $_markFrom WHERE p.id=?',
            [id],
          )).single['mark']
          as String;

  static bool _noEntries(String text) => !const LineSplitter()
      .convert(text.replaceFirst('\uFEFF', ''))
      .any((line) => line.trim().isNotEmpty && !line.trim().startsWith('#'));

  static String? _label(String text) => const LineSplitter()
      .convert(text)
      .where((line) => line.startsWith('#PLAYLIST:'))
      .firstOrNull
      ?.substring(10)
      .trim();
}

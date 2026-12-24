import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import '../domain/ports.dart';
import '../domain/track.dart';
import '../persistence/library_store.dart';
import 'media_cache.dart';
import '../library/file_availability.dart';
import '../sources/source_health.dart';

class DownloadManager extends ChangeNotifier
    implements MediaSourceResolver, AuthenticatedMediaResolver {
  @override
  Future<Map<String, String>> mediaHeaders(Track track, Uri uri) =>
      uri.scheme == 'file' ? Future.value({}) : getMediaHeaders(track, uri);
  Future<Map<String, String>> getMediaHeaders(Track track, Uri uri) =>
      remote is AuthenticatedMediaResolver
      ? (remote as AuthenticatedMediaResolver).mediaHeaders(track, uri)
      : Future.value({});
  @override
  bool allowsInsecureMedia(Uri uri) => allowedMediaUri(remote, uri);
  DownloadManager(
    this.store,
    this.remote, {
    http.Client? client,
    this.directory,
    this.cache,
  }) : client = client ?? http.Client();
  final LibraryStore store;
  final MediaSourceResolver remote;
  final http.Client client;
  final Future<Directory> Function()? directory;
  final MediaCache? cache;
  bool offlineOnly = false;

  /// Which sources answer. Without it every source is always asked.
  SourceHealth? health;
  Future<Directory> dataDirectory() async {
    if (directory != null) return directory!();
    final support = await getApplicationSupportDirectory();
    return Directory(path.join(support.path, 'offline'));
  }

  bool running = false, _disposed = false;
  bool suspended = false;
  bool maintaining = false;
  bool _processRequested = false;
  final cancelled = <String>{};
  String? current;
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> select(String selection, List<Track> tracks) async {
    await store.selectOffline(selection, tracks);
    await process();
  }

  Future<void> pause(String id) async {
    cancelled.add(id);
    await store.updateDownload(id, 'paused');
    _notify();
  }

  Future<void> retry(String id) async {
    cancelled.remove(id);
    await store.updateDownload(id, 'pending');
    await process();
  }

  Future<void> unselect(String selection) async {
    final ids = await store.removeOfflineSelection(selection);
    final tasks = await store.downloadTasks(includeCovers: false);
    final directory = (await dataDirectory()).path;
    for (final id in ids) {
      cancelled.add(id);
      final task = tasks.where((row) => row['id'] == id).firstOrNull;
      final downloaded = task?['download_path'] as String?;
      final expected = path.join(
        directory,
        '${sha256.convert(utf8.encode(id))}.audio',
      );
      if (downloaded != null &&
          path.equals(path.normalize(downloaded), path.normalize(expected))) {
        final file = File(downloaded);
        if (await file.exists()) await file.delete();
      }
      await store.updateDownload(id, 'removed');
    }
    _notify();
  }

  static String _pathKey(String value) =>
      value.replaceAll('\\', '/').toLowerCase();

  Future<Set<String>> _localPathKeys() async => (await store.database.query(
    'tracks',
    columns: ['path'],
  )).map((r) => _pathKey(r['path'] as String? ?? '')).toSet();

  /// With [row], [localPaths] and [updateRows] a caller removing many tracks
  /// loads the tasks and the local paths once and updates the rows in a batch.
  Future<void> removePermanentTrack(
    String id, {
    Map<String, Object?>? row,
    Set<String>? localPaths,
    bool updateRows = true,
  }) async {
    if (current == id || cache?.pinned == id || maintaining) {
      throw StateError('Faixa em uso');
    }
    if (row == null) {
      final rows = await store.downloadTasks(includeCovers: false);
      row = rows.where((r) => r['id'] == id).firstOrNull;
    }
    if (row == null || row['status'] != 'complete') return;
    final source = row['path'] as String?;
    final downloaded = row['download_path'] as String?;
    if (source != null &&
        downloaded != null &&
        path.equals(
          path.normalize(path.absolute(source)),
          path.normalize(path.absolute(downloaded)),
        )) {
      if (updateRows) {
        await store.removeOfflineTrackReferences(id);
        await store.updateDownload(id, 'removed');
        _notify();
      }
      return;
    }
    final root = path.normalize(path.absolute((await dataDirectory()).path));
    if (await FileSystemEntity.type(root, followLinks: false) !=
        FileSystemEntityType.directory) {
      throw StateError('Diretório gerenciado inválido');
    }
    final expected = path.join(
      root,
      '${sha256.convert(utf8.encode(id))}.audio',
    );
    final actual = row['download_path'] as String?;
    if (actual == null ||
        !path.equals(path.normalize(path.absolute(actual)), expected)) {
      throw StateError('Arquivo fora do diretório gerenciado');
    }
    // Never follow a substituted link or delete a source file.
    final type = await FileSystemEntity.type(expected, followLinks: false);
    if (type != FileSystemEntityType.notFound &&
        type != FileSystemEntityType.file) {
      throw StateError('Arquivo gerenciado inválido');
    }
    final original = row['path'] as String?;
    if (original != null &&
        path.equals(path.normalize(path.absolute(original)), expected)) {
      throw StateError('Arquivo original preservado');
    }
    final isOriginal = localPaths != null
        ? localPaths.contains(_pathKey(expected))
        : (await store.database.rawQuery(
            "SELECT id FROM tracks WHERE lower(replace(path, char(92), '/'))=? LIMIT 1",
            [_pathKey(expected)],
          )).isNotEmpty;
    if (isOriginal || current == id || cache?.pinned == id) {
      throw StateError('Arquivo original ou em uso preservado');
    }
    if (type == FileSystemEntityType.file) await File(expected).delete();
    if (updateRows) {
      await store.removeOfflineTrackReferences(id);
      await store.updateDownload(id, 'removed');
      _notify();
    }
  }

  /// Removes the cache and permanent copies of files that left the catalog.
  /// Returns how many were removed. A file that cannot be removed is skipped.
  Future<int> removeStaleFiles(List<String> ids) async {
    if (running || maintaining) {
      throw StateError('Wait for downloads before cleaning old files.');
    }
    var removed = 0;
    for (var start = 0; start < ids.length; start += 100) {
      final chunk = ids.skip(start).take(100).toList();
      try {
        await removeSourceTracks(chunk);
        removed += chunk.length;
      } on StateError {
        for (final id in chunk) {
          try {
            await removeSourceTracks([id]);
            removed++;
          } on StateError {
            // In use, or outside the managed folder: keep it.
          }
        }
      }
    }
    return removed;
  }

  Future<void> removeSourceTracks(List<String> ids) async {
    if (ids.isEmpty) return;
    final removing = ids.toSet();
    if (running || maintaining || removing.contains(cache?.pinned)) {
      throw StateError(
        'Stop playback and wait for downloads before removing this source.',
      );
    }
    final wasSuspended = suspended;
    suspended = true;
    try {
      final tasks = (await store.downloadTasks(
        includeCovers: false,
      )).where((r) => removing.contains(r['id'])).toList();
      await cache?.removeSourceTracks(removing);
      final localPaths = await _localPathKeys();
      for (final row in tasks) {
        final id = row['id'] as String;
        cancelled.add(id);
        if (row['status'] == 'complete') {
          await removePermanentTrack(
            id,
            row: row,
            localPaths: localPaths,
            updateRows: false,
          );
        }
      }
      await store.markDownloadsRemoved([
        for (final row in tasks) row['id'] as String,
      ]);
      final root = path.normalize(path.absolute((await dataDirectory()).path));
      if (await FileSystemEntity.type(root, followLinks: false) ==
          FileSystemEntityType.directory) {
        for (final row in tasks) {
          final part = path.join(
            root,
            '${sha256.convert(utf8.encode(row['id'] as String))}.audio.part',
          );
          if (!localPaths.contains(_pathKey(part)) &&
              await FileSystemEntity.type(part, followLinks: false) ==
                  FileSystemEntityType.file) {
            await File(part).delete();
          }
        }
      }
    } finally {
      suspended = wasSuspended;
      _notify();
    }
  }

  Future<void> process() async {
    if (_disposed || suspended || offlineOnly) return;
    if (running || maintaining) {
      _processRequested = true;
      return;
    }
    running = true;
    _notify();
    try {
      do {
        _processRequested = false;
        var waited = 0;
        for (final row in await store.downloadTasks(includeCovers: false)) {
          if (_disposed || suspended || offlineOnly) break;
          if (row['status'] != 'pending') continue;
          // Waits for its source, which starts this again when it returns.
          if (health case final watch? when watch.outages.isNotEmpty) {
            if (watch.down(
              sourceKeyOfRow(row, () => store.trackFromRow(row)),
            )) {
              // Thousands of them do not hold the interface.
              if (++waited % 100 == 0) await _breathe();
              continue;
            }
          }
          final track = store.trackFromRow(row);
          final latest = await store.database.query(
            'downloads',
            columns: ['status'],
            where: 'track_id=?',
            whereArgs: [track.id],
          );
          if (latest.isEmpty || latest.single['status'] != 'pending') continue;
          cancelled.remove(track.id);
          current = track.id;
          await _download(track);
          _notify();
        }
      } while (_processRequested && !_disposed && !suspended);
    } finally {
      running = false;
      current = null;
      _notify();
    }
  }

  Future<void> clearIncomplete() async {
    if (running || maintaining) {
      throw StateError('Aguarde os downloads terminarem');
    }
    maintaining = true;
    try {
      final root = await dataDirectory();
      if (await FileSystemEntity.type(root.path, followLinks: false) !=
          FileSystemEntityType.directory) {
        return;
      }
      await for (final file in root.list(followLinks: false)) {
        if (file is File &&
            RegExp(r'^[a-f0-9]{64}\.audio\.part$')
                .hasMatch(path.basename(file.path))) {
          await file.delete();
        }
      }
    } finally {
      maintaining = false;
      if (_processRequested && !_disposed) unawaited(process());
    }
  }

  Future<void> _download(Track track) async {
    File? temporary;
    IOSink? sink;
    try {
      if (track.localPath != null) {
        if (!await _there(track.localPath!)) {
          throw shareOf(track.localPath!) == null
              ? StateError('Arquivo ausente')
              : const MediaSourceUnreachable();
        }
        if (_disposed ||
            suspended ||
            offlineOnly ||
            cancelled.contains(track.id)) {
          throw const _Paused();
        }
        await store.updateDownload(track.id, 'complete', path: track.localPath);
        return;
      }
      final directory = await dataDirectory();
      await directory.create(recursive: true);
      final key = sha256.convert(utf8.encode(track.id)).toString();
      final completed = File(path.join(directory.path, '$key.audio'));
      temporary = File('${completed.path}.part');
      final uri = await remote.resolve(track);
      if (_disposed ||
          suspended ||
          offlineOnly ||
          cancelled.contains(track.id)) {
        throw const _Paused();
      }
      if (uri.scheme != 'file' && !allowedMediaUri(remote, uri)) {
        throw StateError('Fonte remota deve usar HTTPS');
      }
      final request = http.Request('GET', uri)..followRedirects = false;
      request.headers.addAll(await getMediaHeaders(track, uri));
      request.followRedirects = request.headers.isEmpty;
      final response = uri.scheme == 'file'
          ? http.StreamedResponse(
              File.fromUri(uri).openRead(),
              200,
              contentLength: await File.fromUri(uri).length(),
            )
          : await client.send(request).timeout(const Duration(seconds: 30));
      if (_disposed ||
          suspended ||
          offlineOnly ||
          cancelled.contains(track.id)) {
        await response.stream.listen(null).cancel();
        throw const _Paused();
      }
      if (serverIsDown(response.statusCode)) {
        await response.stream.listen(null).cancel();
        throw const MediaSourceUnreachable();
      }
      if (response.statusCode != 200) throw StateError('Download indisponível');
      final total = response.contentLength;
      var received = 0, unflushed = 0;
      final progress = Stopwatch()..start();
      sink = temporary.openWrite();
      await store.updateDownload(track.id, 'downloading', total: total);
      await for (final bytes in response.stream.timeout(
        const Duration(seconds: 30),
      )) {
        if (_disposed ||
            suspended ||
            offlineOnly ||
            cancelled.contains(track.id)) {
          throw const _Paused();
        }
        sink.add(bytes);
        received += bytes.length;
        unflushed += bytes.length;
        if (unflushed >= 1024 * 1024) {
          // Wait for the disk instead of queueing the whole file in memory.
          await sink.flush();
          unflushed = 0;
        }
        // Progress drives database and interface work: twice a second is enough.
        if (progress.elapsedMilliseconds >= 500) {
          progress.reset();
          await store.updateDownload(
            track.id,
            'downloading',
            received: received,
            total: total,
          );
          _notify();
        }
      }
      await sink.flush();
      await sink.close();
      sink = null;
      if (_disposed ||
          suspended ||
          offlineOnly ||
          cancelled.contains(track.id)) {
        throw const _Paused();
      }
      if (received == 0 || (total != null && received != total)) {
        throw StateError('Arquivo incompleto');
      }
      await temporary.rename(completed.path);
      temporary = null;
      if (_disposed ||
          suspended ||
          offlineOnly ||
          cancelled.contains(track.id)) {
        if (await completed.exists()) await completed.delete();
        throw const _Paused();
      }
      final promoted = await store.database.update(
        'downloads',
        {
          'status': 'complete',
          'path': completed.path,
          'received': received,
          'total': total,
          'error': null,
        },
        where: 'track_id=? AND status=?',
        whereArgs: [track.id, 'downloading'],
      );
      if (promoted == 0 && await completed.exists()) await completed.delete();
    } on _Paused {
      // Removal or a new selection may already have replaced this task.
      await store.database.update(
        'downloads',
        {'status': 'paused'},
        where: 'track_id=? AND status=?',
        whereArgs: [track.id, 'downloading'],
      );
    } catch (error) {
      if (cancelled.contains(track.id)) return;
      if (await _unreachable(track, error)) {
        await store.updateDownload(track.id, 'pending');
        return;
      }
      if (cancelled.contains(track.id)) return;
      await store.updateDownload(
        track.id,
        'failed',
        error: 'Download não concluído. Confira rede e espaço disponível.',
      );
    } finally {
      await sink?.close();
      if (temporary != null && await temporary.exists()) {
        await temporary.delete();
      }
    }
  }

  static Future<void> _breathe() => Future<void>.delayed(Duration.zero);

  /// How many downloads wait for each source that is down.
  Future<Map<String, int>> waiting() async {
    final result = <String, int>{};
    final watch = health;
    if (watch == null || watch.outages.isEmpty) return result;
    var read = 0;
    for (final row in await store.downloadTasks(includeCovers: false)) {
      if (row['status'] != 'pending') continue;
      if (++read % 100 == 0) await _breathe();
      final key = sourceKeyOfRow(row, () => store.trackFromRow(row));
      if (watch.down(key)) result[key!] = (result[key] ?? 0) + 1;
    }
    return result;
  }

  /// Whether [error] happened because the source of [track] does not answer.
  Future<bool> _unreachable(Track track, Object error) async {
    final watch = health, key = sourceKeyOf(track);
    if (watch == null || key == null) return false;
    if (!connectionFailure(error) &&
        !(error is FileSystemException && _onNetwork(track, key))) {
      return false;
    }
    return !await watch.confirm(key);
  }

  /// Folders of the network, added as a folder or as a source.
  bool _onNetwork(Track track, String key) =>
      key.startsWith('share:') || track.provider == 'smb';

  /// A file of the network does not keep the app waiting for Windows.
  Future<bool> _there(String file) => shareOf(file) == null
      ? File(file).exists()
      : File(file)
            .exists()
            .timeout(const Duration(seconds: 10), onTimeout: () => false);

  /// The source of [track] stopped answering while it was opened or played.
  Future<bool> lost(Track track) async {
    final watch = health, key = sourceKeyOf(track);
    if (watch == null || key == null || await hasCopy(track)) return false;
    return !await watch.confirm(key);
  }

  /// A download or a file of the cache, ready without the source.
  Future<bool> hasCopy(Track track) async {
    final value = (await store.offlineFile(track.id))?['path'];
    if (value is String &&
        shareOf(value) == null &&
        await File(value).exists()) {
      return true;
    }
    return await cache?.valid(track) != null;
  }

  /// Whether [track] plays now, without asking its source.
  Future<bool> playable(Track track) async =>
      !(health?.trackDown(track) ?? false) || await hasCopy(track);

  @override
  Future<Uri> resolve(Track track) async {
    final file = await store.offlineFile(track.id);
    final value = file?['path'] as String?;
    if (value != null &&
        await _there(value) &&
        (!offlineOnly || fileHasLocalData(File(value)))) {
      return Uri.file(value);
    }
    final waiting = health?.trackDown(track) ?? false;
    if (track.localPath != null &&
        !waiting &&
        await _there(track.localPath!) &&
        (!offlineOnly || fileHasLocalData(File(track.localPath!)))) {
      return Uri.file(track.localPath!);
    }
    final cached = await cache?.valid(track);
    if (cached != null) {
      cache!.pinned = track.id;
      return Uri.file(cached.path);
    }
    if (offlineOnly) {
      throw const MediaSourceFailure(
        'Esta faixa não está disponível offline. Desative o modo offline para acessar a nuvem.',
      );
    }
    if (waiting) throw const MediaSourceUnreachable();
    final Uri result;
    try {
      if (track.localPath != null && shareOf(track.localPath!) != null) {
        throw const MediaSourceUnreachable();
      }
      result = await remote.resolve(track);
    } catch (error) {
      if (await _unreachable(track, error)) {
        throw const MediaSourceUnreachable();
      }
      // The share answers: only the file is missing.
      if (error is MediaSourceUnreachable) {
        throw const MediaSourceFailure('Arquivo ausente');
      }
      rethrow;
    }
    if (offlineOnly) {
      throw const MediaSourceFailure(
        'O modo offline está ativo. Escolha uma faixa disponível neste dispositivo.',
      );
    }
    return result;
  }

  @override
  void dispose() {
    _disposed = true;
    if (current != null) cancelled.add(current!);
    client.close();
    super.dispose();
  }
}

class _Paused implements Exception {
  const _Paused();
}

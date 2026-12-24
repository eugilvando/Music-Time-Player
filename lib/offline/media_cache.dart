import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../sources/source_health.dart';
import '../domain/track.dart';
import '../domain/ports.dart';
import '../application/playback_diagnostics.dart';
import '../persistence/library_store.dart';

/// Complete automatic files only. Never shares paths with original music/offline selections.
class MediaCache extends ChangeNotifier {
  MediaCache(
    this.store,
    this.remote, {
    http.Client? client,
    this.directory,
    DateTime Function()? now,
  }) : client = client ?? http.Client(),
       now = now ?? DateTime.now;
  final LibraryStore store;
  final MediaSourceResolver remote;
  final http.Client client;
  final Future<Directory> Function()? directory;

  /// Which sources answer.
  SourceHealth? health;
  final DateTime Function() now;
  bool enabled = true, offlineOnly = false, _disposed = false;
  int maxBytes = 10 * 1000 * 1000 * 1000, prefetchCount = 5, _epoch = 0;
  String? pinned, current;
  final pending = <String>{};
  final _queued = <String, Track>{};
  Future<void> _tail = Future.value();
  Future<void> get idle => _tail;
  Completer<void>? _abort;
  StreamIterator<List<int>>? _reader;
  bool _clearing = false, _held = false;
  Completer<void>? _gate;
  static const _flushBytes = 1024 * 1024;
  bool get held => _held;

  /// Stops reading automatic downloads while playback needs the connection.
  void hold(bool value) {
    if (_held == value) return;
    _held = value;
    if (!value) _release();
  }

  void _release() {
    final gate = _gate;
    _gate = null;
    if (gate != null && !gate.isCompleted) gate.complete();
  }

  Future<void> _waitWhileHeld(int epoch) async {
    while (_held && epoch == _epoch && !_disposed) {
      await (_gate ??= Completer<void>()).future;
    }
  }

  void suspendForExit() {
    enabled = false;
    _epoch++;
    _cancelActive();
  }

  void _cancelActive() {
    if (_abort?.isCompleted == false) _abort!.complete();
    unawaited(_reader?.cancel() ?? Future<void>.value());
    // Waiting work must wake up to notice that it was cancelled.
    _release();
  }

  Future<Directory> root() async => directory != null
      ? directory!()
      : Directory(
          path.join(
            (await getApplicationSupportDirectory()).path,
            'media-cache',
          ),
        );
  String key(String id) => sha256.convert(utf8.encode(id)).toString();
  /// Changes when a stored file is added or removed.
  int filesRevision = 0;
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<bool> _owned(String value, String id) async {
    final expected = path.join((await root()).path, '${key(id)}.audio');
    return path.equals(path.normalize(value), path.normalize(expected)) &&
        await FileSystemEntity.type(path.dirname(value), followLinks: false) ==
            FileSystemEntityType.directory &&
        await FileSystemEntity.type(value, followLinks: false) ==
            FileSystemEntityType.file;
  }

  Future<List<Map<String, Object?>>> rows({
    bool validOnly = false,
  }) => store.database.rawQuery(
    "SELECT c.*,COALESCE(json_extract(t.metadata,'\$.userOverride.title'),t.title) AS title,COALESCE(json_extract(t.metadata,'\$.userOverride.artist'),t.artist) AS artist FROM media_cache c JOIN tracks t ON t.id=c.track_id ${validOnly ? "WHERE c.revision=COALESCE(json_extract(t.metadata,'\$.revision'),'')" : ''} ORDER BY COALESCE(c.last_played,c.cached_at) DESC",
  );
  /// Cancelling the writer also cancels every queued download. Callers ask for
  /// the unaffected ones again once the files they need are released.
  List<Track> _queuedExcept(Set<String> ids) => [
    for (final track in _queued.values)
      if (!ids.contains(track.id)) track,
  ];

  void _requestAll(List<Track> tracks) {
    for (final track in tracks) {
      request(track);
    }
  }

  Future<void> remove(String id) async {
    if (id == pinned) throw StateError('Faixa em reprodução');
    final others = _queuedExcept({id});
    _epoch++;
    _cancelActive();
    await _tail;
    try {
      await _removeStored(id);
    } finally {
      _requestAll(others);
    }
  }

  Future<void> _removeStored(String id) async {
    final records = await store.database.query(
      'media_cache',
      where: 'track_id=?',
      whereArgs: [id],
    );
    if (records.isEmpty) return;
    final value = records.single['path'] as String;
    final originals = await store.database.query(
      'tracks',
      columns: ['path'],
      where: r"json_extract(metadata,'$.driveId') IS NULL",
    );
    if (originals.any(
      (r) => path.equals(
        path.normalize(r['path'] as String),
        path.normalize(value),
      ),
    )) {
      throw StateError('Arquivo original protegido');
    }
    if (id == pinned) throw StateError('Faixa em reprodução');
    if (await _owned(value, id)) await File(value).delete();
    await store.database.delete(
      'media_cache',
      where: 'track_id=?',
      whereArgs: [id],
    );
    filesRevision++;
    _notify();
  }

  Future<void> removeSourceTracks(Set<String> ids) async {
    if (ids.contains(pinned)) throw StateError('Faixa em reprodução');
    final others = _queuedExcept(ids);
    _clearing = true;
    _epoch++;
    _cancelActive();
    try {
      // A read stuck on an unavailable file must not hold the removal.
      await _tail.timeout(const Duration(seconds: 15), onTimeout: () {});
      // One pass for the whole batch: the original-file check, the file
      // deletion and the row deletion no longer repeat per track.
      final stored = (await rows())
          .where((r) => ids.contains(r['track_id']))
          .toList();
      if (stored.isEmpty) return;
      final originals = (await store.database.query(
        'tracks',
        columns: ['path'],
        where: r"json_extract(metadata,'$.driveId') IS NULL",
      )).map((r) => path.normalize(r['path'] as String)).toSet();
      for (final row in stored) {
        if (originals.contains(path.normalize(row['path'] as String))) {
          throw StateError('Arquivo original protegido');
        }
      }
      for (final row in stored) {
        final id = row['track_id'] as String;
        final value = row['path'] as String;
        if (await _owned(value, id)) await File(value).delete();
      }
      final keys = [for (final row in stored) row['track_id'] as String];
      for (var i = 0; i < keys.length; i += 500) {
        await store.database.delete(
          'media_cache',
          where: 'track_id IN (SELECT value FROM json_each(?))',
          whereArgs: [jsonEncode(keys.skip(i).take(500).toList())],
        );
      }
      filesRevision++;
      _notify();
    } finally {
      _clearing = false;
      _requestAll(others);
    }
  }

  Future<File?> valid(Track track) async {
    final rows = await store.database.query(
      'media_cache',
      where: 'track_id=?',
      whereArgs: [track.id],
    );
    if (rows.isEmpty) return null;
    final row = rows.single;
    final file = File(row['path'] as String);
    try {
      if (row['revision'] != track.revision ||
          !await _owned(file.path, track.id) ||
          await file.length() != row['bytes'] ||
          (row['bytes'] as int) <= 0) {
        return null;
      }
      return file;
    } on FileSystemException {
      return null;
    }
  }

  /// Pins the playing track. With [download] false, an uncached track is left
  /// for the caller to request once it no longer competes with playback.
  Future<void> markPlayed(Track track, {bool download = true}) async {
    pinned = track.id;
    if (await valid(track) != null) {
      await store.database.update(
        'media_cache',
        {'last_played': now().toUtc().toIso8601String()},
        where: 'track_id=?',
        whereArgs: [track.id],
      );
      _notify();
    } else if (download) {
      request(track);
    }
  }

  void configure({
    required bool enabled,
    required bool offlineOnly,
    required int maxBytes,
    required int prefetchCount,
  }) {
    if (this.enabled != enabled ||
        this.offlineOnly != offlineOnly ||
        this.prefetchCount != prefetchCount) {
      _epoch++;
      _cancelActive();
    }
    this.enabled = enabled;
    this.offlineOnly = offlineOnly;
    this.maxBytes = maxBytes.clamp(1024 * 1024, 100 * 1000 * 1000 * 1000);
    this.prefetchCount = prefetchCount.clamp(0, 20);
  }

  void request(Track track) {
    if (_disposed ||
        _clearing ||
        !enabled ||
        offlineOnly ||
        track.localPath != null ||
        !track.available ||
        !pending.add(track.id)) {
      return;
    }
    _queued[track.id] = track;
    final epoch = _epoch;
    _tail = _tail
        .then((_) async {
          if (_disposed || epoch != _epoch || !enabled || offlineOnly) return;
          // Nothing is asked of a source that is down.
          if (health?.trackDown(track) ?? false) return;
          if (await valid(track) != null) return;
          final permanent = await store.offlineFile(track.id);
          if (permanent?['path'] is String &&
              await File(permanent!['path'] as String).exists()) {
            return;
          }
          await _waitWhileHeld(epoch);
          if (_disposed || epoch != _epoch) return;
          current = track.id;
          _notify();
          await PlaybackDiagnostics.shared.measure(
            'prefetch',
            () => _fetch(track, epoch),
          );
        })
        .catchError((Object _) {})
        .whenComplete(() {
          pending.remove(track.id);
          _queued.remove(track.id);
          current = null;
          _notify();
        });
  }

  Future<void> _fetch(Track track, int epoch) async {
    File? part;
    File? promoted;
    IOSink? sink;
    StreamIterator<List<int>>? reader;
    final abort = Completer<void>();
    _abort = abort;
    try {
      final directory = await root();
      await directory.create(recursive: true);
      if (await FileSystemEntity.type(directory.path, followLinks: false) !=
          FileSystemEntityType.directory) {
        return;
      }
      final completed = File(
        path.join(directory.path, '${key(track.id)}.audio'),
      );
      part = File('${completed.path}.part');
      final uri = await Future.any<Uri>([
        remote.resolve(track),
        abort.future.then((_) => throw StateError('Cancelled')),
      ]);
      if ((uri.scheme != 'file' && !allowedMediaUri(remote, uri)) ||
          epoch != _epoch ||
          _disposed) {
        return;
      }
      final request = http.Request('GET', uri)..followRedirects = false;
      request.headers.addAll(await mediaHeaders(remote, track, uri));
      request.followRedirects = request.headers.isEmpty;
      final responseFuture = uri.scheme == 'file'
          ? File.fromUri(uri).length().then(
              (length) => http.StreamedResponse(
                File.fromUri(uri).openRead(),
                200,
                contentLength: length,
              ),
            )
          : client.send(request).timeout(const Duration(seconds: 20));
      unawaited(
        responseFuture
            .then((response) async {
              if (epoch != _epoch || _disposed) {
                await response.stream.listen(null).cancel();
              }
            })
            .catchError((Object _) {}),
      );
      final response = await Future.any<http.StreamedResponse>([
        responseFuture,
        abort.future.then((_) => throw StateError('Cancelled')),
      ]);
      if (serverIsDown(response.statusCode)) {
        await response.stream.listen(null).cancel();
        throw const MediaSourceUnreachable();
      }
      final mime = response.headers['content-type'] ?? '';
      if (response.statusCode != 200 ||
          mime.startsWith('text/') ||
          mime.contains('json') ||
          mime.contains('xml') ||
          (response.contentLength ?? 0) > maxBytes ||
          epoch != _epoch ||
          _disposed) {
        await response.stream.listen(null).cancel();
        return;
      }
      var bytes = 0, unflushed = 0;
      sink = part.openWrite();
      reader = StreamIterator(
        response.stream.timeout(const Duration(seconds: 30)),
      );
      _reader = reader;
      while (await reader.moveNext()) {
        final chunk = reader.current;
        if (epoch != _epoch || _disposed || offlineOnly) {
          throw StateError('Cancelled');
        }
        bytes += chunk.length;
        if (bytes > maxBytes) throw StateError('Cache limit');
        sink.add(chunk);
        unflushed += chunk.length;
        if (unflushed >= _flushBytes) {
          // Wait for the disk instead of queueing the whole file in memory.
          await sink.flush();
          unflushed = 0;
        }
        await _waitWhileHeld(epoch);
        if (epoch != _epoch || _disposed) throw StateError('Cancelled');
      }
      await sink.flush();
      await sink.close();
      sink = null;
      if (bytes == 0 ||
          (response.contentLength != null && bytes != response.contentLength) ||
          epoch != _epoch ||
          _disposed) {
        return;
      }
      // A full scan is only needed when the limit would be exceeded; expired
      // and orphaned files are handled by the periodic cleanup.
      var used = await _usedBytes(except: track.id);
      if (used + bytes > maxBytes) {
        await cleanup(reserve: bytes);
        used = await _usedBytes(except: track.id);
      }
      if (used + bytes > maxBytes || epoch != _epoch || _disposed) return;
      await part.rename(completed.path);
      part = null;
      promoted = completed;
      if (epoch != _epoch || _disposed) {
        await completed.delete();
        return;
      }
      await store.database.insert('media_cache', {
        'track_id': track.id,
        'revision': track.revision,
        'path': completed.path,
        'bytes': bytes,
        'last_played': pinned == track.id
            ? now().toUtc().toIso8601String()
            : null,
        'cached_at': now().toUtc().toIso8601String(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      filesRevision++;
      promoted = null;
    } catch (error) {
      /* Cache failure never prevents streaming or explicit downloads. */
      final key = sourceKeyOf(track);
      if (key != null &&
          epoch == _epoch &&
          (connectionFailure(error) ||
              error is FileSystemException && track.provider == 'smb')) {
        await health?.confirm(key);
      }
    } finally {
      await reader?.cancel();
      if (identical(_reader, reader)) _reader = null;
      if (identical(_abort, abort)) _abort = null;
      await sink?.close();
      if (part != null && await part.exists()) await part.delete();
      if (promoted != null && await promoted.exists()) {
        try {
          await promoted.delete();
        } on FileSystemException {
          /* Kept for the next safe cleanup. */
        }
      }
    }
  }

  Future<int> _usedBytes({required String except}) async {
    final usage = await store.database.rawQuery(
      'SELECT COALESCE(SUM(bytes),0) AS bytes FROM media_cache WHERE track_id<>?',
      [except],
    );
    return usage.single['bytes'] as int;
  }

  Future<void> cleanup({int reserve = 0, bool all = false}) =>
      PlaybackDiagnostics.shared.measure(
        'cache_cleanup',
        () => _cleanup(reserve: reserve, all: all),
      );

  Future<void> _cleanup({required int reserve, required bool all}) async {
    final values = await rows();
    final originals = (await store.database.query(
      'tracks',
      columns: ['path'],
      where: r"json_extract(metadata,'$.driveId') IS NULL",
    )).map((r) => path.normalize(r['path'] as String)).toSet();
    var bytes = values.fold<int>(0, (sum, row) => sum + (row['bytes'] as int));
    // Freeing some room at once avoids a full scan after every new download.
    final target = reserve > 0 && maxBytes >= 1000000000
        ? maxBytes - maxBytes ~/ 10
        : maxBytes;
    final cutoff = now().toUtc().subtract(const Duration(days: 30));
    for (final row in values.reversed) {
      final id = row['track_id'] as String;
      final expired =
          (DateTime.tryParse(
            row['last_played'] as String? ?? row['cached_at'] as String,
          )?.isBefore(cutoff) ??
          true);
      if (id == pinned || (!all && !expired && bytes + reserve <= target)) {
        continue;
      }
      final value = row['path'] as String;
      if (originals.contains(path.normalize(value))) continue;
      if (await _owned(value, id)) {
        if (id == pinned) continue;
        try {
          await File(value).delete();
        } on FileSystemException {
          continue;
        }
      }
      await store.database.delete(
        'media_cache',
        where: 'track_id=?',
        whereArgs: [id],
      );
      bytes -= row['bytes'] as int;
      filesRevision++;
    }
    final directory = await root();
    if (await FileSystemEntity.type(directory.path, followLinks: false) ==
        FileSystemEntityType.directory) {
      final keep =
          (await rows()).map((r) => path.normalize(r['path'] as String)).toSet()
            ..addAll(originals);
      final protected = {
        for (final id in pending) key(id),
        if (pinned != null) key(pinned!),
      };
      await for (final file in directory.list(followLinks: false)) {
        final name = path.basename(file.path);
        if (file is! File ||
            !RegExp(r'^[a-f0-9]{64}\.audio(\.part)?$').hasMatch(name) ||
            keep.contains(path.normalize(file.path)) ||
            protected.contains(name.substring(0, 64))) {
          continue;
        }
        try {
          await file.delete();
        } on FileSystemException {
          /* In-use files are retried later. */
        }
      }
    }
    _notify();
  }

  Future<void> clear() async {
    _clearing = true;
    _epoch++;
    _cancelActive();
    try {
      await _tail;
      await cleanup(all: true);
    } finally {
      _clearing = false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _epoch++;
    _cancelActive();
    client.close();
    super.dispose();
  }
}

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Audio that the app plays from a folder of the computer.
final audioFile = RegExp(
  r'\.(mp3|flac|m4a|ogg|opus|wav)$',
  caseSensitive: false,
);

/// Lists of music that the app opens.
final playlistFile = RegExp(r'\.m3u8?$', caseSensitive: false);

/// What is being dragged over the window. A folder can enter the library, a
/// playlist can be saved in the app, and a loose file only plays.
class DraggedFiles {
  const DraggedFiles(
    this.paths, {
    required this.folder,
    this.playlist = false,
  });
  final List<String> paths;
  final bool folder, playlist;

  /// Null when there is no music in what came.
  static DraggedFiles? of(List<String> paths) {
    final folders = [
      for (final path in paths)
        if (FileSystemEntity.isDirectorySync(path)) path,
    ];
    if (folders.isNotEmpty) return DraggedFiles(folders, folder: true);
    final lists = paths.where(playlistFile.hasMatch).toList();
    if (lists.isNotEmpty) {
      return DraggedFiles(lists, folder: false, playlist: true);
    }
    final songs = paths.where(audioFile.hasMatch).toList();
    return songs.isEmpty ? null : DraggedFiles(songs, folder: false);
  }
}

/// Files that come from outside of the app: dragged over the window or opened
/// with Music Time in the system.
class IncomingFiles extends ChangeNotifier {
  IncomingFiles._();
  static final instance = IncomingFiles._();

  @visibleForTesting
  IncomingFiles.forTest();
  static const channel = MethodChannel('music_time/files');

  DraggedFiles? dragged;
  Offset pointer = Offset.zero;

  /// [Offset] is where the files were dropped, in the same unit as [pointer].
  void Function(DraggedFiles files, Offset at)? onDrop;

  void Function(List<String> paths)? _onOpen;
  final _waiting = <String>[];
  bool _listening = false;

  /// The app was opened by a file that did not play yet.
  bool get waiting => _waiting.isNotEmpty;

  /// Physical pixels in Windows and Linux, logical ones in macOS.
  double Function() scale = () {
    final views = PlatformDispatcher.instance.views;
    return views.isEmpty ? 1 : views.first.devicePixelRatio;
  };

  void listen() {
    if (_listening) return;
    _listening = true;
    channel.setMethodCallHandler(handle);
    unawaited(_takePending());
  }

  Future<void> _takePending() async {
    try {
      final paths = await channel.invokeListMethod<String>('takePending');
      if (paths != null) open(paths);
    } catch (_) {
      // Only macOS keeps files from before the app was ready.
    }
  }

  /// Plays now, or as soon as the library is ready.
  void open(List<String> paths) {
    if (paths.isEmpty) return;
    final receiver = _onOpen;
    if (receiver == null) {
      _waiting.addAll(paths);
    } else {
      receiver(List.of(paths));
    }
  }

  set onOpen(void Function(List<String> paths)? value) {
    _onOpen = value;
    if (value == null || _waiting.isEmpty) return;
    final paths = List.of(_waiting);
    _waiting.clear();
    value(paths);
  }

  Future<void> handle(MethodCall call) async {
    final data = call.arguments is Map
        ? call.arguments as Map
        : const <Object?, Object?>{};
    final paths = [
      for (final path in data['paths'] as List? ?? const [])
        if (path is String) path,
    ];
    final ratio = data['logical'] == true || Platform.isLinux ? 1 : scale();
    final at = Offset(
      ((data['x'] as num?) ?? 0) / ratio,
      ((data['y'] as num?) ?? 0) / ratio,
    );
    switch (call.method) {
      case 'open':
        open(paths);
      case 'dragEnter':
        dragged = DraggedFiles.of(paths);
        pointer = at;
        notifyListeners();
      case 'dragMove':
        if (dragged == null || pointer == at) return;
        pointer = at;
        notifyListeners();
      case 'dragLeave':
        clear();
      case 'drop':
        final files = DraggedFiles.of(paths);
        clear();
        if (files != null) onDrop?.call(files, at);
    }
  }

  void clear() {
    if (dragged == null) return;
    dragged = null;
    notifyListeners();
  }
}

/// The songs inside [paths], in the order of their folders.
List<String> songsInside(List<String> paths, {int limit = 1000}) {
  final found = <String>[];
  for (final path in paths) {
    if (!FileSystemEntity.isDirectorySync(path)) {
      if (audioFile.hasMatch(path) && File(path).existsSync()) found.add(path);
      continue;
    }
    try {
      final inside = [
        for (final entry in Directory(
          path,
        ).listSync(recursive: true, followLinks: false))
          if (entry is File && audioFile.hasMatch(entry.path)) entry.path,
      ]..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
      found.addAll(inside);
    } catch (_) {
      // A folder without permission does not stop the others.
    }
    if (found.length >= limit) break;
  }
  return found.take(limit).toList();
}

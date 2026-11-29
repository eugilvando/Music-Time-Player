import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as path;

/// Local timeline used to match audio dropouts with background work.
///
/// It records fixed event names and durations only: never titles, file paths,
/// addresses, account data or native message text.
class PlaybackDiagnostics {
  PlaybackDiagnostics({this.maxBytes = 512 * 1024});
  static final shared = PlaybackDiagnostics();
  static const fileName = 'playback_diagnostics.log';
  static final _event = RegExp(r'^[a-z0-9_]+$');
  final int maxBytes;
  Directory? _directory;
  Future<void> _tail = Future.value();
  Future<void> get idle => _tail;

  void attach(Directory directory) => _directory = directory;
  void detach() => _directory = null;

  void record(String event, {Duration? elapsed}) {
    final directory = _directory;
    if (directory == null || !_event.hasMatch(event)) return;
    final time = DateTime.now().toUtc().toIso8601String();
    final suffix = elapsed == null ? '' : ' ${elapsed.inMilliseconds}ms';
    _tail = _tail.then((_) => _append(directory, '$time $event$suffix\n'));
  }

  Future<T> measure<T>(String event, Future<T> Function() work) async {
    final clock = Stopwatch()..start();
    record('${event}_start');
    try {
      return await work();
    } finally {
      record('${event}_end', elapsed: clock.elapsed);
    }
  }

  Future<void> _append(Directory directory, String line) async {
    try {
      final file = File(path.join(directory.path, fileName));
      if (await file.exists() && await file.length() >= maxBytes) {
        await file.rename('${file.path}.1');
      }
      await file.writeAsString(line, mode: FileMode.append);
    } catch (_) {
      // Diagnostics never affect playback.
    }
  }
}

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../domain/ports.dart';
import '../domain/track.dart';
import '../infrastructure/onedrive.dart' show GraphException;

/// What a source says when it does not answer: [since] when, and when it is
/// asked [next].
class SourceOutage {
  SourceOutage(this.since);
  final DateTime since;
  DateTime? next;
  bool checking = false;
  int step = 0;
}

/// Whether [error] comes from the connection, and not from the file, the
/// account or the disk. A wrong password is not an outage.
bool connectionFailure(Object error) => switch (error) {
  SocketException() ||
  TimeoutException() ||
  http.ClientException() ||
  TlsException() ||
  MediaSourceUnreachable() => true,
  GraphException(:final status) => serverIsDown(status),
  _ => false,
};

/// Answers of a proxy or of a server that is starting or stopping.
bool serverIsDown(int status) => status == 502 || status == 503 || status == 504;

/// Whether something answers at [address], without reading what it says.
Future<bool> answers(
  http.Client client,
  Uri address, {
  Duration limit = const Duration(seconds: 8),
}) async {
  try {
    final response = await client
        .send(http.Request('HEAD', address)..followRedirects = false)
        .timeout(limit);
    unawaited(response.stream.listen(null).cancel());
    return !serverIsDown(response.statusCode);
  } catch (_) {
    return false;
  }
}

/// The source that has to be reachable to play [track], or null for a file of
/// this computer.
String? sourceKeyOf(Track track) {
  if (track.localPath case final file?) return shareOf(file);
  return switch (track.provider) {
    'onedrive' => 'onedrive',
    _ when track.sourceAccount.isNotEmpty => 'source:${track.sourceAccount}',
    _ => null,
  };
}

/// `\\server\share` of a file in a folder of the network.
String? shareOf(String file) {
  final value = file.replaceAll('/', r'\');
  if (!value.startsWith(r'\\') || value.startsWith(r'\\?\')) return null;
  final parts = value.substring(2).split(r'\');
  if (parts.length < 2 || parts[0].isEmpty || parts[1].isEmpty) return null;
  return 'share:\\\\${parts[0]}\\${parts[1]}'.toLowerCase();
}

/// One state for each source, shared by everything that uses it. After a
/// failure of connection the source is asked again; without an answer it is
/// down for the whole app, and only a light check goes on, further and further
/// apart, until it returns.
class SourceHealth extends ChangeNotifier {
  SourceHealth(this.probe, {this.now = DateTime.now});

  /// Whether the source answers. Any answer will do, even a refusal.
  final Future<bool> Function(String key) probe;
  final DateTime Function() now;

  static const waits = [
    Duration(seconds: 30),
    Duration(minutes: 1),
    Duration(minutes: 2),
    Duration(minutes: 5),
    Duration(minutes: 15),
  ];

  final _outages = <String, SourceOutage>{};
  final _asking = <String, Future<bool>>{};
  final _timers = <String, Timer>{};
  bool _disposed = false;

  void Function(String key)? onDown, onUp;

  /// The one of the open app, for the rows of songs.
  static SourceHealth? shared;

  /// Songs with a download or a file in the cache.
  Set<String> copies = const {};

  /// Whether [track] cannot play now.
  bool unavailable(Track track) =>
      trackDown(track) && !copies.contains(track.id);

  /// The rows show the copies too.
  void keepCopies(Set<String> value) {
    copies = value;
    if (_outages.isNotEmpty) _changed();
  }

  bool down(String? key) => key != null && _outages.containsKey(key);
  bool trackDown(Track track) =>
      _outages.isNotEmpty && down(sourceKeyOf(track));
  SourceOutage? outage(String key) => _outages[key];
  Set<String> get outages => _outages.keys.toSet();

  /// After a failure: whether the source is there after all. The error was
  /// then of the file, and not of the source.
  Future<bool> confirm(String key) =>
      down(key) ? Future.value(false) : check(key);

  /// Asks now. Calls at the same time share one answer.
  Future<bool> check(String key) => _asking.putIfAbsent(
    key,
    () => _check(key).whenComplete(() {
      // The block returns nothing: waiting for itself would never end.
      _asking.remove(key);
    }),
  );

  Future<bool> _check(String key) async {
    _timers.remove(key)?.cancel();
    if (_outages[key] case final outage?) {
      outage
        ..checking = true
        ..next = null;
      _changed();
    }
    var there = false;
    try {
      there = await probe(key);
    } catch (_) {
      // No answer.
    }
    if (_disposed) return there;
    if (there) {
      if (_outages.remove(key) != null) {
        _changed();
        onUp?.call(key);
      }
      return true;
    }
    final fresh = !_outages.containsKey(key);
    final outage = _outages.putIfAbsent(key, () => SourceOutage(now()));
    final wait = waits[outage.step.clamp(0, waits.length - 1)];
    outage
      ..checking = false
      ..step = outage.step + 1
      ..next = now().add(wait);
    _timers[key] = Timer(wait, () => unawaited(check(key)));
    _changed();
    if (fresh) onDown?.call(key);
    return false;
  }

  /// The source was removed or disconnected: nothing to wait for.
  void forget(String key) {
    _timers.remove(key)?.cancel();
    if (_outages.remove(key) != null) _changed();
  }

  /// Something came from it: no need to ask.
  void succeeded(String? key) {
    if (!down(key)) return;
    _timers.remove(key)?.cancel();
    _outages.remove(key);
    _changed();
    onUp?.call(key!);
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    for (final timer in _timers.values) {
      timer.cancel();
    }
    super.dispose();
  }
}

/// A folder of the network may keep Windows waiting for a long time. The
/// question goes on by itself, and meanwhile the folder counts as down.
class SharePatience {
  final _open = <String>{};
  Future<bool> exists(
    String folder, {
    Duration limit = const Duration(seconds: 8),
    Future<bool> Function(String)? look,
  }) async {
    if (!_open.add(folder)) return false;
    final answer = (look ?? (value) => Directory(value).exists())(folder)
        .catchError((Object _) => false)
        .whenComplete(() {
          _open.remove(folder);
        });
    return answer.timeout(limit, onTimeout: () => false);
  }
}

import 'dart:async';

import '../domain/track.dart';
import 'media_cache.dart';

/// Decides when automatic downloads may run, so they do not compete with the
/// stream that is playing.
///
/// Local and cached playback prefetches at once. Network playback waits for a
/// period without buffering, asks for a short look-ahead and caches the
/// streamed track only after playback has moved on.
class PrefetchScheduler {
  PrefetchScheduler(
    this.cache, {
    this.healthyDelay = const Duration(seconds: 15),
    this.recoveryDelay = const Duration(seconds: 5),
    this.streamingLimit = 2,
  });
  final MediaCache cache;
  final Duration healthyDelay, recoveryDelay;
  final int streamingLimit;
  Timer? _timer;
  Track? _current, _streamed;
  List<Track> _upcoming = const [];
  String _signature = '';
  bool _streaming = false, _open = false, _requested = false;

  /// Asks for the look-ahead again after a configuration change.
  void reset() {
    _signature = '';
    _requested = false;
    _open = false;
    _cancelTimer();
  }

  void update({
    required Track? current,
    required List<Track> upcoming,
    required bool playing,
    required bool buffering,
    required bool opening,
    required bool streaming,
  }) {
    if (current == null) {
      reset();
      _current = _streamed = null;
      cache.pinned = null;
      cache.hold(false);
      return;
    }
    if (opening) {
      // The first buffer of a new track has the connection to itself.
      _cancelTimer();
      _open = false;
      cache.hold(true);
      return;
    }
    if (!playing) {
      // Nothing new starts while paused; work already requested may finish.
      _cancelTimer();
      _open = false;
      cache.hold(false);
      return;
    }
    final signature = [
      for (final track in [current, ...upcoming])
        '${track.id}:${track.revision}',
    ].join('|');
    if (signature != _signature) {
      final previous = _current;
      if (previous != null && previous.id != current.id) {
        // Only a track heard past the healthy period is worth keeping.
        if (_streaming && _requested) _streamed = previous;
        _open = false;
        _cancelTimer();
      }
      _signature = signature;
      _requested = false;
      unawaited(
        cache
            .markPlayed(current, download: false)
            .catchError((Object _) {}),
      );
    }
    _current = current;
    _upcoming = List.of(upcoming);
    _streaming = streaming;
    if (!streaming) {
      _cancelTimer();
      _open = true;
      cache.hold(false);
      _request();
    } else if (buffering) {
      _cancelTimer();
      _open = false;
      cache.hold(true);
    } else if (_open) {
      _request();
    } else if (_timer == null) {
      cache.hold(true);
      _timer = Timer(_requested ? recoveryDelay : healthyDelay, () {
        _timer = null;
        _open = true;
        cache.hold(false);
        _request();
      });
    }
  }

  void _request() {
    if (_requested) return;
    _requested = true;
    final next = _streaming ? _upcoming.take(streamingLimit) : _upcoming;
    for (final track in next) {
      cache.request(track);
    }
    final streamed = _streamed;
    if (streamed != null && streamed.id != _current?.id) {
      _streamed = null;
      cache.request(streamed);
    }
  }

  void _cancelTimer() {
    _timer?.cancel();
    _timer = null;
  }

  void dispose() => _cancelTimer();
}

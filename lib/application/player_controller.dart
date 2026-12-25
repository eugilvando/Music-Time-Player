import '../settings/equalizer_presets.dart';
import '../settings/parametric_eq.dart';

import 'dart:async';
import 'dart:io';

import 'fade_analysis.dart';

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart' hide Track;

import '../domain/track.dart';
import '../domain/scrobble_policy.dart';
import '../domain/queue_navigation.dart';
import '../domain/ports.dart';
import 'playback_diagnostics.dart';

/// The queue as it was when another one took its place.
class LeftQueue {
  const LeftQueue({
    required this.tracks,
    required this.index,
    required this.position,
    required this.finished,
    this.title,
    this.order,
  });
  final List<Track> tracks;
  final int index;
  final Duration position;

  /// It got to the end of its last song.
  final bool finished;
  final String? title;

  /// Where each song was before the shuffle, when it was on.
  final List<int>? order;
}

class PlayerController extends ChangeNotifier {
  PlayerController({this.onListening, this.resolver, this.coverLoader}) {
    _bindPlayer();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_clock.isRunning) {
        _settle();
        _updateClock();
      }
      // Listening accounting is independent of visual progress.
    });
  }

  void _bindPlayer() {
    final boundPlayer = player;
    _subscriptions.add(
      player.stream.playing.listen((value) {
        if (_disposed || !identical(player, boundPlayer)) return;
        if (playing == value) return;
        if (!value && _aboutToJoin(boundPlayer)) return;
        _settle();
        if (!value) _generation++;
        playing = value;
        if (!value && _tail != null) unawaited(_finishFade());
        _updateClock();
        _notify();
      }),
    );
    _subscriptions.add(
      player.stream.buffering.listen((value) {
        if (_disposed || !identical(player, boundPlayer)) return;
        if (buffering == value) return;
        if (value && _staged != null) {
          // The next file opens while the end of this one still sounds.
          final waiting = _staged;
          Timer(const Duration(milliseconds: 400), () {
            if (!_disposed &&
                identical(player, boundPlayer) &&
                identical(_staged, waiting) &&
                boundPlayer.state.buffering) {
              _settle();
              buffering = true;
              _notify();
            }
          });
          return;
        }
        _settle();
        buffering = value;
        PlaybackDiagnostics.shared.record(
          value ? 'buffering_start' : 'buffering_end',
        );
        _updateClock();
        _notify();
      }),
    );
    _subscriptions.add(
      player.stream.position.listen((value) {
        if (_disposed || !identical(player, boundPlayer)) return;
        position = value;
        _checkTransition();
        _checkGapless();
        // The player reports about 12 positions per second and each one redraws
        // the window. Five are enough for the bar and the lyrics.
        if (!playing ||
            value < progress.value ||
            value - progress.value >= progressStep) {
          progress.value = value;
        }
      }),
    );
    _subscriptions.add(
      player.stream.duration.listen((value) {
        if (_disposed || !identical(player, boundPlayer)) return;
        duration = value;
        session?.duration = value;
        _notify();
      }),
    );
    _subscriptions.add(
      player.stream.completed.listen((value) {
        if (_disposed || !identical(player, boundPlayer)) return;
        if (value && !opening && !_aboutToJoin(boundPlayer)) _finished();
      }),
    );
    _subscriptions.add(
      player.stream.playlist.listen((value) {
        if (_disposed || !identical(player, boundPlayer) || opening) return;
        if (value.index == 1) _join();
      }),
    );
    _watchLoads(boundPlayer);
    _subscriptions.add(
      player.stream.error.listen((message) {
        if (_disposed || !identical(player, boundPlayer)) return;
        PlaybackDiagnostics.shared.record(
          message.startsWith('tcp:') ? 'player_error_network' : 'player_error',
        );
        _handlePlayerError(boundPlayer);
      }),
    );
    _subscriptions.add(
      player.stream.log.listen((entry) {
        if (_disposed || !identical(player, boundPlayer)) return;
        _recordNativeLog(entry);
      }),
    );
  }

  void _finished() {
    _settle();
    playing = false;
    completed = true;
    final sleep = sleepAfterTrack;
    sleepAfterTrack = false;
    _notify();
    if (!sleep) unawaited(next(automatic: true));
  }

  // Without a crossfade, the next track is handed to the player before this
  // one ends: the player joins the two with no silence between them.
  _Staged? _staged, _loading;
  bool _staging = false;
  int? _stageFailed;
  static const _stageAhead = Duration(seconds: 15);

  /// Where the queue goes by itself; -1 when it stops.
  int get _following {
    if (sleepAfterTrack || queueIndex < 0 || queueIndex >= queue.length) {
      return -1;
    }
    if (repeat == PlaybackRepeat.track) return queueIndex;
    return nextQueueIndex(
      current: queueIndex,
      length: queue.length,
      repeat: repeat,
      shuffle: false,
      automatic: true,
    );
  }

  bool _joinsWith(int index) =>
      fadeSeconds <= 0 ||
      index == queueIndex + 1 && _sequentialAlbum(queue[index]);

  void _checkGapless() {
    if (_disposed ||
        !playing ||
        opening ||
        buffering ||
        seeking ||
        _staging ||
        _staged != null ||
        _tail != null ||
        _preparing ||
        duration <= Duration.zero) {
      return;
    }
    final left = duration - position;
    if (left > _stageAhead || left < const Duration(milliseconds: 300)) return;
    final index = _following;
    if (index < 0 ||
        !_joinsWith(index) ||
        _stageFailed == queueKeys[queueIndex]) {
      return;
    }
    unawaited(_stage(index));
  }

  Future<void> _stage(int index) async {
    _staging = true;
    final target = player;
    final from = queueKeys[queueIndex], key = queueKeys[index];
    var track = queue[index];
    bool valid() {
      final next = _following;
      return !_disposed &&
          identical(player, target) &&
          !opening &&
          queueIndex >= 0 &&
          queueIndex < queueKeys.length &&
          queueKeys[queueIndex] == from &&
          next >= 0 &&
          queueKeys[next] == key &&
          _joinsWith(next);
    }

    try {
      if (track.cover == null && track.hasArtwork && coverLoader != null) {
        try {
          track = track.withCover(await coverLoader!(track.id));
        } catch (_) {
          // The picture is optional.
        }
      }
      final source = resolver == null
          ? Uri.file(track.localPath!)
          : await resolver!.resolve(track);
      final headers = resolver == null
          ? <String, String>{}
          : await mediaHeaders(resolver!, track, source);
      if (!valid()) return;
      final native = target.platform;
      if (native is NativePlayer) {
        // Opened ahead without its headers, a private address would fail.
        await native.setProperty(
          'prefetch-playlist',
          headers.isEmpty ? 'yes' : 'no',
        );
        if (!valid()) return;
      }
      final staged = _Staged(key, track, source);
      _staged = _loading = staged;
      if (source.scheme == 'file') {
        onSource?.call(track, source.toFilePath());
      }
      await target.add(Media(source.toString(), httpHeaders: headers));
      if (!identical(_staged, staged)) await _unstage(target);
    } catch (_) {
      // The ordinary advance at the end of the track is still there.
      _staged = null;
      _stageFailed = from;
    } finally {
      _staging = false;
    }
  }

  /// The queue changed: what was handed to the player may no longer be next.
  void _checkStaged() {
    final staged = _staged;
    if (staged == null || opening) return;
    final index = _following;
    if (index >= 0 && queueKeys[index] == staged.key && _joinsWith(index)) {
      return;
    }
    _staged = _loading = null;
    unawaited(_unstage(player));
  }

  static Future<void> _unstage(Player target) async {
    try {
      if (target.state.playlist.medias.length > 1 &&
          target.state.playlist.index == 0) {
        await target.remove(1);
      }
    } catch (_) {
      // Opening another track replaces the list anyway.
    }
  }

  /// Between two joined files the player may say for an instant that it
  /// stopped. If it really did, the queue goes on as usual.
  bool _aboutToJoin(Player target) {
    final waiting = _staged;
    if (waiting == null ||
        opening ||
        duration - position > const Duration(milliseconds: 1500)) {
      return false;
    }
    if (_joinCheck?.isActive ?? false) return true;
    _joinCheck = Timer(const Duration(milliseconds: 600), () {
      if (_disposed ||
          !identical(player, target) ||
          !identical(_staged, waiting)) {
        return;
      }
      if (target.state.completed) {
        _staged = null;
        _finished();
      } else if (!target.state.playing && playing) {
        _settle();
        _generation++;
        playing = false;
        _updateClock();
        _notify();
      }
    });
    return true;
  }

  Timer? _joinCheck;

  /// The player went on to the track that was waiting.
  void _join() {
    final staged = _staged;
    _staged = null;
    final index = staged == null ? -1 : queueKeys.indexOf(staged.key);
    if (staged == null || index < 0) {
      unawaited(next(automatic: true));
      return;
    }
    _joinCheck?.cancel();
    _settle();
    _generation++;
    _errorCheck?.cancel();
    queueIndex = index;
    final track = staged.track;
    current = track;
    streaming = staged.source.scheme != 'file';
    error = null;
    completed = false;
    playing = true;
    buffering = false;
    position = Duration.zero;
    progress.value = Duration.zero;
    if (track.duration > Duration.zero) duration = track.duration;
    session = ListeningSession(track, DateTime.now().toUtc())
      ..duration = duration;
    _attemptedKey = null;
    _stageFailed = null;
    PlaybackDiagnostics.shared.record('gapless_join');
    _updateClock();
    _notify();
    unawaited(_dropPlayed(player));
    unawaited(_reportLevel(player, track));
  }

  static Future<void> _dropPlayed(Player target) async {
    try {
      if (target.state.playlist.medias.length > 1) await target.remove(0);
    } catch (_) {
      // It only keeps the list short.
    }
  }

  // Equal volume (5.0.1). Files with ReplayGain or R128 data are read by the
  // player itself; the others use what was measured before.
  String leveling = 'off';

  /// Volume to add to a file without that data, in dB.
  Future<double?> Function(Track track, String mode)? loudness;

  /// Which file is going to play, so that it can be measured.
  void Function(Track track, String path)? onSource;

  /// The gain written in the file that started, when it has one.
  void Function(Track track, double gain, double? peak)? onLevelTag;
  final _gains = Expando<double>();
  final _watched = Expando<bool>();

  Future<void> configureLeveling(String mode) async {
    if (leveling == mode) return;
    leveling = mode;
    final active = current;
    if (active == null || !_nativeConfigured) return;
    await _readGain(player, active);
    await _applyLevel(player);
    await _reportLevel(player, active);
  }

  Future<void> _readGain(Player target, Track track) async {
    var gain = 0.0;
    if (leveling != 'off') {
      try {
        gain = await loudness?.call(track, leveling) ?? 0;
      } catch (_) {
        // Without the measure, the track plays as it is.
      }
    }
    _gains[target] = gain.isFinite ? gain.clamp(-30.0, 12.0) : 0;
  }

  /// Changes the volume of the current track little by little, for a measure
  /// that came with the music already playing.
  Future<void> levelCurrent(String id) async {
    final target = player, active = current;
    if (leveling == 'off' || active?.id != id || !_nativeConfigured) return;
    final from = _gains[target] ?? 0;
    await _readGain(target, active!);
    final to = _gains[target] ?? 0;
    const steps = 20;
    for (var i = 1; i <= steps; i++) {
      if (_disposed ||
          !identical(player, target) ||
          current?.id != id ||
          leveling == 'off') {
        return;
      }
      _gains[target] = from + (to - from) * i / steps;
      await _applyLevel(target);
      await Future<void>.delayed(const Duration(milliseconds: 80));
    }
  }

  /// Joined files change with no call to [open]: the gain of the next one is
  /// set at the moment the player loads it.
  void _watchLoads(Player target) {
    final native = target.platform;
    if (native is! NativePlayer || _watched[target] == true) return;
    _watched[target] = true;
    native.onLoadHooks.add(() async {
      // The player may tell of the new track before it loads the file.
      final staged = _loading;
      _loading = null;
      if (_disposed ||
          staged == null ||
          opening ||
          leveling == 'off' ||
          !identical(player, target)) {
        return;
      }
      await _readGain(target, staged.track);
      await _applyLevel(target);
    });
  }

  Future<void> _reportLevel(Player target, Track track) async {
    final native = target.platform;
    if (leveling == 'off' || native is! NativePlayer || onLevelTag == null) {
      return;
    }
    Future<double?> number(String name) async {
      try {
        final text = await native.getProperty(name);
        return double.tryParse(
          text.trim().split(RegExp(r'\s+')).first.replaceAll(',', '.'),
        );
      } catch (_) {
        return null;
      }
    }

    await Future<void>.delayed(const Duration(milliseconds: 600));
    if (_disposed || !identical(player, target) || current?.id != track.id) {
      return;
    }
    var gain = await number('metadata/by-key/REPLAYGAIN_TRACK_GAIN');
    if (gain == null) {
      final r128 = await number('metadata/by-key/R128_TRACK_GAIN');
      if (r128 != null) gain = r128 / 256 + 5;
    }
    final peak = await number('metadata/by-key/REPLAYGAIN_TRACK_PEAK');
    if (gain == null || current?.id != track.id) return;
    onLevelTag?.call(track, gain, peak);
  }

  Timer? _errorCheck;
  DateTime? _lastNativeLog;

  /// Native errors can be recoverable, for example during a reconnection. While
  /// audio is running, confirm that it really stopped before saying so.
  void _handlePlayerError(Player failed) {
    if (!playing || opening || !failed.state.playing) {
      _showPlaybackError();
      return;
    }
    final active = current;
    final before = position;
    _errorCheck?.cancel();
    _errorCheck = Timer(const Duration(seconds: 2), () {
      if (_disposed ||
          !identical(player, failed) ||
          current?.id != active?.id ||
          opening) {
        return;
      }
      if (failed.state.playing &&
          !failed.state.buffering &&
          position != before) {
        PlaybackDiagnostics.shared.record('player_error_recovered');
        return;
      }
      _showPlaybackError();
    });
  }

  void _showPlaybackError() {
    // A song opened only to be ready does not make the queue go on.
    final wanted = session != null;
    _settle();
    playing = false;
    error = 'Não foi possível reproduzir este arquivo.';
    _notify();
    final track = current;
    if (track != null && sourceLost != null) {
      unawaited(_leaveLostSource(track, wanted));
    }
  }

  /// Whether the source of a song that failed stopped answering, and whether a
  /// song plays without asking its source.
  Future<bool> Function(Track track)? sourceLost, playable;

  /// How many songs of the queue are looked at after one without a source.
  static const lostLimit = 200;

  /// The song failed because its source is down: the queue goes on with the
  /// next one that plays. It never goes around the whole library.
  Future<void> _leaveLostSource(Track track, bool playing) async {
    bool changed() => _disposed || opening || current?.id != track.id;
    try {
      if (!await sourceLost!(track) || changed()) return;
      error = const MediaSourceUnreachable().message;
      _notify();
      if (!playing || playable == null) return;
      final keys = List<int>.of(queueKeys), from = queueIndex;
      for (var step = 1; step <= lostLimit && step < keys.length; step++) {
        var index = from + step;
        if (index >= keys.length) {
          if (repeat != PlaybackRepeat.queue) return;
          index -= keys.length;
        }
        if (!await playable!(queue[index])) {
          if (changed() || !listEquals(keys, queueKeys)) return;
          continue;
        }
        if (changed() || !listEquals(keys, queueKeys)) return;
        queueIndex = index;
        await open(queue[index]);
        return;
      }
    } catch (_) {
      // The message of the failure stays.
    }
  }

  /// Only the sender and level are kept: message text may contain addresses.
  void _recordNativeLog(PlayerLog entry) {
    if (entry.text.toLowerCase().contains('underrun')) {
      PlaybackDiagnostics.shared.record('audio_underrun');
      return;
    }
    final now = DateTime.now();
    final last = _lastNativeLog;
    if (last != null && now.difference(last) < const Duration(seconds: 1)) {
      return;
    }
    _lastNativeLog = now;
    final source = entry.prefix.toLowerCase().replaceAll(
      RegExp(r'[^a-z0-9]+'),
      '_',
    );
    PlaybackDiagnostics.shared.record('native_${entry.level}_$source');
  }

  static const progressStep = Duration(milliseconds: 200);

  /// Read-ahead and rewind buffers in bytes. media_kit asks for 32 MB each,
  /// also for files on disk. Streams keep the whole read-ahead, which is what
  /// protects them from a slow connection; only the part already played gets
  /// smaller.
  static ({int ahead, int behind}) bufferBytes({required bool local}) => local
      ? (ahead: 8 << 20, behind: 1 << 20)
      : (ahead: 32 << 20, behind: 8 << 20);

  static Future<void> _limitBuffers(Player target, Uri source) async {
    final native = target.platform;
    if (native is! NativePlayer) return;
    final size = bufferBytes(local: source.scheme == 'file');
    await native.setProperty('demuxer-max-bytes', '${size.ahead}');
    await native.setProperty('demuxer-max-back-bytes', '${size.behind}');
  }

  /// Larger buffers and reconnection, chosen in Settings. Read when a player
  /// is configured, so a change applies the next time the app opens.
  static bool stabilityProfile = false;

  static Player _createPlayer() => Player(
    configuration: const PlayerConfiguration(logLevel: MPVLogLevel.warn),
  );

  Future<void> _configureNative(NativePlayer native) async {
    // Lyrics are handled by Music Time, without native sidecar loading.
    await native.setProperty('sub-auto', 'no');
    await native.setProperty('vid', 'no');
    // MediaCache owns persistent downloads; native read-ahead stays in RAM.
    await native.setProperty('cache-on-disk', 'no');
    if (stabilityProfile ||
        Platform.environment['MUSIC_TIME_AUDIO_TUNING'] == '1') {
      // Profile against dropouts. Off by default until longer measurements on
      // real devices confirm the improvement.
      await native.setProperty('audio-buffer', '0.8');
      await native.setProperty('demuxer-readahead-secs', '20');
      await native.setProperty('network-timeout', '20');
      await native.setProperty(
        'stream-lavf-o',
        'reconnect=1,reconnect_streamed=1,reconnect_delay_max=5',
      );
      PlaybackDiagnostics.shared.record('audio_tuning_enabled');
    }
    if (Platform.environment['MUSIC_TIME_NULL_AUDIO'] == '1') {
      // Automated runs on machines without a sound device. Playback keeps real
      // timing and produces no sound.
      await native.setProperty('ao', 'null');
    } else if (Platform.isWindows) {
      // Restrict the backend list (no trailing comma): the bundled OpenAL
      // fallback can pass a null renderer string to strstr and crash the
      // process when opening 32-bit audio without a valid OpenAL context.
      // WASAPI failure must surface as a playback error, not select OpenAL.
      await native.setProperty('ao', 'wasapi');
    }
  }

  final void Function(ListeningSession)? onListening;
  final MediaSourceResolver? resolver;
  final Future<Uint8List?> Function(String)? coverLoader;
  Future<List<Track>> Function(Track, List<Track>)? continuous;
  bool extending = false;
  Future<Map<int, Track>> Function(List<Track>, List<int>)? _smartFlow;
  final automaticEntries = <int, String>{};
  final _flowHandled = <int>{};
  bool _flowBusy = false;
  String _flowAttempt = '';

  Set<int> get automaticIndices => {
    for (var i = 0; i < queueKeys.length; i++)
      if (automaticEntries.containsKey(queueKeys[i])) i,
  };
  String? automaticOrigin(int index) =>
      automaticEntries[queueKeys[index]] == 'flow_played'
      ? 'flow'
      : automaticEntries[queueKeys[index]];
  Map<String, dynamic> get automationSnapshot => {
    'queue': queue.map((t) => t.id).toList(),
    'origins': [for (final key in queueKeys) automaticEntries[key]],
    'handled': [
      for (var i = 0; i < queueKeys.length; i++)
        if (_flowHandled.contains(queueKeys[i])) i,
    ],
  };
  void restoreAutomationSnapshot(Map<String, dynamic> value) {
    final ids = value['queue'],
        origins = value['origins'],
        handled = value['handled'];
    if (ids is! List ||
        origins is! List ||
        origins.length != queue.length ||
        !listEquals(ids, queue.map((t) => t.id).toList())) {
      return;
    }
    automaticEntries.clear();
    for (var i = 0; i < origins.length; i++) {
      if (origins[i] == 'flow' ||
          origins[i] == 'flow_played' ||
          origins[i] == 'queue') {
        automaticEntries[queueKeys[i]] = origins[i] as String;
      }
    }
    _flowHandled.clear();
    if (handled is List) {
      for (final i in handled) {
        if (i is int && i >= 0 && i < queue.length) {
          _flowHandled.add(queueKeys[i]);
        }
      }
    }
    if (_smartFlow == null) _removeFutureFlow();
  }

  void _removeFutureFlow() {
    for (var i = queue.length - 1; i > queueIndex; i--) {
      if (automaticEntries[queueKeys[i]] != 'flow') continue;
      automaticEntries.remove(queueKeys[i]);
      _originalQueueKeys.remove(queueKeys[i]);
      queueKeys.removeAt(i);
      queue.removeAt(i);
    }
  }

  void configureSmartFlow(
    Future<Map<int, Track>> Function(List<Track>, List<int>)? recommend,
  ) {
    _smartFlow = recommend;
    _generation++;
    _removeFutureFlow();
    _flowHandled.removeWhere((key) => queueKeys.indexOf(key) >= queueIndex);
    _flowAttempt = '';
    _notify();
  }

  /// Prepare a bounded look-ahead without blocking audio or rescanning on ticks.
  Future<void> prepareFlow() async {
    final recommend = _smartFlow;
    if (_disposed ||
        opening ||
        _flowBusy ||
        recommend == null ||
        repeat != PlaybackRepeat.off ||
        queueIndex < 0) {
      return;
    }
    final keys = List<int>.of(queueKeys);
    final active = queueIndex;
    final signature = '$active:${keys.join(',')}';
    if (_flowAttempt == signature) return;
    _flowAttempt = signature;
    final anchors = <int>[];
    for (var i = active; i + 1 < keys.length && anchors.length < 12; i++) {
      if (!automaticEntries.containsKey(keys[i]) &&
          !_flowHandled.contains(keys[i])) {
        anchors.add(i);
      }
    }
    if (anchors.isEmpty) return;
    _flowBusy = true;
    try {
      final suggestions = await recommend(List.of(queue), anchors);
      if (_disposed ||
          !identical(recommend, _smartFlow) ||
          opening ||
          repeat != PlaybackRepeat.off ||
          active != queueIndex ||
          !listEquals(keys, queueKeys)) {
        _flowAttempt = '';
        return;
      }
      final used = queue.map((t) => t.id).toSet();
      for (final i in anchors.reversed) {
        _flowHandled.add(keys[i]);
        final track = suggestions[i];
        if (track == null || !used.add(track.id)) continue;
        final key = _nextQueueKey++;
        queue.insert(i + 1, track);
        queueKeys.insert(i + 1, key);
        automaticEntries[key] = 'flow';
        final original = _originalQueueKeys.indexOf(keys[i]);
        if (original >= 0) _originalQueueKeys.insert(original + 1, key);
      }
      _generation++;
      _notify(prepareSuggestions: false);
    } catch (_) {
      // Optional suggestions never interrupt or replace user choices.
    } finally {
      _flowBusy = false;
      if (_flowAttempt.isEmpty && !_disposed) {
        scheduleMicrotask(() => unawaited(prepareFlow()));
      }
    }
  }

  /// Position updates must not rebuild the library or schedule prefetch work.
  final progress = ValueNotifier<Duration>(Duration.zero);
  Player player = _createPlayer();
  int fadeSeconds = 0;
  String fadeMode = 'fixed';
  void configureFade({required String mode, required int seconds}) {
    if (fadeMode == mode && fadeSeconds == seconds) return;
    fadeMode = mode;
    fadeSeconds = seconds;
    unawaited(_finishFade());
    _checkStaged();
  }

  int get _transitionSeconds => fadeMode == 'auto'
      ? (automaticOverlapMs(
                  duration,
                  queueIndex >= 0 && queueIndex + 1 < queue.length
                      ? queue[queueIndex + 1].duration
                      : Duration.zero,
                ) /
                1000)
            .ceil()
      : fadeSeconds;
  Player? _tail;
  ListeningSession? _tailSession;
  final Stopwatch _tailClock = Stopwatch();
  bool get transitioning => _tail != null;
  double _fadeFraction = 1;
  String? _activeFadeMode;

  void _settleTail() {
    final tail = _tailSession;
    if (tail == null) return;
    _tailClock.stop();
    tail.addListening(_tailClock.elapsed);
    _tailClock.reset();
    onListening?.call(tail);
    if (_tail?.state.playing == true && _tail?.state.buffering == false) {
      _tailClock.start();
    }
  }

  int _generation = 0;
  bool _preparing = false;
  int? _attemptedKey;
  bool _eqEnabled = false;
  ParametricEqProfile? _eqProfile;
  List<double> _eqGains = const [0, 0, 0, 0, 0];

  Timer? _sleepTimer;
  DateTime? sleepAt;
  Duration? sleepDelay;
  bool sleepAfterTrack = false;
  bool get sleeping => sleepAt != null || sleepAfterTrack;

  /// Pauses after [delay] or when the current track ends. With neither, the
  /// sleep timer is turned off. It is not kept between sessions.
  void setSleepTimer({Duration? delay, bool afterTrack = false}) {
    if (_disposed) return;
    _sleepTimer?.cancel();
    sleepDelay = delay;
    sleepAt = delay == null ? null : DateTime.now().add(delay);
    sleepAfterTrack = afterTrack;
    if (delay != null) {
      _sleepTimer = Timer(delay, () => unawaited(_sleepNow()));
    }
    if (afterTrack) {
      // A transition already being prepared would start the next track.
      _generation++;
      _attemptedKey = null;
    }
    _notify();
  }

  Future<void> _sleepNow() async {
    if (_disposed) return;
    if (opening) {
      _sleepTimer = Timer(
        const Duration(seconds: 1),
        () => unawaited(_sleepNow()),
      );
      return;
    }
    sleepAt = null;
    sleepDelay = null;
    _generation++;
    _attemptedKey = null;
    await _finishFade();
    if (_disposed) return;
    try {
      await player.pause();
    } catch (_) {
      error = 'Falha ao controlar reprodução.';
    }
    _notify();
  }

  void _checkTransition() {
    if (fadeSeconds <= 0 ||
        sleepAfterTrack ||
        !playing ||
        opening ||
        buffering ||
        seeking ||
        _disposed ||
        _preparing ||
        _tail != null ||
        repeat == PlaybackRepeat.track ||
        queueIndex < 0 ||
        queueIndex + 1 >= queue.length ||
        duration.inMilliseconds < _transitionSeconds * 2000 ||
        _attemptedKey == queueKeys[queueIndex]) {
      return;
    }
    final remaining = duration - position;
    if (remaining.inMilliseconds < 400 ||
        remaining.inMilliseconds >= (_transitionSeconds + 3) * 1000) {
      return;
    }
    final next = queue[queueIndex + 1];
    if (fadeMode == 'mix' &&
        (next.localPath == null || current?.localPath == null)) {
      return;
    }
    if (_sequentialAlbum(next)) return;
    _attemptedKey = queueKeys[queueIndex];
    unawaited(_overlap(next, queueKeys[queueIndex + 1], _generation));
  }

  /// The next track of the same album, in order: it keeps the passage of the
  /// record.
  bool _sequentialAlbum(Track next) =>
      !shuffle &&
      current != null &&
      current!.album.trim().isNotEmpty &&
      current!.album == next.album &&
      (current!.albumArtist.isEmpty ? current!.artist : current!.albumArtist) ==
          (next.albumArtist.isEmpty ? next.artist : next.albumArtist);

  Future<void> _overlap(Track next, int nextKey, int generation) async {
    _preparing = true;
    Player? incoming;
    final outgoingKey = queueKeys[queueIndex];
    var interrupted = false, swapped = false;
    PlaybackDiagnostics.shared.record('crossfade_prepare');
    try {
      // Queue entries omit artwork bytes. Hydrate the staged track just as in
      // open(), before publishing it to the player bar and OS media controls.
      if (next.cover == null && next.hasArtwork && coverLoader != null) {
        try {
          next = next.withCover(await coverLoader!(next.id));
        } catch (_) {
          // Optional artwork must never prevent playback.
        }
        if (_disposed || generation != _generation) return;
      }
      final staged = _createPlayer();
      incoming = staged;
      await staged.setVolume(0);
      if (staged.platform is NativePlayer) {
        await _configureNative(staged.platform as NativePlayer);
      }
      final source = resolver == null
          ? Uri.file(next.localPath!)
          : await resolver!.resolve(next);
      final headers = resolver == null
          ? <String, String>{}
          : await mediaHeaders(resolver!, next, source);
      await _limitBuffers(staged, source);
      if (source.scheme == 'file') onSource?.call(next, source.toFilePath());
      await staged.open(
        Media(source.toString(), httpHeaders: headers),
        play: false,
      );
      if (staged.state.duration <= Duration.zero) {
        await staged.stream.duration
            .firstWhere((value) => value > Duration.zero)
            .timeout(const Duration(seconds: 3));
      }
      final mode = fadeMode;
      bool valid() {
        final result =
            generation == _generation &&
            !_disposed &&
            playing &&
            !opening &&
            !seeking &&
            fadeSeconds > 0 &&
            !sleepAfterTrack &&
            queueIndex >= 0 &&
            queueKeys[queueIndex] == outgoingKey &&
            queueIndex + 1 < queueKeys.length &&
            queueKeys[queueIndex + 1] == nextKey &&
            repeat != PlaybackRepeat.track &&
            fadeMode == mode;
        if (!result) interrupted = true;
        return result;
      }

      if (!valid()) return;
      int? window = mode == 'auto'
          ? automaticOverlapMs(duration, staged.state.duration)
          : null;
      if (mode != 'fixed' &&
          current?.localPath != null &&
          next.localPath != null) {
        try {
          final analyzed = await smartOverlapMs(
            current!.localPath!,
            next.localPath!,
            mode == 'auto' ? (window! / 1000).ceil() : fadeSeconds,
            mixOnly: mode == 'mix',
          );
          if (analyzed != null) {
            window = window == null || analyzed < window ? analyzed : window;
          } else if (mode == 'mix') {
            return;
          }
        } catch (_) {
          // Optional analysis must not cancel a usable automatic/fixed fade.
          if (mode == 'mix') return;
        }
      }
      if (!valid() || window == 0) return;
      window ??= fadeSeconds * 1000;
      if (window > 0) {
        while (valid() && (duration - position).inMilliseconds > window) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
      }
      if (!valid()) return;
      await _readGain(staged, next);
      if (_eqEnabled) {
        if (_eqProfile != null) {
          await _applyParametric(staged, true, _eqProfile!);
        } else {
          await _applyEqualizer(staged, true, _eqGains);
        }
      } else if (leveling != 'off') {
        await _applyLevel(staged);
      }
      final milliseconds = (duration - position).inMilliseconds;
      if (!valid() || milliseconds < 250) return;
      if (mode == 'mix' && _eqEnabled) return;
      if (mode == 'mix') await staged.setVolume(volume);
      await staged.play();
      if (!valid()) return;
      final outgoing = player;
      _settle();
      for (final sub in _subscriptions) {
        unawaited(sub.cancel());
      }
      _subscriptions.clear();
      player = staged;
      incoming = null;
      swapped = true;
      streaming = source.scheme != 'file';
      PlaybackDiagnostics.shared.record('crossfade_start');
      _tail = outgoing;
      _tailSession = session;
      _tailClock
        ..reset()
        ..start();
      _activeFadeMode = mode;
      _fadeFraction = mode == 'mix' ? 1 : 0;
      current = next;
      queueIndex++;
      position = staged.state.position;
      duration = staged.state.duration;
      completed = false;
      playing = true;
      buffering = staged.state.buffering;
      session = ListeningSession(next, DateTime.now().toUtc())
        ..duration = duration;
      _bindPlayer();
      _updateClock();
      _notify();
      unawaited(_reportLevel(staged, next));
      final elapsed = Stopwatch()..start();
      while (identical(_tail, outgoing) && !_disposed) {
        final fraction = (elapsed.elapsedMilliseconds / milliseconds).clamp(
          0.0,
          1.0,
        );
        _fadeFraction = fraction;
        if (_tailClock.elapsed >= const Duration(seconds: 1)) _settleTail();
        if (mode != 'mix') {
          await Future.wait([
            staged.setVolume(volume * fraction),
            outgoing.setVolume(volume * (1 - fraction)),
          ]);
        }
        if (fraction >= 1) break;
        await Future<void>.delayed(const Duration(milliseconds: 45));
      }
    } catch (_) {
      // A failed preload leaves the ordinary end-of-track advance available.
    } finally {
      // An attempt interrupted by pause, seek or a queue change may run again.
      // Failures and tracks that cannot be mixed are not retried.
      if (!swapped &&
          (interrupted || generation != _generation) &&
          _attemptedKey == outgoingKey) {
        _attemptedKey = null;
      }
      if (incoming != null) await incoming.dispose();
      if (_tail != null) await _finishFade();
      _preparing = false;
    }
  }

  Future<void> _finishFade() async {
    _generation++;
    _settleTail();
    _tailClock.stop();
    _tailSession = null;
    _activeFadeMode = null;
    _fadeFraction = 1;
    final tail = _tail;
    _tail = null;
    if (tail != null) {
      await tail.dispose();
      if (!_disposed) await player.setVolume(volume);
    }
  }

  static const equalizerFrequencies = equalizerBands;

  /// Volume added to the equalizer of the current output, in dB, on top of
  /// the reduction that makes room for its boosts.
  double _eqPreamp = 0;
  double get equalizerPreamp => _eqPreamp;

  /// Keeps [value] for the next equalizer change.
  set equalizerPreamp(double value) =>
      _eqPreamp = value.isFinite ? value.clamp(-12.0, 12.0).toDouble() : 0;

  /// Changes only the preamp: the filters stay, so it is not audible as a cut.
  Future<void> setEqualizerPreamp(double value) async {
    equalizerPreamp = value;
    if (!_eqEnabled || player.platform is! NativePlayer) return;
    await _applyLevel(player);
  }

  /// What the equalizer adds to the volume, or takes from it.
  double get _eqRoom => _eqEnabled
      ? (_eqProfile?.effectivePreamp ??
                filterHeadroom(bandFilters(_eqGains))) +
            _eqPreamp
      : 0;

  /// The equalizer and the equal volume share the gain of the player:
  /// replaygain-preamp goes on top of what the file says, and
  /// replaygain-fallback is used by the files that say nothing.
  Future<void> _applyLevel(Player target, {double? room}) async {
    final native = target.platform;
    if (native is! NativePlayer) return;
    final base = room ?? _eqRoom;
    String text(double value) => value == 0 ? '0' : value.toStringAsFixed(2);
    await native.setProperty(
      'replaygain',
      const {'track', 'album'}.contains(leveling) ? leveling : 'no',
    );
    await native.setProperty('replaygain-preamp', text(base));
    await native.setProperty(
      'replaygain-fallback',
      text(base + (leveling == 'off' ? 0 : _gains[target] ?? 0)),
    );
  }
  Future<void> setEqualizer(bool enabled, List<double> gains) async {
    await _finishFade();
    await _applyEqualizer(player, enabled, gains);
    _eqEnabled = enabled;
    _eqGains = List.of(gains);
    _eqProfile = null;
  }

  Future<void> setParametricEqualizer(
    bool enabled,
    ParametricEqProfile profile,
  ) async {
    await _finishFade();
    await _applyParametric(player, enabled, profile);
    _eqEnabled = enabled;
    _eqProfile = profile;
  }

  Future<void> _applyParametric(
    Player target,
    bool enabled,
    ParametricEqProfile profile,
  ) async {
    if (target.platform is! NativePlayer) {
      throw UnsupportedError('Equalizador indisponível');
    }
    final native = target.platform as NativePlayer;
    await _applyLevel(
      target,
      room: enabled ? profile.effectivePreamp + _eqPreamp : 0,
    );
    await native.setProperty('af', enabled ? profile.nativeChain : '');
  }

  Future<void> _applyEqualizer(
    Player player,
    bool enabled,
    List<double> gains,
  ) async {
    if (player.platform is! NativePlayer) {
      throw UnsupportedError('Equalizador indisponível');
    }
    if (gains.length != equalizerFrequencies.length ||
        gains.any((v) => !v.isFinite || v < -12 || v > 12)) {
      throw ArgumentError('Ganhos inválidos');
    }
    final filters = bandFilters(gains);
    final native = player.platform as NativePlayer;
    // The bundled FFmpeg omits volume & aresample. Convert in mpv before
    // entering lavfi; 48 kHz also keeps all five bands below Nyquist.
    // Room for the loudest point of the curve, not for the sum of the bands:
    // adding them up made presets such as Rock 9 dB quieter than needed.
    await _applyLevel(
      player,
      room: enabled ? filterHeadroom(filters) + _eqPreamp : 0,
    );
    await native.setProperty(
      'af',
      enabled
          ? 'format=format=floatp:srate=48000,lavfi=[${filters.map((f) => f.native).join(',')}]'
          : '',
    );
  }

  final List<StreamSubscription<dynamic>> _subscriptions = [];
  final Stopwatch _clock = Stopwatch();
  late final Timer _timer;
  final List<Track> queue = [];
  String? queueTitle;
  final queueKeys = <int>[];
  final _originalQueueKeys = <int>[];
  List<int> get originalQueueOrder {
    final positions = {
      for (var i = 0; i < queueKeys.length; i++) queueKeys[i]: i,
    };
    final ordered = _originalQueueKeys.where(positions.containsKey).toList();
    final known = ordered.toSet();
    ordered.addAll(queueKeys.where((key) => !known.contains(key)));
    return ordered.map((key) => positions[key]!).toList();
  }

  void restoreShuffleSnapshot(Map<String, dynamic> snapshot) {
    final ids = snapshot['queue'], order = snapshot['order'];
    if (!shuffle ||
        ids is! List ||
        order is! List ||
        !listEquals(ids, queue.map((t) => t.id).toList()) ||
        order.length != queue.length ||
        order.any((i) => i is! int || i < 0 || i >= queue.length) ||
        order.toSet().length != queue.length) {
      return;
    }
    _originalQueueKeys
      ..clear()
      ..addAll(order.cast<int>().map((i) => queueKeys[i]));
  }

  int _nextQueueKey = 0;

  /// Compact description of the queue arrangement. While it stays equal, the
  /// stored queue and its restore snapshots do not need to be written again.
  List<int> get queueLayout => [
    ...queueKeys,
    -1,
    ..._originalQueueKeys,
    -1,
    shuffle ? 1 : 0,
    ..._flowHandled,
    -1,
    for (final entry in automaticEntries.entries) ...[
      entry.key,
      entry.value.hashCode,
    ],
  ];
  bool get canGoPrevious => queueIndex > 0;
  int queueIndex = -1;
  List<Track> upcoming(int count) {
    final values = queue.skip(queueIndex + 1).take(count).toList();
    if (repeat == PlaybackRepeat.queue && values.length < count) {
      values.addAll(queue.take(count - values.length));
    }
    return values;
  }

  PlaybackRepeat repeat = PlaybackRepeat.off;
  bool shuffle = false;
  double volume = 100;
  double volumeBeforeMute = 100;
  bool _muted = false;

  /// The volume to save: closing the app muted keeps the one from before.
  double get volumeToKeep => _muted ? volumeBeforeMute : volume;
  Future<void> toggleMute() async {
    if (volume > 0) {
      volumeBeforeMute = volume;
      final silence = setVolume(0);
      _muted = true;
      await silence;
    } else {
      await setVolume(volumeBeforeMute > 0 ? volumeBeforeMute : 100);
    }
  }

  Track? current;

  /// True while the active track is being read from the network.
  bool streaming = false;
  ListeningSession? session;
  bool playing = false, buffering = false, opening = false;
  bool completed = false, seeking = false, _disposed = false;
  bool _nativeConfigured = false;
  Duration position = Duration.zero, duration = Duration.zero;
  String? error;

  void _notify({bool prepareSuggestions = true}) {
    // History stays history even when shuffle moves it after the current song.
    if (queueIndex >= 0 &&
        queueIndex < queueKeys.length &&
        current?.id == queue[queueIndex].id &&
        automaticEntries[queueKeys[queueIndex]] == 'flow') {
      automaticEntries[queueKeys[queueIndex]] = 'flow_played';
    }
    if (!_disposed) {
      _checkStaged();
      notifyListeners();
      // Queue/state events prepare suggestions, never the playback clock.
      if (prepareSuggestions) {
        scheduleMicrotask(() {
          if (!_disposed) unawaited(prepareFlow());
        });
      }
    }
  }

  void _settle() {
    _clock.stop();
    session?.addListening(_clock.elapsed);
    if (session != null) {
      onListening?.call(session!);
    }
    _clock.reset();
  }

  void _updateClock() {
    if (playing && !buffering && !opening && !seeking && !_disposed) {
      _clock.start();
    }
  }

  /// Apply catalog changes without reopening audio or creating a new audition.
  Future<void> refreshMetadata(List<Track> tracks) async {
    if (_disposed) return;
    final updated = {for (final track in tracks) track.id: track};
    for (var i = 0; i < queue.length; i++) {
      queue[i] = updated[queue[i].id] ?? queue[i];
    }
    final active = current;
    final metadata = active == null ? null : updated[active.id];
    if (metadata == null) {
      _notify();
      return;
    }
    Track value = metadata;
    if (value.cover == null && value.hasArtwork && coverLoader != null) {
      try {
        value = value.withCover(await coverLoader!(value.id));
      } catch (_) {
        // Optional cover failure does not interrupt the current music.
      }
    }
    if (_disposed || !identical(current, active)) return;
    current = value;
    final listening = session;
    if (listening != null && listening.track.id == value.id) {
      session = ListeningSession(value, listening.startedAt)
        ..listened = listening.listened
        ..duration = listening.duration
        ..claimed = listening.claimed;
    }
    _notify();
  }

  Future<void> open(
    Track track, {
    bool play = true,
    Duration start = Duration.zero,
  }) async {
    if (opening || _disposed) return;
    opening = true;
    _staged = _loading = null;
    _stageFailed = null;
    _joinCheck?.cancel();
    await _finishFade();
    _attemptedKey = null;
    _settle();
    playing = false;
    completed = false;
    if (track.cover == null && track.hasArtwork && coverLoader != null) {
      // The picture does not hold the sound: when it takes long, it comes
      // after the music starts.
      final id = track.id;
      final picture = coverLoader!(id);
      try {
        track = track.withCover(
          await picture.timeout(const Duration(milliseconds: 80)),
        );
      } on TimeoutException {
        unawaited(_attachCover(id, picture));
      } catch (_) {
        /* Artwork failure must not prevent audio playback. */
      }
      if (_disposed) {
        opening = false;
        return;
      }
    }
    current = track;
    streaming = false;
    _errorCheck?.cancel();
    session = play ? ListeningSession(track, DateTime.now().toUtc()) : null;
    error = null;
    position = Duration.zero;
    duration = Duration.zero;
    var failed = false;
    _notify();
    try {
      if (!_nativeConfigured && player.platform is NativePlayer) {
        await _configureNative(player.platform as NativePlayer);
        _nativeConfigured = true;
      }
      final source = resolver != null
          ? await resolver!.resolve(track)
          : Uri.file(track.localPath!);
      final headers = resolver == null
          ? <String, String>{}
          : await mediaHeaders(resolver!, track, source);
      streaming = source.scheme != 'file';
      PlaybackDiagnostics.shared.record(
        streaming ? 'track_open_network' : 'track_open_file',
      );
      await _limitBuffers(player, source);
      if (leveling != 'off') {
        await _readGain(player, track);
        await _applyLevel(player);
      }
      if (!streaming) onSource?.call(track, source.toFilePath());
      await player.open(
        Media(source.toString(), httpHeaders: headers),
        play: false,
      );
      if (start > Duration.zero) await player.seek(start);
      if (play && !_disposed) await player.play();
      unawaited(_reportLevel(player, track));
    } on MediaSourceFailure catch (failure) {
      error = failure.message;
      failed = true;
    } catch (_) {
      error = 'Não foi possível abrir este arquivo.';
      failed = true;
    } finally {
      opening = false;
      _updateClock();
      _notify();
    }
    if (failed && !_disposed && sourceLost != null) {
      unawaited(_leaveLostSource(track, play));
    }
  }

  Future<void> _attachCover(String id, Future<Uint8List?> picture) async {
    try {
      final bytes = await picture;
      final active = current;
      if (_disposed || bytes == null || active?.id != id) return;
      if (active!.cover != null) return;
      current = active.withCover(bytes);
      _notify(prepareSuggestions: false);
    } catch (_) {
      // The track plays without its picture.
    }
  }

  /// A queue is about to be changed for another list of songs.
  void Function(LeftQueue left)? onLeft;

  void _leave(List<Track> next) {
    final told = onLeft;
    if (told == null || queue.length < 2) return;
    if (queueIndex < 0 || queueIndex >= queue.length) return;
    // Another song of the same list is not another queue.
    final ids = {for (final track in queue) track.id};
    if (next.length == queue.length &&
        next.every((track) => ids.contains(track.id))) {
      return;
    }
    // Nothing of it was heard.
    if (queueIndex == 0 && position < const Duration(seconds: 1)) return;
    final rest = duration - position;
    told(
      LeftQueue(
        tracks: List.of(queue),
        index: queueIndex,
        position: position,
        finished:
            repeat == PlaybackRepeat.off &&
            queueIndex == queue.length - 1 &&
            (completed ||
                duration > Duration.zero && rest < const Duration(seconds: 5)),
        title: queueTitle,
        order: shuffle ? originalQueueOrder : null,
      ),
    );
  }

  /// Waits for the song that is opening. False when it takes too long.
  Future<bool> opened() async {
    for (var i = 0; opening && i < 200 && !_disposed; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    return !opening && !_disposed;
  }

  /// Goes back to a queue left before, from the point where it stopped.
  Future<void> resumeQueue(
    List<Track> tracks,
    int index,
    Duration at, {
    String? title,
    List<int>? order,
  }) async {
    // The song opened by mistake may still be loading.
    if (tracks.isEmpty || !await opened()) return;
    _leave(tracks);
    await restore(tracks, index, at, title: title, order: order, play: true);
  }

  Future<void> playQueue(List<Track> tracks, int index, {String? title}) async {
    if (opening || index < 0 || index >= tracks.length) return;
    _leave(tracks);
    queueTitle = title?.trim().isNotEmpty == true ? title!.trim() : null;
    final sameOrder = listEquals(tracks, queue);
    final copy = List<Track>.of(tracks);
    queue
      ..clear()
      ..addAll(copy);
    queueIndex = index;
    if (!sameOrder) {
      automaticEntries.clear();
      _flowHandled.clear();
      _flowAttempt = '';
      queueKeys
        ..clear()
        ..addAll(List.generate(queue.length, (_) => _nextQueueKey++));
      _originalQueueKeys.clear();
    }
    if (shuffle && !sameOrder) shuffleQueue();
    await open(queue[queueIndex]);
  }

  Future<void> restore(
    List<Track> tracks,
    int index,
    Duration position, {
    String? title,
    List<int>? order,
    bool play = false,
  }) async {
    if (tracks.isEmpty) return;
    automaticEntries.clear();
    _flowHandled.clear();
    _flowAttempt = '';
    queueTitle = title;
    queue
      ..clear()
      ..addAll(tracks);
    queueIndex = index.clamp(0, tracks.length - 1);
    queueKeys
      ..clear()
      ..addAll(List.generate(queue.length, (_) => _nextQueueKey++));
    _originalQueueKeys
      ..clear()
      ..addAll(queueKeys);
    if (order != null) {
      restoreShuffleSnapshot({
        'queue': [for (final track in tracks) track.id],
        'order': order,
      });
    }
    await open(queue[queueIndex], play: play, start: position);
  }

  int get nextIndex => nextQueueIndex(
    current: queueIndex,
    length: queue.length,
    repeat: repeat,
    shuffle: false,
  );
  Future<void> next({bool automatic = false}) async {
    if (opening || extending) return;
    var index = automatic && repeat == PlaybackRepeat.track
        ? queueIndex
        : nextQueueIndex(
            current: queueIndex,
            length: queue.length,
            repeat: repeat,
            shuffle: false,
            automatic: automatic,
          );
    if (index < 0 &&
        automatic &&
        repeat == PlaybackRepeat.off &&
        continuous != null &&
        current != null) {
      final active = current;
      final recommend = continuous!;
      final previousIndex = queueIndex;
      final keys = List<int>.of(queueKeys);
      extending = true;
      try {
        final suggested = await recommend(current!, List.of(queue));
        if (_disposed ||
            !identical(continuous, recommend) ||
            !identical(current, active) ||
            queueIndex != previousIndex ||
            !listEquals(keys, queueKeys)) {
          return;
        }
        if (suggested.isNotEmpty) {
          index = queue.length;
          queue.addAll(suggested);
          for (final _ in suggested) {
            final key = _nextQueueKey++;
            queueKeys.add(key);
            automaticEntries[key] = 'queue';
          }
        }
      } catch (_) {
        /* Optional recommendations do not alter the existing queue on failure. */
      } finally {
        extending = false;
      }
    }
    if (index < 0) return;
    queueIndex = index;
    await open(queue[queueIndex]);
  }

  void shuffleQueue() {
    if (queue.isEmpty) return;
    _originalQueueKeys
      ..clear()
      ..addAll(queueKeys);
    final order = shuffledQueueOrder(queue.length, queueIndex);
    final tracks = [for (final i in order) queue[i]];
    final keys = [for (final i in order) queueKeys[i]];
    queue
      ..clear()
      ..addAll(tracks);
    queueKeys
      ..clear()
      ..addAll(keys);
    queueIndex = 0;
  }

  void toggleShuffle() {
    if (opening) return;
    shuffle = !shuffle;
    _generation++;
    _removeFutureFlow();
    _flowHandled.removeWhere((key) => queueKeys.indexOf(key) >= queueIndex);
    _flowAttempt = '';
    if (shuffle) {
      shuffleQueue();
    } else if (queue.isNotEmpty) {
      final currentKey = queueKeys[queueIndex];
      final order = originalQueueOrder;
      final tracks = [for (final i in order) queue[i]];
      final keys = [for (final i in order) queueKeys[i]];
      queue
        ..clear()
        ..addAll(tracks);
      queueKeys
        ..clear()
        ..addAll(keys);
      queueIndex = queueKeys.indexOf(currentKey);
      _originalQueueKeys.clear();
    }
    _notify();
  }

  void cycleRepeat() {
    repeat = PlaybackRepeat
        .values[(repeat.index + 1) % PlaybackRepeat.values.length];
    _generation++;
    if (repeat != PlaybackRepeat.off) _removeFutureFlow();
    _flowHandled.removeWhere((key) => queueKeys.indexOf(key) >= queueIndex);
    _flowAttempt = '';
    _notify();
  }

  Future<void> setVolume(double value) async {
    _muted = false;
    try {
      volume = value.clamp(0, 100);
      final mixed = _activeFadeMode == 'mix';
      await player.setVolume(
        volume * (_tail == null || mixed ? 1 : _fadeFraction),
      );
      final tail = _tail;
      if (tail != null) {
        await tail.setVolume(volume * (mixed ? 1 : 1 - _fadeFraction));
      }
      _notify();
    } catch (_) {
      error = 'Não foi possível alterar o volume.';
      _notify();
    }
  }

  Future<void> previous() async {
    if (opening) return;
    final index = queueIndex - 1;
    if (index < 0) return;
    queueIndex = index;
    await open(queue[queueIndex]);
  }

  Future<void> enqueue(Track track, {bool asNext = false}) async {
    if (opening) return;
    if (queue.isEmpty) {
      queue.add(track);
      queueKeys.add(_nextQueueKey++);
      queueIndex = 0;
      await open(track, play: false);
      return;
    }
    final key = _nextQueueKey++;
    if (shuffle) {
      final baseline = originalQueueOrder.map((i) => queueKeys[i]).toList();
      _originalQueueKeys
        ..clear()
        ..addAll(baseline);
      final current = _originalQueueKeys.indexOf(queueKeys[queueIndex]);
      _originalQueueKeys.insert(
        asNext && current >= 0 ? current + 1 : _originalQueueKeys.length,
        key,
      );
    }
    if (asNext) _flowHandled.add(queueKeys[queueIndex]);
    queueKeys.insert(asNext ? queueIndex + 1 : queue.length, key);
    queue.insert(asNext ? queueIndex + 1 : queue.length, track);
    _notify();
  }

  Future<void> insertTracks(List<Track> items, int at) async {
    if (opening || items.isEmpty) return;
    final wasEmpty = queue.isEmpty;
    final index = at.clamp(0, queue.length);
    final keys = items.map((_) => _nextQueueKey++).toList();
    if (shuffle) {
      final baseline = originalQueueOrder.map((i) => queueKeys[i]).toList();
      baseline.insertAll(
        index == queue.length
            ? baseline.length
            : baseline.indexOf(queueKeys[index]),
        keys,
      );
      _originalQueueKeys
        ..clear()
        ..addAll(baseline);
    }
    if (index > 0) _flowHandled.add(queueKeys[index - 1]);
    queue.insertAll(index, items);
    queueKeys.insertAll(index, keys);
    if (wasEmpty) {
      queueIndex = 0;
      await open(queue.first, play: false);
    } else {
      if (index <= queueIndex) queueIndex += items.length;
      _notify();
    }
  }

  void reorderQueue(int oldIndex, int newIndex) {
    if (opening || oldIndex == newIndex) return;
    final track = queue.removeAt(oldIndex);
    final key = queueKeys.removeAt(oldIndex);
    // Moving a suggestion makes it an explicit user choice.
    automaticEntries.remove(key);
    queueKeys.insert(newIndex, key);
    if (queueIndex == oldIndex) {
      queueIndex = newIndex;
    } else {
      if (oldIndex < queueIndex) queueIndex--;
      if (newIndex <= queueIndex) queueIndex++;
    }
    queue.insert(newIndex, track);
    _notify();
  }

  Future<void> removeQueueEntry(int index) async {
    if (opening) return;
    final active = index == queueIndex, wasPlaying = playing;
    queue.removeAt(index);
    queueKeys.removeAt(index);
    if (queue.isEmpty) {
      await clearQueue();
      return;
    }
    if (index < queueIndex) queueIndex--;
    if (active) {
      queueIndex = queueIndex.clamp(0, queue.length - 1);
      await open(queue[queueIndex], play: wasPlaying);
    }
    _notify();
  }

  Future<void> clearQueue() async {
    if (opening) return;
    _settle();
    await _finishFade();
    await player.stop();
    queue.clear();
    queueTitle = null;
    queueKeys.clear();
    automaticEntries.clear();
    _flowHandled.clear();
    _flowAttempt = '';
    _originalQueueKeys.clear();
    queueIndex = -1;
    current = null;
    session = null;
    position = Duration.zero;
    duration = Duration.zero;
    playing = false;
    _notify();
  }

  /// The queue as it is, to be put back after it was cleared.
  Future<void> Function() keepQueue() {
    final tracks = List.of(queue), index = queueIndex, at = position;
    final title = queueTitle, sounding = playing;
    return () async {
      if (tracks.isEmpty || opening || _disposed) return;
      // Something new started to play: it is not thrown away.
      final added = List.of(queue);
      if (added.isNotEmpty) {
        await insertTracks(tracks, queue.length);
        return;
      }
      await restore(tracks, index, at, title: title);
      if (sounding && error == null) await toggle();
    };
  }

  Future<void> removeSourceTracks(Set<String> ids) async {
    if (opening || extending || playing) {
      throw StateError('Pause playback before removing this source.');
    }
    final remaining = queue.where((t) => !ids.contains(t.id)).toList();
    final active = current;
    if (remaining.length == queue.length) return;
    if (active == null || ids.contains(active.id)) {
      final title = queueTitle;
      final remainingKeys = [
        for (var i = 0; i < queue.length; i++)
          if (!ids.contains(queue[i].id)) queueKeys[i],
      ];
      final original = [
        for (final i in originalQueueOrder)
          if (!ids.contains(queue[i].id)) remainingKeys.indexOf(queueKeys[i]),
      ];
      await clearQueue();
      if (remaining.isNotEmpty) {
        await restore(remaining, 0, Duration.zero, title: title);
        restoreShuffleSnapshot({
          'queue': remaining.map((t) => t.id).toList(),
          'order': original,
        });
      }
      return;
    }
    final before = queue
        .take(queueIndex)
        .where((t) => !ids.contains(t.id))
        .length;
    final keys = [
      for (var i = 0; i < queue.length; i++)
        if (!ids.contains(queue[i].id)) queueKeys[i],
    ];
    queue
      ..clear()
      ..addAll(remaining);
    queueKeys
      ..clear()
      ..addAll(keys);
    queueIndex = before;
    _notify();
  }

  Future<void> toggle() async {
    if (current == null || opening) return;
    await _finishFade();
    if (completed) {
      await open(current!);
      return;
    }
    session ??= ListeningSession(current!, DateTime.now().toUtc())
      ..duration = duration;
    try {
      await player.playOrPause();
    } catch (_) {
      error = 'Falha ao controlar reprodução.';
      _notify();
    }
  }

  Future<void> seek(Duration target) async {
    if (opening || seeking || current == null) return;
    seeking = true;
    await _finishFade();
    _settle();
    try {
      await player.seek(target);
    } catch (_) {
      error = 'Falha ao avançar a faixa.';
    } finally {
      seeking = false;
      _updateClock();
      _notify();
    }
  }

  @override
  void dispose() {
    _settle();
    _disposed = true;
    unawaited(_finishFade());
    _timer.cancel();
    _sleepTimer?.cancel();
    _errorCheck?.cancel();
    _joinCheck?.cancel();
    _staged = null;
    _clock.stop();
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    unawaited(player.dispose());
    progress.dispose();
    super.dispose();
  }
}

/// The track handed to the player to follow the current one without a pause.
class _Staged {
  const _Staged(this.key, this.track, this.source);
  final int key;
  final Track track;
  final Uri source;
}

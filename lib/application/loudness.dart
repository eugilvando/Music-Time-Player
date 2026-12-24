import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart' hide Track;

import '../domain/track.dart';
import '../persistence/library_store.dart';

typedef Loudness = ({double lufs, double peak});

/// The level every track is brought to: the one of ReplayGain.
const targetLoudness = -18.0;

/// Volume to add, in dB. A quiet track only grows up to where its highest
/// point would distort.
double levelGain(double lufs, double peak) =>
    math.min(targetLoudness - lufs, math.max(0.0, -peak)).clamp(-24.0, 12.0);

/// The album as one: the quiet song of a loud record stays quiet.
Loudness? albumLevel(Iterable<({double lufs, double peak, int ms})> tracks) {
  var energy = 0.0, weight = 0.0, peak = double.negativeInfinity;
  for (final track in tracks) {
    final length = math.max(1, track.ms).toDouble();
    energy += length * math.pow(10, track.lufs / 10);
    weight += length;
    peak = math.max(peak, track.peak);
  }
  if (weight == 0) return null;
  return (lufs: 10 * math.log(energy / weight) / math.ln10, peak: peak);
}

/// Reads the whole file, much faster than it plays and without any sound, and
/// measures it as in EBU R 128. Null when it cannot be measured.
Future<Loudness?> measureLoudness(
  String path, {
  Duration limit = const Duration(minutes: 3),
  bool Function()? cancelled,
}) async {
  var stopped = false;
  final player = Player(
    configuration: const PlayerConfiguration(logLevel: MPVLogLevel.error),
  );
  StreamSubscription<bool>? ended;
  Timer? timer;
  Directory? notes;
  try {
    // Asking libmpv 0.37, the one of Ubuntu 24.04, for a measure that is not
    // there yet, or not anymore, closes the app. There the filter writes them.
    if (!Platform.isWindows) {
      notes = await Directory.systemTemp.createTemp('music-time-level-');
    }
    final written = notes == null
        ? ''
        : [
            for (final key in ['I', 'sample_peaks_ch0', 'sample_peaks_ch1'])
              ',ametadata=mode=print:key=lavfi.r128.$key:file=${notes.path}/$key:direct=1',
          ].join();
    final native = player.platform;
    if (native is! NativePlayer) return null;
    for (final (name, value) in [
      ('ao', 'null'),
      ('ao-null-untimed', 'yes'),
      ('vid', 'no'),
      ('sub-auto', 'no'),
      ('cache', 'no'),
      ('cache-on-disk', 'no'),
      ('demuxer-max-bytes', '${2 << 20}'),
      ('demuxer-max-back-bytes', '0'),
      ('volume', '100'),
      ('af', '@level:lavfi=[ebur128=metadata=1:peak=sample$written]'),
    ]) {
      await native.setProperty(name, value);
    }
    final finished = Completer<void>();
    void finish() {
      if (!finished.isCompleted) finished.complete();
    }

    ended = player.stream.completed.listen((value) {
      if (value) finish();
    });
    Future<double?> read(String key) async {
      try {
        if (notes != null) return await _lastNote(File('${notes.path}/$key'));
        return double.tryParse(
          await native.getProperty('af-metadata/level/by-key/lavfi.r128.$key'),
        );
      } catch (_) {
        return null;
      }
    }

    double? lufs;
    var peak = 0.0, reading = false;
    Future<void> sample() async {
      if (reading) return;
      reading = true;
      try {
        lufs = await read('I') ?? lufs;
        for (final key in ['sample_peaks_ch0', 'sample_peaks_ch1']) {
          peak = math.max(peak, await read(key) ?? 0);
        }
      } finally {
        reading = false;
      }
    }

    timer = Timer.periodic(
      const Duration(milliseconds: 120),
      (_) {
        if (cancelled?.call() ?? false) {
          stopped = true;
          finish();
          return;
        }
        // The notes keep the last one: they are read at the end.
        if (notes == null) unawaited(sample());
      },
    );
    await player.open(Media(Uri.file(path).toString()));
    await finished.future.timeout(limit);
    timer.cancel();
    if (stopped) return null;
    while (reading) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    await sample();
    final value = lufs;
    // -70 is what the measure says of silence.
    if (value == null || !value.isFinite || value <= -69) return null;
    return (
      lufs: value,
      peak: peak <= 0 ? 0.0 : 20 * math.log(peak) / math.ln10,
    );
  } catch (_) {
    return null;
  } finally {
    timer?.cancel();
    await ended?.cancel();
    await player.dispose();
    try {
      await notes?.delete(recursive: true);
    } catch (_) {
      // The system cleans its own temporary folder.
    }
  }
}

/// The last value the filter wrote: `lavfi.r128.I=-19.9`.
Future<double?> _lastNote(File file) async {
  if (!await file.exists()) return null;
  final length = await file.length();
  final text = await file
      .openRead(math.max(0, length - 400))
      .transform(const Utf8Decoder(allowMalformed: true))
      .join();
  final values = RegExp(r'=(-?[\d.]+)\s').allMatches(text);
  return values.isEmpty ? null : double.tryParse(values.last[1]!);
}

/// "Equal volume": knows how loud each track is and measures, one at a time,
/// the ones that are played and say nothing about it. The files never change.
class VolumeLeveling extends ChangeNotifier {
  VolumeLeveling(
    this.store, {
    Future<Loudness?> Function(String path)? measure,
    this.rest = const Duration(seconds: 3),
  }) {
    // Turned off, or with the app closing, it stops in the middle.
    this.measure =
        measure ??
        (path) =>
            measureLoudness(path, cancelled: () => _disposed || !enabled);
  }
  final LibraryStore store;
  late final Future<Loudness?> Function(String path) measure;

  /// The music starts first; the measure comes after.
  final Duration rest;

  bool enabled = false;
  final _waiting = Queue<(Track, String)>();
  final _failed = <String>{};
  bool _busy = false, _disposed = false;

  /// A track was measured and may be playing now.
  void Function(String id)? onMeasured;

  /// Volume to add to a track without the data in the file.
  Future<double?> gain(Track track, String mode) async {
    final own = await store.loudness(track);
    if (mode == 'album') {
      final album = albumLevel(await store.albumLoudness(track));
      if (album != null) return levelGain(album.lufs, album.peak);
    }
    return own == null ? null : levelGain(own.lufs, own.peak);
  }

  /// The file says it: nothing to measure.
  Future<void> tagged(Track track, double gain, double? peak) async {
    _waiting.removeWhere((entry) => entry.$1.id == track.id);
    final known = await store.loudness(track);
    if (_disposed || (known?.tagged ?? false)) return;
    await store.saveLoudness(
      track,
      targetLoudness - gain,
      peak == null || peak <= 0 ? 0 : 20 * math.log(peak) / math.ln10,
      tagged: true,
    );
    if (!_disposed) notifyListeners();
  }

  void playing(Track track, String path) {
    if (!enabled || _failed.contains('${track.id}|${track.revision}')) return;
    if (_waiting.any((entry) => entry.$1.id == track.id)) return;
    _waiting.add((track, path));
    // Only what is near the ears: skipping songs does not make a line.
    while (_waiting.length > 2) {
      _waiting.removeFirst();
    }
    unawaited(_work());
  }

  Future<void> _work() async {
    if (_busy) return;
    _busy = true;
    try {
      while (_waiting.isNotEmpty && enabled && !_disposed) {
        await Future<void>.delayed(rest);
        if (_waiting.isEmpty || !enabled || _disposed) break;
        final (track, path) = _waiting.removeFirst();
        if (await store.loudness(track) != null) continue;
        if (!await File(path).exists()) continue;
        final result = await measure(path);
        if (_disposed || !enabled) return;
        if (result == null) {
          _failed.add('${track.id}|${track.revision}');
          continue;
        }
        await store.saveLoudness(track, result.lufs, result.peak);
        if (_disposed) return;
        onMeasured?.call(track.id);
        notifyListeners();
      }
    } catch (_) {
      // The database may be closing. It is measured on another day.
    } finally {
      _busy = false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _waiting.clear();
    super.dispose();
  }
}

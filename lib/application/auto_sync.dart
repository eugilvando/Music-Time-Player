import 'package:shared_preferences/shared_preferences.dart';

/// Runs the synchronization of every source from time to time. It never starts
/// while [canRun] is false, such as during playback, and stops between sources
/// when that changes.
class AutoSync {
  AutoSync({
    required this.preferences,
    required this.interval,
    required this.canRun,
    required this.tasks,
    this.now = DateTime.now,
  });

  /// State of this computer only: it is not part of backups.
  static const lastKey = 'auto_sync.last';
  final SharedPreferences preferences;

  /// Null when automatic synchronization is turned off.
  final Duration? Function() interval;
  final bool Function() canRun;
  final Future<List<Future<void> Function()>> Function() tasks;
  final DateTime Function() now;
  bool running = false;

  /// Returns how many sources were synchronized or attempted.
  Future<int> tick() async {
    final every = interval();
    if (running || every == null || !canRun()) return 0;
    final time = now();
    final last = DateTime.tryParse(preferences.getString(lastKey) ?? '');
    // A date in the future means the clock changed: do not wait for it.
    if (last != null && !time.isBefore(last) && time.difference(last) < every) {
      return 0;
    }
    running = true;
    var attempted = 0, interrupted = false;
    try {
      for (final task in await tasks()) {
        if (interval() == null || !canRun()) {
          interrupted = true;
          break;
        }
        attempted++;
        try {
          await task();
        } catch (_) {
          // Each source reports its own error and does not stop the others.
        }
      }
      if (!interrupted) {
        await preferences.setString(lastKey, time.toIso8601String());
      }
    } finally {
      running = false;
    }
    return attempted;
  }
}

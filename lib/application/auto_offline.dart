import 'package:shared_preferences/shared_preferences.dart';

import '../sources/source_health.dart';

/// Turns on the offline mode while there is no connection at all, and off
/// when it returns. What the person turned on stays with the person.
class AutoOffline {
  AutoOffline(
    this.health,
    this.preferences, {
    required this.sources,
    required this.internet,
    required this.enabled,
    required this.offline,
    required this.setOffline,
    this.onChanged,
  });

  final SourceHealth health;
  final SharedPreferences preferences;

  /// Sources that need the network, whether or not they answer.
  final Iterable<String> Function() sources;
  final Future<bool> Function() internet;
  final bool Function() enabled, offline;
  final Future<void> Function(bool value) setOffline;
  final void Function(bool on)? onChanged;

  /// Survives closing the app: the mode is turned off when it opens connected.
  static const key = 'offline.automatic';
  bool get active => preferences.getBool(key) ?? false;

  bool _working = false, _again = false;

  /// Turned off by hand without a connection: not turned on again until some
  /// source answers.
  bool _declined = false;

  Future<void> update() async {
    if (_working) {
      _again = true;
      return;
    }
    _working = true;
    try {
      do {
        _again = false;
        await _update();
      } while (_again);
    } finally {
      _working = false;
    }
  }

  Future<void> _update() async {
    final keys = sources().toList();
    final someone = keys.any((key) => !health.down(key));
    if (someone) _declined = false;
    if (active) {
      if (!offline()) {
        _declined = !someone;
        await preferences.setBool(key, false);
      } else if (!enabled() || someone || keys.isEmpty || await internet()) {
        await preferences.setBool(key, false);
        await setOffline(false);
        onChanged?.call(false);
      }
      return;
    }
    if (offline() || !enabled() || _declined || keys.isEmpty || someone) return;
    if (await internet()) return;
    // The world may have changed while asking.
    if (offline() || keys.any((key) => !health.down(key))) return;
    await preferences.setBool(key, true);
    await setOffline(true);
    onChanged?.call(true);
  }
}

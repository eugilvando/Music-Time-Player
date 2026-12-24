import 'dart:async';

import 'package:flutter/foundation.dart';

import '../domain/track.dart';

/// In the offline mode the app works as if only the songs that play without a
/// connection were in the library: pages, suggestions, mixes and radios.
class OfflineShelf extends ChangeNotifier {
  OfflineShelf(this.read);

  /// The ids that play without a connection.
  final Future<Set<String>> Function() read;

  bool _on = false, _disposed = false;
  int _ticket = 0;
  Set<String>? _here;

  /// Null out of the offline mode, or until the files are checked.
  Set<String>? get here => _on ? _here : null;

  void turn(bool on) {
    if (_on == on) return;
    _on = on;
    _ticket++;
    if (on) {
      unawaited(refresh());
    } else {
      _here = null;
      _shown = _from = null;
      // The settings that changed are still telling everyone.
      scheduleMicrotask(_tell);
    }
  }

  void _tell() {
    if (!_disposed) notifyListeners();
  }

  /// A copy was made or removed. Out of the offline mode nothing is read.
  Future<void> refresh() async {
    if (!_on || _disposed) return;
    final ticket = ++_ticket;
    try {
      final next = await read();
      if (_disposed || ticket != _ticket || setEquals(next, _here)) return;
      _here = next;
      _shown = _from = null;
      notifyListeners();
    } catch (_) {
      // The next change asks again.
    }
  }

  List<Track>? _from, _shown;

  /// [all], or what of it plays now. The same list while nothing changes, so
  /// that the pages do not work it out again.
  List<Track> over(List<Track> all) {
    if (!_on) return all;
    if (identical(all, _from) && _length == all.length) return _shown!;
    final here = _here;
    _from = all;
    _length = all.length;
    return _shown = [
      for (final track in all)
        if (here == null ? track.localPath != null : here.contains(track.id))
          track,
    ];
  }

  int _length = -1;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

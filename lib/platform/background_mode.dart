import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// The window is in the tray or minimized. Flutter for desktop keeps drawing
/// in that state, so the app says it is hidden: no frames are produced until
/// it comes back, and after [trimDelay] the memory that only serves the
/// screen is released. Playback, the queue and the media keys do not depend
/// on frames.
class BackgroundMode extends ChangeNotifier with WidgetsBindingObserver {
  BackgroundMode({
    this.trimDelay = const Duration(seconds: 20),
    this.trimAgain = const Duration(minutes: 10),
  });
  static final instance = BackgroundMode();

  final Duration trimDelay;

  /// Hidden for hours, the next songs and synchronizations use memory again.
  final Duration trimAgain;

  /// Whether the window is really on screen; set by the window integration.
  Future<bool> Function()? windowShown;
  final _trims = <Future<void> Function()>[];
  Timer? _timer;
  bool _active = false, _observing = false;
  bool get active => _active;

  /// Called [trimDelay] after the window is hidden, and then from time to
  /// time while it stays that way.
  void addTrim(Future<void> Function() action) => _trims.add(action);
  void removeTrim(Future<void> Function() action) => _trims.remove(action);

  void enter() {
    if (_active) return;
    _active = true;
    if (!_observing) {
      WidgetsBinding.instance.addObserver(this);
      _observing = true;
    }
    _send(AppLifecycleState.hidden);
    _timer = Timer(trimDelay, () => unawaited(_trim()));
    notifyListeners();
  }

  void leave() {
    if (!_active) return;
    _active = false;
    _timer?.cancel();
    _timer = null;
    _send(AppLifecycleState.resumed);
    notifyListeners();
  }

  Future<void> _trim() async {
    for (final action in List.of(_trims)) {
      if (!_active) return;
      try {
        await action();
      } catch (_) {
        // Releasing memory is optional.
      }
    }
    if (_active) _timer = Timer(trimAgain, () => unawaited(_trim()));
  }

  /// The engine reports focus changes on its own and does not know that the
  /// window is hidden, so its message must not start the frames again.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_active || state == AppLifecycleState.hidden) return;
    scheduleMicrotask(() => unawaited(_check()));
  }

  Future<void> _check() async {
    if (!_active ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.hidden) {
      return;
    }
    var shown = false;
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      try {
        // Without an answer, a focused window counts as visible.
        shown = await (windowShown?.call() ?? Future.value(true));
      } catch (_) {
        shown = true;
      }
    }
    if (!_active) return;
    if (shown) {
      leave();
    } else if (WidgetsBinding.instance.lifecycleState !=
        AppLifecycleState.hidden) {
      _send(AppLifecycleState.hidden);
    }
  }

  /// Same path as the engine's message, so every state in between is reported.
  static void _send(AppLifecycleState state) => ui.channelBuffers.push(
    SystemChannels.lifecycle.name,
    const StringCodec().encodeMessage('$state'),
    (_) {},
  );
}

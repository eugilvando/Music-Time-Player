import 'dart:async';

import 'package:flutter/material.dart';

import 'ui_language.dart';
import 'vivid_dialog.dart';

/// The last thing that can be undone, by the button of its notice or with
/// Ctrl+Z while the notice is there.
class Undo {
  Undo._();
  static const time = Duration(seconds: 8);
  static Future<void> Function()? _last;
  static VoidCallback? _close;
  static Timer? _timer;

  static bool get waiting => _last != null;

  /// Says what was done and offers to take it back.
  static void offer(
    ScaffoldMessengerState? messenger,
    String text,
    Future<void> Function() undo,
  ) {
    if (messenger == null || !messenger.mounted) return;
    _timer?.cancel();
    _last = undo;
    messenger.removeCurrentSnackBar();
    final shown = messenger.showSnackBar(
      Notice(
        key: const ValueKey('undo.notice'),
        duration: time,
        content: UiText(text, maxLines: 2, overflow: TextOverflow.ellipsis),
        action: 'Desfazer',
        onAction: () => unawaited(run()),
      ),
    );
    _close = shown.close;
    _timer = Timer(time, forget);
    unawaited(
      shown.closed.then((_) {
        if (identical(_last, undo)) forget();
      }),
    );
  }

  static void forget() {
    _timer?.cancel();
    _timer = null;
    _last = null;
    _close = null;
  }

  static Future<bool> run() async {
    final undo = _last, close = _close;
    if (undo == null) return false;
    forget();
    close?.call();
    try {
      await undo();
    } catch (_) {
      return false;
    }
    return true;
  }
}

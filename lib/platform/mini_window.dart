import 'package:flutter/widgets.dart';
import 'package:window_manager/window_manager.dart';

/// Smallest size of the full application window.
const windowMinimumSize = Size(480, 600);
const miniWindowSize = Size(420, 180);

/// Shrinks the window into a mini player kept above other windows and returns
/// how to restore it. Some Linux compositors ignore "always on top".
Future<Future<void> Function()> enterMiniWindow() async {
  final maximized = await windowManager.isMaximized();
  if (maximized) await windowManager.unmaximize();
  final bounds = await windowManager.getBounds();
  Future<void> restore() async {
    await windowManager.setAlwaysOnTop(false);
    await windowManager.setBounds(bounds);
    await windowManager.setMinimumSize(windowMinimumSize);
    if (maximized) await windowManager.maximize();
  }

  try {
    await windowManager.setMinimumSize(const Size(320, 150));
    await windowManager.setSize(miniWindowSize);
    await windowManager.setAlwaysOnTop(true);
  } catch (_) {
    await restore();
    rethrow;
  }
  return restore;
}

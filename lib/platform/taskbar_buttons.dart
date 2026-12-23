import 'dart:async';

import 'package:flutter/services.dart';

import '../application/player_controller.dart';
import '../presentation/ui_language.dart';
import '../settings/app_settings.dart';

/// Previous, play or pause, and next in the preview of the Windows taskbar.
class TaskbarButtons {
  TaskbarButtons(this.controller, this.settings);
  final PlayerController controller;
  final AppSettings settings;
  static const channel = MethodChannel('music_time/taskbar');

  String _sent = '';
  bool _disposed = false;

  void start() {
    channel.setMethodCallHandler(_pressed);
    controller.addListener(update);
    settings.addListener(update);
    update();
  }

  Future<void> _pressed(MethodCall call) async {
    if (_disposed || call.method != 'pressed') return;
    switch (call.arguments) {
      case 0:
        await controller.previous();
      case 1:
        await controller.toggle();
      case 2:
        await controller.next();
    }
  }

  /// What the buttons show now.
  Map<String, Object> get state {
    String name(String text) =>
        settings.language == 'en' ? englishLabel(text) : text;
    final track = controller.current != null;
    return {
      'playing': controller.playing,
      'canPlay': track,
      'canPrevious': track && controller.canGoPrevious,
      'canNext': track && controller.nextIndex >= 0,
      'previous': name('Anterior'),
      'play': name(controller.playing ? 'Pausar' : 'Reproduzir'),
      'next': name('Próxima'),
    };
  }

  /// The player speaks many times a second; Windows only hears the changes.
  void update() {
    if (_disposed) return;
    final value = state, signature = '$value';
    if (signature == _sent) return;
    _sent = signature;
    unawaited(
      channel.invokeMethod<void>('update', value).catchError((Object _) {}),
    );
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    controller.removeListener(update);
    settings.removeListener(update);
    channel.setMethodCallHandler(null);
  }
}

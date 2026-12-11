import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../application/player_controller.dart';
import '../settings/app_settings.dart';

enum GlobalAction {
  toggle('Reproduzir ou pausar'),
  next('Próxima faixa'),
  previous('Faixa anterior'),
  volumeUp('Aumentar o volume'),
  volumeDown('Diminuir o volume'),
  show('Mostrar o Music Time');

  const GlobalAction(this.label);
  final String label;
}

// Values of RegisterHotKey on Windows.
const hotkeyAlt = 1, hotkeyControl = 2, hotkeyShift = 4;

final _namedKeys = <int, (int, String)>{
  LogicalKeyboardKey.space.keyId: (0x20, 'Space'),
  LogicalKeyboardKey.pageUp.keyId: (0x21, 'Page Up'),
  LogicalKeyboardKey.pageDown.keyId: (0x22, 'Page Down'),
  LogicalKeyboardKey.end.keyId: (0x23, 'End'),
  LogicalKeyboardKey.home.keyId: (0x24, 'Home'),
  LogicalKeyboardKey.arrowLeft.keyId: (0x25, '←'),
  LogicalKeyboardKey.arrowUp.keyId: (0x26, '↑'),
  LogicalKeyboardKey.arrowRight.keyId: (0x27, '→'),
  LogicalKeyboardKey.arrowDown.keyId: (0x28, '↓'),
  LogicalKeyboardKey.insert.keyId: (0x2D, 'Insert'),
  LogicalKeyboardKey.comma.keyId: (0xBC, ','),
  LogicalKeyboardKey.period.keyId: (0xBE, '.'),
  for (final (i, key) in [
    LogicalKeyboardKey.f1,
    LogicalKeyboardKey.f2,
    LogicalKeyboardKey.f3,
    LogicalKeyboardKey.f4,
    LogicalKeyboardKey.f5,
    LogicalKeyboardKey.f6,
    LogicalKeyboardKey.f7,
    LogicalKeyboardKey.f8,
    LogicalKeyboardKey.f9,
    LogicalKeyboardKey.f10,
    LogicalKeyboardKey.f11,
    LogicalKeyboardKey.f12,
  ].indexed)
    key.keyId: (0x70 + i, 'F${i + 1}'),
};

/// The Windows virtual key and its name, or null for an unsupported key.
(int, String)? hotkeyKey(int keyId) {
  // Letters are identified by their lower case code, digits by their own.
  if (keyId >= 0x61 && keyId <= 0x7a) {
    return (keyId - 0x20, String.fromCharCode(keyId - 0x20));
  }
  if (keyId >= 0x30 && keyId <= 0x39) {
    return (keyId, String.fromCharCode(keyId));
  }
  return _namedKeys[keyId];
}

@immutable
class HotkeyCombo {
  const HotkeyCombo(this.modifiers, this.keyId);
  final int modifiers, keyId;

  /// A global combination needs Ctrl or Alt, so that typing is never taken.
  bool get valid =>
      modifiers & (hotkeyAlt | hotkeyControl) != 0 && hotkeyKey(keyId) != null;

  String get label => [
    if (modifiers & hotkeyControl != 0) 'Ctrl',
    if (modifiers & hotkeyAlt != 0) 'Alt',
    if (modifiers & hotkeyShift != 0) 'Shift',
    hotkeyKey(keyId)?.$2 ?? '?',
  ].join(' + ');

  @override
  bool operator ==(Object other) =>
      other is HotkeyCombo &&
      other.modifiers == modifiers &&
      other.keyId == keyId;
  @override
  int get hashCode => Object.hash(modifiers, keyId);
}

Map<GlobalAction, HotkeyCombo> defaultHotkeys() => {
  for (final (action, key) in [
    (GlobalAction.toggle, LogicalKeyboardKey.space),
    (GlobalAction.next, LogicalKeyboardKey.arrowRight),
    (GlobalAction.previous, LogicalKeyboardKey.arrowLeft),
    (GlobalAction.volumeUp, LogicalKeyboardKey.arrowUp),
    (GlobalAction.volumeDown, LogicalKeyboardKey.arrowDown),
    (GlobalAction.show, LogicalKeyboardKey.keyM),
  ])
    action: HotkeyCombo(hotkeyControl | hotkeyAlt, key.keyId),
};

/// Saved choices over the defaults. An empty entry removes a shortcut.
Map<GlobalAction, HotkeyCombo> decodeHotkeys(String saved) {
  final result = defaultHotkeys();
  try {
    final data = jsonDecode(saved) as Map<String, dynamic>;
    for (final action in GlobalAction.values) {
      final value = data[action.name];
      if (value is! String) continue;
      if (value.isEmpty) {
        result.remove(action);
        continue;
      }
      final parts = value.split(':').map(int.tryParse).toList();
      if (parts.length != 2 || parts[0] == null || parts[1] == null) continue;
      final combo = HotkeyCombo(parts[0]!, parts[1]!);
      if (combo.valid) result[action] = combo;
    }
  } on Object {
    // Nothing saved, or a value from another version: use the defaults.
  }
  return result;
}

String encodeHotkeys(Map<GlobalAction, HotkeyCombo> hotkeys) => jsonEncode({
  for (final action in GlobalAction.values)
    action.name: switch (hotkeys[action]) {
      final combo? => '${combo.modifiers}:${combo.keyId}',
      null => '',
    },
});

/// Registers the chosen shortcuts with Windows and runs them.
class GlobalHotkeys {
  GlobalHotkeys(this.controller, this.settings, {required this.onShow});
  final PlayerController controller;
  final AppSettings settings;
  final Future<void> Function() onShow;

  static const channel = MethodChannel('music_time/global_hotkeys');

  /// Set while a new combination is being typed, so Windows does not take it.
  static final recording = ValueNotifier(false);

  /// Combinations already used by Windows or another program.
  static final refused = ValueNotifier<Set<GlobalAction>>({});

  String? _applied;

  void start() {
    channel.setMethodCallHandler(handle);
    settings.addListener(apply);
    recording.addListener(apply);
    unawaited(apply());
  }

  Future<void> handle(MethodCall call) async {
    final index = call.arguments;
    if (call.method != 'pressed' ||
        index is! int ||
        index < 0 ||
        index >= GlobalAction.values.length) {
      return;
    }
    switch (GlobalAction.values[index]) {
      case GlobalAction.toggle:
        await controller.toggle();
      case GlobalAction.next:
        await controller.next();
      case GlobalAction.previous:
        await controller.previous();
      case GlobalAction.volumeUp:
        await controller.setVolume(controller.volume + 5);
      case GlobalAction.volumeDown:
        await controller.setVolume(controller.volume - 5);
      case GlobalAction.show:
        await onShow();
    }
  }

  Future<void> apply() async {
    final enabled =
        settings.visualBool('global_hotkeys_enabled', fallback: false) &&
        !recording.value;
    final hotkeys = enabled
        ? decodeHotkeys(settings.visualChoice('global_hotkeys', ''))
        : <GlobalAction, HotkeyCombo>{};
    final signature = enabled ? encodeHotkeys(hotkeys) : '';
    if (signature == _applied) return;
    _applied = signature;
    try {
      final failed = await channel.invokeListMethod<int>('set', [
        for (final MapEntry(key: action, value: combo) in hotkeys.entries)
          [action.index, combo.modifiers, hotkeyKey(combo.keyId)!.$1],
      ]);
      refused.value = {
        for (final index in failed ?? const <int>[]) GlobalAction.values[index],
      };
    } on PlatformException {
      refused.value = hotkeys.keys.toSet();
    } on MissingPluginException {
      refused.value = {};
    }
  }

  void dispose() {
    settings.removeListener(apply);
    recording.removeListener(apply);
    channel.setMethodCallHandler(null);
    unawaited(
      channel
          .invokeListMethod<int>('set', const <Object>[])
          .then<void>((_) {}, onError: (_) {}),
    );
  }
}

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/platform/global_hotkeys.dart';
import 'package:music_time/presentation/playback_shortcuts.dart';

void main() {
  test('Ctrl and period opens the settings', () {
    expect(
      playbackShortcut(LogicalKeyboardKey.period, command: true),
      PlaybackShortcut.settings,
    );
    expect(
      playbackShortcut(LogicalKeyboardKey.period, command: false),
      isNull,
    );
  });

  test('global shortcuts keep choices, removals and defaults', () {
    final hotkeys = defaultHotkeys()..remove(GlobalAction.next);
    hotkeys[GlobalAction.toggle] = HotkeyCombo(
      hotkeyControl | hotkeyShift,
      LogicalKeyboardKey.keyP.keyId,
    );
    final saved = decodeHotkeys(encodeHotkeys(hotkeys));
    expect(saved[GlobalAction.toggle]!.label, 'Ctrl + Shift + P');
    expect(saved.containsKey(GlobalAction.next), isFalse);
    expect(saved[GlobalAction.previous]!.label, 'Ctrl + Alt + ←');
    expect(decodeHotkeys('not json'), defaultHotkeys());
  });

  test('typing keys are never taken globally', () {
    expect(HotkeyCombo(0, LogicalKeyboardKey.keyA.keyId).valid, isFalse);
    expect(
      HotkeyCombo(hotkeyShift, LogicalKeyboardKey.keyA.keyId).valid,
      isFalse,
    );
    expect(hotkeyKey(LogicalKeyboardKey.keyA.keyId), (0x41, 'A'));
    expect(hotkeyKey(LogicalKeyboardKey.f12.keyId), (0x7B, 'F12'));
  });
}

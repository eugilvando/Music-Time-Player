import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/platform/taskbar_buttons.dart';

void main() {
  test('both sides agree on the buttons of the taskbar', () {
    final native = File('windows/runner/flutter_window.cpp').readAsStringSync();
    final dart = File('lib/platform/taskbar_buttons.dart').readAsStringSync();
    expect(TaskbarButtons.channel, const MethodChannel('music_time/taskbar'));
    expect(native, contains('"music_time/taskbar"'));
    for (final name in [
      'playing',
      'canPlay',
      'canPrevious',
      'canNext',
      'previous',
      'play',
      'next',
    ]) {
      expect(dart, contains("'$name':"));
      expect(native, contains('("$name")'));
    }
  });

  test('every button has its icon in the two tones', () {
    final resources = File('windows/runner/Runner.rc').readAsStringSync();
    for (final name in ['previous', 'play', 'pause', 'next']) {
      for (final tone in ['white', 'black']) {
        expect(resources, contains('taskbar_${name}_$tone.ico'));
        expect(
          File('windows/runner/resources/taskbar_${name}_$tone.ico').existsSync(),
          isTrue,
        );
      }
    }
  });
}

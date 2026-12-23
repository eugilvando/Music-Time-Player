import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/presentation/playback_shortcuts.dart';

void main() {
  test('keys map to playback actions', () {
    PlaybackShortcut? map(LogicalKeyboardKey key, {bool command = false}) =>
        playbackShortcut(key, command: command);
    expect(map(LogicalKeyboardKey.space), PlaybackShortcut.toggle);
    expect(map(LogicalKeyboardKey.arrowRight), isNull);
    expect(
      map(LogicalKeyboardKey.arrowRight, command: true),
      PlaybackShortcut.next,
    );
    expect(
      map(LogicalKeyboardKey.arrowLeft, command: true),
      PlaybackShortcut.previous,
    );
    expect(
      map(LogicalKeyboardKey.arrowUp, command: true),
      PlaybackShortcut.volumeUp,
    );
    expect(
      map(LogicalKeyboardKey.arrowDown, command: true),
      PlaybackShortcut.volumeDown,
    );
    expect(map(LogicalKeyboardKey.f1), PlaybackShortcut.help);
    expect(map(LogicalKeyboardKey.keyF, command: true), isNull);
    expect(
      playbackShortcut(LogicalKeyboardKey.space, command: false, shift: true),
      isNull,
    );
    expect(
      playbackShortcut(LogicalKeyboardKey.arrowLeft, command: true, alt: true),
      isNull,
    );
  });

  testWidgets('the shortcut list names every action', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: KeyboardShortcutList()),
        ),
      ),
    );
    expect(find.text('Esc'), findsOneWidget);
    expect(find.text('F1'), findsOneWidget);
    expect(find.text('Backspace'), findsOneWidget);
  });
}

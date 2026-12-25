import 'vivid_dialog.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../application/player_controller.dart';
import '../platform/global_hotkeys.dart';
import 'ui_language.dart';
import 'undo.dart';

enum PlaybackShortcut {
  toggle,
  next,
  previous,
  volumeUp,
  volumeDown,
  help,
  settings,
  undo,
  back,
}

/// The playback action bound to [key]. [command] is Ctrl, or ⌘ on macOS.
PlaybackShortcut? playbackShortcut(
  LogicalKeyboardKey key, {
  required bool command,
  bool shift = false,
  bool alt = false,
}) {
  if (alt) {
    return key == LogicalKeyboardKey.arrowLeft && !command && !shift
        ? PlaybackShortcut.back
        : null;
  }
  if (key == LogicalKeyboardKey.f1) return PlaybackShortcut.help;
  if (command && key == LogicalKeyboardKey.slash) return PlaybackShortcut.help;
  if (shift) return null;
  if (command && key == LogicalKeyboardKey.period) {
    return PlaybackShortcut.settings;
  }
  if (!command) {
    if (key == LogicalKeyboardKey.backspace) return PlaybackShortcut.back;
    return key == LogicalKeyboardKey.space ? PlaybackShortcut.toggle : null;
  }
  if (key == LogicalKeyboardKey.keyZ) return PlaybackShortcut.undo;
  if (key == LogicalKeyboardKey.arrowRight) return PlaybackShortcut.next;
  if (key == LogicalKeyboardKey.arrowLeft) return PlaybackShortcut.previous;
  if (key == LogicalKeyboardKey.arrowUp) return PlaybackShortcut.volumeUp;
  if (key == LogicalKeyboardKey.arrowDown) return PlaybackShortcut.volumeDown;
  return null;
}

/// The volume of a key of the numeric keypad with Ctrl (⌘ on macOS): 1 to 9
/// for 10% to 90%, "+" for 100% and 0 to mute or give the sound back. Null
/// for any other key. By its place on the keyboard: with Num Lock off, the
/// system calls the 1 "End".
double? keypadVolume(PhysicalKeyboardKey key) => _keypadVolumes[key];

final _keypadVolumes = {
  PhysicalKeyboardKey.numpad0: 0.0,
  PhysicalKeyboardKey.numpad1: 10.0,
  PhysicalKeyboardKey.numpad2: 20.0,
  PhysicalKeyboardKey.numpad3: 30.0,
  PhysicalKeyboardKey.numpad4: 40.0,
  PhysicalKeyboardKey.numpad5: 50.0,
  PhysicalKeyboardKey.numpad6: 60.0,
  PhysicalKeyboardKey.numpad7: 70.0,
  PhysicalKeyboardKey.numpad8: 80.0,
  PhysicalKeyboardKey.numpad9: 90.0,
  PhysicalKeyboardKey.numpadAdd: 100.0,
};

/// Keyboard playback control while the screen that holds it is on top. Text
/// fields keep every key, and a focused button keeps the space bar.
class PlaybackShortcuts extends StatefulWidget {
  const PlaybackShortcuts({
    super.key,
    required this.controller,
    required this.child,
    this.onSettings,
    this.onBack,
  });
  final VoidCallback? onSettings;

  /// Returns to the page before; false when there is none.
  final bool Function()? onBack;
  final PlayerController controller;
  final Widget child;
  @override
  State<PlaybackShortcuts> createState() => _PlaybackShortcutsState();
}

class _PlaybackShortcutsState extends State<PlaybackShortcuts> {
  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(handle);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(handle);
    super.dispose();
  }

  bool handle(KeyEvent event) {
    if (!mounted ||
        event is KeyUpEvent ||
        // A new global combination is being typed: do not act on it.
        GlobalHotkeys.recording.value ||
        ModalRoute.of(context)?.isCurrent == false) {
      return false;
    }
    final keyboard = HardwareKeyboard.instance;
    final command = defaultTargetPlatform == TargetPlatform.macOS
        ? keyboard.isMetaPressed
        : keyboard.isControlPressed;
    // Also while typing: Ctrl with the keypad writes nothing.
    final level = command && !keyboard.isShiftPressed && !keyboard.isAltPressed
        ? keypadVolume(event.physicalKey)
        : null;
    if (level != null) {
      if (event is KeyRepeatEvent) return true;
      unawaited(
        level == 0
            ? widget.controller.toggleMute()
            : widget.controller.setVolume(level),
      );
      return true;
    }
    final action = playbackShortcut(
      event.logicalKey,
      command: command,
      shift: keyboard.isShiftPressed,
      alt: keyboard.isAltPressed,
    );
    if (action == null ||
        action == PlaybackShortcut.settings && widget.onSettings == null ||
        action == PlaybackShortcut.back && widget.onBack == null ||
        // With nothing to undo, the keys belong to whoever wants them.
        action == PlaybackShortcut.undo && !Undo.waiting) {
      return false;
    }
    final target = FocusManager.instance.primaryFocus?.context;
    if (action != PlaybackShortcut.help &&
        action != PlaybackShortcut.settings &&
        target != null) {
      if (target.findAncestorStateOfType<EditableTextState>() != null) {
        return false;
      }
      if (action == PlaybackShortcut.toggle &&
          Actions.maybeFind<ActivateIntent>(target) != null) {
        return false;
      }
    }
    final volume =
        action == PlaybackShortcut.volumeUp ||
        action == PlaybackShortcut.volumeDown;
    if (event is KeyRepeatEvent && !volume) return true;
    final controller = widget.controller;
    switch (action) {
      case PlaybackShortcut.toggle:
        unawaited(controller.toggle());
      case PlaybackShortcut.next:
        unawaited(controller.next());
      case PlaybackShortcut.previous:
        unawaited(controller.previous());
      case PlaybackShortcut.volumeUp:
        unawaited(controller.setVolume(controller.volume + 5));
      case PlaybackShortcut.volumeDown:
        unawaited(controller.setVolume(controller.volume - 5));
      case PlaybackShortcut.help:
        unawaited(showKeyboardShortcuts(context));
      case PlaybackShortcut.settings:
        widget.onSettings?.call();
      case PlaybackShortcut.undo:
        unawaited(Undo.run());
      case PlaybackShortcut.back:
        return widget.onBack!();
    }
    return true;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

Future<void> showKeyboardShortcuts(BuildContext context) => showDialog<void>(
  context: context,
  builder: (context) => MtDialog(
    title: const UiText('Atalhos de teclado'),
    content: const SizedBox(
      width: 420,
      child: SingleChildScrollView(child: KeyboardShortcutList()),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const UiText('Fechar'),
      ),
    ],
  ),
);

class KeyboardShortcutList extends StatelessWidget {
  const KeyboardShortcutList({super.key});

  @override
  Widget build(BuildContext context) {
    final command = defaultTargetPlatform == TargetPlatform.macOS
        ? '⌘'
        : 'Ctrl';
    final space = ui(context, 'Espaço');
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (label, keys) in [
          ('Reproduzir ou pausar', space),
          ('Próxima faixa', '$command + →'),
          ('Faixa anterior', '$command + ←'),
          ('Aumentar o volume', '$command + ↑'),
          ('Diminuir o volume', '$command + ↓'),
          (
            'Volume de 10% a 90%, no teclado numérico',
            '$command + ${ui(context, '1 a 9')}',
          ),
          ('Volume em 100%, no teclado numérico', '$command + +'),
          ('Silenciar ou voltar o som, no teclado numérico', '$command + 0'),
          ('Buscar', '$command + F'),
          ('Selecionar tudo na página', '$command + A'),
          ('Desfazer', '$command + Z'),
          ('Voltar à página anterior', 'Backspace'),
          ('Selecionar um item', '$command + ${ui(context, 'clique')}'),
          ('Abrir as configurações', '$command + .'),
          ('Limpar a seleção ou a busca, sair da tela cheia', 'Esc'),
          ('Mostrar esta lista', 'F1'),
        ])
          // 4.0 design: 48 px rows with each key drawn as a keycap.
          Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: UiText(label, style: const TextStyle(fontSize: 14)),
                ),
                const SizedBox(width: 16),
                Semantics(
                  label: keys,
                  child: ExcludeSemantics(
                    child: Wrap(
                      spacing: 6,
                      children: [
                        for (final key in keys.split(' + '))
                          Container(
                            constraints: const BoxConstraints(
                              minWidth: 34,
                              minHeight: 30,
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                            ),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.onSurface,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: Theme.of(context).colorScheme.outlineVariant,
                              ),
                            ),
                            child: Text(
                              key,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: Theme.of(context).colorScheme.surface,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

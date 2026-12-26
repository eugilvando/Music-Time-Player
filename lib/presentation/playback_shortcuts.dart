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

/// The volume of a number with Ctrl (⌘ on macOS), over the letters or on the
/// keypad: 1 to 9 for 10% to 90%, "+" for 100% and 0 to mute or give the
/// sound back. Null for any other key. The numbers go by their place on the
/// keyboard: with Num Lock off, the system calls the 1 of the keypad "End".
double? volumeKey(PhysicalKeyboardKey key, [LogicalKeyboardKey? name]) =>
    _volumeKeys[key] ?? (volumePlus(key, name) ? 100 : null);

/// The "+" over the letters shares its key with "=", so Shift can be held.
bool volumePlus(PhysicalKeyboardKey key, LogicalKeyboardKey? name) =>
    key == PhysicalKeyboardKey.numpadAdd ||
    name == LogicalKeyboardKey.add ||
    name == LogicalKeyboardKey.equal;

final _volumeKeys = {
  for (final (i, key) in const [
    PhysicalKeyboardKey.digit0,
    PhysicalKeyboardKey.digit1,
    PhysicalKeyboardKey.digit2,
    PhysicalKeyboardKey.digit3,
    PhysicalKeyboardKey.digit4,
    PhysicalKeyboardKey.digit5,
    PhysicalKeyboardKey.digit6,
    PhysicalKeyboardKey.digit7,
    PhysicalKeyboardKey.digit8,
    PhysicalKeyboardKey.digit9,
    PhysicalKeyboardKey.numpad0,
    PhysicalKeyboardKey.numpad1,
    PhysicalKeyboardKey.numpad2,
    PhysicalKeyboardKey.numpad3,
    PhysicalKeyboardKey.numpad4,
    PhysicalKeyboardKey.numpad5,
    PhysicalKeyboardKey.numpad6,
    PhysicalKeyboardKey.numpad7,
    PhysicalKeyboardKey.numpad8,
    PhysicalKeyboardKey.numpad9,
  ].indexed)
    key: i % 10 * 10.0,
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
    // Also while typing: Ctrl with a number writes nothing.
    final level =
        command &&
            !keyboard.isAltPressed &&
            (!keyboard.isShiftPressed ||
                volumePlus(event.physicalKey, event.logicalKey))
        ? volumeKey(event.physicalKey, event.logicalKey)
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
            'Volume de 10% a 90%',
            '$command + ${ui(context, '1 a 9')}',
          ),
          ('Volume em 100%', '$command + +'),
          ('Silenciar ou voltar o som', '$command + 0'),
          ('Buscar', '$command + F'),
          ('Selecionar tudo na página', '$command + A'),
          ('Desfazer', '$command + Z'),
          ('Voltar à página anterior', 'Backspace'),
          ('Andar entre os itens', ui(context, 'Setas')),
          ('Abrir o item', 'Enter'),
          ('Menu do item', 'Shift + F10'),
          ('Rolar a página', 'Page Up + Page Down'),
          ('Começo ou fim da página', 'Home + End'),
          ('Início, Tocando agora, Descobrir…', 'Alt + ${ui(context, '1 a 6')}'),
          ('Trocar entre página, player e menu', 'F6'),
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

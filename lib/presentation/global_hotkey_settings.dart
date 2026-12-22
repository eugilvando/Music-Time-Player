import 'vivid_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../platform/global_hotkeys.dart';
import '../settings/app_settings.dart';
import 'ui_language.dart';

/// Shortcuts that work while another program is in front. Windows only.
class GlobalHotkeySettings extends StatelessWidget {
  const GlobalHotkeySettings({super.key, required this.settings});
  final AppSettings settings;

  Future<void> save(Map<GlobalAction, HotkeyCombo> hotkeys) =>
      settings.updateVisual('global_hotkeys', encodeHotkeys(hotkeys));

  Future<void> change(BuildContext context, GlobalAction action) async {
    GlobalHotkeys.recording.value = true;
    final _Choice? choice;
    try {
      choice = await showDialog<_Choice>(
        context: context,
        builder: (context) => _Recorder(action: action),
      );
    } finally {
      GlobalHotkeys.recording.value = false;
    }
    if (choice == null) return;
    final hotkeys = decodeHotkeys(settings.visualChoice('global_hotkeys', ''));
    final combo = choice.combo;
    if (combo == null) {
      hotkeys.remove(action);
    } else {
      hotkeys.removeWhere((_, other) => other == combo);
      hotkeys[action] = combo;
    }
    await save(hotkeys);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([settings, GlobalHotkeys.refused]),
    builder: (context, _) {
      final enabled = settings.visualBool(
        'global_hotkeys_enabled',
        fallback: false,
      );
      final hotkeys = decodeHotkeys(
        settings.visualChoice('global_hotkeys', ''),
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile(
            key: const ValueKey('hotkeys.enabled'),
            contentPadding: EdgeInsets.zero,
            title: const UiText('Atalhos globais'),
            subtitle: const UiText(
              'Funcionam mesmo com outro programa em primeiro plano.',
            ),
            value: enabled,
            onChanged: (value) =>
                settings.updateVisual('global_hotkeys_enabled', value),
          ),
          if (enabled)
            for (final action in GlobalAction.values)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: UiText(action.label),
                subtitle: GlobalHotkeys.refused.value.contains(action)
                    ? const UiText('Em uso por outro programa.')
                    : null,
                trailing: OutlinedButton(
                  key: ValueKey('hotkeys.${action.name}'),
                  onPressed: () => change(context, action),
                  child: hotkeys[action] == null
                      ? const UiText('Definir')
                      : Text(hotkeys[action]!.label),
                ),
              ),
        ],
      );
    },
  );
}

class _Choice {
  const _Choice(this.combo);
  final HotkeyCombo? combo;
}

class _Recorder extends StatelessWidget {
  const _Recorder({required this.action});
  final GlobalAction action;

  @override
  Widget build(BuildContext context) => Focus(
    autofocus: true,
    onKeyEvent: (node, event) {
      if (event is! KeyDownEvent ||
          event.logicalKey == LogicalKeyboardKey.escape) {
        return KeyEventResult.ignored;
      }
      final keyboard = HardwareKeyboard.instance;
      final combo = HotkeyCombo(
        (keyboard.isControlPressed ? hotkeyControl : 0) |
            (keyboard.isAltPressed ? hotkeyAlt : 0) |
            (keyboard.isShiftPressed ? hotkeyShift : 0),
        event.logicalKey.keyId,
      );
      if (!combo.valid) return KeyEventResult.ignored;
      Navigator.pop(context, _Choice(combo));
      return KeyEventResult.handled;
    },
    child: MtDialog(
      title: UiText(action.label),
      content: const UiText(
        'Pressione a nova combinação com Ctrl ou Alt. Esc cancela.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, const _Choice(null)),
          child: const UiText('Remover atalho'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const UiText('Cancelar'),
        ),
      ],
    ),
  );
}

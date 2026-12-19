import 'package:flutter/material.dart';

import '../settings/app_settings.dart';
import 'design_icon.dart';
import 'design_tokens.dart';
import 'settings_controls.dart';
import 'ui_language.dart';

class IconSettings extends StatelessWidget {
  const IconSettings({super.key, required this.settings});
  final AppSettings settings;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: settings,
    builder: (context, _) {
      final scale = settings.visualNumber('icon_scale', 1).clamp(.8, 1.3);
      final percent = (scale * 100).round();
      Future<void> step(int delta) => settings.updateVisual(
        'icon_scale',
        ((percent + delta) / 100).clamp(.8, 1.3).toDouble(),
      );
      final muted = TextStyle(
        fontSize: 13,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SettingRow(
            label: 'Pacote de ícones',
            description: 'Atual: Material Symbols. Também Solar e Phosphor.',
            controlWidth: 220,
            control: MtSelect<String>(
              key: ValueKey('icons.pack.${settings.iconPack}'),
              value: settings.iconPack,
              translate: false,
              items: const {
                'current': 'Material Symbols',
                'solar': 'Solar',
                'phosphor': 'Phosphor',
              },
              onChanged: settings.saving
                  ? null
                  : (value) => settings.updateVisual('icon_pack', value),
            ),
          ),
          SettingRow(
            label: 'Estilo',
            control: MtSegments<String>(
              keyPrefix: 'icons.style',
              value: settings.iconStyle,
              items: const {'outlined': 'Contorno', 'filled': 'Preenchido'},
              onChanged: (value) {
                if (!settings.saving) settings.updateVisual('icon_style', value);
              },
            ),
          ),
          SettingRow(
            label: 'Tamanho dos ícones',
            control: MtStepper(
              keyPrefix: 'icons.scale',
              label: '$percent%',
              onMinus: settings.saving || percent <= 80
                  ? null
                  : () => step(-10),
              onPlus: settings.saving || percent >= 130
                  ? null
                  : () => step(10),
            ),
          ),
          SettingRow(
            label: 'Prévia',
            description: 'Biblioteca, Favoritos, Reproduzir, Aleatório, Configurações.',
            control: MtIconTheme(
              pack: settings.iconPack,
              style: settings.iconStyle,
              scale: scale.toDouble(),
              child: Wrap(
                spacing: 18,
                runSpacing: 12,
                children: [
                  for (final entry in <IconData, String>{
                    Icons.library_music: 'Biblioteca',
                    Icons.favorite: 'Favoritos',
                    Icons.play_arrow: 'Reproduzir',
                    Icons.shuffle: 'Aleatório',
                    Icons.settings: 'Configurações',
                  }.entries)
                    Tooltip(
                      message: ui(context, entry.value),
                      child: MtIcon(
                        entry.key,
                        size: 22,
                        semanticLabel: ui(context, entry.value),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          UiText(
            'A escolha se aplica imediatamente e fica salva neste dispositivo.',
            style: muted,
          ),
        ],
      );
    },
  );
}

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
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SettingRow(
            label: 'Pacote de ícones',
            description: switch (settings.iconPack) {
              'solar' => 'Traços arredondados e suaves.',
              'phosphor' => 'Traços firmes e geométricos.',
              _ => 'O conjunto padrão do app.',
            },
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
            description:
                'Setas, menus e outros ícones de linha são iguais nos dois.',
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
          const SizedBox(height: 12),
          DecoratedBox(
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.onSurface.withValues(
                alpha: .05,
              ),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: MtIconTheme(
                pack: settings.iconPack,
                style: settings.iconStyle,
                scale: scale.toDouble(),
                child: Wrap(
                  key: const ValueKey('icons.preview'),
                  alignment: WrapAlignment.center,
                  spacing: 24,
                  runSpacing: 16,
                  children: [
                    for (final entry in <IconData, String>{
                      Icons.home: 'Início',
                      Icons.library_music: 'Biblioteca',
                      Icons.album: 'Álbuns',
                      Icons.person: 'Artistas',
                      Icons.favorite: 'Favoritos',
                      Icons.play_arrow: 'Reproduzir',
                      Icons.skip_next: 'Próxima',
                      Icons.shuffle: 'Aleatório',
                      Icons.repeat: 'Repetir',
                      Icons.queue_music: 'Fila',
                      Icons.volume_up: 'Volume',
                      Icons.cloud: 'Nuvem',
                      Icons.settings: 'Configurações',
                      Icons.add: 'Adicionar',
                      Icons.close: 'Fechar',
                    }.entries)
                      Tooltip(
                        message: ui(context, entry.value),
                        child: MtIcon(
                          entry.key,
                          size: 24,
                          semanticLabel: ui(context, entry.value),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}

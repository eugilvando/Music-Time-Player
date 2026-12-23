import 'package:flutter/material.dart';

import '../persistence/library_store.dart';
import '../settings/app_settings.dart';
import 'design_tokens.dart';
import 'settings_controls.dart';
import 'ui_language.dart';
import 'vivid.dart';

/// "Equal volume": off, by track or by album.
class LevelingSettings extends StatefulWidget {
  const LevelingSettings({super.key, required this.settings, this.store});
  final AppSettings settings;
  final LibraryStore? store;

  @override
  State<LevelingSettings> createState() => _LevelingSettingsState();
}

class _LevelingSettingsState extends State<LevelingSettings> {
  late final measured = widget.store?.loudnessProgress();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.settings,
    builder: (context, _) {
      final mode = widget.settings.visualChoice('volume_level', 'off');
      final muted = TextStyle(
        fontSize: 13,
        height: 1.45,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          UiText(
            'Deixa as músicas na mesma altura. Os arquivos não mudam.',
            style: muted,
          ),
          const SizedBox(height: 8),
          SettingRow(
            label: 'Igualar o volume',
            control: MtSegments<String>(
              keyPrefix: 'volume.level',
              value: mode,
              items: const {
                'off': 'Desligado',
                'track': 'Por faixa',
                'album': 'Por álbum',
              },
              onChanged: (value) {
                if (!widget.settings.saving) {
                  widget.settings.updateVisual('volume_level', value);
                }
              },
            ),
          ),
          const SizedBox(height: 4),
          UiText(
            switch (mode) {
              'track' => 'Todas as músicas tocam na mesma altura. Bom para mixes e rádios.',
              'album' => 'Cada disco mantém a diferença entre as suas faixas.',
              _ => 'Cada música toca na altura em que foi gravada.',
            },
            style: muted,
          ),
          if (mode != 'off' && measured != null)
            FutureBuilder(
              future: measured,
              builder: (context, snapshot) {
                final value = snapshot.data;
                if (value == null) return const SizedBox.shrink();
                final known = thousands(context, value.known);
                final total = thousands(context, value.total);
                return Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    uiFormat(
                      context,
                      'Músicas já medidas, $known de $total. As outras são medidas enquanto tocam.',
                      'Songs already measured, $known of $total. The others are measured while they play.',
                    ),
                    key: const ValueKey('volume.measured'),
                    style: muted,
                  ),
                );
              },
            ),
        ],
      );
    },
  );
}

import 'package:flutter/material.dart';

import '../settings/app_settings.dart';
import '../library/intelligent_queue.dart';
import 'design_icon.dart';
import 'design_tokens.dart';
import 'rounded_select.dart';
import 'settings_controls.dart';
import 'ui_language.dart';

class PlaybackSettingField<T> extends StatelessWidget {
  const PlaybackSettingField({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
    this.description,
  });
  final String label;
  final String? description;
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  @override
  Widget build(BuildContext context) => SettingRow(
    label: label,
    description: description,
    controlWidth: 220,
    control: RoundedSelect(
      child: DropdownButton<T>(
        key: ValueKey('$label:$value'),
        value: value,
        isExpanded: true,
        borderRadius: BorderRadius.circular(16),
        icon: const MtIcon(Icons.expand_more, size: 20),
        items: items,
        onChanged: onChanged,
      ),
    ),
  );
}

class CrossfadeSettings extends StatelessWidget {
  const CrossfadeSettings({super.key, required this.settings});
  final AppSettings settings;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: settings,
    builder: (context, _) {
      final mode = settings.crossfadeSetting;
      final effect = settings.visualChoice('crossfade_mode', 'fixed');
      final seconds = settings.crossfadeDuration;
      final muted = TextStyle(
        fontSize: 13,
        height: 1.45,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      );
      Future<void> setSeconds(int value) =>
          settings.updateVisual('crossfade_seconds', value.toDouble());
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          UiText(
            'O que acontece quando uma música termina e outra começa.',
            style: muted,
          ),
          const SizedBox(height: 8),
          SettingRow(
            label: 'Transição entre faixas',
            control: MtSegments<String>(
              keyPrefix: 'crossfade.mode',
              value: mode,
              items: const {
                'off': 'Sem pausa',
                'auto': 'Crossfade automático',
                'manual': 'Crossfade manual',
              },
              onChanged: (value) {
                if (!settings.saving) {
                  settings.updateVisual('crossfade_setting', value);
                }
              },
            ),
          ),
          if (mode == 'manual') ...[
            SettingRow(
              label: 'Duração da transição',
              control: MtStepper(
                keyPrefix: 'crossfade.seconds',
                label: '$seconds s',
                onMinus: settings.saving || seconds <= 1
                    ? null
                    : () => setSeconds(seconds - 1),
                onPlus: settings.saving || seconds >= 12
                    ? null
                    : () => setSeconds(seconds + 1),
              ),
            ),
            PlaybackSettingField<String>(
              label: 'Estilo da transição',
              description: effect == 'mix'
                  ? 'Sobrepõe as músicas sem alterar o volume.'
                  : effect == 'smart'
                  ? 'Ajusta o ponto da transição quando possível.'
                  : 'Suave reduz a música atual enquanto a próxima entra.',
              value: effect,
              items: const [
                DropdownMenuItem(value: 'fixed', child: UiText('Suave')),
                DropdownMenuItem(value: 'smart', child: Text('Smart fades')),
                DropdownMenuItem(value: 'mix', child: Text('Mix only')),
              ],
              onChanged: settings.saving
                  ? null
                  : (value) {
                      if (value != null) {
                        settings.updateVisual('crossfade_mode', value);
                      }
                    },
            ),
          ],
          const SizedBox(height: 12),
          UiText(
            mode == 'off'
                ? 'Uma faixa emenda na outra, como no disco.'
                : mode == 'auto'
                ? 'O app escolhe uma transição de até 6 segundos conforme a duração das faixas e ajusta o ponto quando a análise está disponível.'
                : effect == 'mix'
                ? 'Sobrepõe as músicas sem alterar o volume. Exige análise compatível e equalizador desativado.'
                : effect == 'smart'
                ? 'Ajusta o ponto da transição quando possível. Nos demais casos, usa a duração escolhida.'
                : 'Reduz o volume da música atual enquanto a próxima entra.',
            style: muted,
          ),
          if (mode != 'off') ...[
            const SizedBox(height: 8),
            UiText(
              'Álbuns em ordem sequencial mantêm a passagem original entre faixas.',
              style: muted,
            ),
            const SizedBox(height: 12),
            UiText(
              'Como funciona: a análise de início e final está disponível para arquivos WAV locais compatíveis. O automático usa a duração das músicas quando não pode analisá-las. Mix only é ignorado quando a sobreposição não pode ser validada.',
              style: muted,
            ),
          ],
        ],
      );
    },
  );
}

class ContinuousPlaybackSettings extends StatelessWidget {
  const ContinuousPlaybackSettings({super.key, required this.settings});
  final AppSettings settings;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: settings,
    builder: (context, _) {
      final enabled = settings.intelligentQueueEnabled;
      final count = settings
          .visualNumber('continuous_count', 5)
          .round()
          .clamp(1, 100);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const UiText('Fila inteligente'),
            subtitle: const UiText(
              'Continua ao terminar a fila, considerando seus artistas, gêneros e épocas. Suas escolhas têm mais peso.',
            ),
            value: enabled,
            onChanged: settings.saving
                ? null
                : (value) => settings.updateVisual('smart_play', value),
          ),
          const SizedBox(height: 20),
          PlaybackSettingField<String>(
            label: 'Modo da fila inteligente',
            value: settings.intelligentQueueMode,
            items: [
              for (final mode in intelligentQueueModes.entries)
                DropdownMenuItem(
                  value: mode.key,
                  child: Text(ui(context, mode.value)),
                ),
            ],
            onChanged: !enabled || settings.saving
                ? null
                : (value) {
                    if (value != null) {
                      settings.updateVisual('continuous_mode', value);
                    }
                  },
          ),
          const SizedBox(height: 24),
          PlaybackSettingField<int>(
            label: 'Faixas a adicionar',
            value: count,
            items: [
              for (final n in ({1, 5, 10, 20, 50, 100, count}.toList()..sort()))
                DropdownMenuItem(value: n, child: Text('$n')),
            ],
            onChanged: !enabled || settings.saving
                ? null
                : (value) {
                    if (value != null) {
                      settings.updateVisual(
                        'continuous_count',
                        value.toDouble(),
                      );
                    }
                  },
          ),
          const SizedBox(height: 28),
          const Divider(),
          const SizedBox(height: 12),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const UiText('Smart Flow'),
            subtitle: const UiText(
              'Intercala sugestões entre as músicas da fila. Não altera a playlist salva.',
            ),
            value: settings.smartFlowEnabled,
            onChanged: settings.saving
                ? null
                : (value) => settings.updateVisual('smart_flow', value),
          ),
          const SizedBox(height: 20),
          PlaybackSettingField<String>(
            label: 'Modo do Smart Flow',
            value: settings.smartFlowMode,
            items: [
              for (final mode in smartFlowModes.entries)
                DropdownMenuItem(
                  value: mode.key,
                  child: Text(ui(context, mode.value)),
                ),
            ],
            onChanged: !settings.smartFlowEnabled || settings.saving
                ? null
                : (value) {
                    if (value != null) {
                      settings.updateVisual('smart_flow_mode', value);
                    }
                  },
          ),
          const SizedBox(height: 16),
          UiText(switch (settings.smartFlowMode) {
            'double' => 'Forma duplas do mesmo artista, preservando as duplas que já existem.',
            'artist' => 'Prioriza os artistas da fila e artistas semelhantes. Sem similaridade disponível, usa os gêneros locais.',
            'era' => 'Intercala músicas da mesma década, priorizando artistas semelhantes.',
            _ => 'Insere uma música aleatória entre as faixas escolhidas por você.',
          }),
          const SizedBox(height: 16),
          const UiText(
            'Use os dois recursos juntos ou separadamente. As sugestões usam sua biblioteca e pausam durante a repetição.',
          ),
        ],
      );
    },
  );
}

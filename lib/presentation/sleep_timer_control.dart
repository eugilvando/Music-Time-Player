import 'package:flutter/material.dart';

import '../application/player_controller.dart';
import 'design_icon.dart';
import 'ui_language.dart';

/// Choices that pause playback after a while or when the track ends.
class SleepTimerOptions extends StatelessWidget {
  const SleepTimerOptions({super.key, required this.controller});
  final PlayerController controller;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final at = controller.sleepAt;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const UiText(
            'Pausa a reprodução depois de um tempo ou ao terminar a faixa.',
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                key: const ValueKey('sleep.off'),
                label: const UiText('Desligado'),
                selected: !controller.sleeping,
                onSelected: (_) => controller.setSleepTimer(),
              ),
              for (final minutes in const [15, 30, 45, 60])
                ChoiceChip(
                  key: ValueKey('sleep.$minutes'),
                  label: Text('$minutes min'),
                  selected: controller.sleepDelay?.inMinutes == minutes,
                  onSelected: (_) => controller.setSleepTimer(
                    delay: Duration(minutes: minutes),
                  ),
                ),
              ChoiceChip(
                key: const ValueKey('sleep.track'),
                label: const UiText('Fim da faixa'),
                selected: controller.sleepAfterTrack,
                onSelected: (_) => controller.setSleepTimer(afterTrack: true),
              ),
            ],
          ),
          if (at != null) ...[
            const SizedBox(height: 12),
            Text(
              uiFormat(
                context,
                'A reprodução pausa às ${TimeOfDay.fromDateTime(at).format(context)}.',
                'Playback pauses at ${TimeOfDay.fromDateTime(at).format(context)}.',
              ),
            ),
          ],
        ],
      );
    },
  );
}

class SleepTimerButton extends StatelessWidget {
  const SleepTimerButton({super.key, required this.controller});
  final PlayerController controller;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => IconButton(
      key: const ValueKey('sleep.button'),
      tooltip: ui(context, 'Timer para dormir'),
      isSelected: controller.sleeping,
      color: controller.sleeping
          ? Theme.of(context).colorScheme.primary
          : null,
      icon: const MtIcon(Icons.history),
      onPressed: () => showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const UiText('Timer para dormir'),
          content: SizedBox(
            width: 420,
            child: SleepTimerOptions(controller: controller),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const UiText('Fechar'),
            ),
          ],
        ),
      ),
    ),
  );
}

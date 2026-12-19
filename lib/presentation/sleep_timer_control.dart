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
          // 4.0 design: a short list, the chosen option tinted with a check.
          for (final (key, label, selected, choose) in <(
            String,
            String,
            bool,
            VoidCallback,
          )>[
            (
              'sleep.off',
              ui(context, 'Desligado'),
              !controller.sleeping,
              () => controller.setSleepTimer(),
            ),
            for (final minutes in const [15, 30, 45, 60])
              (
                'sleep.$minutes',
                '$minutes min',
                controller.sleepDelay?.inMinutes == minutes,
                () => controller.setSleepTimer(
                  delay: Duration(minutes: minutes),
                ),
              ),
            (
              'sleep.track',
              ui(context, 'Fim da faixa'),
              controller.sleepAfterTrack,
              () => controller.setSleepTimer(afterTrack: true),
            ),
          ])
            Material(
              color: selected
                  ? Theme.of(context).colorScheme.secondaryContainer
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              child: InkWell(
                key: ValueKey(key),
                borderRadius: BorderRadius.circular(10),
                onTap: choose,
                child: SizedBox(
                  height: 40,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: selected
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                        if (selected) const MtIcon(Icons.check_circle, size: 18),
                      ],
                    ),
                  ),
                ),
              ),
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
            width: 320,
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

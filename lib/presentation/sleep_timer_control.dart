import 'dart:async';

import 'package:flutter/material.dart';

import '../application/player_controller.dart';
import 'design_icon.dart';
import 'ui_language.dart';
import 'vivid.dart';
import 'vivid_dialog.dart';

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
          if (at != null) ...[
            Center(child: SleepCountdown(until: at)),
            const SizedBox(height: 20),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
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
            ChoiceChip(
              key: ValueKey(key),
              label: Text(label),
              selected: selected,
              onSelected: (_) => choose(),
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

/// What is left before playback pauses.
class SleepCountdown extends StatefulWidget {
  const SleepCountdown({super.key, required this.until});
  final DateTime until;
  @override
  State<SleepCountdown> createState() => _SleepCountdownState();
}

class _SleepCountdownState extends State<SleepCountdown> {
  late final Timer timer;

  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final left = widget.until.difference(DateTime.now());
    final seconds = left.isNegative ? 0 : left.inSeconds;
    return Column(
      children: [
        ExcludeSemantics(
          child: BigNumber(
            '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}',
            84,
            Theme.of(context).colorScheme.onSurface,
          ),
        ),
        UiText(
          uiFormat(context, 'para pausar', 'to pause'),
          style: TextStyle(
            fontSize: 14,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// The choices of the timer in a window of their own.
Future<void> showSleepTimer(
  BuildContext context,
  PlayerController controller,
) => showDialog<void>(
  context: context,
  builder: (context) => MtDialog(
    tone: blueTone,
    title: const UiText('Timer para dormir'),
    detail: const UiText(
      'Pausa a reprodução depois de um tempo ou ao terminar a faixa.',
    ),
    content: SizedBox(
      width: 380,
      child: SleepTimerOptions(controller: controller),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const UiText('Fechar'),
      ),
    ],
  ),
);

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
      // Filled while it counts.
      icon: MtIcon(
        controller.sleeping ? Icons.bedtime : Icons.bedtime_outlined,
      ),
      onPressed: () => showSleepTimer(context, controller),
    ),
  );
}

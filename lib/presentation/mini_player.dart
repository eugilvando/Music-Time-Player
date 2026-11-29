import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../application/player_controller.dart';
import 'design_icon.dart';
import 'now_playing_artwork.dart';
import 'ui_language.dart';

class MiniPlayer extends StatelessWidget {
  const MiniPlayer({
    super.key,
    required this.controller,
    required this.onExit,
    this.onDrag,
  });
  final PlayerController controller;
  final VoidCallback onExit;

  /// Moves the window: it has no title bar of its own.
  final VoidCallback? onDrag;

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {const SingleActivator(LogicalKeyboardKey.escape): onExit},
    child: Focus(
      autofocus: true,
      child: Scaffold(
        body: AnimatedBuilder(
          animation: controller,
          builder: (context, _) {
            final track = controller.current;
            final text = Theme.of(context).textTheme;
            return Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                children: [
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onPanStart: onDrag == null ? null : (_) => onDrag!(),
                      child: Row(
                        children: [
                          AspectRatio(
                            aspectRatio: 1,
                            child: TrackCover(track: track, indicators: false),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (track == null)
                                  UiText(
                                    'Nada tocando',
                                    style: text.titleSmall,
                                  )
                                else ...[
                                  Text(
                                    track.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: text.titleSmall,
                                  ),
                                  Text(
                                    track.artist,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: text.bodySmall,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  ValueListenableBuilder<Duration>(
                    valueListenable: controller.progress,
                    builder: (context, position, _) {
                      final total = controller.duration.inMilliseconds;
                      return LinearProgressIndicator(
                        minHeight: 3,
                        value: total > 0
                            ? (position.inMilliseconds / total).clamp(0.0, 1.0)
                            : 0,
                      );
                    },
                  ),
                  Row(
                    children: [
                      const SizedBox(width: 40),
                      const Spacer(),
                      IconButton(
                        tooltip: ui(context, 'Anterior'),
                        onPressed: track == null ? null : controller.previous,
                        icon: const MtIcon(Icons.skip_previous),
                      ),
                      IconButton.filled(
                        key: const ValueKey('mini.toggle'),
                        tooltip: ui(context, 'Reproduzir/Pausar'),
                        onPressed: track == null ? null : controller.toggle,
                        icon: MtIcon(
                          controller.playing ? Icons.pause : Icons.play_arrow,
                        ),
                      ),
                      IconButton(
                        tooltip: ui(context, 'Próxima'),
                        onPressed: track == null ? null : controller.next,
                        icon: const MtIcon(Icons.skip_next),
                      ),
                      const Spacer(),
                      IconButton(
                        key: const ValueKey('mini.exit'),
                        tooltip: ui(context, 'Voltar à janela completa'),
                        onPressed: onExit,
                        icon: const MtIcon(Icons.open_in_full),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ),
    ),
  );
}

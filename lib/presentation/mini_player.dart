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
        backgroundColor: Theme.of(context).cardColor,
        body: AnimatedBuilder(
          animation: controller,
          builder: (context, _) {
            final track = controller.current;
            final scheme = Theme.of(context).colorScheme;
            // 4.0 design: cover on the left; title, progress and controls in
            // a column beside it.
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: onDrag == null ? null : (_) => onDrag!(),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    AspectRatio(
                      aspectRatio: 1,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: TrackCover(track: track, indicators: false),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    if (track == null)
                                      const UiText(
                                        'Nada tocando',
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      )
                                    else ...[
                                      Text(
                                        track.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      Text(
                                        track.artist,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: scheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              IconButton(
                                key: const ValueKey('mini.exit'),
                                style: IconButton.styleFrom(
                                  minimumSize: const Size(28, 28),
                                  padding: const EdgeInsets.all(4),
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                tooltip: ui(
                                  context,
                                  'Voltar à janela completa',
                                ),
                                onPressed: onExit,
                                icon: const MtIcon(
                                  Icons.open_in_full,
                                  size: 16,
                                ),
                              ),
                            ],
                          ),
                          ValueListenableBuilder<Duration>(
                            valueListenable: controller.progress,
                            builder: (context, position, _) {
                              final total = controller.duration.inMilliseconds;
                              return LinearProgressIndicator(
                                minHeight: 4,
                                borderRadius: BorderRadius.circular(2),
                                value: total > 0
                                    ? (position.inMilliseconds / total)
                                          .clamp(0.0, 1.0)
                                    : 0,
                              );
                            },
                          ),
                          IconButtonTheme(
                            data: IconButtonThemeData(
                              style: IconButton.styleFrom(
                                minimumSize: const Size(34, 34),
                                padding: const EdgeInsets.all(6),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                            ),
                            child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              IconButton(
                                tooltip: ui(context, 'Anterior'),
                                onPressed: track == null
                                    ? null
                                    : controller.previous,
                                icon: const MtIcon(Icons.skip_previous),
                              ),
                              const SizedBox(width: 2),
                              IconButton.filled(
                                key: const ValueKey('mini.toggle'),
                                style: IconButton.styleFrom(
                                  minimumSize: const Size(40, 40),
                                ),
                                tooltip: ui(context, 'Reproduzir/Pausar'),
                                onPressed: track == null
                                    ? null
                                    : controller.toggle,
                                icon: MtIcon(
                                  controller.playing
                                      ? Icons.pause
                                      : Icons.play_arrow,
                                ),
                              ),
                              const SizedBox(width: 2),
                              IconButton(
                                tooltip: ui(context, 'Próxima'),
                                onPressed: track == null
                                    ? null
                                    : controller.next,
                                icon: const MtIcon(Icons.skip_next),
                              ),
                            ],
                          ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    ),
  );
}

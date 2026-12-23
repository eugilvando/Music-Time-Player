import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../application/player_controller.dart';
import 'design_icon.dart';
import 'design_tokens.dart';
import 'now_playing_artwork.dart';
import 'ui_language.dart';
import 'vivid.dart';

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
  Widget build(BuildContext context) {
    // The whole window in the accent, as the cards of the app.
    final tone = accentTone(context);
    return CallbackShortcuts(
    bindings: {const SingleActivator(LogicalKeyboardKey.escape): onExit},
    child: Focus(
      autofocus: true,
      child: Scaffold(
        backgroundColor: tone.paper,
        body: AnimatedBuilder(
          animation: controller,
          builder: (context, _) {
            final track = controller.current;
            // 4.0 design: cover on the left; title, progress and controls in
            // a column beside it.
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: onDrag == null ? null : (_) => onDrag!(),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    AspectRatio(
                      aspectRatio: 1,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: TrackCover(
                          track: track,
                          indicators: false,
                          rounded: false,
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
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
                                      UiText(
                                        'Nada tocando',
                                        style: displayStyle(
                                          20,
                                          color: tone.ink,
                                          height: 1.2,
                                        ),
                                      )
                                    else ...[
                                      Text(
                                        track.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: displayStyle(
                                          20,
                                          color: tone.ink,
                                          height: 1.2,
                                        ),
                                      ),
                                      Text(
                                        track.mainArtist,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: tone.ink,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              IconButton(
                                key: const ValueKey('mini.exit'),
                                style: IconButton.styleFrom(
                                  foregroundColor: tone.ink,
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
                                icon: MtIcon(
                                  Icons.open_in_full,
                                  size: 16,
                                  color: tone.ink,
                                ),
                              ),
                            ],
                          ),
                          ValueListenableBuilder<Duration>(
                            valueListenable: controller.progress,
                            builder: (context, position, _) {
                              final total = controller.duration.inMilliseconds;
                              return LinearProgressIndicator(
                                minHeight: 6,
                                borderRadius: BorderRadius.circular(3),
                                color: tone.ink,
                                backgroundColor: tone.ghost,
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
                                foregroundColor: tone.ink,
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
                                  backgroundColor: mtInk,
                                  foregroundColor: mtPaper,
                                  minimumSize: const Size(44, 44),
                                ),
                                tooltip: ui(context, 'Reproduzir/Pausar'),
                                onPressed: track == null
                                    ? null
                                    : controller.toggle,
                                icon: MtIcon(
                                  controller.playing
                                      ? Icons.pause
                                      : Icons.play_arrow,
                                  color: mtPaper,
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
}

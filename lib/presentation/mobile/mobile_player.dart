import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../../domain/queue_navigation.dart';
import '../design_icon.dart';
import '../ui_language.dart';
import 'mobile_catalog.dart';
import 'mobile_host.dart';
import 'mobile_sheets.dart';
import 'mobile_style.dart';

class MobilePlayer extends StatelessWidget {
  const MobilePlayer({
    super.key,
    required this.host,
    required this.catalog,
    required this.close,
    required this.openAlbum,
    required this.openEqualizer,
  });
  final MobileHost host;
  final MobileCatalog catalog;
  final VoidCallback close, openEqualizer;
  final ValueChanged<String> openAlbum;

  @override
  Widget build(BuildContext context) {
    final player = host.player;
    final track = player.current;
    final scheme = Theme.of(context).colorScheme;
    final source = player.queueTitle ?? track?.album ?? '';
    return ColoredBox(
      key: const ValueKey('mobile.player'),
      color: Color.alphaBlend(
        scheme.primary.withValues(alpha: .04),
        scheme.surface,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final scale = mobileScale(context);
          // The cover gives up room first, so the controls stay reachable.
          final edge = max(
            120.0,
            min(
              constraints.maxWidth - 48,
              constraints.maxHeight - 340 * scale,
            ),
          );
          return SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        MobileIcon(
                          icon: Icons.expand_more,
                          label: 'Fechar',
                          onPressed: close,
                        ),
                        Expanded(
                          child: Text(
                            source.isEmpty
                                ? ui(context, 'Tocando agora')
                                : uiFormat(
                                    context,
                                    'Tocando de $source',
                                    'Playing from $source',
                                  ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: mobileMuted(context),
                          ),
                        ),
                        MobileIcon(
                          icon: Icons.more_horiz,
                          label: 'Ações da faixa',
                          onPressed: track == null
                              ? null
                              : () => showTrackSheet(
                                  context,
                                  host,
                                  track,
                                  openAlbum: openAlbum,
                                  openEqualizer: openEqualizer,
                                ),
                        ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: MobileCover(
                        track: track,
                        covers: host.covers,
                        revision: host.revision,
                        size: edge,
                        radius: 20,
                        rings: true,
                      ),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                track?.title ??
                                    ui(context, 'Nada em reprodução'),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: mobileTitle(context, 24),
                              ),
                              Text(
                                track?.artist ?? '',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: mobileMuted(context, 14),
                              ),
                            ],
                          ),
                        ),
                        if (track != null)
                          IconButton(
                            tooltip: ui(
                              context,
                              host.favorites.contains(track.id)
                                  ? 'Remover favorito'
                                  : 'Favoritar',
                            ),
                            style: IconButton.styleFrom(
                              minimumSize: const Size(48, 48),
                            ),
                            color: scheme.primary,
                            onPressed: () =>
                                unawaited(host.toggleFavorite(track)),
                            icon: MtIcon(
                              host.favorites.contains(track.id)
                                  ? Icons.favorite
                                  : Icons.favorite_border,
                            ),
                          ),
                      ],
                    ),
                    MobileProgress(
                      host: host,
                      note:
                          track != null &&
                              (catalog.data?.offline.contains(track.id) ??
                                  false)
                          ? 'Disponível offline'
                          : null,
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        MobileIcon(
                          icon: Icons.shuffle,
                          label: 'Aleatório',
                          selected: player.shuffle,
                          onPressed: player.toggleShuffle,
                        ),
                        MobileIcon(
                          icon: Icons.skip_previous,
                          label: 'Anterior',
                          size: 32,
                          onPressed: track == null
                              ? null
                              : () => unawaited(player.previous()),
                        ),
                        IconButton.filled(
                          key: const ValueKey('mobile.player.toggle'),
                          tooltip: ui(
                            context,
                            player.playing ? 'Pausar' : 'Reproduzir',
                          ),
                          iconSize: 36,
                          style: IconButton.styleFrom(
                            backgroundColor: scheme.primary,
                            foregroundColor: scheme.onPrimary,
                            minimumSize: const Size(72, 72),
                          ),
                          onPressed: track == null
                              ? null
                              : () => unawaited(player.toggle()),
                          icon: player.opening || player.buffering
                              ? SizedBox.square(
                                  dimension: 32,
                                  child: CircularProgressIndicator(
                                    color: scheme.onPrimary,
                                  ),
                                )
                              : MtIcon(
                                  player.playing
                                      ? Icons.pause
                                      : Icons.play_arrow,
                                  size: 36,
                                  color: scheme.onPrimary,
                                ),
                        ),
                        MobileIcon(
                          icon: Icons.skip_next,
                          label: 'Próxima',
                          size: 32,
                          onPressed: track == null
                              ? null
                              : () => unawaited(player.next()),
                        ),
                        MobileIcon(
                          icon: player.repeat == PlaybackRepeat.track
                              ? Icons.repeat_one
                              : Icons.repeat,
                          label: 'Repetir',
                          selected: player.repeat != PlaybackRepeat.off,
                          onPressed: player.cycleRepeat,
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        for (final (label, open) in [
                          ('Letras', showLyricsSheet),
                          ('Fila', showQueueSheet),
                          ('Fluxos', showFlowSheet),
                          ('Timer', showTimerSheet),
                        ])
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 3,
                              ),
                              child: TextButton(
                                key: ValueKey('mobile.tool.$label'),
                                style: TextButton.styleFrom(
                                  minimumSize: const Size(48, 52),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                  ),
                                  backgroundColor: scheme.onSurface.withValues(
                                    alpha: .08,
                                  ),
                                  foregroundColor: scheme.onSurface,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                onPressed: () => open(context, host),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: UiText(label, maxLines: 1),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class MobileProgress extends StatefulWidget {
  const MobileProgress({super.key, required this.host, this.note});
  final MobileHost host;
  final String? note;
  @override
  State<MobileProgress> createState() => _MobileProgressState();
}

class _MobileProgressState extends State<MobileProgress> {
  double? dragging;

  @override
  Widget build(BuildContext context) {
    final player = widget.host.player;
    return ValueListenableBuilder<Duration>(
      valueListenable: player.progress,
      builder: (context, _, _) {
        final total = player.duration.inMilliseconds.toDouble();
        final value = (dragging ?? player.position.inMilliseconds.toDouble())
            .clamp(0.0, max(0.0, total))
            .toDouble();
        return Column(
          children: [
            Slider(
              value: value,
              max: total <= 0 ? 1 : total,
              semanticFormatterCallback: (v) =>
                  mobileTime(Duration(milliseconds: v.round())),
              onChanged: total <= 0
                  ? null
                  : (v) => setState(() => dragging = v),
              onChangeEnd: (v) {
                setState(() => dragging = null);
                unawaited(player.seek(Duration(milliseconds: v.round())));
              },
            ),
            Row(
              children: [
                Text(
                  mobileTime(Duration(milliseconds: value.round())),
                  style: mobileMuted(context),
                ),
                Expanded(
                  child: widget.note == null
                      ? const SizedBox()
                      : UiText(
                          widget.note!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: mobileMuted(context),
                        ),
                ),
                Text(mobileTime(player.duration), style: mobileMuted(context)),
              ],
            ),
          ],
        );
      },
    );
  }
}

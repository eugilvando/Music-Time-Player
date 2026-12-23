import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../application/past_queues.dart';
import '../application/player_controller.dart';
import '../domain/track.dart';
import '../domain/queue_navigation.dart';
import 'design_icon.dart';
import 'now_playing_artwork.dart';
import 'past_queues_view.dart';
import 'queue_drag_row.dart';
import 'design_tokens.dart';
import 'ui_language.dart';
import 'undo.dart';
import 'vivid.dart';
import 'vivid_dialog.dart';

class QueuePanel extends StatefulWidget {
  const QueuePanel({
    super.key,
    required this.controller,
    required this.onClose,
    required this.onSave,
    required this.onSavePlaylist,
    required this.onPlay,
    required this.trackActions,
  });
  final PlayerController controller;
  final VoidCallback onClose;
  final Future<void> Function() onSave, onSavePlaylist;
  final Future<void> Function(int) onPlay;
  final Widget Function(Track, int) trackActions;
  @override
  State<QueuePanel> createState() => _QueuePanelState();
}

class _QueuePanelState extends State<QueuePanel> {
  final scroll = ScrollController();
  bool following = true;
  int? occurrence;
  int previousIndex = -1;
  double rowHeight = 80;
  PlayerController get player => widget.controller;
  @override
  void initState() {
    super.initState();
    player.addListener(changed);
    changed();
  }

  @override
  void dispose() {
    player.removeListener(changed);
    scroll.dispose();
    super.dispose();
  }

  void changed() {
    final index = player.queueIndex;
    final key = index >= 0 && index < player.queueKeys.length
        ? player.queueKeys[index]
        : null;
    if (key != occurrence || previousIndex != index) {
      occurrence = key;
      previousIndex = index;
      if (following) reveal();
    }
  }

  void reveal({bool resume = false}) {
    if (resume) setState(() => following = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !following ||
          !scroll.hasClients ||
          player.queueIndex < 0) {
        return;
      }
      final target =
          (player.queueIndex * rowHeight -
                  (scroll.position.viewportDimension - rowHeight) / 2)
              .clamp(0.0, scroll.position.maxScrollExtent);
      scroll.animateTo(
        target,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOut,
      );
    });
  }

  Widget dropTarget(int index, Widget child, {Key? key}) =>
      DragTarget<List<Track>>(
        key: key,
        onWillAcceptWithDetails: (_) => !player.opening,
        onAcceptWithDetails: (details) async {
          await player.insertTracks(details.data, index);
          await widget.onSave();
        },
        builder: (context, candidates, _) => DecoratedBox(
          decoration: BoxDecoration(
            color: candidates.isEmpty
                ? Colors.transparent
                : Theme.of(context).colorScheme.primaryContainer,
            border: Border(
              top: BorderSide(
                width: 2,
                color: candidates.isEmpty
                    ? Colors.transparent
                    : Theme.of(context).colorScheme.primary,
              ),
            ),
          ),
          child: child,
        ),
      );
  @override
  Widget build(BuildContext context) {
    final past = PastQueues.of(context);
    return AnimatedBuilder(
    animation: player,
    builder: (context, _) {
      final earlier = past?.shown ?? false;
      rowHeight =
          80 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0);
      final colors = Theme.of(context).colorScheme;
      return LayoutBuilder(
        builder: (context, box) {
      final narrow = box.maxWidth < 340;
      // The panel ends above the floating player, which owns the bottom.
      final bottom = DockInset.of(context);
      return Padding(
        padding: EdgeInsets.fromLTRB(
          narrow ? 0 : 6, 8, 12, 8 + bottom),
        child: Material(
        key: const ValueKey('queue.surface'),
        color: Theme.of(context).cardColor,
        elevation: 8,
        shadowColor: const Color(0x2916140f),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(34),
          side: BorderSide(color: colors.outlineVariant),
        ),
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              DialogHeading(
                tone: accentTone(context),
                size: 26,
                leading: earlier
                    ? IconButton(
                        key: const ValueKey('queue.past.back'),
                        tooltip: ui(context, 'Voltar para a fila'),
                        onPressed: () => past!.shown = false,
                        color: accentTone(context).ink,
                        icon: MtIcon(
                          Icons.arrow_back,
                          color: accentTone(context).ink,
                        ),
                      )
                    : null,
                title: UiText(earlier ? 'Filas anteriores' : 'Fila'),
                closeTip: 'Fechar fila',
                onClose: () {
                  widget.onClose();
                  past?.shown = false;
                },
                // Only when it adds something: the album, artist or playlist
                // the queue came from.
                detail: player.queueTitle?.trim().isNotEmpty ?? false
                    ? Text(
                        earlier
                            ? uiFormat(
                                context,
                                'Tocando ${player.queueTitle}',
                                'Playing ${player.queueTitle}',
                              )
                            : player.queueTitle!,
                        key: const ValueKey('queue.context'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      )
                    : null,
              ),
              if (earlier)
                Expanded(child: PastQueuesList(queues: past!, onSave: widget.onSave))
              else ...[
              Padding(
                // The first icon lines up with the title above it.
                padding: const EdgeInsets.fromLTRB(20, 14, 16, 12),
                child: Row(
                  key: const ValueKey('queue.toolbar'),
                  children: [
                    IconButton(
                      key: const ValueKey('queue.current'),
                      tooltip: ui(context, 'Ir para a faixa atual'),
                      isSelected: following,
                      onPressed: player.current == null
                          ? null
                          : () => reveal(resume: true),
                      icon: const MtIcon(Icons.my_location),
                    ),
                    IconButton(
                      tooltip:
                          '${ui(context, 'Repetir')}: ${ui(context, switch (player.repeat) {
                            PlaybackRepeat.off => 'desligado',
                            PlaybackRepeat.queue => 'fila',
                            PlaybackRepeat.track => 'faixa',
                          })}',
                      isSelected: player.repeat != PlaybackRepeat.off,
                      onPressed: () {
                        player.cycleRepeat();
                        widget.onSave();
                      },
                      icon: MtIcon(
                        player.repeat == PlaybackRepeat.track
                            ? Icons.repeat_one
                            : Icons.repeat,
                      ),
                    ),
                    IconButton(
                      tooltip: ui(context, 'Aleatório'),
                      isSelected: player.shuffle,
                      onPressed: () {
                        player.toggleShuffle();
                        widget.onSave();
                      },
                      icon: const MtIcon(Icons.shuffle),
                    ),
                    IconButton(
                      key: const ValueKey('queue.save'),
                      tooltip: ui(context, 'Salvar playlist'),
                      onPressed: player.queue.isEmpty
                          ? null
                          : widget.onSavePlaylist,
                      icon: const MtIcon(Icons.playlist_add),
                    ),
                    const Spacer(),
                    PopupMenuButton<String>(
                      key: const ValueKey('queue.actions'),
                      tooltip: ui(context, 'Opções da playlist'),
                      icon: const MtIcon(Icons.more_horiz),
                      onSelected: (action) async {
                        final messenger = ScaffoldMessenger.maybeOf(context);
                        if (action == 'past') past?.shown = true;
                        if (action == 'save') {
                          await widget.onSavePlaylist();
                        }
                        if (action == 'clear') {
                          final back = player.keepQueue();
                          await player.clearQueue();
                          await widget.onSave();
                          Undo.offer(messenger, 'Fila limpa.', () async {
                            await back();
                            await widget.onSave();
                          });
                        }
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          key: const ValueKey('queue.save-playlist'),
                          value: 'save',
                          enabled: player.queue.isNotEmpty,
                          child: const UiText('Save queue as playlist'),
                        ),
                        if (past != null)
                          PopupMenuItem(
                            key: const ValueKey('queue.past'),
                            value: 'past',
                            child: Row(
                              children: [
                                const Expanded(
                                  child: UiText('Filas anteriores'),
                                ),
                                if (past.items.isNotEmpty) ...[
                                  const SizedBox(width: 20),
                                  Text(
                                    '${past.items.length}',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        PopupMenuItem(
                          key: const ValueKey('queue.clear'),
                          value: 'clear',
                          enabled: !player.opening && player.queue.isNotEmpty,
                          child: const UiText('Limpar fila'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (player.current != null)
                Padding(
                  key: const ValueKey('queue.nowPlayingCard'),
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: colors.primary,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: SizedBox.square(
                              dimension: 56,
                              child: TrackCover(
                                track: player.current,
                                indicators: false,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  player.current!.title,
                                  semanticsLabel:
                                      '${ui(context, 'Tocando agora')}: ${player.current!.title}',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: MtDesign.headingFont,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 17,
                                    height: 1.15,
                                    color: colors.onPrimary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  player.current!.mainArtist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: colors.onPrimary.withValues(
                                      alpha: .8,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          DecoratedBox(
                            decoration: const BoxDecoration(
                              color: Color(0xff16140f),
                              shape: BoxShape.circle,
                            ),
                            child: IconButton(
                              tooltip: ui(context, 'Reproduzir / pausar'),
                              onPressed: player.toggle,
                              color: Colors.white,
                              icon: MtIcon(
                                player.playing ? Icons.pause : Icons.play_arrow,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              Padding(
                key: const ValueKey('queue.upNext'),
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: UiText(
                        'A seguir',
                        style: TextStyle(
                          fontFamily: MtDesign.headingFont,
                          fontWeight: FontWeight.w700,
                          fontSize: 18,
                        ),
                      ),
                    ),
                    Tooltip(
                      message: uiFormat(
                        context,
                        '${player.queue.length} faixas na fila',
                        '${player.queue.length} tracks in the queue',
                      ),
                      child: Text(
                      '${uiCount(context, math.max(0, player.queue.length - player.queueIndex - 1), 'faixa', 'faixas')} · ${player.queue.skip(player.queueIndex + 1).fold<int>(0, (sum, t) => sum + t.duration.inSeconds) ~/ 60} min',
                      style: TextStyle(
                        fontSize: 12,
                        color: colors.onSurfaceVariant,
                      ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, size) =>
                      NotificationListener<UserScrollNotification>(
                        onNotification: (notification) {
                          if (notification.direction != ScrollDirection.idle &&
                              following) {
                            setState(() => following = false);
                          }
                          return false;
                        },
                        child: ReorderableListView.builder(
                          key: const ValueKey('queue.list'),
                          scrollController: scroll,
                          buildDefaultDragHandles: false,
                          itemExtent: rowHeight,
                          itemCount: player.queue.length,
                          onReorderStart: (_) =>
                              setState(() => following = false),
                          onReorderItem: (oldIndex, newIndex) {
                            player.reorderQueue(oldIndex, newIndex);
                            widget.onSave();
                          },
                          footer: dropTarget(
                            player.queue.length,
                            SizedBox(
                              height: math.max(
                                88,
                                size.maxHeight -
                                    player.queue.length * rowHeight,
                              ),
                              child: Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: UiText(
                                    player.queue.isEmpty
                                        ? 'Arraste faixas para a fila.'
                                        : 'Solte aqui para adicionar ao final',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall,
                                  ),
                                ),
                              ),
                            ),
                            key: const ValueKey('queue.drop.end'),
                          ),
                          itemBuilder: (context, index) {
                            final current = index == player.queueIndex;
                            final track = player.queue[index];
                            return dropTarget(
                              index,
                              QueueDragRow(
                                index: index,
                                child: Container(
                                  height: rowHeight,
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  decoration: BoxDecoration(
                                    color: current
                                        ? colors.secondaryContainer
                                        : null,
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: Material(
                                    type: MaterialType.transparency,
                                    child: ListTile(
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 4,
                                          ),
                                      leading: ClipRRect(
                                        borderRadius: BorderRadius.circular(10),
                                        child: SizedBox.square(
                                          dimension: 44,
                                          child: TrackCover(
                                            track: track,
                                            indicators: false,
                                          ),
                                        ),
                                      ),
                                      title: Text(
                                        track.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                              fontSize: 14,
                                              color: colors.onSurface,
                                            ),
                                      ),
                                      subtitle: Text(
                                        '${track.mainArtist}${player.automaticOrigin(index) == null ? '' : ' · ${ui(context, player.automaticOrigin(index) == 'flow' ? 'Smart Flow' : 'Fila inteligente')}'}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      selected: current,
                                      onTap: player.opening
                                          ? null
                                          : () => widget.onPlay(index),
                                      trailing: widget.trackActions(
                                        track,
                                        index,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              key: ValueKey(player.queueKeys[index]),
                            );
                          },
                        ),
                      ),
                ),
              ),
              ],
            ],
          ),
        ),
        ),
      );
        },
      );
    },
    );
  }
}

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';

import '../application/past_queues.dart';
import 'design_icon.dart';
import 'design_tokens.dart';
import 'home_tiles.dart';
import 'now_playing_artwork.dart';
import 'ui_language.dart';
import 'undo.dart';
import 'vivid.dart';
import 'vivid_dialog.dart';

/// Plays a queue from where it stopped, saying so when it is not possible.
Future<void> resumePastQueue(
  BuildContext context,
  PastQueues queues,
  PastQueue queue, {
  bool again = false,
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  Undo.forget();
  messenger?.removeCurrentSnackBar();
  if (!await queues.resume(queue, again: again)) _gone(messenger);
}

void _gone(ScaffoldMessengerState? messenger) {
  if (messenger == null || !messenger.mounted) return;
  messenger.removeCurrentSnackBar();
  messenger.showSnackBar(
    Notice.error(
      content: const UiText(
        'As músicas desta fila não estão mais na biblioteca.',
      ),
    ),
  );
}

Future<void> removePastQueues(
  BuildContext context,
  PastQueues queues,
  List<PastQueue> gone,
  String text,
) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  Undo.offer(messenger, text, await queues.remove(gone));
}

/// What can be done with a queue, where it was clicked.
Future<void> pastQueueMenu(
  BuildContext context,
  PastQueues queues,
  PastQueue queue,
  Offset at,
) async {
  final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
  final messenger = ScaffoldMessenger.maybeOf(context);
  final point = overlay.globalToLocal(at);
  PopupMenuItem<String> item(
    String value,
    IconData icon,
    String label, {
    bool enabled = true,
  }) => PopupMenuItem(
    key: ValueKey('past.$value'),
    value: value,
    enabled: enabled,
    child: Row(
      spacing: 12,
      children: [
        MtIcon(icon, size: 20),
        Flexible(child: UiText(label)),
      ],
    ),
  );
  final action = await showMenu<String>(
    context: context,
    position: RelativeRect.fromRect(
      point & Size.zero,
      Offset.zero & overlay.size,
    ),
    items: [
      item('resume', Icons.play_arrow, 'Retomar'),
      item('again', Icons.skip_previous, 'Tocar do início'),
      item(
        'merge',
        Icons.queue_music,
        'Mesclar com a fila atual',
        enabled: queues.player.queue.isNotEmpty,
      ),
      if (queues.onSavePlaylist != null)
        item('save', Icons.playlist_add, 'Salvar fila como playlist'),
      const PopupMenuDivider(),
      item('remove', Icons.close, 'Remover'),
    ],
  );
  if (action == null || !context.mounted) return;
  switch (action) {
    case 'resume' || 'again':
      await resumePastQueue(context, queues, queue, again: action == 'again');
    case 'merge':
      final count = await queues.merge(queue);
      if (count == null || messenger == null || !messenger.mounted) return;
      Undo.forget();
      messenger.removeCurrentSnackBar();
      messenger.showSnackBar(
        Notice(
          icon: Icons.queue_music,
          content: Builder(
            builder: (context) => Text(
              count == 1
                  ? uiFormat(
                      context,
                      '1 faixa entrou na fila.',
                      '1 track added to the queue.',
                    )
                  : uiFormat(
                      context,
                      '$count faixas entraram na fila.',
                      '$count tracks added to the queue.',
                    ),
            ),
          ),
        ),
      );
    case 'save':
      final kept = await queues.read(queue);
      if (kept.tracks.isEmpty) return _gone(messenger);
      await queues.onSavePlaylist!(kept.tracks);
    case 'remove':
      await removePastQueues(context, queues, [queue], 'Fila removida.');
  }
}

String pastQueueName(BuildContext context, PastQueue queue) =>
    queue.name.isEmpty ? ui(context, 'Fila sem nome') : ui(context, queue.name);

String _stopped(BuildContext context, PastQueue queue) =>
    uiFormat(context, 'Parou em ${queue.song}', 'Stopped at ${queue.song}');

String _place(BuildContext context, PastQueue queue) {
  final at = thousands(context, queue.index + 1);
  final all = thousands(context, queue.length);
  return uiFormat(context, '$at de $all', '$at of $all');
}

/// How long ago, or the day.
String _when(BuildContext context, DateTime at) {
  final now = DateTime.now(), past = now.difference(at);
  if (past.inMinutes < 1) return uiFormat(context, 'agora', 'now');
  if (past.inMinutes < 60) {
    return uiFormat(
      context,
      'há ${past.inMinutes} min',
      '${past.inMinutes} min ago',
    );
  }
  final days = DateTime(
    now.year,
    now.month,
    now.day,
  ).difference(DateTime(at.year, at.month, at.day)).inHours;
  if (days < 12) {
    return uiFormat(context, 'há ${past.inHours} h', '${past.inHours} h ago');
  }
  if (days < 36) return uiFormat(context, 'ontem', 'yesterday');
  final (pt, en) = const [
    ('jan', 'Jan'),
    ('fev', 'Feb'),
    ('mar', 'Mar'),
    ('abr', 'Apr'),
    ('mai', 'May'),
    ('jun', 'Jun'),
    ('jul', 'Jul'),
    ('ago', 'Aug'),
    ('set', 'Sep'),
    ('out', 'Oct'),
    ('nov', 'Nov'),
    ('dez', 'Dec'),
  ][at.month - 1];
  return uiFormat(context, '${at.day} $pt', '$en ${at.day}');
}

/// The covers of a queue: one over the other, or alone for an album.
class PastQueueCover extends StatelessWidget {
  const PastQueueCover({
    super.key,
    required this.queues,
    required this.queue,
    this.size = 52,
  });
  final PastQueues queues;
  final PastQueue queue;
  final double size;

  @override
  Widget build(BuildContext context) {
    Widget cover(String id, double side) => ClipRRect(
      borderRadius: BorderRadius.circular(side * .26),
      child: SizedBox.square(
        dimension: side,
        child: TrackCover(
          track: queues.cover(id),
          rounded: false,
          indicators: false,
        ),
      ),
    );
    if (queue.covers.length < 2) {
      return cover(queue.covers.firstOrNull ?? '', size);
    }
    return SizedBox.square(
      dimension: size,
      child: Stack(
        children: [
          Positioned(
            right: 0,
            top: 0,
            child: Transform.rotate(
              angle: 7 * math.pi / 180,
              child: cover(queue.covers[1], size * .77),
            ),
          ),
          Positioned(
            left: 0,
            bottom: 0,
            child: Transform.rotate(
              angle: -4 * math.pi / 180,
              child: cover(queue.covers[0], size * .8),
            ),
          ),
        ],
      ),
    );
  }
}

/// What the notice says when a queue is left.
class PastQueueLeft extends StatelessWidget {
  const PastQueueLeft({super.key, required this.queue});
  final PastQueue queue;
  @override
  Widget build(BuildContext context) {
    final name = pastQueueName(context, queue);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      spacing: 3,
      children: [
        Text(
          uiFormat(context, 'Você saiu de $name', 'You left $name'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        Text(
          '${_stopped(context, queue)}, ${_place(context, queue)}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w400),
        ),
      ],
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress({
    required this.queue,
    required this.ink,
    required this.color,
    required this.height,
    this.weight = FontWeight.w400,
  });
  final PastQueue queue;
  final Color ink, color;
  final double height;
  final FontWeight weight;
  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: 12,
      color: ink,
      fontWeight: weight,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: height + 2,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                _place(context, queue),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: style,
              ),
            ),
            Text(_when(context, queue.at), maxLines: 1, style: style),
          ],
        ),
        ClipRRect(
          borderRadius: BorderRadius.circular(height),
          child: LinearProgressIndicator(
            value: ((queue.index + 1) / queue.length).clamp(0, 1),
            minHeight: height,
            color: color,
            backgroundColor: ink.withValues(alpha: .2),
          ),
        ),
      ],
    );
  }
}

/// The queues that did not get to the end, in the panel of the queue.
class PastQueuesList extends StatelessWidget {
  const PastQueuesList({super.key, required this.queues});
  final PastQueues queues;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final items = queues.items;
    if (items.isEmpty) {
      return Center(
        key: const ValueKey('queue.past.empty'),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(32, 16, 32, 64),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 12,
            children: [
              CircleAvatar(
                radius: 38,
                backgroundColor: colors.surfaceContainerHigh,
                child: MtIcon(
                  Icons.history,
                  size: 34,
                  color: colors.onSurfaceVariant,
                ),
              ),
              UiText(
                'Nenhuma fila parada',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: MtDesign.headingFont,
                  fontWeight: FontWeight.w700,
                  fontSize: 20,
                ),
              ),
              UiText(
                'As filas trocadas antes do fim ficam aqui.',
                textAlign: TextAlign.center,
                style: TextStyle(color: colors.onSurfaceVariant),
              ),
            ],
          ),
        ),
      );
    }
    return ListView.separated(
      key: const ValueKey('queue.past.list'),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
      itemCount: items.length + 1,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        if (i == 0) {
          return Padding(
            padding: const EdgeInsets.only(left: 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    uiCount(
                      context,
                      items.length,
                      'não terminada',
                      'não terminadas',
                    ),
                    style: TextStyle(
                      fontSize: 13,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
                TextButton(
                  key: const ValueKey('queue.past.clear'),
                  onPressed: () => unawaited(
                    removePastQueues(
                      context,
                      queues,
                      items,
                      'Filas anteriores removidas.',
                    ),
                  ),
                  child: const UiText('Remover todas'),
                ),
              ],
            ),
          );
        }
        final queue = items[i - 1];
        return GestureDetector(
          key: ValueKey('queue.past.${queue.id}'),
          onSecondaryTapDown: (details) => unawaited(
            pastQueueMenu(context, queues, queue, details.globalPosition),
          ),
          child: Material(
          color: colors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(24),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
            child: Column(
              spacing: 10,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PastQueueCover(queues: queues, queue: queue),
                    const SizedBox(width: 13),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 4,
                          children: [
                            Text(
                              pastQueueName(context, queue),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: MtDesign.headingFont,
                                fontWeight: FontWeight.w700,
                                fontSize: 16.5,
                                height: 1.15,
                                letterSpacing: -.4,
                              ),
                            ),
                            Text(
                              _stopped(context, queue),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    IconButton(
                      key: ValueKey('queue.past.remove.${queue.id}'),
                      tooltip: ui(context, 'Remover'),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => unawaited(
                        removePastQueues(
                          context,
                          queues,
                          [queue],
                          'Fila removida.',
                        ),
                      ),
                      icon: const MtIcon(Icons.close, size: 19),
                    ),
                  ],
                ),
                Row(
                  children: [
                    Expanded(
                      child: _Progress(
                        queue: queue,
                        ink: colors.onSurfaceVariant,
                        color: colors.primary,
                        height: 4,
                      ),
                    ),
                    const SizedBox(width: 14),
                    // The last one left stands out.
                    OutlinedButton(
                      key: ValueKey('queue.past.resume.${queue.id}'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 36),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        padding: const EdgeInsets.fromLTRB(11, 0, 15, 0),
                        shape: const StadiumBorder(),
                        backgroundColor: i == 1 ? colors.primary : null,
                        side: i == 1
                            ? BorderSide.none
                            : BorderSide(color: colors.outline),
                      ),
                      onPressed: () => unawaited(
                        resumePastQueue(context, queues, queue),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 6,
                        children: [
                          MtIcon(
                            Icons.play_arrow,
                            size: 18,
                            color: i == 1 ? colors.onPrimary : colors.onSurface,
                          ),
                          UiText(
                            'Retomar',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: i == 1
                                  ? colors.onPrimary
                                  : colors.onSurface,
                            ),
                          ),
                        ],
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
    );
  }
}

/// The same queues on Home, side by side.
class HomePastQueues extends StatefulWidget {
  const HomePastQueues({super.key, required this.title, this.top = 0});
  final String title;
  final double top;
  @override
  State<HomePastQueues> createState() => _HomePastQueuesState();
}

class _HomePastQueuesState extends State<HomePastQueues> {
  static const gap = 16.0;
  final scroll = ScrollController(keepScrollOffset: false);

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  void move(int direction) {
    if (!scroll.hasClients) return;
    scroll.animateTo(
      (scroll.offset + direction * (scroll.position.viewportDimension + gap))
          .clamp(0, scroll.position.maxScrollExtent),
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final queues = PastQueues.of(context);
    if (queues == null || queues.items.isEmpty) return const SizedBox.shrink();
    final items = queues.items;
    return Padding(
      padding: EdgeInsets.only(top: widget.top),
      child: LayoutBuilder(
        builder: (context, box) {
          // Whole cards: the next ones come with the arrows.
          final columns = math.max(1, ((box.maxWidth + gap) / 326).floor());
          final width = (box.maxWidth - gap * (columns - 1)) / columns;
          return Column(
            key: const ValueKey('home.section.unfinished'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              HomeTitle(
                widget.title,
                actions: [
                  TextButton(
                    key: const ValueKey('home.unfinished.all'),
                    onPressed: queues.onShowAll,
                    child: const UiText('Ver todas'),
                  ),
                  if (items.length > columns) ...[
                    RowArrow(forward: false, onPressed: () => move(-1)),
                    RowArrow(forward: true, onPressed: () => move(1)),
                  ],
                ],
              ),
              SizedBox(
                height: 206 * letterGrowth(context),
                child: ScrollConfiguration(
                  behavior: ScrollConfiguration.of(context).copyWith(
                    dragDevices: PointerDeviceKind.values.toSet(),
                    scrollbars: false,
                  ),
                  child: ListView.separated(
                    controller: scroll,
                    scrollDirection: Axis.horizontal,
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox(width: gap),
                    itemBuilder: (context, i) => SizedBox(
                      width: width,
                      child: _HomeCard(
                        queues: queues,
                        queue: items[i],
                        tone: toneAt(context, i),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _HomeCard extends StatelessWidget {
  const _HomeCard({
    required this.queues,
    required this.queue,
    required this.tone,
  });
  final PastQueues queues;
  final PastQueue queue;
  final Tone tone;

  @override
  Widget build(BuildContext context) => GestureDetector(
    key: ValueKey('home.unfinished.${queue.id}'),
    behavior: HitTestBehavior.opaque,
    onSecondaryTapDown: (details) => unawaited(
      pastQueueMenu(context, queues, queue, details.globalPosition),
    ),
    child: Container(
    padding: const EdgeInsets.fromLTRB(24, 22, 24, 22),
    decoration: BoxDecoration(
      color: tone.paper,
      borderRadius: BorderRadius.circular(36),
    ),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          children: [
            PastQueueCover(queues: queues, queue: queue, size: 72),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [
                  Text(
                    pastQueueName(context, queue),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: displayStyle(21, color: tone.ink, height: 1.05),
                  ),
                  Text(
                    _stopped(context, queue),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: tone.ink),
                  ),
                ],
              ),
            ),
            Builder(
              builder: (button) => IconButton(
                tooltip: ui(context, 'Mais opções'),
                visualDensity: VisualDensity.compact,
                onPressed: () {
                  final box = button.findRenderObject()! as RenderBox;
                  unawaited(
                    pastQueueMenu(
                      context,
                      queues,
                      queue,
                      box.localToGlobal(box.size.bottomLeft(Offset.zero)),
                    ),
                  );
                },
                icon: RotatedBox(
                  quarterTurns: 1,
                  child: MtIcon(Icons.more_horiz, size: 20, color: tone.ink),
                ),
              ),
            ),
          ],
        ),
        Row(
          children: [
            Expanded(
              child: _Progress(
                queue: queue,
                ink: tone.ink,
                color: tone.ink,
                height: 6,
                weight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 18),
            IconButton.filled(
              tooltip: ui(context, 'Retomar'),
              style: IconButton.styleFrom(
                fixedSize: const Size.square(48),
                backgroundColor: mtInk,
                foregroundColor: mtPaper,
              ),
              onPressed: () => unawaited(
                resumePastQueue(context, queues, queue),
              ),
              icon: const MtIcon(Icons.play_arrow, size: 24, color: mtPaper),
            ),
          ],
        ),
      ],
    ),
    ),
  );
}

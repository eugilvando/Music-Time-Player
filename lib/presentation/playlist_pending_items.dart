import 'dart:async';

import 'vivid_dialog.dart';
import 'design_icon.dart';
import 'design_tokens.dart';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import '../library/m3u8.dart';
import '../library/playlist_recommendations.dart';

import '../domain/track.dart';
import '../library/playlist_batch_import.dart';
import '../persistence/library_store.dart';
import 'item_action_region.dart';
import 'playlist_import_review.dart';
import 'selection_tools.dart';
import 'ui_language.dart';
import 'undo.dart';
import 'media_indicators.dart';
import 'vivid.dart';
import 'vivid_rows.dart';

class PlaylistPendingItems extends StatefulWidget {
  const PlaylistPendingItems({
    super.key,
    required this.store,
    required this.id,
    required this.rows,
    this.every,
    required this.queue,
    required this.busy,
    required this.onChanged,
    required this.onPlay,
    this.trackActions,
    this.onAction,
    this.header,
    this.stats = const {},
    this.favorite,
    this.onAppend,
  });

  /// The whole playlist, when [rows] is only what is shown of it.
  final List<Map<String, Object?>>? every;

  /// Over the list, scrolling with it.
  final Widget? header;
  final Map<String, Map<String, Object?>> stats;
  final bool Function(String id)? favorite;
  final VoidCallback? onAppend;
  final Future<void> Function(String action, List<Track> tracks)? onAction;
  final LibraryStore store;
  final int id;
  final List<Map<String, Object?>> rows;
  final List<Track> queue;
  final bool busy;
  final Future<void> Function(Future<void> Function()) onChanged;
  final void Function(List<Track>, int) onPlay;
  final Widget Function(Track)? trackActions;
  @override
  State<PlaylistPendingItems> createState() => _PlaylistPendingItemsState();
}

class _PlaylistPendingItemsState extends State<PlaylistPendingItems> {
  bool missingOnly = false;

  /// Lines selected with Ctrl+A or Ctrl+click.
  Set<int> picked = {};

  @override
  void didUpdateWidget(PlaylistPendingItems old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id) {
      picked = {};
    } else if (picked.isNotEmpty) {
      picked = picked.intersection({
        for (final row in widget.rows) row['id'] as int,
      });
    }
  }

  void pick(int id) => setState(() {
    if (!picked.remove(id)) picked.add(id);
  });

  bool leaveSelection() {
    if (picked.isEmpty) return false;
    setState(() => picked = {});
    return true;
  }

  Widget? selectionBar(Map<String, Track> byId) {
    if (picked.isEmpty) return null;
    final tracks = [
      for (final row in widget.rows)
        if (picked.contains(row['id'])) ?byId[row['track_id']],
    ];
    final act = widget.onAction;
    return SelectionBar(
      label: selectionLabel(context, picked.length, 'song'),
      onClear: leaveSelection,
      actions: [
        if (tracks.isNotEmpty) ...[
          (
            id: 'play',
            icon: Icons.play_arrow,
            label: 'Reproduzir',
            onPressed: () => widget.onPlay(tracks, 0),
          ),
          if (act != null) ...[
            (
              id: 'queue',
              icon: Icons.queue_music,
              label: 'Adicionar à fila',
              onPressed: () => act('queue', tracks),
            ),
            (
              id: 'favorite',
              icon: Icons.favorite,
              label: 'Favoritar',
              onPressed: () => act('favorite', tracks),
            ),
            (
              id: 'unfavorite',
              icon: Icons.favorite_border,
              label: 'Remover favorito',
              onPressed: () => act('unfavorite', tracks),
            ),
          ],
        ],
        (
          id: 'remove',
          icon: Icons.delete_outline,
          label: 'Remover da playlist',
          onPressed: () {
            final ids = {...picked};
            unawaited(remove(ids));
          },
        ),
      ],
    );
  }

  /// Takes songs out of the playlist, with a way back.
  Future<void> remove(Set<int> ids) async {
    final store = widget.store, changed = widget.onChanged;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final text = ids.length == 1
        ? uiFormat(
            context,
            'Música removida da playlist.',
            'Song removed from the playlist.',
          )
        : uiFormat(
            context,
            '${ids.length} músicas removidas da playlist.',
            '${ids.length} songs removed from the playlist.',
          );
    final copy = await store.copyPlaylistEntries(ids);
    await changed(() => store.removePlaylistEntries(ids));
    Undo.offer(messenger, text, () async {
      if (mounted) {
        await changed(() => store.restorePlaylists(copy));
      } else {
        await store.restorePlaylists(copy);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final hasPending = widget.rows.any((r) => r['track_id'] == null);
    final showMissingOnly = hasPending && missingOnly;
    final values = widget.rows
        .where((r) => !showMissingOnly || r['track_id'] == null)
        .toList();
    final byId = {for (final t in widget.queue) t.id: t};
    Future<void> move(int from, int to) async {
      if (widget.busy) return;
      final ids = values.map((r) => r['id'] as int).toList();
      final shown = ids.toSet();
      ids.insert(to, ids.removeAt(from));
      // The ones that are not on the screen stay where they are.
      final next = ids.iterator;
      final order = [
        for (final row in widget.every ?? widget.rows)
          if (shown.contains(row['id']) && next.moveNext())
            next.current
          else
            row['id'] as int,
      ];
      await widget.onChanged(
        () => widget.store.reorderPlaylist(widget.id, order),
      );
    }

    final indicators = MediaIndicatorScope.of(context);
    Widget item(int i, SongColumns fields) {
      final row = values[i], track = byId[values[i]['track_id']];
      final trackMenu = track == null ? null : widget.trackActions?.call(track);
      final general = trackMenu is PopupMenuButton<String> ? trackMenu : null;
      final title = row['import_title'] as String? ?? '';
      final id = row['id'] as int;
      final menu = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!showMissingOnly && values.length > 1)
            HoverReveal(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (step, label, icon) in [
                    (-1, 'Mover para cima', Icons.arrow_upward),
                    (1, 'Mover para baixo', Icons.arrow_downward),
                  ])
                    IconButton(
                      key: ValueKey(
                        'playlist.move.${step < 0 ? 'up' : 'down'}.${row['id']}',
                      ),
                      tooltip: ui(context, label),
                      iconSize: 18,
                      visualDensity: VisualDensity.compact,
                      onPressed:
                          widget.busy ||
                              i + step < 0 ||
                              i + step >= values.length
                          ? null
                          : () => move(i, i + step),
                      icon: MtIcon(icon),
                    ),
                  ReorderableDragStartListener(
                    index: i,
                    enabled: !widget.busy,
                    child: MouseRegion(
                      cursor: SystemMouseCursors.grab,
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: MtIcon(
                          Icons.drag_handle,
                          size: 18,
                          semanticLabel: ui(context, 'Arrastar para reordenar'),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
      PopupMenuButton<String>(
        tooltip: ui(context, 'Ações da faixa'),
        enabled: !widget.busy,
        onSelected: (action) async {
          if (action == 'playlist_link') {
            final catalog = await widget.store.loadTracks(
              includeCovers: false,
              includeHidden: true,
            );
            if (!context.mounted) return;
            final expected = PlaylistImportEntry(
              1,
              row['original_reference'] as String? ?? '',
              [],
              [],
              title: title,
              artist: row['import_artist'] as String? ?? '',
            );
            final suggestions = await compute(
              recommendPlaylistReplacements,
              ([expected], catalog),
            );
            if (!context.mounted) return;
            final id = await pickPlaylistTrack(
              context,
              catalog,
              suggested: suggestions[1] ?? [],
              expected:
                  '${expectedPlaylistTitle(expected)} • ${expected.artist}',
            );
            if (id != null && mounted) {
              await widget.onChanged(
                () => widget.store.linkPlaylistOccurrence(
                  row['id'] as int,
                  id,
                ),
              );
            }
          } else if (action == 'playlist_reference') {
            await showDialog<void>(
              context: context,
              builder: (context) => MtDialog(
                title: const UiText('Original reference'),
                content: SelectableText(
                  '${row['original_reference'] ?? ''}',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const UiText('Close'),
                  ),
                ],
              ),
            );
          } else if (action == 'playlist_remove') {
            await remove({row['id'] as int});
          } else {
            general?.onSelected?.call(action);
          }
        },
        itemBuilder: (_) => [
          if (track == null)
            const PopupMenuItem(
              value: 'playlist_link',
              child: UiText('Find in library'),
            ),
          if (row['original_reference'] != null)
            const PopupMenuItem(
              value: 'playlist_reference',
              child: UiText('Original reference'),
            ),
          const PopupMenuItem(
            value: 'playlist_remove',
            child: UiText('Remove from playlist'),
          ),
          if (general != null) ...[
            const PopupMenuDivider(),
            ...general.itemBuilder(context),
          ],
        ],
      ),
        ],
      );
      final last = i == values.length - 1;
      void play() {
        if (selectionClick) return pick(id);
        final ordinal = widget.rows.indexWhere((r) => r['id'] == row['id']);
        final index = widget.rows
            .take(ordinal)
            .where((r) => r['track_id'] != null)
            .length;
        widget.onPlay(widget.queue, index);
      }

      return SelectableItem(
        key: ValueKey(id),
        active: picked.isNotEmpty,
        selected: picked.contains(id),
        onToggle: () => pick(id),
        radius: 18,
        child: track == null
            ? ItemActionRegion(
                child: Material(
                  type: MaterialType.transparency,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: last
                          ? null
                          : Border(
                              bottom: BorderSide(
                                color: Theme.of(
                                  context,
                                ).colorScheme.outlineVariant,
                              ),
                            ),
                    ),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      leading: ClipRRect(
                        borderRadius: BorderRadius.circular(11),
                        child: SizedBox.square(
                          dimension: 44,
                          child: ColoredBox(
                            color: amberTone.paper,
                            child: Center(
                              child: MtIcon(
                                Icons.warning_amber,
                                size: 22,
                                color: amberTone.ink,
                              ),
                            ),
                          ),
                        ),
                      ),
                      title: Text(
                        title.isEmpty ? ui(context, 'Unresolved item') : title,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        '${row['import_artist'] ?? ''} · ${ui(context, row['resolution_reason'] == 'ambiguous'
                            ? 'Ambiguous reference'
                            : row['resolution_reason'] == 'unsupported'
                            ? 'Unsupported remote reference. Link a library track.'
                            : 'Item not found')}',
                      ),
                      trailing: menu,
                    ),
                  ),
                ),
              )
            : SongLine(
                track: track,
                columns: fields,
                number: '${i + 1}',
                detail: track.mainArtist,
                favorite: widget.favorite?.call(track.id) ?? false,
                playing:
                    indicators?.playing == true &&
                    indicators?.currentId == track.id,
                last: last,
                actions: menu,
                onTap: widget.busy ? () {} : play,
              ),
      );
    }

    final empty = values.isEmpty
        ? showMissingOnly
              ? 'No pending items'
              : 'Add tracks to this playlist.'
        : null;
    return SelectionKeys(
      onSelectAll: () {
        if (values.isEmpty || widget.busy) return false;
        setState(() => picked = {for (final row in values) row['id'] as int});
        return true;
      },
      onClear: leaveSelection,
      child: SelectionPage(
        bar: selectionBar(byId),
        child: LayoutBuilder(
          builder: (context, box) {
            final fields = SongColumns(
              box.maxWidth,
              artist: false,
              genre: false,
            );
            return CustomScrollView(
              slivers: [
                if (widget.header case final header?)
                  SliverToBoxAdapter(child: header),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.only(
                      top: widget.header == null ? 0 : 28,
                      bottom: 16,
                    ),
                    child: Wrap(
                      spacing: 12,
                      runSpacing: 10,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (hasPending)
                          MtSegments<bool>(
                            value: showMissingOnly,
                            items: const {false: 'All', true: 'Missing items'},
                            onChanged: (value) =>
                                setState(() => missingOnly = value),
                          )
                        else if (widget.header != null)
                          Text(
                            ui(context, 'Músicas'),
                            style: displayStyle(
                              30,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 10,
                          children: [
                            if (hasPending)
                              OutlinedButton.icon(
                                onPressed: widget.busy
                                    ? null
                                    : () => widget.onChanged(() async {
                                        final catalog = await widget.store
                                            .loadTracks(
                                              includeCovers: false,
                                              includeHidden: true,
                                            );
                                        await retryPlaylistReferences(
                                          widget.store,
                                          widget.id,
                                          catalog,
                                        );
                                      }),
                                icon: const MtIcon(Icons.refresh, size: 18),
                                label: const UiText('Retry resolution'),
                              ),
                            if (widget.onAppend != null)
                              OutlinedButton.icon(
                                onPressed: widget.busy ? null : widget.onAppend,
                                icon: const MtIcon(Icons.add, size: 18),
                                label: const UiText('Adicionar música'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                if (widget.queue.isEmpty && values.isNotEmpty)
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.all(8),
                      child: UiText(
                        'No playable tracks. Pending items are preserved.',
                      ),
                    ),
                  ),
                if (empty != null)
                  SliverToBoxAdapter(
                    child: EmptyState(icon: Icons.queue_music, text: empty),
                  )
                else
                  PanelSliver(
                    sliver: SliverReorderableList(
                      itemCount: values.length,
                      onReorderItem: move,
                      itemBuilder: (_, i) => showMissingOnly
                          ? item(i, fields)
                          : ReorderableDelayedDragStartListener(
                              key: ValueKey('drag.${values[i]['id']}'),
                              index: i,
                              enabled: !widget.busy && picked.isEmpty,
                              child: item(i, fields),
                            ),
                    ),
                  ),
                // The last songs stay above the player that floats here.
                SliverToBoxAdapter(
                  child: SizedBox(height: DockInset.of(context) + 24),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

Widget playlistPendingBadge(BuildContext context, int count) => Row(
  mainAxisSize: MainAxisSize.min,
  children: [
    MtIcon(
      Icons.warning_amber,
      size: 18,
      color: Theme.of(context).colorScheme.error,
    ),
    const SizedBox(width: 4),
    Flexible(child: Text('$count ${ui(context, 'items not found')}')),
  ],
);

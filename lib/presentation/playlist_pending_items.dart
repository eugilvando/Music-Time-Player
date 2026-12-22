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

class PlaylistPendingItems extends StatefulWidget {
  const PlaylistPendingItems({
    super.key,
    required this.store,
    required this.id,
    required this.rows,
    required this.queue,
    required this.busy,
    required this.onChanged,
    required this.onPlay,
    this.trackActions,
    this.onAction,
  });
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
      label: uiCount(context, picked.length, 'música', 'músicas'),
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
            widget.onChanged(() => widget.store.removePlaylistEntries(ids));
          },
        ),
      ],
    );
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
      ids.insert(to, ids.removeAt(from));
      await widget.onChanged(
        () => widget.store.reorderPlaylist(widget.id, ids),
      );
    }

    Widget item(int i) {
      final row = values[i], track = byId[values[i]['track_id']];
      final trackMenu = track == null ? null : widget.trackActions?.call(track);
      final general = trackMenu is PopupMenuButton<String> ? trackMenu : null;
      final title = row['import_title'] as String? ?? '';
      final id = row['id'] as int;
      return SelectableItem(
        key: ValueKey(id),
        active: picked.isNotEmpty,
        selected: picked.contains(id),
        onToggle: () => pick(id),
        radius: 12,
        child: ItemActionRegion(
        child: ListTile(
          dense: true,
          leading: MtIcon(
            track == null ? Icons.warning_amber : Icons.music_note,
          ),
          title: Text(
            track?.title ??
                (title.isEmpty ? ui(context, 'Unresolved item') : title),
          ),
          subtitle: track != null
              ? Text(track.artist)
              : Text(
                  '${row['import_artist'] ?? ''} · ${ui(context, row['resolution_reason'] == 'ambiguous'
                      ? 'Ambiguous reference'
                      : row['resolution_reason'] == 'unsupported'
                      ? 'Unsupported remote reference. Link a library track.'
                      : 'Item not found')}',
                ),
          onTap: track == null || widget.busy
              ? null
              : () {
                  if (selectionClick) return pick(id);
                  final ordinal = widget.rows.indexWhere(
                    (r) => r['id'] == row['id'],
                  );
                  final index = widget.rows
                      .take(ordinal)
                      .where((r) => r['track_id'] != null)
                      .length;
                  widget.onPlay(widget.queue, index);
                },
          trailing: Padding(
            padding: const EdgeInsets.only(right: 32),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!showMissingOnly && values.length > 1)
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
                          widget.busy || i + step < 0 || i + step >= values.length
                          ? null
                          : () => move(i, i + step),
                      icon: MtIcon(icon),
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
                        builder: (context) => AlertDialog(
                          insetPadding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 24,
                          ),
                          titlePadding: const EdgeInsets.fromLTRB(
                            24,
                            24,
                            24,
                            16,
                          ),
                          contentPadding: const EdgeInsets.fromLTRB(
                            24,
                            8,
                            24,
                            24,
                          ),
                          actionsPadding: const EdgeInsets.fromLTRB(
                            24,
                            0,
                            24,
                            24,
                          ),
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
                      await widget.onChanged(
                        () =>
                            widget.store.removePlaylistEntry(row['id'] as int),
                      );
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
            ),
          ),
        ),
        ),
      );
    }

    return SelectionKeys(
      onSelectAll: () {
        if (values.isEmpty || widget.busy) return false;
        setState(() => picked = {for (final row in values) row['id'] as int});
        return true;
      },
      onClear: leaveSelection,
      child: SelectionPage(
        bar: selectionBar(byId),
        child: Column(
      children: [
        if (hasPending)
          Wrap(
            spacing: 8,
            children: [
              FilterChip(
                label: const UiText('All'),
                selected: !missingOnly,
                onSelected: (_) => setState(() => missingOnly = false),
              ),
              FilterChip(
                label: const UiText('Missing items'),
                selected: missingOnly,
                onSelected: (_) => setState(() => missingOnly = true),
              ),
              OutlinedButton.icon(
                onPressed: widget.busy
                    ? null
                    : () => widget.onChanged(() async {
                        final catalog = await widget.store.loadTracks(
                          includeCovers: false,
                          includeHidden: true,
                        );
                        await retryPlaylistReferences(
                          widget.store,
                          widget.id,
                          catalog,
                        );
                      }),
                icon: const MtIcon(Icons.refresh),
                label: const UiText('Retry resolution'),
              ),
            ],
          ),
        if (widget.queue.isEmpty)
          const Padding(
            padding: EdgeInsets.all(8),
            child: UiText('No playable tracks. Pending items are preserved.'),
          ),
        Expanded(
          child: values.isEmpty
              ? Center(
                  child: UiText(
                    showMissingOnly
                        ? 'No pending items'
                        : 'Add tracks to this playlist.',
                  ),
                )
              : showMissingOnly
              ? ListView.builder(
                  padding: dockPadding(
                    context,
                    const EdgeInsets.only(bottom: 24),
                  ),
                  itemCount: values.length,
                  itemBuilder: (_, i) => item(i),
                )
              : ReorderableListView.builder(
                  // The last songs stay above the player that floats here.
                  padding: dockPadding(
                    context,
                    const EdgeInsets.only(bottom: 24),
                  ),
                  itemCount: values.length,
                  onReorderItem: move,
                  itemBuilder: (_, i) => item(i),
                ),
        ),
      ],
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

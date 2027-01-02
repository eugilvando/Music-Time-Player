import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../application/playlist_workshop.dart';
import '../domain/track.dart';
import '../library/catalog.dart';
import '../library/playlist_maker.dart';
import '../persistence/library_store.dart';
import '../persistence/playlist_songs.dart';
import 'design_icon.dart';
import 'design_tokens.dart';
import 'dialog_fields.dart';
import 'playlist_generate.dart';
import 'playlist_picker.dart';
import 'playlist_swap.dart';
import 'selection_tools.dart';
import 'settings_controls.dart';
import 'ui_language.dart';
import 'vivid.dart';
import 'vivid_dialog.dart';
import 'vivid_rows.dart';

/// A song in the list that is being edited. The same song twice is two of
/// these.
class DraftSong {
  DraftSong(this.track, [this.row, this.before]);

  /// What was in this place, for a song that took it.
  final DraftSong? before;
  final Track? track;

  /// How it was in the playlist; null for what was added now.
  final Map<String, Object?>? row;

  String get title =>
      track?.title ??
      row?['import_title'] as String? ??
      row?['original_reference'] as String? ??
      '';
  String get detail => track == null
      ? (row?['import_artist'] as String?) ?? ''
      : [track!.mainArtist, if (track!.album.isNotEmpty) track!.album].join(' · ');
}

/// Changes a playlist without touching it until it is saved.
class PlaylistEditor extends StatefulWidget {
  const PlaylistEditor({
    super.key,
    required this.store,
    required this.id,
    required this.name,
    required this.rows,
    required this.tracks,
    required this.stats,
    required this.picture,
    required this.onDone,
    this.onRedo,
    this.onListen,
  });
  final Listen? onListen;
  final LibraryStore store;
  final int id;
  final String name;

  /// Every entry, with the ones that are not in the library.
  final List<Map<String, Object?>> rows;

  /// The songs of the entries.
  final List<Track> tracks;
  final Map<String, Map<String, Object?>> stats;
  final Widget picture;

  /// True when something was saved.
  final void Function(bool changed) onDone;
  final VoidCallback? onRedo;

  /// What was being edited when the page was left: it goes on from there.
  static final drafts = <int, (String, List<DraftSong>)>{};

  @override
  State<PlaylistEditor> createState() => PlaylistEditorState();
}

class PlaylistEditorState extends State<PlaylistEditor> {
  late List<DraftSong> songs;
  final chosen = Set<DraftSong>.identity();
  bool changed = false, saving = false;
  PlaylistOrder? order;
  Set<DraftSong> repeated = Set.identity();
  DraftSong? last;

  /// Of the entries that were read: with others, an old draft is of no use.
  late final String base = widget.rows.map((r) => r['id']).join(',');

  int plays(Track t) => widget.stats[t.id]?['play_count'] as int? ?? 0;

  @override
  void initState() {
    super.initState();
    final kept = PlaylistEditor.drafts[widget.id];
    if (kept != null && kept.$1 == base) {
      songs = kept.$2;
      changed = true;
    } else {
      final byId = {for (final t in widget.tracks) t.id: t};
      songs = [
        for (final row in widget.rows) DraftSong(byId[row['track_id']], row),
      ];
    }
    count();
  }

  @override
  void dispose() {
    if (changed) {
      PlaylistEditor.drafts[widget.id] = (base, songs);
    }
    super.dispose();
  }

  void count() {
    repeated = Set.identity()
      ..addAll([
        for (final one in repeatedSongs([for (final s in songs) s.track], plays: plays))
          for (final place in one.leave) songs[place],
      ]);
  }

  void edit(List<DraftSong> next, {PlaylistOrder? order}) => setState(() {
    songs = next;
    this.order = order;
    changed = true;
    chosen.retainAll(next.toSet());
    count();
  });

  void sort(PlaylistOrder value) => edit(
    orderPlaylist(songs, value, track: (s) => s.track, plays: plays),
    order: value,
  );

  void pick(DraftSong song) {
    setState(() {
      if (last != null && HardwareKeyboard.instance.isShiftPressed) {
        final a = songs.indexOf(last!), b = songs.indexOf(song);
        if (a >= 0 && b >= 0) {
          chosen.addAll(songs.sublist(min(a, b), max(a, b) + 1));
          return;
        }
      }
      if (!chosen.remove(song)) chosen.add(song);
      last = song;
    });
  }

  bool leave() {
    if (chosen.isEmpty) return false;
    setState(chosen.clear);
    return true;
  }

  Future<void> clean() async {
    final covers = coversOf(context);
    final out = await showDialog<List<DraftSong>>(
      context: context,
      builder: (_) => covers(_CleanDialog(songs: songs, plays: plays)),
    );
    if (out == null || out.isEmpty || !mounted) return;
    final gone = Set<DraftSong>.identity()..addAll(out);
    edit([for (final s in songs) if (!gone.contains(s)) s]);
  }

  Future<void> add() async {
    final workshop = PlaylistWorkshop.shared;
    if (workshop == null) return;
    final covers = coversOf(context);
    final more = await showDialog<List<Track>>(
      context: context,
      builder: (_) => covers(
        AddSongsDialog(
          workshop: workshop,
          name: widget.name,
          here: [for (final s in songs) ?s.track],
          playlist: widget.id,
        ),
      ),
    );
    if (more == null || more.isEmpty || !mounted) return;
    edit([...songs, for (final t in more) DraftSong(t)]);
  }

  static SwapPlace _place(DraftSong song) => (
    track: song.track,
    title: song.title,
    artist: song.track?.mainArtist ?? song.detail,
  );

  /// Another song, or another recording of the same, in the place of [song].
  Future<void> swap(DraftSong song) async {
    final workshop = PlaylistWorkshop.shared;
    final at = songs.indexOf(song);
    if (workshop == null || at < 0) return;
    final covers = coversOf(context);
    final next = await showDialog<Track>(
      context: context,
      builder: (_) => covers(
        SwapSongDialog(
          workshop: workshop,
          place: _place(song),
          position: at,
          here: [for (final s in songs) s.track?.id],
          onListen: widget.onListen,
        ),
      ),
    );
    if (next == null || !mounted) return;
    put({song: next});
  }

  /// Another version, or another song, in the place of the chosen ones.
  Future<void> versions() async {
    final workshop = PlaylistWorkshop.shared;
    if (workshop == null) return;
    final from = [for (final s in songs) if (chosen.contains(s)) s];
    final covers = coversOf(context);
    final next = await showDialog<Map<int, Track>>(
      context: context,
      builder: (_) => covers(
        SwapVersionsDialog(
          workshop: workshop,
          places: [for (final s in from) _place(s)],
          positions: [for (final s in from) songs.indexOf(s)],
          here: [for (final s in songs) s.track?.id],
          onListen: widget.onListen,
        ),
      ),
    );
    if (next == null || next.isEmpty || !mounted) return;
    put({for (final MapEntry(:key, :value) in next.entries) from[key]: value});
  }

  void put(Map<DraftSong, Track> next) => edit([
    for (final s in songs)
      if (next[s] case final track?)
        // Going back always brings the one that was saved.
        DraftSong(track, null, s.before ?? s)
      else
        s,
  ], order: order);

  Future<void> join() async {
    final lists = await widget.store.playlists();
    if (!mounted) return;
    final id = await showDialog<int>(
      context: context,
      builder: (context) => MtChoices(
        tone: tealTone,
        title: const UiText('Juntar playlist'),
        children: [
          SizedBox(
            width: 460,
            height: 420,
            child: ListView(
              children: [
                for (final list in lists)
                  if (list['id'] != widget.id)
                    ListTile(
                      title: Text(
                        list['name'] as String,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        uiCount(context, list['track_count'], 'música', 'músicas'),
                      ),
                      onTap: () => Navigator.pop(context, list['id'] as int),
                    ),
              ],
            ),
          ),
        ],
      ),
    );
    if (id == null || !mounted) return;
    final rows = await widget.store.playlistEntries(id);
    if (!mounted) return;
    final have = {for (final s in songs) ?s.track?.id};
    edit([
      ...songs,
      for (final row in rows)
        if (have.add(row['id'] as String))
          DraftSong(widget.store.trackFromRow(row)),
    ]);
  }

  Future<void> save() async {
    if (saving) return;
    if (!changed) return widget.onDone(false);
    setState(() => saving = true);
    try {
      final undo = await widget.store.replaceSongs({
        widget.id: [
          for (final s in songs)
            (id: s.track?.id, row: s.track == null ? s.row : null),
        ],
      });
      changed = false;
      PlaylistEditor.drafts.remove(widget.id);
      if (!mounted) return;
      offerReplaced(context, 1, undo);
      widget.onDone(true);
    } catch (_) {
      if (mounted) {
        setState(() => saving = false);
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          Notice.error(
            content: const UiText('Não foi possível salvar a playlist.'),
          ),
        );
      }
    }
  }

  void discard() {
    changed = false;
    PlaylistEditor.drafts.remove(widget.id);
    widget.onDone(false);
  }

  @override
  Widget build(BuildContext context) => SelectionKeys(
    onSelectAll: () {
      setState(() => chosen.addAll(songs));
      return true;
    },
    onClear: leave,
    child: SelectionPage(
      bar: chosen.isEmpty ? null : bar(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          heading(),
          const SizedBox(height: 16),
          tools(),
          const SizedBox(height: 8),
          Expanded(
            child: songs.isEmpty
                ? EmptyState(
                    icon: Icons.playlist_play,
                    text: 'Esta playlist está vazia.',
                    action: PlaylistWorkshop.shared == null
                        ? null
                        : 'Adicionar músicas',
                    onAction: add,
                  )
                : ReorderableListView.builder(
                    buildDefaultDragHandles: false,
                    padding: dockPadding(
                      context,
                      const EdgeInsets.only(bottom: 90),
                    ),
                    itemExtent: 64 * letterGrowth(context),
                    itemCount: songs.length,
                    onReorderItem: (from, to) {
                      final next = List.of(songs);
                      next.insert(to, next.removeAt(from));
                      edit(next);
                    },
                    itemBuilder: (_, i) => line(i),
                  ),
          ),
        ],
      ),
    ),
  );

  Widget heading() {
    final tone = toneFor(context, widget.name);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tone.paper,
        borderRadius: BorderRadius.circular(36),
      ),
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Wrap(
          spacing: 20,
          runSpacing: 14,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox.square(
                    dimension: 92,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: widget.picture,
                    ),
                  ),
                  const SizedBox(width: 20),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: displayStyle(36, color: tone.ink),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '${uiCount(context, songs.length, 'música', 'músicas')} · ${ui(context, 'editando')}',
                          key: const ValueKey('playlist.editing'),
                          style: TextStyle(color: tone.ink, fontSize: 14),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                OutlinedButton(
                  key: const ValueKey('playlist.edit.discard'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: tone.ink,
                    side: BorderSide(color: tone.ink, width: 1.5),
                    minimumSize: const Size(0, 48),
                    shape: const StadiumBorder(),
                  ),
                  onPressed: saving ? null : discard,
                  child: UiText(changed ? 'Descartar' : 'Fechar'),
                ),
                const SizedBox(width: 10),
                solidButton(
                  key: const ValueKey('playlist.edit.save'),
                  label: 'Salvar',
                  back: tone.ink,
                  ink: tone.paper,
                  onPressed: saving || !changed ? null : save,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget tools() {
    Widget tool(
      String id,
      IconData icon,
      String label,
      VoidCallback? act, [
      int badge = 0,
    ]) => OutlinedButton.icon(
      key: ValueKey('playlist.edit.$id'),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 46),
        shape: const StadiumBorder(),
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        side: BorderSide(
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: .22),
        ),
      ),
      onPressed: act,
      icon: MtIcon(icon, size: 18),
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          UiText(label),
          if (badge > 0) ...[
            const SizedBox(width: 8),
            TonePill('$badge', amberTone),
          ],
        ],
      ),
    );
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (PlaylistWorkshop.shared != null)
          tool('add', Icons.add, 'Adicionar músicas', add),
        MenuAnchor(
          menuChildren: [
            for (final (value, label) in const [
              (PlaylistOrder.artist, 'Artista e álbum'),
              (PlaylistOrder.title, 'Título'),
              (PlaylistOrder.year, 'Ano'),
              (PlaylistOrder.played, 'Mais ouvidas primeiro'),
              (PlaylistOrder.added, 'Adicionadas por último'),
              (PlaylistOrder.shuffle, 'Embaralhar'),
              (PlaylistOrder.apart, 'Embaralhar sem repetir artista seguido'),
            ]) ...[
              if (value == PlaylistOrder.shuffle) const Divider(height: 9),
              MenuItemButton(
                key: ValueKey('playlist.order.${value.name}'),
                onPressed: () => sort(value),
                trailingIcon: order == value
                    ? const MtIcon(Icons.check, size: 16)
                    : null,
                child: UiText(label),
              ),
            ],
          ],
          builder: (context, menu, _) => tool(
            'order',
            Icons.sort,
            'Ordenar',
            songs.length < 2
                ? null
                : () => menu.isOpen ? menu.close() : menu.open(),
          ),
        ),
        tool(
          'clean',
          Icons.content_copy,
          'Limpar repetidas',
          repeated.isEmpty ? null : clean,
          repeated.length,
        ),
        tool('join', Icons.call_merge, 'Juntar playlist', join),
        if (widget.onRedo != null)
          tool('redo', Icons.autorenew, 'Refazer', changed ? null : widget.onRedo),
      ],
    );
  }

  Widget back(int i, DraftSong song, DraftSong before) {
    void act() => edit([
      for (final s in songs) identical(s, song) ? before : s,
    ], order: order);
    final key = ValueKey('playlist.swap.back.$i');
    const icon = MtIcon(Icons.undo, size: 18);
    return MediaQuery.sizeOf(context).width < 900
        ? IconButton(
            key: key,
            tooltip: ui(context, 'Voltar à anterior'),
            onPressed: act,
            icon: icon,
          )
        : TextButton.icon(
            key: key,
            onPressed: act,
            icon: icon,
            label: const UiText('Voltar à anterior'),
          );
  }

  Widget line(int i) {
    final song = songs[i], track = song.track;
    final colors = Theme.of(context).colorScheme;
    final on = chosen.contains(song);
    return Material(
      key: ObjectKey(song),
      color: on ? colors.surfaceContainerHigh : Colors.transparent,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => pick(song),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            children: [
              Checkbox(value: on, onChanged: (_) => pick(song)),
              SizedBox(
                width: 44,
                child: Text(
                  '${i + 1}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(width: 8),
              dialogCover(track, 44),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      song.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      track == null
                          ? '${song.detail} · ${ui(context, 'Fora da biblioteca')}'
                          : song.detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (song.before case final before?) back(i, song, before),
              if (repeated.contains(song))
                TonePill(ui(context, 'Repetida'), amberTone),
              if (MediaQuery.sizeOf(context).width >= 620) ...[
                const SizedBox(width: 14),
                Text(clock(track?.duration ?? Duration.zero)),
              ],
              const SizedBox(width: 6),
              if (PlaylistWorkshop.shared != null)
                IconButton(
                  key: ValueKey('playlist.swap.open.$i'),
                  tooltip: uiFormat(
                    context,
                    'Trocar ${song.title}',
                    'Swap ${song.title}',
                  ),
                  onPressed: () => swap(song),
                  icon: const MtIcon(Icons.swap_horiz, size: 20),
                ),
              ReorderableDragStartListener(
                index: i,
                child: MouseRegion(
                  cursor: SystemMouseCursors.grab,
                  child: Tooltip(
                    message: ui(context, 'Arrastar para reordenar'),
                    child: const SizedBox.square(
                      dimension: 44,
                      child: Center(
                        child: MtIcon(Icons.drag_indicator, size: 20),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget bar() => SelectionBar(
    label: selectionLabel(context, chosen.length, 'song'),
    onClear: leave,
    actions: [
      (
        id: 'top',
        icon: Icons.arrow_upward,
        label: 'Para o topo',
        onPressed: () => edit([
          ...songs.where(chosen.contains),
          ...songs.where((s) => !chosen.contains(s)),
        ]),
      ),
      (
        id: 'bottom',
        icon: Icons.arrow_downward,
        label: 'Para o fim',
        onPressed: () => edit([
          ...songs.where((s) => !chosen.contains(s)),
          ...songs.where(chosen.contains),
        ]),
      ),
      (
        id: 'copy',
        icon: Icons.playlist_add,
        label: 'Copiar para',
        onPressed: () {
          final values = [
            for (final s in songs)
              if (chosen.contains(s)) ?s.track,
          ];
          if (values.isNotEmpty) {
            final covers = coversOf(context);
            unawaited(
              showDialog<void>(
                context: context,
                builder: (_) => covers(
                  PlaylistPicker(store: widget.store, tracks: values),
                ),
              ),
            );
          }
        },
      ),
      if (PlaylistWorkshop.shared != null)
        (
          id: 'versions',
          icon: Icons.swap_horiz,
          label: 'Trocar versão',
          onPressed: versions,
        ),
      (
        id: 'remove',
        icon: Icons.delete_outline,
        label: 'Remover',
        onPressed: () =>
            edit([for (final s in songs) if (!chosen.contains(s)) s]),
      ),
    ],
  );
}

/// The same songs of a playlist, and which of them go.
class _CleanDialog extends StatefulWidget {
  const _CleanDialog({required this.songs, required this.plays});
  final List<DraftSong> songs;
  final int Function(Track) plays;
  @override
  State<_CleanDialog> createState() => _CleanDialogState();
}

class _CleanDialogState extends State<_CleanDialog> {
  bool versions = true;
  late final found = repeatedSongs([
    for (final s in widget.songs) s.track,
  ], plays: widget.plays);

  @override
  Widget build(BuildContext context) {
    final files = found.where((r) => r.sameFile).toList();
    final others = found.where((r) => !r.sameFile).toList();
    final out = {
      for (final one in [...files, if (versions) ...others]) ...one.leave,
    };
    int count(List<Repeated> values) =>
        values.fold(0, (sum, r) => sum + r.leave.length);
    final lines = <Widget>[
      for (final (label, values) in [
        ('A mesma música', files),
        ('Outra versão da mesma música', others),
      ])
        if (values.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
            child: Row(
              children: [
                Expanded(
                  child: UiText(
                    label,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                Text(uiCount(context, count(values), 'repetida', 'repetidas')),
              ],
            ),
          ),
          for (final one in values)
            for (final place in [one.stays, ...one.leave])
              DialogLine(
                picture: dialogCover(widget.songs[place].track, 44),
                pictureSize: 44,
                title: widget.songs[place].title,
                detail: widget.songs[place].track!.mainArtist,
                end: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      one.sameFile
                          ? uiFormat(
                              context,
                              'Posição ${place + 1}',
                              'Position ${place + 1}',
                            )
                          : uiCount(
                              context,
                              widget.plays(widget.songs[place].track!),
                              'reprodução',
                              'reproduções',
                            ),
                      style: const TextStyle(fontSize: 13),
                    ),
                    const SizedBox(width: 10),
                    out.contains(place)
                        ? TonePill(ui(context, 'Sai'), coralTone)
                        : TonePill(ui(context, 'Fica'), limeTone),
                  ],
                ),
              ),
        ],
    ];
    return MtDialog(
      tone: amberTone,
      title: const UiText('Limpar repetidas'),
      content: SizedBox(
        width: 640,
        height: min(480, MediaQuery.sizeOf(context).height * .6),
        child: Column(
          children: [
            Expanded(
              child: ListView.builder(
                itemCount: lines.length,
                itemBuilder: (_, i) => lines[i],
              ),
            ),
            SettingSwitch(
              label: 'Incluir outras versões',
              description: 'Ao vivo, remaster e acústico.',
              value: versions,
              onChanged: (value) => setState(() => versions = value),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const UiText('Cancelar'),
        ),
        FilledButton(
          key: const ValueKey('playlist.clean.remove'),
          onPressed: out.isEmpty
              ? null
              : () => Navigator.pop(context, [
                  for (final place in out) widget.songs[place],
                ]),
          child: Text('${ui(context, 'Remover')} ${out.length}'),
        ),
      ],
    );
  }
}

enum _AddFrom { suggestions, songs, albums, artists, playlists }

/// Something that can be added: a song, or the songs of an album, of an
/// artist or of a playlist.
typedef _Offer = ({String key, String title, String detail, List<String> ids});

/// The search in the library, away from the interface.
List<_Offer> _search(CatalogIndex index, (_AddFrom, String) question) {
  final (from, text) = question;
  final words = searchKey(text).split(' ')..removeWhere((w) => w.isEmpty);
  bool matches(String value) {
    final key = searchKey(value);
    return words.every(key.contains);
  }

  const most = 80;
  final visible = index.tracks.where((t) => !t.libraryHidden);
  if (from == _AddFrom.songs) {
    return [
      for (final t
          in visible
              .where((t) => words.isEmpty || matches('${t.title} ${t.artist}'))
              .take(most))
        (key: t.id, title: t.title, detail: t.mainArtist, ids: [t.id]),
    ];
  }
  final groups = index
      .groups(
        from == _AddFrom.albums ? 'albums' : 'artists',
        words.isEmpty
            ? visible.toList()
            : [
                for (final t in visible)
                  if (matches(
                    from == _AddFrom.albums
                        ? '${t.album} ${t.albumArtistNames.join(' ')} ${t.mainArtist}'
                        : t.mainArtists.join(' '),
                  ))
                    t,
              ],
      )
      .where(
        (g) => from == _AddFrom.albums
            ? g.tracks.any((t) => t.album.isNotEmpty)
            : words.isEmpty || matches(g.name),
      )
      .take(most);
  return [
    for (final g in groups)
      (
        key: g.id,
        title: g.name,
        detail: from == _AddFrom.albums ? g.tracks.first.mainArtist : '',
        ids: [for (final t in g.tracks) t.id],
      ),
  ];
}

/// Songs to put in a playlist, several at once.
class AddSongsDialog extends StatefulWidget {
  const AddSongsDialog({
    super.key,
    required this.workshop,
    required this.name,
    required this.here,
    this.playlist,
  });
  final PlaylistWorkshop workshop;
  final String name;

  /// What is already in it.
  final List<Track> here;
  final int? playlist;
  @override
  State<AddSongsDialog> createState() => _AddSongsDialogState();
}

class _AddSongsDialogState extends State<AddSongsDialog> {
  final search = TextEditingController();
  late var from = widget.here.isEmpty ? _AddFrom.songs : _AddFrom.suggestions;
  late final have = {for (final t in widget.here) t.id};
  CatalogIndex? index;
  List<_Offer> offers = const [];
  final chosen = <String, _Offer>{};
  bool loading = true;
  int request = 0;
  Timer? soon;

  @override
  void initState() {
    super.initState();
    unawaited(find());
  }

  @override
  void dispose() {
    request++;
    soon?.cancel();
    search.dispose();
    super.dispose();
  }

  Future<void> find() async {
    final ticket = ++request;
    setState(() => loading = true);
    try {
      final all = index ??= await widget.workshop.index();
      final List<_Offer> found;
      switch (from) {
        case _AddFrom.suggestions:
          final names = <String, int>{};
          for (final t in widget.here) {
            final name = t.mainArtists.firstOrNull;
            if (name != null) names[name] = (names[name] ?? 0) + 1;
          }
          final top = names.keys.toList()
            ..sort((a, b) => names[b]!.compareTo(names[a]!));
          final made = await widget.workshop.make(
            PlaylistRecipe(
              from: MadeFrom.artist,
              values: top.take(4).toList(),
              radio: true,
              count: 40,
            ),
            over: all,
            without: have,
          );
          found = [
            for (final t in made.tracks)
              (key: t.id, title: t.title, detail: t.mainArtist, ids: [t.id]),
          ];
        case _AddFrom.playlists:
          final text = searchKey(search.text);
          final lists = await widget.workshop.store.playlists();
          found = [
            for (final list in lists)
              if (list['id'] != widget.playlist &&
                  searchKey(list['name'] as String).contains(text))
                (
                  key: 'playlist:${list['id']}',
                  title: list['name'] as String,
                  detail: '',
                  ids: await widget.workshop.store.playlistTrackIds(
                    list['id'] as int,
                  ),
                ),
          ];
        default:
          found = await widget.workshop.desk.ask(all, _search, (
            from,
            search.text,
          ));
      }
      if (!mounted || ticket != request) return;
      setState(() {
        offers = found;
        loading = false;
      });
    } catch (_) {
      if (mounted && ticket == request) {
        setState(() {
          offers = const [];
          loading = false;
        });
      }
    }
  }

  List<String> fresh(_Offer offer) => [
    for (final id in offer.ids)
      if (!have.contains(id)) id,
  ];

  /// In the order in which they were chosen, without repeating.
  Set<String> get ids => {
    for (final offer in chosen.values) ...fresh(offer),
  };

  @override
  Widget build(BuildContext context) {
    final free = [for (final o in offers) if (fresh(o).isNotEmpty) o];
    final all = free.isNotEmpty && free.every((o) => chosen.containsKey(o.key));
    final total = ids.length;
    return MtDialog(
      tone: limeTone,
      title: const UiText('Adicionar músicas'),
      detail: Text(widget.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      content: SizedBox(
        width: 780,
        height: min(580, MediaQuery.sizeOf(context).height * .66),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DialogSearch(
              controller: search,
              hint: 'Músicas, álbuns, artistas ou playlists',
              onChanged: (text) {
                if (from == _AddFrom.suggestions && text.trim().isNotEmpty) {
                  setState(() => from = _AddFrom.songs);
                }
                soon?.cancel();
                soon = Timer(const Duration(milliseconds: 220), find);
              },
            ),
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                PillChoice<_AddFrom>(
                  value: from,
                  items: {
                    if (widget.here.isNotEmpty)
                      _AddFrom.suggestions: 'Sugestões',
                    _AddFrom.songs: 'Músicas',
                    _AddFrom.albums: 'Álbuns',
                    _AddFrom.artists: 'Artistas',
                    _AddFrom.playlists: 'Playlists',
                  },
                  onChanged: (value) {
                    setState(() {
                      from = value;
                      offers = const [];
                    });
                    unawaited(find());
                  },
                ),
                if (free.isNotEmpty)
                  TextButton(
                    key: const ValueKey('playlist.add.all'),
                    onPressed: () => setState(() {
                      for (final o in free) {
                        all ? chosen.remove(o.key) : chosen[o.key] = o;
                      }
                    }),
                    child: UiText(all ? 'Limpar seleção' : 'Selecionar todas'),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 3,
              child: loading ? const LinearProgressIndicator() : null,
            ),
            Expanded(
              child: !loading && offers.isEmpty
                  ? const Center(child: UiText('Nada encontrado.'))
                  : ListView.builder(
                      itemCount: offers.length,
                      itemBuilder: (_, i) => line(offers[i]),
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const UiText('Cancelar'),
        ),
        FilledButton.icon(
          key: const ValueKey('playlist.add.confirm'),
          onPressed: total == 0
              ? null
              : () => Navigator.pop(context, [
                  for (final id in ids) ?index?.byId[id],
                ]),
          icon: const MtIcon(Icons.add, size: 18),
          label: Text('${ui(context, 'Adicionar')} $total'),
        ),
      ],
    );
  }

  Widget line(_Offer offer) {
    final left = fresh(offer).length;
    final song = index?.byId[offer.ids.firstOrNull];
    void toggle() => setState(
      () => chosen.containsKey(offer.key)
          ? chosen.remove(offer.key)
          : chosen[offer.key] = offer,
    );
    final single = from == _AddFrom.suggestions || from == _AddFrom.songs;
    return Row(
      key: ValueKey('playlist.offer.${offer.key}'),
      children: [
        if (left == 0)
          const SizedBox.square(
            dimension: 40,
            child: Center(child: MtIcon(Icons.check, size: 18)),
          )
        else
          Checkbox(
            value: chosen.containsKey(offer.key),
            onChanged: (_) => toggle(),
          ),
        Expanded(
          child: DialogLine(
            picture: dialogCover(song, 44),
            pictureSize: 44,
            round: from == _AddFrom.artists,
            title: offer.title,
            detail: offer.detail,
            onTap: left == 0 ? null : toggle,
            end: Text(
              left == 0
                  ? ui(context, 'Já está na playlist')
                  : single
                  ? clock(song?.duration ?? Duration.zero)
                  : uiCount(context, left, 'música', 'músicas'),
              style: const TextStyle(fontSize: 13),
            ),
          ),
        ),
      ],
    );
  }
}

/// Puts playlists together, in a new one or in one of them. The playlist to
/// open, or null when nothing changed.
Future<int?> showJoinPlaylists(
  BuildContext context, {
  required LibraryStore store,
  required List<Map<String, Object?>> lists,
  required Set<int> first,
  required Widget Function(int id) picture,
  Future<void> Function(Set<int> ids)? onDelete,
}) async {
  final result = await showDialog<_Joined>(
    context: context,
    builder: (_) => _JoinDialog(
      store: store,
      lists: lists,
      first: first,
      picture: picture,
      canDelete: onDelete != null,
    ),
  );
  if (result == null || !context.mounted) return null;
  int? id = result.into;
  if (id == null) {
    id = await savePlaylist(context, store, result.name, [
      for (final place in result.places) ?place.id,
    ]);
    if (id == null) return null;
  } else {
    final now = await store.playlistTrackIds(id);
    if (!context.mounted) return null;
    if (!await confirmReplacement(
          context,
          result.name,
          PlaylistDifference(now, [
            for (final place in result.places) ?place.id,
          ]),
        ) ||
        !context.mounted) {
      return null;
    }
    final undo = await store.replaceSongs({id: result.places});
    if (context.mounted) offerReplaced(context, 1, undo);
  }
  if (result.delete.isNotEmpty) {
    await onDelete?.call({...result.delete}..remove(id));
  }
  return id;
}

typedef _Joined = ({
  int? into,
  String name,
  List<PlaylistPlace> places,
  Set<int> delete,
});

class _JoinDialog extends StatefulWidget {
  const _JoinDialog({
    required this.store,
    required this.lists,
    required this.first,
    required this.picture,
    required this.canDelete,
  });
  final LibraryStore store;
  final List<Map<String, Object?>> lists;
  final Set<int> first;
  final Widget Function(int id) picture;
  final bool canDelete;
  @override
  State<_JoinDialog> createState() => _JoinDialogState();
}

class _JoinDialogState extends State<_JoinDialog> {
  late final ids = [
    for (final list in widget.lists)
      if (widget.first.contains(list['id'])) list['id'] as int,
  ];
  final rows = <int, List<Map<String, Object?>>>{};
  final name = TextEditingController();
  bool alternate = false, once = true, delete = false;
  int? into;

  String nameOf(int id) =>
      widget.lists.firstWhere((l) => l['id'] == id)['name'] as String;

  @override
  void initState() {
    super.initState();
    unawaited(read());
  }

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> read() async {
    for (final id in List.of(ids)) {
      rows[id] ??= await widget.store.playlistOccurrences(id);
    }
    if (mounted) setState(() {});
  }

  List<Map<String, Object?>> joined({required bool once}) => joinLists(
    [for (final id in ids) rows[id] ?? const []],
    alternate: alternate,
    // What is not in the library is never taken for another one.
    once: once ? (row) => row['track_id'] : null,
  );

  Future<void> another() async {
    final id = await showDialog<int>(
      context: context,
      builder: (context) => MtChoices(
        tone: tealTone,
        title: const UiText('Outra playlist'),
        children: [
          SizedBox(
            width: 460,
            height: 420,
            child: ListView(
              children: [
                for (final list in widget.lists)
                  if (!ids.contains(list['id']))
                    ListTile(
                      title: Text(
                        list['name'] as String,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => Navigator.pop(context, list['id'] as int),
                    ),
              ],
            ),
          ),
        ],
      ),
    );
    if (id == null || !mounted) return;
    setState(() => ids.add(id));
    await read();
  }

  @override
  Widget build(BuildContext context) {
    final all = joined(once: false), result = once ? joined(once: true) : all;
    final repeated = all.length - joined(once: true).length;
    final ready =
        ids.length > 1 &&
        ids.every(rows.containsKey) &&
        result.isNotEmpty &&
        (into != null || name.text.trim().isNotEmpty);
    final left = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Padding(
          padding: EdgeInsets.only(left: 6, bottom: 8),
          child: UiText('Playlists', style: TextStyle(fontWeight: FontWeight.w600)),
        ),
        ReorderableListView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          onReorderItem: (from, to) =>
              setState(() => ids.insert(to, ids.removeAt(from))),
          children: [
            for (final (i, id) in ids.indexed)
              Row(
                key: ValueKey('join.$id'),
                children: [
                  ReorderableDragStartListener(
                    index: i,
                    child: const MouseRegion(
                      cursor: SystemMouseCursors.grab,
                      child: SizedBox.square(
                        dimension: 36,
                        child: Center(
                          child: MtIcon(Icons.drag_indicator, size: 18),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: DialogLine(
                      picture: widget.picture(id),
                      pictureSize: 46,
                      title: nameOf(id),
                      detail: uiCount(
                        context,
                        rows[id]?.length ?? 0,
                        'música',
                        'músicas',
                      ),
                      end: IconButton(
                        tooltip: ui(context, 'Tirar'),
                        onPressed: () => setState(() {
                          ids.remove(id);
                          if (into == id) into = null;
                        }),
                        icon: const MtIcon(Icons.close, size: 18),
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            key: const ValueKey('join.another'),
            onPressed: another,
            icon: const MtIcon(Icons.add, size: 18),
            label: const UiText('Outra playlist'),
          ),
        ),
      ],
    );
    final right = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        FieldLabel(
          'Ordem',
          child: PillChoice<bool>(
            value: alternate,
            items: const {false: 'Uma depois da outra', true: 'Alternadas'},
            onChanged: (value) => setState(() => alternate = value),
          ),
        ),
        const SizedBox(height: 18),
        FieldLabel(
          'Salvar em',
          child: PillChoice<int>(
            value: into ?? 0,
            items: {
              0: 'Playlist nova',
              for (final id in ids) id: nameOf(id),
            },
            onChanged: (value) =>
                setState(() => into = value == 0 ? null : value),
          ),
        ),
        if (into == null) ...[
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('join.name'),
            controller: name,
            maxLength: 120,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: ui(context, 'Nome da playlist'),
              counterText: '',
            ),
          ),
        ],
        const SizedBox(height: 10),
        SettingSwitch(
          label: 'Tirar repetidas',
          value: once,
          onChanged: (value) => setState(() => once = value),
        ),
        Text(
          uiCount(context, repeated, 'música', 'músicas'),
          style: TextStyle(
            fontSize: 13,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        if (widget.canDelete)
          SettingSwitch(
            label: 'Excluir as originais',
            value: delete,
            onChanged: (value) => setState(() => delete = value),
          ),
      ],
    );
    return MtDialog(
      tone: tealTone,
      title: const UiText('Juntar playlists'),
      detail: Text(
        uiCount(context, result.length, 'música no total', 'músicas no total'),
        key: const ValueKey('join.total'),
      ),
      content: SizedBox(
        width: 900,
        height: min(520, MediaQuery.sizeOf(context).height * .62),
        child: LayoutBuilder(
          builder: (context, box) => box.maxWidth < 680
              ? ListView(children: [left, const SizedBox(height: 24), right])
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: SingleChildScrollView(child: left)),
                    const SizedBox(width: 20),
                    VerticalDivider(
                      width: 1,
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                    const SizedBox(width: 20),
                    Expanded(child: SingleChildScrollView(child: right)),
                  ],
                ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const UiText('Cancelar'),
        ),
        FilledButton.icon(
          key: const ValueKey('join.confirm'),
          onPressed: !ready
              ? null
              : () => Navigator.pop<_Joined>(context, (
                  into: into,
                  name: into == null ? name.text.trim() : nameOf(into!),
                  places: [
                    for (final row in result)
                      (
                        id: row['track_id'] as String?,
                        row: row['track_id'] == null ? row : null,
                      ),
                  ],
                  delete: delete ? ids.toSet() : const {},
                )),
          icon: const MtIcon(Icons.call_merge, size: 18),
          label: const UiText('Juntar'),
        ),
      ],
    );
  }
}

import 'vivid_dialog.dart';
import 'selection_tools.dart';
import 'cover_stack.dart';
import 'alphabet_scrollbar.dart';
import 'rounded_select.dart';
import 'auto_playlists.dart';
import 'design_icon.dart';
import 'media_details_table.dart';
import 'compact_media_card.dart';
import 'media_card_size.dart';
import 'page_scrollbar.dart';
import 'media_indicators.dart';
import 'item_action_region.dart';
import 'view_style_selector.dart';
import 'design_tokens.dart';
import 'dialog_fields.dart';
import 'ui_language.dart';
import 'undo.dart';
import 'artwork_placeholder.dart';
import 'bounded_artwork.dart';
import '../library/m3u8.dart';
import '../library/catalog.dart';
import 'playlist_batch_summary.dart';
import 'playlist_pending_items.dart';
import '../library/playlist_batch_import.dart';
import '../library/playlist_folder.dart';
import 'playlist_folder_panel.dart';
import 'playlists_delete_dialog.dart';
import 'now_playing_artwork.dart';
import 'vivid.dart';
import 'vivid_rows.dart';

import 'package:flutter/foundation.dart';

import 'dart:convert';
import 'dart:math' as math;

import 'package:file_selector/file_selector.dart';
import 'package:path/path.dart' as path;
import 'package:flutter/material.dart';

import '../domain/track.dart';
import '../application/playlist_workshop.dart';
import '../library/playlist_maker.dart';
import '../sources/source_health.dart';
import '../persistence/library_store.dart';
import '../persistence/playlist_songs.dart';
import 'mix_artist_picker.dart';
import 'playlist_editor.dart';
import 'playlist_automatic.dart';
import 'playlist_cover_dialog.dart';
import 'playlist_covers.dart';
import 'playlist_generate.dart';
import 'playlist_recover.dart';
import '../settings/app_settings.dart';
import '../library/artwork.dart';
import 'smart_playlists_dialog.dart';
import 'page_wait.dart';

class PlaylistsPage extends StatefulWidget {
  const PlaylistsPage({
    super.key,
    required this.store,
    required this.tracks,
    this.offlineIds,
    required this.onPlay,
    this.onPlayNamed,
    this.onOffline,
    this.onShuffle,
    this.onQueue,
    this.trackActions,
    this.initialPlaylist,
    this.query = '',
    this.settings,
    this.onChanged,
    this.onAction,
    this.folder,
    this.closed = 0,
    this.onOpened,
    this.onListen,
  });

  /// Plays one song while choosing it, or pauses it.
  final Future<bool> Function(Track track)? onListen;

  /// Changes when the page has to show every playlist again.
  final int closed;

  /// Tells which playlist is open.
  final ValueChanged<int?>? onOpened;

  /// In the offline mode, the songs that can be shown.
  final Set<String>? offlineIds;

  /// Play, queue and favorites for several songs at once.
  final Future<void> Function(String action, List<Track> tracks)? onAction;

  /// Keeps the playlists equal to the files of a folder.
  final PlaylistFolder? folder;
  final Future<void> Function(List<Track>, int, String)? onPlayNamed;
  final Widget Function(Track)? trackActions;
  final int? initialPlaylist;
  final String query;
  final AppSettings? settings;
  final VoidCallback? onChanged;
  final LibraryStore store;
  final List<Track> tracks;
  final void Function(List<Track>, int) onPlay;
  final void Function(String, List<Track>)? onOffline;
  final void Function(List<Track>)? onShuffle, onQueue;
  @override
  State<PlaylistsPage> createState() => _PlaylistsPageState();
}

class _PlaylistsPageState extends State<PlaylistsPage> {
  List<Map<String, Object?>> playlists = [], entries = [];
  int? selected;
  bool busy = false;
  List<Track> playlistQueue = [];
  String? error;
  final alphabetScroll = ScrollController();
  ScrollController? get rootScroll =>
      selected == null && sort == 'name' ? alphabetScroll : null;
  String view = 'compact', sort = 'name';
  bool descending = false, controlsExpanded = false;
  int coverRevision = 0;
  final covers = PlaylistCovers.shared;
  int loadGeneration = 0;
  bool loading = true;

  /// Known data is on screen while the database is checked.
  bool quiet = false;
  String? importProgress, importingName;
  String importingPhase = 'Reading file';
  int importingFound = 0, importingPending = 0;
  List<Map<String, Object?>> occurrences = [];

  /// Plays of each song, for how much of a playlist was heard.
  Map<String, Map<String, Object?>> stats = const {};

  /// File of each playlist kept in the folder.
  Map<int, String> files = const {};
  PlaylistFolderReport? seen;

  /// Shows what came from the folder while the page is open.
  void folderChanged() {
    final report = widget.folder?.last;
    if (!mounted || identical(report, seen)) return;
    seen = report;
    if (report == null || !report.empty) {
      coverRevision++;
      refresh();
    }
  }

  /// The app drew a cover by itself.
  void coverDrawn() {
    if (!mounted) return;
    coverRevision++;
    refresh();
  }

  Future<void> openFolder() async {
    await showPlaylistFolder(
      context,
      widget.folder!,
      widget.settings!.preferences,
    );
    if (mounted) await refresh();
  }

  @override
  void initState() {
    super.initState();
    seen = widget.folder?.last;
    widget.folder?.addListener(folderChanged);
    covers?.changes.addListener(coverDrawn);
    selected = widget.initialPlaylist;
    view =
        widget.settings?.visualChoice('playlists_view', 'compact') ?? 'compact';
    sort = widget.settings?.visualChoice('playlists_sort', 'name') ?? 'name';
    descending =
        widget.settings?.visualBool('playlists_descending', fallback: false) ??
        false;
    refresh();
  }

  @override
  void didUpdateWidget(covariant PlaylistsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.offlineIds, widget.offlineIds)) refresh();
    if (oldWidget.closed != widget.closed && selected != null) {
      selected = null;
    } else if (oldWidget.initialPlaylist != widget.initialPlaylist) {
      selected = widget.initialPlaylist;
      refresh();
    }
  }

  /// The playlists with something to play now, and how much. Empty ones, just
  /// created, stay too.
  Future<List<Map<String, Object?>>> _playable(
    List<Map<String, Object?>> lists,
    Set<String> here,
    int? open,
  ) async {
    final counts = <Object?, int>{};
    for (final row in await widget.store.database.rawQuery(
      'SELECT playlist_id,track_id FROM playlist_entries WHERE track_id IS NOT NULL',
    )) {
      if (!here.contains(row['track_id'])) continue;
      counts.update(row['playlist_id'], (n) => n + 1, ifAbsent: () => 1);
    }
    return [
      for (final list in lists)
        if (counts.containsKey(list['id']) ||
            list['track_count'] == 0 ||
            list['id'] == open)
          {...list, 'track_count': counts[list['id']] ?? 0},
    ];
  }

  Future<void> refresh() async {
    if (!mounted) return;
    final generation = ++loadGeneration;
    final playlistId = selected;
    final reads = widget.store.remembered;
    final known = reads
        .peek<(List<Map<String, Object?>>, List<Map<String, Object?>>, List<Track>)>(
          'playlist:$playlistId',
        );
    setState(() {
      loading = true;
      error = null;
      // What was shown last time, until the check below finishes.
      if (playlists.isEmpty) {
        playlists =
            (widget.offlineIds == null
                ? reads.peek<List<Map<String, Object?>>>('playlists')
                : null) ??
            playlists;
      }
      if (known != null) {
        entries = known.$1;
        occurrences = known.$2;
        playlistQueue = known.$3;
      }
      quiet = playlistId == null ? playlists.isNotEmpty : known != null;
    });
    try {
      final lists = await reads.read('playlists', widget.store.playlists);
      final here = widget.offlineIds;
      final shown = here == null
          ? lists
          : await _playable(lists, here, playlistId);
      final linked = widget.folder?.folder() == null
          ? const <int, String>{}
          : await widget.folder!.linked();
      final exists = lists.any((p) => p['id'] == playlistId);
      final rows = playlistId == null || !exists
          ? <Map<String, Object?>>[]
          : await widget.store.playlistEntries(playlistId);
      final allEntries = playlistId == null || !exists
          ? <Map<String, Object?>>[]
          : await widget.store.playlistOccurrences(playlistId);
      final decoded = rows.length > 1000
          ? await compute(decodeCatalogRows, rows)
          : decodeCatalogRows(rows);
      final heard = playlistId == null
          ? stats
          : await widget.store.listeningStats();
      if (playlistId != null && exists) {
        reads.put('playlist:$playlistId', (rows, allEntries, decoded));
      }
      if (mounted && generation == loadGeneration) {
        setState(() {
          if (playlistId != null && !exists) selected = null;
          playlists = shown;
          files = linked;
          entries = rows;
          stats = heard;
          occurrences = allEntries;
          playlistQueue = decoded;
        });
      }
    } catch (_) {
      if (mounted && generation == loadGeneration) {
        setState(() => error = 'Não foi possível carregar playlists.');
      }
    } finally {
      if (mounted && generation == loadGeneration) {
        setState(() => loading = false);
      }
    }
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
      widget.onChanged?.call();
      await refresh();
    } on FormatException catch (failure) {
      if (mounted) setState(() => error = failure.message);
    } catch (_) {
      if (mounted) {
        setState(() => error = 'Não foi possível salvar a alteração.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<String?> name(String title, [String initial = '']) =>
      showDialog<String>(
        context: context,
        builder: (_) => _PlaylistNameDialog(title: title, initial: initial),
      );

  Future<void> openSmartPlaylists() => showDialog<void>(
    context: context,
    builder: (_) => coversOf(context)(SmartPlaylistsDialog(
      store: widget.store,
      settings: widget.settings!,
      tracks: offered,
      onShuffle: widget.onShuffle,
      onPlay: (name, tracks) {
        final named = widget.onPlayNamed;
        if (named != null) {
          named(tracks, 0, name);
        } else {
          widget.onPlay(tracks, 0);
        }
      },
      onSaved: () {
        widget.onChanged?.call();
        refresh();
      },
    )),
  );

  Future<void> create() async {
    final workshop = PlaylistWorkshop.shared;
    if (workshop == null) return createEmpty();
    final start = await askPlaylistStart(
      context,
      canJoin: playlists.length > 1,
    );
    if (!mounted) return;
    switch (start) {
      case PlaylistStart.empty:
        await createEmpty();
      case PlaylistStart.made:
        await generate(workshop);
      case PlaylistStart.automatic:
        if (widget.settings != null) await automatic();
      case PlaylistStart.file:
        await importPlaylist();
      case PlaylistStart.join:
        await joinSeveral(const {});
      case null:
        break;
    }
  }

  Future<void> joinSeveral(Set<int> ids) async {
    final covers = coversOf(context);
    final id = await showJoinPlaylists(
      context,
      store: widget.store,
      lists: sortedPlaylists,
      first: ids,
      picture: (id) => covers(
        artwork(playlists.firstWhere((p) => p['id'] == id), plain: true),
      ),
      onDelete: deleteSeveral,
    );
    if (id == null || !mounted) return;
    setState(() {
      picked = {};
      selected = id;
    });
    widget.onChanged?.call();
    await refresh();
  }

  /// The open playlist is being edited.
  bool editing = false;

  Future<void> createEmpty() async {
    if (!mounted) return;
    if (PlaylistCovers.shared case final covers?) {
      final id = await showNewPlaylist(
        context,
        covers: covers,
        store: widget.store,
      );
      if (id == null || !mounted) return;
      selected = id;
      widget.onChanged?.call();
      await refresh();
      return;
    }
    final value = await name('Criar playlist');
    if (value != null && mounted) {
      await run(() async {
        selected = await widget.store.createPlaylist(value);
      });
    }
  }

  Future<void> generate(PlaylistWorkshop workshop) async {
    final id = await showGeneratePlaylist(
      context,
      workshop: workshop,
      onPlay: widget.onPlayNamed == null
          ? null
          : (tracks, name) => widget.onPlayNamed!(tracks, 0, name),
    );
    if (id == null || !mounted) return;
    selected = id;
    widget.onChanged?.call();
    await refresh();
  }

  /// How each playlist was made; the ones of before say it in their names.
  Future<List<RedoItem>> remade(Iterable<int> ids) async {
    final workshop = PlaylistWorkshop.shared;
    if (workshop == null) return const [];
    final recipes = await widget.store.playlistRecipes();
    CatalogIndex? index;
    final result = <RedoItem>[];
    for (final id in ids) {
      final list = playlists.where((p) => p['id'] == id).firstOrNull;
      if (list == null) continue;
      final name = list['name'] as String;
      var recipe = recipes[id];
      if (recipe == null) {
        index ??= await workshop.index();
        recipe = recipeFromName(
          name,
          index,
          count: list['track_count'] as int? ?? 50,
        );
      }
      if (recipe != null) result.add((id: id, name: name, recipe: recipe));
    }
    return result;
  }

  /// Makes the open playlist again. When nothing says how it was made, the
  /// person tells it.
  Future<void> redo() async {
    final id = selected, workshop = PlaylistWorkshop.shared;
    if (id == null || workshop == null) return;
    final name = opened['name'] as String? ?? '';
    var recipe = (await remade([id])).firstOrNull?.recipe;
    if (!mounted) return;
    if (recipe == null) {
      final names = <String, String>{};
      for (final track in playlistQueue) {
        for (final artist in track.mainArtists) {
          names.putIfAbsent(artistNameKey(artist), () => artist);
        }
      }
      final artist = await pickMixArtist(context, names.values.toList());
      if (artist == null || !mounted) return;
      recipe = PlaylistRecipe(
        from: MadeFrom.artist,
        values: [artist],
        radio: names.length > 1,
        count: playlistQueue.length.clamp(PlaylistRecipe.smallest, 500),
      );
    }
    if (await showRedoPlaylist(
          context,
          workshop: workshop,
          id: id,
          name: name,
          recipe: recipe,
        ) &&
        mounted) {
      widget.onChanged?.call();
      await refresh();
    }
  }

  Future<void> recover() async {
    try {
      final changed = await PlaylistWorkshop.shared?.recover?.call(
        context,
        name: opened['name'] as String?,
      );
      if (changed != true || !mounted) return;
      widget.onChanged?.call();
      await refresh();
    } catch (_) {
      if (mounted) recoverFailed(context);
    }
  }

  Future<void> makeCover() async {
    final id = selected, covers = PlaylistCovers.shared;
    if (id == null || covers == null) return;
    try {
      final changed = await showPlaylistCover(
        context,
        covers: covers,
        id: id,
        name: opened['name'] as String? ?? '',
      );
      if (!changed || !mounted) return;
      coverRevision++;
      await refresh();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        Notice.error(
          content: const UiText('Não foi possível trocar a capa.'),
        ),
      );
    }
  }

  Future<void> automatic() async {
    final chosen = await showAutomaticPlaylist(
      context,
      settings: widget.settings!,
      store: widget.store,
      tracks: offered,
    );
    if (!mounted) return;
    switch (chosen) {
      case AutomaticRules():
        await openSmartPlaylists();
      case AutomaticSaved(:final id):
        if (id != null) selected = id;
        widget.onChanged?.call();
        await refresh();
      case null:
        break;
    }
  }

  Future<void> redoSeveral(Set<int> ids) async {
    final workshop = PlaylistWorkshop.shared;
    if (workshop == null) return;
    final items = await remade(ids);
    if (!mounted) return;
    final covers = coversOf(context);
    if (items.isEmpty) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        Notice(
          content: const UiText(
            'Nenhuma das selecionadas é um mix ou uma rádio.',
          ),
        ),
      );
      return;
    }
    if (await showRedoSeveral(
          context,
          workshop: workshop,
          items: items,
          picture: (id) => covers(
            artwork(playlists.firstWhere((p) => p['id'] == id), plain: true),
          ),
        ) &&
        mounted) {
      setState(() => picked = {});
      widget.onChanged?.call();
      await refresh();
    }
  }

  Future<void> append() async {
    final id = selected, workshop = PlaylistWorkshop.shared;
    if (id == null || workshop == null) return;
    final covers = coversOf(context);
    final more = await showDialog<List<Track>>(
      context: context,
      builder: (_) => covers(
        AddSongsDialog(
          workshop: workshop,
          name: opened['name'] as String? ?? '',
          here: playlistQueue,
          playlist: id,
        ),
      ),
    );
    if (more != null && more.isNotEmpty && mounted) {
      await run(
        () => widget.store.appendTracksToPlaylist(id, [
          for (final track in more) track.id,
        ]),
      );
    }
  }

  Future<void> importPlaylist() => run(_importPlaylist);
  Future<void> _importPlaylist() async {
    final files = await openFiles(
      acceptedTypeGroups: [
        const XTypeGroup(label: 'M3U8, M3U', extensions: ['m3u8', 'm3u']),
      ],
    );
    if (files.isEmpty || !mounted) return;
    final catalog = await widget.store.loadTracks(
      includeCovers: false,
      includeHidden: true,
    );
    final results = await importPlaylistBatch(
      widget.store,
      files
          .map(
            (f) => PlaylistImportFile(
              f.path,
              () => compute(readPlaylistText, f.path),
            ),
          )
          .toList(),
      catalog,
      onProgress: (done, total, current) {
        if (mounted) {
          setState(() {
            importProgress = '$done / $total';
            importingName = current.name;
            importingPhase = current.phase;
            importingFound = current.found;
            importingPending = current.pending;
          });
        }
      },
    );
    if (!mounted) return;
    selected = results.where((r) => r.id != null).lastOrNull?.id ?? selected;
    setState(() {
      importProgress = null;
      importingName = null;
    });
    await showPlaylistBatchSummary(context, results);
  }

  Future<void> exportPlaylist() async {
    final id = selected;
    if (id == null) return;
    final title =
        playlists.firstWhere((row) => row['id'] == id)['name'] as String;
    final location = await getSaveLocation(
      suggestedName:
          '${path.basename(title.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_'))}.m3u8',
      acceptedTypeGroups: [
        const XTypeGroup(label: 'Playlist M3U8', extensions: ['m3u8']),
      ],
    );
    if (location == null || !mounted) return;
    await run(() async {
      final catalog = await widget.store.loadTracks(
        includeCovers: false,
        includeHidden: true,
      );
      final data = exportPlaylistOccurrences(
        title,
        await widget.store.playlistOccurrences(id),
        {for (final t in catalog) t.id: t},
        location.path,
      );
      await XFile.fromData(
        utf8.encode(data),
        mimeType: 'audio/x-mpegurl',
      ).saveTo(location.path);
    });
  }

  Future<void> rename() async {
    final id = selected;
    if (id == null) return;
    final current =
        playlists.firstWhere((row) => row['id'] == id)['name'] as String;
    final value = await name('Renomear playlist', current);
    if (value != null && mounted) {
      await run(() => widget.store.renamePlaylist(id, value));
    }
  }

  Future<void> delete() async {
    final id = selected;
    if (id == null) return;
    final inFolder = files.containsKey(id);
    var both = inFolder;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => MtDialog(
        title: const UiText('Excluir playlist?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const UiText(
              'As músicas e os arquivos originais serão preservados.',
            ),
            if (inFolder)
              StatefulBuilder(
                builder: (context, update) => CheckboxListTile(
                  key: const ValueKey('playlist.delete.file'),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: both,
                  onChanged: (value) => update(() => both = value ?? false),
                  title: const UiText(
                    'Apagar também o arquivo e a capa da pasta de playlists',
                  ),
                  subtitle: const UiText(
                    'Em uma pasta sincronizada, saem também dos outros aparelhos.',
                  ),
                ),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const UiText('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const UiText('Excluir'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await run(() async {
        final gone = [if (both) ?await widget.folder?.removeFile(id)];
        final copy = await widget.store.copyPlaylists([id]);
        final marked =
            widget.settings?.collectionFavorites.contains('playlist:$id') ==
            true;
        await widget.store.deletePlaylist(id);
        if (marked) await widget.settings!.favoriteCollection('playlist:$id');
        selected = null;
        offerPlaylists(copy, marked ? {id} : const {}, gone);
      });
    }
  }

  void offerPlaylists(
    PlaylistCopy copy,
    Set<int> marked, [
    List<RemovedPlaylistFiles> gone = const [],
  ]) {
    if (!mounted) return;
    final folder = widget.folder;
    final left = gone.any((one) => one.pictureLeft)
        ? ' ${ui(context, 'A capa ficou na pasta: não foi possível apagar.')}'
        : '';
    final settings = widget.settings, store = widget.store;
    final changed = widget.onChanged;
    final n = copy.playlists.length;
    Undo.offer(
      ScaffoldMessenger.maybeOf(context),
      n == 1
          ? '${uiFormat(context, 'Playlist excluída.', 'Playlist deleted.')}$left'
          : '${uiFormat(context, '$n playlists excluídas.', '$n playlists deleted.')}$left',
      () async {
        await store.restorePlaylists(copy);
        if (gone.isNotEmpty) await folder?.putBack(gone);
        for (final id in marked) {
          if (settings?.collectionFavorites.contains('playlist:$id') == false) {
            await settings!.favoriteCollection('playlist:$id');
          }
        }
        changed?.call();
        if (mounted) await refresh();
      },
    );
  }

  /// Playlists selected with Ctrl+A or Ctrl+click.
  Set<int> picked = {};

  void pick(int id) => setState(() {
    if (!picked.remove(id)) picked.add(id);
  });

  /// Opens a playlist or, with Ctrl held, selects it.
  void tapPlaylist(int id) {
    if (busy) return;
    if (picked.isNotEmpty || selectionClick) {
      pick(id);
    } else {
      openPlaylist(id);
    }
  }

  Widget pickable(
    int id,
    Widget child, {
    double radius = 16,
    double outset = 0,
  }) => SelectableItem(
    active: picked.isNotEmpty,
    selected: picked.contains(id),
    onToggle: () => pick(id),
    radius: radius,
    outset: outset,
    child: child,
  );

  bool selectEverything() {
    // An opened playlist selects its own songs.
    if (selected != null || busy || playlists.isEmpty) return false;
    setState(
      () => picked = {for (final list in sortedPlaylists) list['id'] as int},
    );
    return true;
  }

  bool leaveSelection() {
    if (picked.isEmpty || selected != null) return false;
    setState(picked.clear);
    return true;
  }

  Widget? selectionBar() {
    if (selected != null || picked.isEmpty) return null;
    final chosen = [
      for (final list in sortedPlaylists)
        if (picked.contains(list['id'])) list['id'] as int,
    ];
    if (chosen.isEmpty) return null;
    Future<List<Track>> tracks() async => [
      for (final id in chosen)
        for (final row in await widget.store.playlistEntries(id))
          widget.store.trackFromRow(row),
    ];
    Future<void> favorite(bool value) async {
      await widget.settings?.setCollectionFavorites({
        for (final id in chosen) 'playlist:$id': const [],
      }, value);
      if (mounted) setState(() {});
    }

    return SelectionBar(
      label: selectionLabel(context, chosen.length, 'playlist'),
      onClear: leaveSelection,
      actions: [
        (
          id: 'play',
          icon: Icons.play_arrow,
          label: 'Reproduzir',
          onPressed: () async {
            final values = await tracks();
            if (values.isNotEmpty) widget.onPlay(values, 0);
          },
        ),
        if (widget.onQueue != null)
          (
            id: 'queue',
            icon: Icons.queue_music,
            label: 'Adicionar à fila',
            onPressed: () async {
              final values = await tracks();
              if (values.isNotEmpty) widget.onQueue!(values);
            },
          ),
        if (widget.settings != null) ...[
          (
            id: 'favorite',
            icon: Icons.favorite,
            label: 'Favoritar',
            onPressed: () => favorite(true),
          ),
          (
            id: 'unfavorite',
            icon: Icons.favorite_border,
            label: 'Remover favorito',
            onPressed: () => favorite(false),
          ),
        ],
        if (PlaylistWorkshop.shared != null)
          (
            id: 'join',
            icon: Icons.call_merge,
            label: 'Juntar',
            onPressed: () => joinSeveral({...chosen}),
          ),
        if (PlaylistWorkshop.shared != null)
          (
            id: 'redo',
            icon: Icons.autorenew,
            label: 'Refazer',
            onPressed: () => redoSeveral({...chosen}),
          ),
        (
          id: 'delete',
          icon: Icons.delete_outline,
          label: 'Excluir',
          onPressed: () => deleteSeveral({...chosen}),
        ),
      ],
    );
  }

  Future<void> deleteSeveral([Set<int> initial = const {}]) async {
    final choice = await choosePlaylistsToDelete(
      context,
      initial: initial,
      playlists: playlists,
      inFolder: files.keys.toSet(),
    );
    if (choice == null || !mounted) return;
    picked.removeAll(choice.ids);
    await run(() async {
      final gone = [
        if (choice.files)
          for (final id in choice.ids) ?await widget.folder?.removeFile(id),
      ];
      final copy = await widget.store.copyPlaylists(choice.ids);
      final marked = {
        for (final id in choice.ids)
          if (widget.settings?.collectionFavorites.contains('playlist:$id') ==
              true)
            id,
      };
      await widget.store.deletePlaylists(choice.ids);
      for (final id in marked) {
        await widget.settings!.favoriteCollection('playlist:$id');
      }
      offerPlaylists(copy, marked, gone);
    });
  }

  List<Track> get queue => switch (widget.offlineIds) {
    null => playlistQueue,
    final here => [
      for (final track in playlistQueue)
        if (here.contains(track.id)) track,
    ],
  };
  List<Map<String, Object?>> get shownRows => switch (widget.offlineIds) {
    null => occurrences,
    final here => [
      for (final row in occurrences)
        if (here.contains(row['track_id'])) row,
    ],
  };

  /// The library, or what of it is shown.
  List<Track> get offered => switch (widget.offlineIds) {
    null => widget.tracks,
    final here => [
      for (final track in widget.tracks)
        if (here.contains(track.id)) track,
    ],
  };

  Future<void> chooseCover() => run(() async {
    final id = selected;
    if (id == null) return;
    final file = await openFile(
      acceptedTypeGroups: [
        const XTypeGroup(
          label: 'PNG / JPEG',
          extensions: ['png', 'jpg', 'jpeg'],
        ),
      ],
    );
    if (file == null) return;
    if (await file.length() > maxArtworkBytes) {
      throw const FormatException('Use uma imagem PNG ou JPEG de até 4 MB.');
    }
    final bytes = await file.readAsBytes();
    if (validatedArtwork(bytes) == null) {
      throw const FormatException('Use uma imagem PNG ou JPEG de até 4 MB.');
    }
    final cover = await playlistCoverFrom(bytes);
    if (cover == null) {
      throw const FormatException('Não foi possível ler a imagem.');
    }
    await widget.store.setPlaylistCover(id, cover);
    coverRevision++;
  });

  Widget favoriteButton(int id) => IconButton(
    key: ValueKey('playlist.favorite.$id'),
    tooltip: ui(
      context,
      widget.settings?.collectionFavorites.contains('playlist:$id') == true
          ? 'Remove playlist favorite'
          : 'Favorite playlist',
    ),
    isSelected:
        widget.settings?.collectionFavorites.contains('playlist:$id') == true,
    icon: const MtIcon(Icons.favorite_border),
    selectedIcon: const MtIcon(Icons.favorite),
    onPressed: widget.settings == null || busy
        ? null
        : () async {
            await widget.settings!.favoriteCollection('playlist:$id');
            if (mounted) setState(() {});
          },
  );
  /// [plain] leaves the heart out, over cards that are all favorites.
  Widget artwork(
    Map<String, Object?> playlist, {
    Track? fallback,
    bool plain = false,
  }) =>
      PlaylistArtwork(
        key: ValueKey(
          'playlist.artwork.${plain ? 'card.' : ''}${playlist['id']}',
        ),
        store: widget.store,
        id: playlist['id'] as int,
        favorite: !plain &&
            (widget.settings?.collectionFavorites.contains(
                  'playlist:${playlist['id']}',
                ) ??
                false),
        hasCover: playlist['has_cover'] == 1,
        revision: Object.hash(coverRevision, identityHashCode(playlists)),
        empty: playlist['track_count'] == 0,
        fallback: fallback,
      );

  List<Map<String, Object?>> get sortedPlaylists {
    final values = playlists
        .where(
          (p) =>
              searchKey(p['name'] as String).contains(searchKey(widget.query)),
        )
        .toList();
    values.sort((a, b) {
      final comparison = switch (sort) {
        'count' => (a['track_count'] as int).compareTo(b['track_count'] as int),
        'added' => (a['id'] as int).compareTo(b['id'] as int),
        _ => searchKey(
          a['name'] as String,
        ).compareTo(searchKey(b['name'] as String)),
      };
      final stable = comparison == 0
          ? (a['id'] as int).compareTo(b['id'] as int)
          : comparison;
      return descending ? -stable : stable;
    });
    return values;
  }

  void openPlaylist(int id) {
    editing = false;
    setState(() {
      picked.clear();
      selected = id;
      entries = [];
      playlistQueue = [];
    });
    refresh();
  }

  Widget playlistControls() => Padding(
    padding: EdgeInsets.zero,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        SizedBox(
          width: 170,
          child: RoundedSelect(
            child: DropdownButton<String>(
              borderRadius: BorderRadius.circular(16),
              key: const ValueKey('playlists.sort'),
              isExpanded: true,
              value: {'name', 'count', 'added'}.contains(sort) ? sort : 'name',
              items: const [
                DropdownMenuItem(value: 'name', child: UiText('Nome')),
                DropdownMenuItem(
                  value: 'count',
                  child: UiText('Quantidade de faixas'),
                ),
                DropdownMenuItem(value: 'added', child: UiText('Data de adição')),
              ],
              onChanged: (value) {
                if (value == null) return;
                setState(() => sort = value);
                widget.settings?.updateVisual('playlists_sort', value);
              },
            ),
          ),
        ),
        IconButton(
          tooltip: ui(
            context,
            descending ? 'Ordem decrescente' : 'Ordem crescente',
          ),
          icon: MtIcon(descending ? Icons.arrow_downward : Icons.arrow_upward),
          onPressed: () {
            setState(() => descending = !descending);
            widget.settings?.updateVisual('playlists_descending', descending);
          },
        ),
        ViewStyleButton(
          key: const ValueKey('playlists.view'),
          value: view,
          families: {
            'list': const {
              'compact': 'Lista compacta',
              'detailed': 'Lista detalhada',
            },
            if (selected == null) ...{
              'grid': const {'grid': 'Grade'},
              'cards': const {'compact_card': 'Compact cards'},
            },
          },
          onChanged: (value) {
            setState(() => view = value);
            widget.settings?.updateVisual('playlists_view', value);
          },
        ),
      ],
    ),
  );

  Future<void> playItem(
    Map<String, Object?> item, {
    bool shuffle = false,
  }) async {
    final rows = await widget.store.playlistEntries(item['id'] as int);
    final tracks = rows.map(widget.store.trackFromRow).toList();
    if (tracks.isEmpty) return;
    if (shuffle) tracks.shuffle();
    if (widget.onPlayNamed != null) {
      widget.onPlayNamed!(tracks, 0, item['name'] as String);
    } else {
      widget.onPlay(tracks, 0);
    }
  }

  Widget playlistActions(Map<String, Object?> item) => PopupMenuButton<String>(
    tooltip: ui(context, 'Ações da playlist'),
    onSelected: (value) async {
      final id = item['id'] as int;
      if (value == 'open') {
        openPlaylist(id);
        return;
      }
      if (value == 'favorite') {
        await widget.settings?.favoriteCollection('playlist:$id');
        if (mounted) setState(() {});
        return;
      }
      await playItem(item, shuffle: value == 'shuffle');
    },
    itemBuilder: (_) => [
      const PopupMenuItem(value: 'open', child: UiText('Open playlist')),
      const PopupMenuItem(value: 'play', child: UiText('Reproduzir')),
      const PopupMenuItem(value: 'shuffle', child: UiText('Aleatório')),
      PopupMenuItem(
        value: 'favorite',
        child: UiText(
          widget.settings?.collectionFavorites.contains(
                    'playlist:${item['id']}',
                  ) ==
                  true
              ? 'Remover favorito'
              : 'Favoritar',
        ),
      ),
    ],
  );

  Widget content() {
    final child = playlistContent();
    if (selected != null || sort != 'name' || playlists.isEmpty) return child;
    final names = sortedPlaylists.map((p) => p['name'] as String).toList();
    return AlphabetScrollbar(
      controller: alphabetScroll,
      positions: alphabetPositions(names),
      itemCount: names.length,
      child: child,
    );
  }

  /// Kept across view changes, so the shelf is not computed again.
  final shelfKey = GlobalKey();

  /// Automatic playlists scroll with the playlists under them.
  Widget? shelf() {
    if (selected != null || widget.settings == null || widget.query.isNotEmpty) {
      return null;
    }
    final favorites = [
      for (final item in sortedPlaylists)
        if (widget.settings!.collectionFavorites.contains(
          'playlist:${item['id']}',
        ))
          item,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AutoPlaylistShelf(
          key: shelfKey,
          store: widget.store,
          settings: widget.settings!,
          tracks: offered,
          onPlay: (name, tracks) {
            final named = widget.onPlayNamed;
            if (named != null) {
              named(tracks, 0, name);
            } else {
              widget.onPlay(tracks, 0);
            }
          },
        ),
        if (favorites.isNotEmpty)
          LayoutBuilder(
            builder: (context, box) => CardCarousel(
              width: box.maxWidth,
              least: 250,
              most: 420,
              height: 240 * letterGrowth(context),
              heading: (arrows) => SectionTitle(
                uiFormat(context, 'Favoritas', 'Favorites'),
                trailing: arrows,
              ),
              cards: [
                for (final (i, item) in favorites.indexed)
                  PlaylistCard(
                    key: ValueKey('playlists.favorite.${item['id']}'),
                    tone: toneAt(context, i + 1),
                    name: item['name'] as String,
                    detail: countOf(item),
                    picture: artwork(item, plain: true),
                    onTap: () => tapPlaylist(item['id'] as int),
                    onPlay: () => playItem(item),
                  ),
              ],
            ),
          ),
        SectionTitle(
          uiFormat(context, 'Todas as playlists', 'All playlists'),
        ),
      ],
    );
  }

  String countOf(Map<String, Object?> item) =>
      uiCount(context, item['track_count'], 'faixa', 'faixas');

  Widget playlistContent() {
    if (loading && (selected != null ? entries.isEmpty : playlists.isEmpty)) {
      return const PageWait.rows();
    }
    if (selected == null) {
      if (playlists.isEmpty) {
        return ListView(
          padding: dockPadding(context, const EdgeInsets.only(bottom: 24)),
          children: [
            ...scrolledHeading(),
            ?shelf(),
            EmptyState(
              icon: Icons.playlist_play,
              text: 'Crie sua primeira playlist.',
              action: 'Criar playlist',
              onAction: create,
            ),
          ],
        );
      }
      final values = sortedPlaylists;
      if (values.isEmpty) {
        return const EmptyState(
          icon: Icons.search,
          text: 'Nenhuma playlist corresponde à busca.',
        );
      }
      if (view == 'grid' || view == 'compact_card') {
        return LayoutBuilder(
          builder: (context, space) {
            final compact = view == 'compact_card';
            final preferredWidth = compact
                ? MediaCardSizeScope.horizontalWidth(context)
                : MediaCardSizeScope.cardWidth(context);
            final columns = ((space.maxWidth + 20) / (preferredWidth + 20))
                .floor()
                .clamp(1, 12);
            final width = (space.maxWidth - (columns - 1) * 20) / columns;
            return CustomScrollView(
 controller: rootScroll,
 slivers: [
 for (final part in scrolledHeading()) SliverToBoxAdapter(child: part),
 if (shelf() case final header?) SliverToBoxAdapter(child: header),
 SliverGrid.builder(
              
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                mainAxisExtent: compact
                    ? MediaCardSizeScope.horizontalHeight(context)
                    : width + 56 * MediaQuery.textScalerOf(context).scale(1),
                crossAxisSpacing: 20,
                mainAxisSpacing: compact ? 12 : 26,
              ),
              itemCount: values.length,
              itemBuilder: (context, index) {
                final item = values[index];
                final id = item['id'] as int;
                if (compact) {
                  return pickable(
                    id,
                    CompactMediaCard(
                      artwork: artwork(item),
                      title: item['name'] as String,
                      subtitle: uiCount(
                        context,
                        item['track_count'],
                        'música',
                        'músicas',
                      ),
                      actions: playlistActions(item),
                      onTap: () => tapPlaylist(id),
                    ),
                  );
                }
                return pickable(id, outset: 5, radius: 28, ItemActionRegion(
                  child: InkWell(
                    // Cards react to hover on the artwork (CoverStack), not with a box.
                    hoverColor: Colors.transparent,
                    highlightColor: Colors.transparent,
                    splashFactory: NoSplash.splashFactory,
                    onTap: busy ? null : () => tapPlaylist(id),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AspectRatio(
                          aspectRatio: 1,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(24),
                            child: CoverStack(
                              cover: artwork(item),
                              actions: [
                                (
                                  Alignment.topLeft,
                                  IconButton(
                                    tooltip: ui(context, 'Reproduzir'),
                                    onPressed: () => playItem(item),
                                    icon: const MtIcon(Icons.play_arrow),
                                  ),
                                ),
                                (
                                  Alignment.bottomRight,
                                  playlistActions(item),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          item['name'] as String,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          uiCount(context, item['track_count'], 'música', 'músicas'),
                          style: TextStyle(
                            fontSize: 13,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                        ),
                        if ((item['pending_count'] as int? ?? 0) > 0)
                          playlistPendingBadge(
                            context,
                            item['pending_count'] as int,
                          ),
                      ],
                    ),
                  ),
                ));
              },
            ),
 SliverToBoxAdapter(child: SizedBox(height: DockInset.of(context) + 24)),
 ],
 );
          },
        );
      }
      if (view == 'detailed') {
        return PaperPanel(
          radius: 32,
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
          child: MediaDetailsTable(
          controller: rootScroll,
          columnKey: 'playlists',
          headers: [
            ui(context, 'Título'),
            ui(context, 'Músicas'),
            ui(context, 'Pendências'),
            '',
          ],
          widths: const [340, 140, 140, 128],
          itemCount: values.length,
          rowBuilder: (i) {
            final item = values[i];
            return [
              InkWell(
                onTap: busy ? null : () => tapPlaylist(item['id'] as int),
                child: Row(
                  children: [
                    if (picked.isNotEmpty)
                      Checkbox(
                        value: picked.contains(item['id']),
                        onChanged: (_) => pick(item['id'] as int),
                      ),
                    SizedBox.square(dimension: 36, child: artwork(item)),
                    const SizedBox(width: 8),
                    Expanded(child: Text(item['name'] as String)),
                  ],
                ),
              ),
              Text('${item['track_count']}'),
              Text('${item['pending_count'] ?? 0}'),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  favoriteButton(item['id'] as int),
                  playlistActions(item),
                ],
              ),
            ];
          },
        ),
        );
      }
      return CustomScrollView(
 controller: rootScroll,
 slivers: [
 for (final part in scrolledHeading()) SliverToBoxAdapter(child: part),
 if (shelf() case final header?) SliverToBoxAdapter(child: header),
 PanelSliver(
   sliver: SliverList.builder(
        itemCount: values.length,
        itemBuilder: (context, index) {
          final item = values[index];
          final id = item['id'] as int;
          return pickable(
            id,
            radius: 18,
            ItemActionRegion(
              child: Material(
                type: MaterialType.transparency,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: index == values.length - 1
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
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                    leading: SizedBox.square(
                      dimension: 48,
                      child: artwork(item),
                    ),
                    title: Text(
                      item['name'] as String,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(countOf(item)),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if ((item['pending_count'] as int? ?? 0) > 0)
                          playlistPendingBadge(
                            context,
                            item['pending_count'] as int,
                          ),
                        favoriteButton(id),
                        playlistActions(item),
                      ],
                    ),
                    onTap: busy ? null : () => tapPlaylist(id),
                  ),
                ),
              ),
            ),
          );
        },
      ),
 ),
 SliverToBoxAdapter(child: SizedBox(height: DockInset.of(context) + 24)),
 ],
 );
    }
    if (editing && !loading) {
      return PlaylistEditor(
        key: ValueKey('playlist.editor.$selected'),
        store: widget.store,
        id: selected!,
        name: opened['name'] as String? ?? '',
        rows: occurrences,
        tracks: playlistQueue,
        stats: stats,
        picture: artwork(opened, fallback: queue.firstOrNull),
        onListen: widget.onListen,
        onRedo: PlaylistWorkshop.shared == null
            ? null
            : () {
                setState(() => editing = false);
                redo();
              },
        onDone: (changed) {
          setState(() => editing = false);
          if (changed) {
            widget.onChanged?.call();
            refresh();
          }
        },
      );
    }
    return PlaylistPendingItems(
      store: widget.store,
      id: selected!,
      rows: shownRows,
      every: occurrences,
      queue: queue,
      busy: busy,
      onChanged: run,
      onPlay: playPlaylist,
      trackActions: widget.trackActions,
      onAction: widget.onAction,
      header: playlistHeader(),
      stats: stats,
      favorite: MediaIndicatorScope.of(context)?.favorites.contains,
      onAppend: append,
    );
  }

  void playPlaylist(List<Track> values, int index) {
    if (values.isEmpty) return;
    final name =
        playlists.where((p) => p['id'] == selected).firstOrNull?['name']
            as String?;
    if (name != null && widget.onPlayNamed != null) {
      widget.onPlayNamed!(values, index, name);
    } else {
      widget.onPlay(values, index);
    }
  }

  Map<String, Object?> get opened =>
      playlists.where((p) => p['id'] == selected).firstOrNull ??
      {'id': selected, 'has_cover': 0};

  void playShuffled() {
    if (widget.onPlayNamed != null || widget.onShuffle == null) {
      final mixed = List<Track>.of(queue)..shuffle();
      widget.onPlayNamed != null
          ? playPlaylist(mixed, 0)
          : widget.onPlay(mixed, 0);
    } else {
      widget.onShuffle!(queue);
    }
  }

  /// The cover in front of two others of its songs.
  Widget playlistArt(BuildContext context, Size room) {
    final front = math.min(room.height * .74, room.width * .58);
    final others = coverSamples(queue, 4).skip(1).take(2).toList();
    final left = (room.width - front * 1.5) / 2;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        for (final (i, track) in others.indexed.toList().reversed)
          Positioned(
            left: left + front * (i == 0 ? .5 : .74),
            top: (room.height - front * .82) / 2 + i * 8,
            child: Transform.rotate(
              angle: (i == 0 ? 5 : 11) * math.pi / 180,
              child: ToneCover(track, front * .82),
            ),
          ),
        Positioned(
          left: left,
          top: (room.height - front) / 2,
          width: front,
          height: front,
          child: Transform.rotate(
            angle: -4 * math.pi / 180,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(front * .1),
              child: Tooltip(
                message: ui(context, 'Escolher capa da playlist'),
                child: InkWell(
                  onTap: busy ? null : chooseCover,
                  child: artwork(opened, fallback: queue.firstOrNull),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget playlistHeader() {
    final name = opened['name'] as String? ?? 'Playlist';
    final time = queue.fold(Duration.zero, (sum, t) => sum + t.duration);
    final artists = {for (final t in queue) ...t.mainArtists}.length;
    final minutes = time.inMinutes;
    final heard = queue
        .where((t) => (stats[t.id]?['play_count'] as int? ?? 0) > 0)
        .length;
    final pending = widget.offlineIds == null
        ? occurrences.length - queue.length
        : 0;
    final health = SourceHealth.shared;
    final ready = health == null || health.outages.isEmpty
        ? queue
        : queue.where((t) => !health.unavailable(t)).toList();
    final away = queue.length - ready.length;
    final tone = toneFor(context, name);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Tooltip(
            message: ui(context, 'Todas as playlists'),
            child: TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.onSurface,
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              onPressed: busy ? null : () => setState(() => selected = null),
              icon: const MtIcon(Icons.arrow_back, size: 18),
              label: const UiText('Todas as playlists'),
            ),
          ),
        ),
        const SizedBox(height: 8),
        PageHero(
          tone: tone,
          kind: 'Playlist',
          title: name,
          titleSize: 80,
          art: playlistArt,
          about: [
            Text(
              [
                uiCount(context, queue.length, 'faixa', 'faixas'),
                if (minutes > 0) '${thousands(context, minutes)} min',
                if (artists > 0)
                  uiCount(context, artists, 'artista', 'artistas'),
              ].join(' · '),
            ),
            if (files[selected] case final file?)
              Tooltip(
                message: path.basename(file),
                child: Text(
                  uiFormat(
                    context,
                    'Salva na pasta de playlists',
                    'Saved in the playlist folder',
                  ),
                  key: const ValueKey('playlist.file'),
                ),
              ),
            if (away > 0)
              Text(
                uiFormat(
                  context,
                  '${ready.length} ${ready.length == 1 ? 'disponível' : 'disponíveis'} agora',
                  '${ready.length} available now',
                ),
                key: const ValueKey('playlist.available'),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            if (pending > 0)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: TonePill(
                  '$pending ${ui(context, 'items not found')}',
                  Tone(tone.ink, tone.paper, tone.ghost),
                ),
              ),
          ],
          aside: stats.isEmpty || queue.isEmpty
              ? null
              : HeardCard(heard: heard, total: queue.length),
          actions: [
            FilledButton.icon(
              onPressed: busy || queue.isEmpty
                  ? null
                  : () => playPlaylist(queue, 0),
              icon: const MtIcon(Icons.play_arrow, size: 20),
              label: const UiText('Reproduzir'),
            ),
            IconButton(
              tooltip: ui(context, 'Aleatório'),
              onPressed: busy || queue.isEmpty ? null : playShuffled,
              icon: const MtIcon(Icons.shuffle, size: 20),
            ),
            if (widget.onQueue != null)
              IconButton(
                tooltip: ui(context, 'Adicionar à fila'),
                onPressed: busy || queue.isEmpty
                    ? null
                    : () => widget.onQueue!(queue),
                icon: const MtIcon(Icons.queue_music, size: 20),
              ),
            if (away > 0 && away < queue.length)
              OutlinedButton(
                key: const ValueKey('playlist.play.available'),
                onPressed: busy ? null : () => playPlaylist(ready, 0),
                child: const UiText('Reproduzir as disponíveis'),
              ),
            if (selected != null) favoriteButton(selected!),
            IconButton(
              key: const ValueKey('playlist.edit'),
              tooltip: ui(context, 'Editar playlist'),
              onPressed: busy ? null : () => setState(() => editing = true),
              icon: const MtIcon(Icons.edit, size: 20),
            ),
      PopupMenuButton<String>(
        key: const ValueKey('playlist.actions'),
        tooltip: ui(context, 'Ações da playlist'),
        enabled: !busy,
        onSelected: (value) {
          switch (value) {
            case 'append':
              append();
            case 'edit':
              setState(() => editing = true);
            case 'recover':
              recover();
            case 'redo':
              redo();
            case 'offline':
              widget.onOffline?.call('playlist:$selected', queue);
            case 'rename':
              rename();
            case 'export':
              exportPlaylist();
            case 'delete':
              delete();
            case 'folder':
              run(() => widget.folder!.send(selected!));
            case 'cover':
              chooseCover();
            case 'make_cover':
              makeCover();
            case 'remove_cover':
              run(() async {
                await widget.store.setPlaylistCover(
                  selected!,
                  null,
                );
                coverRevision++;
              });
          }
        },
        itemBuilder: (_) => [
          const PopupMenuItem(
            value: 'cover',
            child: UiText('Escolher capa da playlist'),
          ),
          if (PlaylistCovers.shared != null)
            const PopupMenuItem(
              value: 'make_cover',
              child: UiText('Gerar capa'),
            ),
          if (playlists
                  .where((p) => p['id'] == selected)
                  .firstOrNull?['has_cover'] ==
              1)
            const PopupMenuItem(
              value: 'remove_cover',
              child: UiText('Remover capa personalizada'),
            ),
          const PopupMenuItem(
            value: 'append',
            child: UiText('Adicionar músicas'),
          ),
          const PopupMenuItem(
            value: 'edit',
            child: UiText('Editar playlist'),
          ),
          if (PlaylistWorkshop.shared != null && queue.isNotEmpty)
            const PopupMenuItem(
              value: 'redo',
              child: UiText('Refazer playlist'),
            ),
          if (widget.onOffline != null)
            PopupMenuItem(
              value: 'offline',
              enabled: queue.isNotEmpty,
              child: const UiText('Disponibilizar offline'),
            ),
          const PopupMenuItem(
            value: 'rename',
            child: UiText('Renomear'),
          ),
          if (widget.folder?.folder() != null &&
              !files.containsKey(selected))
            const PopupMenuItem(
              value: 'folder',
              child: UiText('Salvar na pasta de playlists'),
            ),
          if (PlaylistWorkshop.shared?.recover != null)
            const PopupMenuItem(
              value: 'recover',
              child: UiText('Recuperar do backup'),
            ),
          const PopupMenuItem(
            value: 'export',
            child: UiText('Exportar playlist'),
          ),
          const PopupMenuItem(
            value: 'delete',
            child: UiText('Excluir playlist'),
          ),
        ],
      ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    widget.onOpened?.call(selected);
    return SelectionKeys(
      onSelectAll: selectEverything,
      onClear: leaveSelection,
      child: SelectionPage(bar: selectionBar(), child: page(context)),
    );
  }

  /// The list carries the heading with it, except the table, that moves by
  /// itself, and the pages with nothing to scroll.
  bool get headingInside =>
      selected == null &&
      !(loading && playlists.isEmpty) &&
      (playlists.isEmpty || view != 'detailed' && sortedPlaylists.isNotEmpty);

  List<Widget> scrolledHeading() => [
    if (headingInside) ...[heading(), const SizedBox(height: 24)],
  ];

  Widget heading() => PageHeading(
            'Playlists',
            key: const ValueKey('playlists.heading'),
            narrow: controlsExpanded ? 1040 : 860,
            about: loading && playlists.isEmpty
                ? ''
                : [
                    '${thousands(context, playlists.length)} playlist${playlists.length == 1 ? '' : 's'}',
                    if (playlists.isNotEmpty)
                      '${thousands(context, playlists.fold(0, (sum, p) => sum + (p['track_count'] as int? ?? 0)))} ${ui(context, 'faixas')}',
                    if (files.isNotEmpty)
                      uiFormat(
                        context,
                        '${files.length} na pasta sincronizada',
                        '${files.length} in the synced folder',
                      ),
                  ].join(' · '),
            controls: Wrap(
                alignment: WrapAlignment.end,
spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  PlayPill(
                    label: 'Criar playlist',
                    icon: Icons.add,
                    onPressed: busy ? null : create,
                  ),
                  // Open, the order and the view need its room.
                  if (controlsExpanded)
                    RoundButton(
                      tooltip: 'Importar playlist',
                      icon: Icons.file_open,
                      onPressed: busy ? null : importPlaylist,
                    )
                  else
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 48),
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      shape: const StadiumBorder(),
                      foregroundColor: Theme.of(context).colorScheme.onSurface,
                      side: BorderSide(
                        color: Theme.of(
                          context,
                        ).colorScheme.onSurface.withValues(alpha: .22),
                      ),
                    ),
                    onPressed: busy ? null : importPlaylist,
                    icon: const MtIcon(Icons.file_open, size: 18),
                    label: const UiText('Importar playlist'),
                  ),
                  if (widget.folder != null && widget.settings != null)
                    AnimatedBuilder(
                      animation: widget.folder!,
                      builder: (context, _) => RoundButton(
                        key: const ValueKey('playlists.folder'),
                        tooltip: 'Pasta de playlists',
                        icon: Icons.folder_open,
                        badge:
                            widget.folder!.error != null ||
                            widget.folder!.last?.failed.isNotEmpty == true,
                        onPressed: openFolder,
                      ),
                    ),
                  if (widget.settings != null)
                    RoundButton(
                      key: const ValueKey('playlists.smart'),
                      tooltip: 'Playlists inteligentes',
                      icon: Icons.auto_awesome,
                      onPressed: busy ? null : openSmartPlaylists,
                    ),
                  if (playlists.length > 1)
                    RoundButton(
                      key: const ValueKey('playlists.delete_several'),
                      tooltip: 'Excluir várias playlists',
                      icon: Icons.checklist,
                      onPressed: busy ? null : () => deleteSeveral({...picked}),
                    ),
                  if (controlsExpanded) playlistControls(),
                  RoundButton(
                    key: const ValueKey('playlists.controls.toggle'),
                    tooltip: 'Visualização e ordenação',
                    icon: controlsExpanded ? Icons.chevron_right : Icons.tune,
                    selected: controlsExpanded,
                    onPressed: () =>
                        setState(() => controlsExpanded = !controlsExpanded),
                  ),
                ],
            ),
          );

  Widget page(BuildContext context) => PageScrollbar(child: Padding(
    padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (error != null)
          UiText(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (busy || loading && !quiet) const PageBusy(),
        if (importProgress != null)
          Text(
            '$importProgress - $importingName - ${ui(context, importingPhase)} - $importingFound ${ui(context, 'found')} / $importingPending ${ui(context, 'items not found')}',
          ),
        if (error != null)
          TextButton(
            onPressed: refresh,
            child: const UiText('Tentar novamente'),
          ),
        if (selected == null)
          if (!headingInside) ...[heading(), const SizedBox(height: 24)],
        Expanded(child: content()),
      ],
    ),
  ));
  @override
  void dispose() {
    widget.folder?.removeListener(folderChanged);
    covers?.changes.removeListener(coverDrawn);
    alphabetScroll.dispose();
    super.dispose();
  }
}

class PlaylistArtwork extends StatefulWidget {
  const PlaylistArtwork({
    super.key,
    required this.store,
    required this.id,
    required this.hasCover,
    required this.revision,
    this.empty = false,
    this.favorite = false,
    this.fallback,
  });
  final LibraryStore store;
  final int id, revision;
  final bool hasCover;
  final bool empty;
  final bool favorite;
  final Track? fallback;
  @override
  State<PlaylistArtwork> createState() => PlaylistArtworkState();
}

class PlaylistArtworkState extends State<PlaylistArtwork> {
  late Future<Uint8List?> cover;
  late Future<List<Track>> collage;
  void load() {
    cover = widget.hasCover
        ? widget.store.playlistPicture(widget.id)
        : Future.value();
    collage = widget.hasCover || widget.empty
        ? Future.value(<Track>[])
        : widget.store.playlistCollages.read(
            '${widget.id}',
            () => widget.store.playlistArtworkTracks(widget.id),
          );
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(covariant PlaylistArtwork oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id != widget.id ||
        oldWidget.hasCover != widget.hasCover ||
        oldWidget.empty != widget.empty ||
        oldWidget.revision != widget.revision ||
        oldWidget.store != widget.store) {
      load();
    }
  }

  Widget fallback() => FutureBuilder<List<Track>>(
    future: collage,
    initialData: widget.store.playlistCollages.peek<List<Track>>(
      '${widget.id}',
    ),
    builder: (context, snapshot) {
      final tracks = snapshot.data ?? <Track>[];
      return Column(
        key: const ValueKey('playlist.collage'),
        children: [
          for (var row = 0; row < 2; row++)
            Expanded(
              child: Row(
                children: [
                  for (var col = 0; col < 2; col++)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.all(1.5),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: TrackCover(
                            rounded: false,
                            key: ValueKey('playlist.tile.${row * 2 + col}'),
                            indicators: false,
                            track: row * 2 + col < tracks.length
                                ? tracks[row * 2 + col]
                                : null,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      );
    },
  );
  @override
  Widget build(BuildContext context) => MediaBadges(
    favorite: widget.favorite,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: FutureBuilder<Uint8List?>(
        future: cover,
        // What it was the last time, until it is read again.
        initialData: widget.hasCover
            ? widget.store.playlistPictures.peek(widget.id)
            : null,
        builder: (context, snapshot) => snapshot.data == null
            // The collage must not appear before a chosen cover.
            ? widget.hasCover &&
                      snapshot.connectionState != ConnectionState.done
                  ? PendingArtwork(fallback: fallback())
                  : fallback()
            : BoundedArtwork(
                snapshot.data!,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => fallback(),
              ),
      ),
    ),
  );
}

class _PlaylistNameDialog extends StatefulWidget {
  const _PlaylistNameDialog({required this.title, required this.initial});
  final String title, initial;
  @override
  State<_PlaylistNameDialog> createState() => _PlaylistNameDialogState();
}

class _PlaylistNameDialogState extends State<_PlaylistNameDialog> {
  late final TextEditingController input;
  @override
  void initState() {
    super.initState();
    input = TextEditingController(text: widget.initial);
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MtDialog(
    title: Text(widget.title),
    content: TextField(
      controller: input,
      autofocus: true,
      maxLength: 120,
      decoration: InputDecoration(labelText: ui(context, 'Nome da playlist')),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const UiText('Cancelar'),
      ),
      FilledButton(
        onPressed: () {
          if (input.text.trim().isNotEmpty) {
            Navigator.pop(context, input.text.trim());
          }
        },
        child: const UiText('Salvar'),
      ),
    ],
  );
}

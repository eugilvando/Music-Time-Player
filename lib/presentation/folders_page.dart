import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../domain/track.dart';
import '../library/folder_tree.dart';
import '../library/library_desk.dart';
import 'design_icon.dart';
import 'design_tokens.dart';
import 'home_skeleton.dart';
import 'item_action_region.dart';
import 'page_scrollbar.dart';
import 'ui_language.dart';
import 'vivid.dart';
import 'vivid_rows.dart';

/// What the page of folders keeps while the person is in other pages: the
/// tree, and the folder that is open.
class FolderMemory extends ChangeNotifier {
  List<FolderSource>? sources;
  List<Track>? tracks;

  /// Only the folders that are hidden from the library.
  bool onlyHidden = false;

  /// The source, then the key of each folder; empty at the sources.
  List<String> path = const [];

  void open(List<String> next) {
    path = next;
    notifyListeners();
  }

  /// One folder up; false at the sources.
  bool up() {
    if (path.isEmpty) return false;
    open(path.sublist(0, path.length - 1));
    return true;
  }
}

/// Library → Folders: the sources, and inside each one the folders as they
/// are in it.
class FoldersPage extends StatefulWidget {
  const FoldersPage({
    super.key,
    required this.memory,
    required this.tracks,
    required this.roots,
    required this.onPlay,
    required this.onAction,
    required this.onCreatePlaylist,
    required this.trackActions,
    required this.onHide,
    this.names = const {},
    this.current,
  });
  final FolderMemory memory;
  final List<Track> tracks;

  /// The folders of this computer that are sources.
  final Future<List<String>> Function() roots;
  final void Function(List<Track> tracks, int index) onPlay;
  final Future<void> Function(String action, List<Track> tracks) onAction;
  final void Function(String name, List<Track> tracks) onCreatePlaylist;
  final Widget Function(Track track) trackActions;

  /// Hides a folder from the library, or shows it again.
  final Future<void> Function(
    FolderSource source,
    FolderNode folder,
    List<Track> songs,
    bool hide,
  )
  onHide;

  /// How the person called a source, and what it is, by its account.
  final Map<String, (String, String)> names;

  /// The song in the player.
  final String? current;

  @override
  State<FoldersPage> createState() => _FoldersPageState();
}

class _FoldersPageState extends State<FoldersPage> {
  FolderMemory get memory => widget.memory;
  final search = TextEditingController();
  final searchFocus = FocusNode();
  final scroll = ScrollController();
  bool searching = false, failed = false;
  int ticket = 0;

  @override
  void initState() {
    super.initState();
    memory.addListener(moved);
    if (!identical(memory.tracks, widget.tracks)) unawaited(load());
  }

  @override
  void didUpdateWidget(FoldersPage old) {
    super.didUpdateWidget(old);
    if (!identical(old.tracks, widget.tracks)) unawaited(load());
  }

  @override
  void dispose() {
    memory.removeListener(moved);
    search.dispose();
    searchFocus.dispose();
    scroll.dispose();
    super.dispose();
  }

  void moved() {
    if (!mounted) return;
    setState(() {
      searching = false;
      search.clear();
    });
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  Future<void> load() async {
    final mine = ++ticket, tracks = widget.tracks;
    try {
      final roots = await widget.roots();
      final sources = await LibraryDesk.shared.askTracks(
        tracks,
        foldersOf,
        roots,
      );
      if (!mounted || mine != ticket) return;
      setState(() {
        failed = false;
        memory
          ..sources = sources
          ..tracks = tracks;
      });
    } catch (_) {
      if (mounted && mine == ticket) setState(() => failed = true);
    }
  }

  /// What a folder plays: a hidden one, opened on purpose, plays its own.
  List<Track> songsOf(FolderNode node) => [
    for (final i in node.isHidden ? node.allHidden : node.all)
      memory.tracks![i],
  ];

  Future<void> hide(FolderSource source, FolderNode node, bool on) =>
      widget.onHide(source, node, [
        for (final i in on ? node.all : node.allHidden) memory.tracks![i],
      ], on);

  /// The menu of a folder, also with the right button.
  Widget menu(FolderSource source, FolderNode node, String name, {Widget? child}) {
    PopupMenuItem<String> item(String value, String label) =>
        PopupMenuItem(value: value, child: UiText(label));
    return PopupMenuButton<String>(
      key: ValueKey('folders.menu.${node.key}'),
      tooltip: ui(context, 'Ações da pasta'),
      icon: child == null
          ? MtIcon(
              Icons.more_horiz,
              color: Theme.of(context).colorScheme.onSurface,
            )
          : null,
      onSelected: (action) => switch (action) {
        'hide' || 'show' => hide(source, node, action == 'hide'),
        'create' => widget.onCreatePlaylist(name, songsOf(node)),
        'search' => setState(() => searching = true),
        _ => widget.onAction(action, songsOf(node)),
      },
      itemBuilder: (_) => [
        if (child == null) ...[
          item('ranked_play', 'Tocar'),
          item('shuffle', 'Embaralhar'),
        ],
        item('next', 'Tocar a seguir'),
        item('queue', 'Adicionar à fila'),
        const PopupMenuDivider(),
        if (child == null) item('create', 'Criar playlist'),
        item('playlist', 'Adicionar à playlist'),
        item('favorite', 'Favoritar faixas'),
        item('offline', 'Disponibilizar offline'),
        const PopupMenuDivider(),
        if (node.total > 0) item('hide', 'Ocultar da biblioteca'),
        if (node.hidden > 0) item('show', 'Mostrar na biblioteca'),
        if (child != null) item('search', 'Buscar uma pasta'),
      ],
      child: child,
    );
  }

  Widget hiddenTag() => DecoratedBox(
    decoration: BoxDecoration(
      color: amberTone.paper,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Text(
        uiFormat(context, 'Oculta', 'Hidden'),
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: amberTone.ink,
        ),
      ),
    ),
  );

  /// The source that is open and the folders down to the one on the screen.
  /// A folder that is gone gives place to the nearest one that is still here.
  (FolderSource, List<FolderNode>)? get place {
    final path = memory.path, sources = memory.sources;
    if (path.isEmpty || sources == null) return null;
    final source = sources.where((s) => s.key == path.first).firstOrNull;
    if (source == null) return null;
    final way = <FolderNode>[];
    var node = source.top;
    for (final key in path.skip(1)) {
      final next = node.folders.where((f) => f.key == key).firstOrNull;
      if (next == null) break;
      way.add(node = next);
    }
    return (source, way);
  }

  (String, String, IconData) about(FolderSource source) {
    final lead = source.lead.join(', ');
    final named = widget.names[source.account];
    return switch (source.provider) {
      'local' => (
        ui(context, 'Este computador'),
        lead.isNotEmpty
            ? lead
            : [for (final f in source.top.folders.take(4)) f.name].join(', '),
        Icons.storage,
      ),
      FolderSource.files => (
        ui(context, 'Arquivos selecionados'),
        uiFormat(
          context,
          'Adicionados um a um, de várias pastas',
          'Added one by one, from many folders',
        ),
        Icons.music_note,
      ),
      'onedrive' => ('OneDrive', lead, Icons.folder),
      _ => (
        named?.$1 ?? source.provider,
        [
          if (named != null) named.$2,
          if (lead.isNotEmpty) lead,
        ].join(', '),
        Icons.library_music,
      ),
    };
  }

  String songCount(int count) =>
      '${thousands(context, count)} ${uiFormat(context, count == 1 ? 'música' : 'músicas', count == 1 ? 'song' : 'songs')}';
  String folderCount(int count) =>
      '${thousands(context, count)} ${uiFormat(context, count == 1 ? 'pasta' : 'pastas', count == 1 ? 'folder' : 'folders')}';

  Widget sourceCard(int i, FolderSource source, bool wide) {
    final (name, detail, icon) = about(source);
    final tone = switch (source.provider) {
      'local' => accentTone(context),
      FolderSource.files => roseTone,
      'onedrive' => blueTone,
      _ => [tealTone, plumTone, limeTone, violetTone][i % 4],
    };
    return LayoutBuilder(
      builder: (context, box) => VividCard(
        key: ValueKey('folders.source.${source.key}'),
        tone: tone,
        onTap: () => memory.open([source.key]),
        art: [
          Positioned(
            right: -14,
            bottom: -34,
            child: MtIcon(
              icon,
              size: math.min(220, box.maxHeight * .9),
              color: tone.ghost,
            ),
          ),
        ],
        children: [
          Positioned(
            left: 28,
            right: 28,
            top: 26,
            child: CardHeading(
              name,
              detail: detail,
              tone: tone,
              size: wide ? 34 : 28,
              detailSize: 16,
              maxLines: 1,
            ),
          ),
          Positioned(
            left: 28,
            right: 28,
            bottom: 26,
            child: Text(
              source.top.isHidden
                  ? uiFormat(
                      context,
                      'Oculta: ${songCount(source.top.hidden)}',
                      'Hidden: ${songCount(source.top.hidden)}',
                    )
                  : source.top.inside == 0
                  ? songCount(source.top.total)
                  : uiFormat(
                      context,
                      '${songCount(source.top.total)} em ${folderCount(source.top.inside)}',
                      '${songCount(source.top.total)} in ${folderCount(source.top.inside)}',
                    ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: tone.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget folderCard(
    FolderSource source,
    FolderNode folder,
    VoidCallback onTap, {
    String? where,
  }) {
    final hidden = folder.isHidden;
    final scheme = Theme.of(context).colorScheme;
    // Covers of the first songs: enough to tell the folder.
    final covers = coverSamples([
      for (final i in (hidden ? folder.allHidden : folder.all).take(80))
        memory.tracks![i],
    ], 3);
    return ItemActionRegion(child: Material(
      key: ValueKey('folders.folder.${folder.key}'),
      color: Theme.of(context).cardColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(36),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: LayoutBuilder(
          builder: (context, box) {
            final fan = math.min(box.maxWidth * .72, 210.0);
            return Stack(
              children: [
                if (covers.isEmpty)
                  Positioned(
                    left: 8,
                    bottom: -30,
                    child: ExcludeSemantics(
                      child: MtIcon(
                        Icons.folder,
                        size: 130,
                        color: scheme.onSurface.withValues(alpha: .1),
                      ),
                    ),
                  )
                else
                  Positioned(
                    left: covers.length == 1 ? -14 : 20,
                    bottom: -34,
                    child: ExcludeSemantics(
                      child: Opacity(
                        opacity: hidden ? .35 : 1,
                        child: CoverFan(covers, fan),
                      ),
                    ),
                  ),
                Positioned(
                  left: 24,
                  right: 20,
                  top: 20,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        folder.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: displayStyle(
                          24,
                          color: hidden
                              ? scheme.onSurfaceVariant
                              : scheme.onSurface,
                          height: 1.1,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        where ??
                            [
                              if (folder.inside > 0) folderCount(folder.inside),
                              songCount(hidden ? folder.hidden : folder.total),
                            ].join(', '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (hidden)
                  Positioned(left: 24, bottom: 20, child: hiddenTag()),
                Positioned(
                  right: 12,
                  bottom: 12,
                  child: menu(source, folder, folder.name),
                ),
              ],
            );
          },
        ),
      ),
    ));
  }

  Widget folderGrid(List<Widget Function()> cards) => SliverGrid.builder(
    gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
      maxCrossAxisExtent: 380,
      mainAxisExtent: 250 * letterGrowth(context),
      mainAxisSpacing: 20,
      crossAxisSpacing: 20,
    ),
    itemCount: cards.length,
    itemBuilder: (_, i) => cards[i](),
  );

  Widget button(
    String key,
    IconData icon,
    String label,
    VoidCallback? onPressed,
  ) => OutlinedButton.icon(
    key: ValueKey('folders.$key'),
    style: OutlinedButton.styleFrom(
      minimumSize: const Size(0, 48),
      padding: const EdgeInsets.symmetric(horizontal: 22),
      foregroundColor: Theme.of(context).colorScheme.onSurface,
      side: BorderSide(
        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: .22),
      ),
      shape: const StadiumBorder(),
    ),
    onPressed: onPressed,
    icon: MtIcon(icon, size: 18),
    label: UiText(label),
  );

  Widget searchBox() => SizedBox(
    width: 320,
    child: TextField(
      key: const ValueKey('folders.search'),
      controller: search,
      focusNode: searchFocus,
      autofocus: true,
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        hintText: ui(context, 'Buscar uma pasta'),
        prefixIcon: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 14),
          child: MtIcon(Icons.search, size: 18),
        ),
        suffixIcon: IconButton(
          tooltip: ui(context, 'Fechar busca'),
          icon: const MtIcon(Icons.close, size: 18),
          onPressed: () => setState(() {
            searching = false;
            search.clear();
          }),
        ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(28)),
        contentPadding: const EdgeInsets.symmetric(vertical: 14),
      ),
    ),
  );

  Widget get searchControl => searching
      ? searchBox()
      : button(
          'search.open',
          Icons.search,
          'Buscar uma pasta',
          () => setState(() => searching = true),
        );

  /// The way back to any folder above.
  Widget trail(FolderSource source, List<FolderNode> way) {
    final scheme = Theme.of(context).colorScheme;
    final steps = <(String, List<String>)>[
      (ui(context, 'Pastas'), const []),
      (about(source).$1, [source.key]),
      for (var i = 0; i < way.length; i++)
        (
          way[i].name,
          [source.key, for (final f in way.take(i + 1)) f.key],
        ),
    ];
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final (i, (name, to)) in steps.indexed) ...[
          if (i > 0)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text(
                '/',
                style: TextStyle(fontSize: 16, color: scheme.onSurfaceVariant),
              ),
            ),
          if (i == steps.length - 1)
            Text(
              name,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            )
          else
            InkWell(
              key: ValueKey('folders.trail.$i'),
              borderRadius: BorderRadius.circular(8),
              onTap: () => memory.open(to),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 8,
                ),
                child: Text(
                  name,
                  style: TextStyle(
                    fontSize: 16,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
        ],
      ],
    );
  }

  Widget folderControls(FolderSource source, String name, FolderNode node) {
    List<Track> songs() => songsOf(node);
    final accent = accentTone(context);
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        FilledButton.icon(
          key: const ValueKey('folders.play'),
          style: FilledButton.styleFrom(
            backgroundColor: accent.paper,
            foregroundColor: accent.ink,
            minimumSize: const Size(0, 48),
            padding: const EdgeInsets.symmetric(horizontal: 24),
            shape: const StadiumBorder(),
          ),
          onPressed: () => widget.onAction('ranked_play', songs()),
          icon: MtIcon(Icons.play_arrow, size: 18, color: accent.ink),
          label: const UiText('Tocar'),
        ),
        button(
          'shuffle',
          Icons.shuffle,
          'Embaralhar',
          () => widget.onAction('shuffle', songs()),
        ),
        button(
          'playlist',
          Icons.add,
          'Criar playlist',
          () => widget.onCreatePlaylist(name, songs()),
        ),
        KeyedSubtree(
          key: const ValueKey('folders.more'),
          child: menu(
            source,
            node,
            name,
            child: IgnorePointer(
              child: button('more.look', Icons.more_horiz, 'Mais', () {}),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final width = box.maxWidth - 48;
      final sources = memory.sources;
      final here = place;
      final words = search.text.trim();
      final slivers = <Widget>[];
      void put(Widget child) => slivers.add(SliverToBoxAdapter(child: child));

      if (searching && words.isNotEmpty && sources != null) {
        final found = findFolders(sources, words);
        put(PageHeading('Pastas', controls: searchControl));
        put(const SizedBox(height: 24));
        if (found.isEmpty) {
          put(const UiText('Nenhuma pasta com esse nome.'));
        } else {
          slivers.add(
            folderGrid([
              for (final (source, way) in found)
                () => folderCard(
                  source,
                  way.last,
                  () => memory.open([source.key, for (final f in way) f.key]),
                  where: [
                    about(source).$1,
                    for (final f in way.take(way.length - 1)) f.name,
                  ].join(' / '),
                ),
            ]),
          );
        }
      } else if (here == null) {
        final count = sources?.length ?? 0;
        final veiled = sources == null
            ? const <(FolderSource, List<FolderNode>)>[]
            : hiddenFolders(sources);
        put(
          PageHeading(
            'Pastas',
            about: sources == null
                ? ''
                : uiFormat(
                    context,
                    count == 1
                        ? '1 fonte, com as pastas como estão nela'
                        : '$count fontes, com as pastas como estão em cada uma',
                    count == 1
                        ? '1 source, with the folders as they are in it'
                        : '$count sources, with the folders as they are in each one',
                  ),
            controls: count == 0
                ? null
                : Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      MtSegments<bool>(
                        keyPrefix: 'folders.shown',
                        value: memory.onlyHidden,
                        items: {
                          false: 'Todas',
                          true: veiled.isEmpty
                              ? uiFormat(context, 'Ocultas', 'Hidden')
                              : uiFormat(
                                  context,
                                  'Ocultas (${veiled.length})',
                                  'Hidden (${veiled.length})',
                                ),
                        },
                        onChanged: (value) =>
                            setState(() => memory.onlyHidden = value),
                      ),
                      searchControl,
                    ],
                  ),
          ),
        );
        put(const SizedBox(height: 24));
        if (sources == null) {
          put(
            failed
                ? const UiText('Não foi possível montar as pastas.')
                : const SizedBox(height: 600, child: GroupsSkeleton()),
          );
        } else if (sources.isEmpty) {
          put(
            const SizedBox(
              height: 420,
              child: EmptyState(
                icon: Icons.folder,
                text: 'As pastas aparecem aqui quando houver músicas.',
              ),
            ),
          );
        } else if (memory.onlyHidden) {
          if (veiled.isEmpty) {
            put(
              const SizedBox(
                height: 420,
                child: EmptyState(
                  icon: Icons.folder,
                  text: 'Nenhuma pasta oculta.',
                  detail:
                      'Para ocultar uma pasta, clique nela com o botão direito e escolha Ocultar da biblioteca.',
                ),
              ),
            );
          } else {
            slivers.add(
              folderGrid([
                for (final (source, way) in veiled)
                  () => folderCard(
                    source,
                    way.isEmpty ? source.top : way.last,
                    () =>
                        memory.open([source.key, for (final f in way) f.key]),
                    where: [
                      about(source).$1,
                      for (final f in way.take(math.max(0, way.length - 1)))
                        f.name,
                    ].join(' / '),
                  ),
              ]),
            );
          }
        } else {
          put(
            EvenGrid(
              least: 460,
              most: 2,
              row: 240 * letterGrowth(context),
              children: [
                for (final (i, source) in sources.indexed)
                  sourceCard(i, source, width >= 940),
              ],
            ),
          );
        }
      } else {
        final (source, way) = here;
        final node = way.isEmpty ? source.top : way.last;
        final name = way.isEmpty ? about(source).$1 : node.name;
        final path = [source.key, for (final f in way) f.key];
        put(trail(source, way));
        put(const SizedBox(height: 16));
        put(
          PageHeading(
            name,
            translated: true,
            about: [
              if (node.folders.isNotEmpty) folderCount(node.folders.length),
              node.folders.isEmpty
                  ? songCount(node.isHidden ? node.hidden : node.total)
                  : uiFormat(
                      context,
                      '${songCount(node.isHidden ? node.hidden : node.total)} com as subpastas',
                      '${songCount(node.isHidden ? node.hidden : node.total)} with the folders inside',
                    ),
            ].join(' · '),
            controls: searching
                ? searchControl
                : folderControls(source, name, node),
            // Names of folders are long: the buttons take only their room.
            narrow: width >= 1060 * letterGrowth(context) ? 0 : 4000,
          ),
        );
        put(const SizedBox(height: 24));
        if (node.isHidden) {
          put(
            Padding(
              padding: const EdgeInsets.only(bottom: 24),
              child: PaperPanel(
                padding: const EdgeInsets.symmetric(
                  horizontal: 26,
                  vertical: 18,
                ),
                child: Wrap(
                  spacing: 20,
                  runSpacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    const UiText(
                      'Esta pasta está oculta: as músicas dela não aparecem na biblioteca, na busca nem nos mixes.',
                    ),
                    button(
                      'show',
                      Icons.visibility,
                      'Mostrar na biblioteca',
                      () => hide(source, node, false),
                    ),
                  ],
                ),
              ),
            ),
          );
        }
        if (node.folders.isNotEmpty) {
          slivers.add(
            folderGrid([
              for (final folder in node.folders)
                () => folderCard(
                  source,
                  folder,
                  () => memory.open([...path, folder.key]),
                ),
            ]),
          );
        }
        final loose = node.isHidden ? node.veiled : node.songs;
        if (loose.isNotEmpty) {
          if (node.folders.isNotEmpty) {
            put(SectionTitle(ui(context, 'Nesta pasta'), bottom: 12));
          }
          final songs = [for (final i in loose) memory.tracks![i]];
          final columns = SongColumns(
            width,
            album: false,
            artist: false,
            year: false,
            genre: false,
          );
          slivers.add(
            SliverList.builder(
              itemCount: songs.length,
              itemBuilder: (context, i) => SongLine(
                key: ValueKey('folders.song.${songs[i].id}'),
                track: songs[i],
                columns: columns,
                detail: fileNameOf(songs[i]),
                playing: songs[i].id == widget.current,
                last: i == songs.length - 1,
                actions: widget.trackActions(songs[i]),
                onTap: () => widget.onPlay(songs, i),
              ),
            ),
          );
        }
      }
      final room = topPadding(
        context,
        dockPadding(context, const EdgeInsets.all(24)),
      );
      return PageScrollbar(
        child: CustomScrollView(
          key: const ValueKey('folders.page'),
          controller: scroll,
          slivers: [
            SliverPadding(
              padding: room,
              sliver: SliverMainAxisGroup(slivers: slivers),
            ),
          ],
        ),
      );
    },
  );
}

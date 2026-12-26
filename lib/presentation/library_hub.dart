import 'vivid_dialog.dart';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../domain/track.dart';
import '../settings/app_settings.dart';
import '../settings/sidebar_layout.dart' show libraryTabsKey, writeLibraryTabs;
import 'design_tokens.dart';
import 'navigation.dart';
import 'item_action_region.dart';
import 'remembered_builder.dart';
import '../persistence/remembered_reads.dart';
import '../persistence/library_store.dart';
import 'now_playing_artwork.dart';
import 'design_icon.dart';
import 'media_card_size.dart';
import 'ui_language.dart';
import 'vivid.dart';

class LibraryHub extends StatelessWidget {
  const LibraryHub({
    super.key,
    required this.tracks,
    required this.favorites,
    required this.onNavigate,
    required this.settings,
    this.recent,
    this.onPlay,
    this.store,
    this.onPlaylist,
    this.trackActions,
  });
  final LibraryStore? store;
  final void Function(int)? onPlaylist;

  /// The menu of a song, also opened by the right button.
  final Widget Function(Track)? trackActions;
  final Future<List<Track>> Function()? recent;
  final void Function(List<Track>, int)? onPlay;
  final List<Track> tracks;
  final Set<String> favorites;
  final ValueChanged<AppSection> onNavigate;
  final AppSettings settings;

  static const widths = {
    'Extra Small': 160.0,
    'Small': 200.0,
    'Medium': 240.0,
    'Large': 300.0,
    'Extra Large': 360.0,
  };
  /// The sections in the order they are drawn, and their colors.
  static const sections = [
    AppSection.songs,
    AppSection.albums,
    AppSection.years,
    AppSection.genres,
    AppSection.playlists,
    AppSection.history,
    AppSection.artists,
    AppSection.folders,
    AppSection.favorites,
    AppSection.downloads,
  ];

  /// What comes below the cards, in the usual order, and its name.
  static const below = {
    'recent': ('Sua escuta recente', Icons.history),
    'numbers': ('Sua biblioteca em números', Icons.bar_chart),
  };

  /// What 5.2.0 lets organize, apart from the list of the others: a name
  /// that is not in that list may only be new for it.
  static const moreKey = 'library_hub_more', belowKey = 'library_hub_below';


  static Tone toneOf(BuildContext context, AppSection section) =>
      switch (section) {
        AppSection.albums => violetTone,
        AppSection.years => amberTone,
        AppSection.genres => blueTone,
        AppSection.playlists => limeTone,
        AppSection.folders => nightTone(context),
        AppSection.history => clayTone,
        AppSection.artists => tealTone,
        AppSection.favorites => plumTone,
        AppSection.downloads => roseTone,
        _ => accentTone(context),
      };

  /// Columns each card takes, so [count] cards close the rectangle of
  /// [columns]: the ones with the most to show are the first to be wide.
  static List<int> spansFor(List<AppSection> shown, int columns) {
    if (columns < 2) return List.filled(shown.length, 1);
    const first = [
      AppSection.songs,
      AppSection.albums,
      AppSection.artists,
      AppSection.favorites,
      AppSection.playlists,
      AppSection.history,
      AppSection.downloads,
      AppSection.folders,
      AppSection.genres,
      AppSection.years,
    ];
    final order = first.where(shown.contains).toList();
    final n = shown.length;
    // As close as possible to three wide cards.
    var wide = -1;
    for (var w = 0; w <= n; w++) {
      if ((n + w) % columns == 0 && (wide < 0 || (w - 3).abs() < (wide - 3).abs())) {
        wide = w;
      }
    }
    if (wide < 0) wide = math.min(3, n);
    final chosen = order.take(wide).toSet();
    return [for (final section in shown) chosen.contains(section) ? 2 : 1];
  }

  /// Like [flowPlaces], but a hole at the end of a row takes the next card
  /// that fits it.
  static (List<GridPlace>, List<int>) pack(List<int> spans, int columns) {
    final waiting = List.generate(spans.length, (i) => i);
    final places = <GridPlace>[];
    final order = <int>[];
    var x = 0, y = 0;
    while (waiting.isNotEmpty) {
      final at = waiting.indexWhere((i) => x + spans[i] <= columns);
      if (at < 0) {
        x = 0;
        y++;
        continue;
      }
      final i = waiting.removeAt(at);
      places.add((x: x, y: y, w: spans[i], h: 1));
      order.add(i);
      x += spans[i];
      if (x >= columns) {
        x = 0;
        y++;
      }
    }
    return (places, order);
  }

  /// Like [spansFor] for an order the person chose: the cards that are wide
  /// are the ones that close the rows without moving anything.
  static List<int> spansInOrder(List<AppSection> shown, int columns) {
    final n = shown.length;
    if (columns < 2) return List.filled(n, 1);
    final liked = spansFor(shown, columns);
    var best = List.filled(n, 1);
    var least = double.infinity;
    for (var mask = 0; mask < 1 << n; mask++) {
      final spans = [for (var i = 0; i < n; i++) mask >> i & 1 == 1 ? 2 : 1];
      var x = 0, holes = 0, changed = 0;
      for (var i = 0; i < n; i++) {
        if (x + spans[i] > columns) {
          holes += columns - x;
          x = 0;
        }
        x += spans[i];
        if (x == columns) x = 0;
        if (spans[i] != liked[i]) changed++;
      }
      final cost =
          holes * 1000.0 + (x == 0 ? 0 : columns - x) * 100 + changed;
      if (cost < least) {
        least = cost;
        best = spans;
      }
    }
    return best;
  }

  List<String> get visibleItems {
    final saved = settings.visualList(
      'library_hub_items',
      sections.map((section) => section.name).toList(),
    );
    return [
      for (final name in saved)
        if (name != AppSection.folders.name) name,
      if (more[AppSection.folders.name] ?? saved.isNotEmpty)
        AppSection.folders.name,
    ];
  }

  Map<String, bool> get more => {
    for (final entry in settings.visualChoice(moreKey, '').split(','))
      if (entry.split(':') case [final name, final on]) name: on == '1',
  };

  Future<void> showMore(String name, bool on) => settings.updateVisual(
    moreKey,
    {...more, name: on}.entries
        .map((e) => '${e.key}:${e.value ? 1 : 0}')
        .join(','),
  );

  List<String> get belowOrder {
    final saved = settings
        .visualChoice(belowKey, '')
        .split(',')
        .where(below.containsKey);
    return {...saved, ...below.keys}.toList();
  }

  bool get usual =>
      usualOrder &&
      listEquals(belowOrder, below.keys.toList()) &&
      more.values.every((on) => on) &&
      visibleItems.length == sections.length;

  Future<void> backToUsual() => settings.resetVisualKeys({
    'library_hub_order',
    'library_hub_items',
    moreKey,
    belowKey,
  });

  /// Every section in the order the person chose; one that is new to the
  /// app keeps its usual neighbor.
  static List<AppSection> orderOf(List<String> saved) {
    final result = <AppSection>[];
    for (final name in saved) {
      for (final section in sections) {
        if (section.name == name && !result.contains(section)) {
          result.add(section);
        }
      }
    }
    for (final (i, section) in sections.indexed) {
      if (result.contains(section)) continue;
      final before = i == 0 ? -1 : result.indexOf(sections[i - 1]);
      result.insert(before + 1, section);
    }
    return result;
  }

  List<AppSection> get order =>
      orderOf(settings.visualList('library_hub_order', const []));
  bool get usualOrder => listEquals(order, sections);

  Future<void> organize(BuildContext context) => showDialog<void>(
    context: context,
    builder: (_) => _OrganizerDialog(this),
  );

  /// The tabs, or the cards and what is below them.
  Widget organizer(
    BuildContext context, {
    required bool tabs,
    required ValueChanged<bool> onTabs,
  }) => AnimatedBuilder(
      animation: settings,
      builder: (context, _) => MtDialog(
        title: Text(
          uiFormat(context, 'Organizar biblioteca', 'Organize library'),
        ),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: MtSegments<bool>(
                    keyPrefix: 'library.organize.what',
                    value: tabs,
                    items: const {false: 'Cards', true: 'Abas'},
                    onChanged: onTabs,
                  ),
                ),
                const SizedBox(height: 20),
                if (tabs) ...tabOrganizer(context) else ...[
                MediaCardSizePicker(
                  scope: MediaCardSizeScope(
                    value:
                        widths.containsKey(
                          settings.visualChoice(
                            'library_hub_card_size',
                            'Medium',
                          ),
                        )
                        ? settings.visualChoice(
                            'library_hub_card_size',
                            'Medium',
                          )
                        : 'Medium',
                    onChanged: (value) =>
                        settings.updateVisual('library_hub_card_size', value),
                    child: const SizedBox(),
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  uiFormat(
                    context,
                    'Arraste para mudar a ordem. A chave mostra ou esconde. O menu e as abas não mudam.',
                    'Drag to change the order. The switch shows or hides. The menu and the tabs do not change.',
                  ),
                ),
                const SizedBox(height: 8),
                OwnPlace(child: ReorderableListView.builder(
                  key: const ValueKey('library.organizer'),
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  buildDefaultDragHandles: false,
                  itemCount: order.length,
                  onReorderItem: (from, to) {
                    final next = order.map((s) => s.name).toList();
                    next.insert(to, next.removeAt(from));
                    settings.updateVisual('library_hub_order', next);
                  },
                  itemBuilder: (context, i) {
                    final section = order[i];
                    return organizerRow(
                    context,
                    index: i,
                    name: section.name,
                    label: section.label,
                    icon: section.icon,
                    value: visibleItems.contains(section.name),
                    onChanged: (enabled) {
                      if (section == AppSection.folders) {
                        showMore(section.name, enabled);
                        return;
                      }
                      final selected = visibleItems.toSet()
                        ..remove(AppSection.folders.name);
                      // The last of the others does not take this one along.
                      if (more[AppSection.folders.name] == null) {
                        showMore(
                          AppSection.folders.name,
                          visibleItems.contains(AppSection.folders.name),
                        );
                      }
                      if (enabled) {
                        selected.add(section.name);
                      } else {
                        selected.remove(section.name);
                      }
                      settings.updateVisual(
                        'library_hub_items',
                        sections
                            .map((s) => s.name)
                            .where(selected.contains)
                            .toList(),
                      );
                    },
                    );
                  },
                )),
                const SizedBox(height: 20),
                Text(
                  uiFormat(context, 'Abaixo dos cards', 'Below the cards'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                OwnPlace(child: ReorderableListView.builder(
                  key: const ValueKey('library.organizer.below'),
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  buildDefaultDragHandles: false,
                  itemCount: below.length,
                  onReorderItem: (from, to) {
                    final next = belowOrder;
                    next.insert(to, next.removeAt(from));
                    settings.updateVisual(belowKey, next.join(','));
                  },
                  itemBuilder: (context, i) {
                    final name = belowOrder[i];
                    final (label, icon) = below[name]!;
                    return organizerRow(
                      context,
                      index: i,
                      name: name,
                      label: label,
                      icon: icon,
                      value: more[name] ?? true,
                      onChanged: (enabled) => showMore(name, enabled),
                    );
                  },
                )),
                if (!usual)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      key: const ValueKey('library.organize.usual'),
                      onPressed: backToUsual,
                      child: Text(
                        uiFormat(
                          context,
                          'Voltar ao original',
                          'Back to the original',
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            key: const ValueKey('library.organize.close'),
            onPressed: () => Navigator.of(context).pop(),
            child: Text(uiFormat(context, 'Concluir', 'Done')),
          ),
        ],
      ),
  );

  List<Widget> tabOrganizer(BuildContext context) {
    final tabs = settings.tabs;
    void save(List<(String, bool)> next) =>
        settings.updateVisual(libraryTabsKey, writeLibraryTabs(next));
    return [
      Text(
        uiFormat(
          context,
          'As abas ficam na linha abaixo da barra do topo. Arraste para mudar a ordem. A chave mostra ou esconde. O menu e os cards não mudam.',
          'The tabs are in the row below the top bar. Drag to change the order. The switch shows or hides. The menu and the cards do not change.',
        ),
      ),
      const SizedBox(height: 8),
      OwnPlace(child: ReorderableListView.builder(
        key: const ValueKey('library.organizer.tabs'),
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        buildDefaultDragHandles: false,
        itemCount: tabs.length,
        onReorderItem: (from, to) {
          final next = List.of(tabs);
          next.insert(to, next.removeAt(from));
          save(next);
        },
        itemBuilder: (context, i) {
          final (id, on) = tabs[i];
          final section = AppSection.values.firstWhere((s) => s.name == id);
          return organizerRow(
            context,
            index: i,
            name: 'tab.$id',
            label: section.label,
            icon: section.icon,
            value: on,
            onChanged: (value) => save([
              for (final tab in tabs)
                if (tab.$1 == id) (id, value) else tab,
            ]),
          );
        },
      )),
      if (settings.visualChoice(libraryTabsKey, '').isNotEmpty)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            key: const ValueKey('library.organize.tabs.usual'),
            onPressed: () => settings.resetVisualKeys({libraryTabsKey}),
            child: Text(
              uiFormat(context, 'Voltar ao original', 'Back to the original'),
            ),
          ),
        ),
    ];
  }

  Widget organizerRow(
    BuildContext context, {
    required int index,
    required String name,
    required String label,
    required IconData icon,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) => SwitchListTile(
    key: ValueKey('library.visibility.$name'),
    contentPadding: EdgeInsets.zero,
    title: UiText(label),
    secondary: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ReorderableDragStartListener(
          key: ValueKey('library.drag.$name'),
          index: index,
          child: MouseRegion(
            cursor: SystemMouseCursors.grab,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(0, 8, 14, 8),
              child: MtIcon(
                Icons.drag_handle,
                size: 20,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
        MtIcon(icon),
      ],
    ),
    value: value,
    onChanged: onChanged,
  );

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: settings,
    builder: (context, _) {
      final choice = settings.visualChoice('library_hub_card_size', 'Medium');
      final width = widths[choice] ?? 240;
      // Card size changes the columns and the card's own scale.
      final scale = (width / 240).clamp(.7, 1.4);
      final theme = Theme.of(context);
      final albums = tracks
          .where((t) => t.album.isNotEmpty)
          .map((t) => '${t.albumArtist}|${t.album}')
          .toSet()
          .length;
      final artists = tracks.expand((t) => t.mainArtists).toSet().length;
      final minutes =
          tracks.fold<int>(0, (sum, t) => sum + t.duration.inSeconds) ~/ 60;
      final counts = <AppSection, String>{
        AppSection.history: uiFormat(
          context,
          'O que já tocou',
          'What you played',
        ),
        AppSection.songs: uiCount(context, tracks.length, 'música', 'músicas'),
        AppSection.albums: uiCount(context, albums, 'álbum', 'álbuns'),
        AppSection.artists: uiCount(context, artists, 'artista', 'artistas'),
        AppSection.years: uiCount(context, tracks.map((t) => t.year).whereType<int>().toSet().length, 'ano', 'anos'),
        AppSection.genres: uiCount(context, tracks.expand((t) => t.genreNames).toSet().length, 'gênero', 'gêneros'),
        AppSection.favorites: uiCount(context, tracks.where((t) => favorites.contains(t.id)).length, 'música favorita', 'músicas favoritas'),
        AppSection.playlists: uiFormat(
          context,
          'Suas seleções',
          'Your selections',
        ),
        AppSection.folders: uiFormat(
          context,
          'Como estão em cada fonte',
          'As they are in each source',
        ),
        AppSection.downloads: uiFormat(
          context,
          'Para ouvir offline',
          'Available offline',
        ),
      };
      return ListView(
        key: const PageStorageKey('library.overview'),
        padding: topPadding(
          context,
          dockPadding(context, const EdgeInsets.all(24)),
        ),
        children: [
          LayoutBuilder(
            builder: (context, box) {
              final titleBlock = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    UiText(
                      'Biblioteca',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        letterSpacing: .4,
                        color: mtAccentText(context),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      uiFormat(
                        context,
                        'Sua coleção, em um só lugar',
                        'Your collection, all together',
                      ),
                      style: TextStyle(
                        fontFamily: MtDesign.headingFont,
                        fontSize: 44,
                        height: 1.08,
                        letterSpacing: -1,
                        fontWeight: FontWeight.w800,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      uiFormat(
                        context,
                        '${tracks.length} músicas · $albums álbuns · $artists artistas · ${thousands(context, minutes)} min',
                        '${tracks.length} songs · $albums albums · $artists artists · ${thousands(context, minutes)} min',
                      ),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                );
              final organizeButton = OutlinedButton.icon(
                key: const ValueKey('library.organize'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 36),
                  shape: const StadiumBorder(),
                ),
                onPressed: () => organize(context),
                icon: const MtIcon(Icons.tune, size: 16),
                label: Text(
                  uiFormat(
                    context,
                    'Organizar biblioteca',
                    'Organize library',
                  ),
                ),
              );
              if (box.maxWidth < 700) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    organizeButton,
                    const SizedBox(height: 16),
                    titleBlock,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: titleBlock),
                  const SizedBox(width: 16),
                  organizeButton,
                ],
              );
            },
          ),
          const SizedBox(height: 24),
          if (!sections.any(
            (section) => visibleItems.contains(section.name),
          ))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text(
                uiFormat(
                  context,
                  'Nenhum card selecionado. Use Organizar biblioteca para escolher os atalhos.',
                  'No cards selected. Use Organize library to choose your shortcuts.',
                ),
              ),
            ),
          LayoutBuilder(
            builder: (context, size) {
              final shown = [
                for (final section in this.order)
                  if (visibleItems.contains(section.name)) section,
              ];
              if (shown.isEmpty) return const SizedBox.shrink();
              const gap = 20.0;
              final fits =
                  ((size.maxWidth + gap) / (width * .66 + gap)).floor();
              final columns = fits < 2 ? 1 : (fits - fits % 2).clamp(2, 12);
              // With the order of the person nothing changes places.
              final (places, order) = usualOrder
                  ? pack(spansFor(shown, columns), columns)
                  : (
                      flowPlaces(columns, spansInOrder(shown, columns)),
                      List.generate(shown.length, (i) => i),
                    );
              return VividGrid(
                columns: columns,
                row: columns == 1 ? 170 : 224 * scale,
                gap: gap,
                places: places,
                children: [
                  for (final (at, i) in order.indexed)
                    _HubCard(
                      key: ValueKey('library.card.${shown[i].name}'),
                      section: shown[i],
                      detail: counts[shown[i]]!,
                      wide: columns == 1 || places[at].w > 1,
                      scale: scale,
                      tracks: tracks,
                      onTap: () => onNavigate(shown[i]),
                    ),
                ],
              );
            },
          ),
          for (final part in belowOrder)
            if (more[part] ?? true) ...[
          if (part == 'recent' && recent != null) ...[
            SectionTitle(
              ui(context, 'Sua escuta recente'),
              trailing: TextButton(
                key: const ValueKey('library.recent.history'),
                onPressed: () => onNavigate(AppSection.history),
                child: const UiText('Ver histórico'),
              ),
            ),
            PaperPanel(
              padding: const EdgeInsets.all(18),
              child: RememberedBuilder<List<Track>>(
              reads: store?.remembered ?? RememberedReads(),
              name: 'library.recent',
              version: store?.historyVersion,
              load: recent!,
              builder: (context, data) {
                final seen = <String>{};
                final items = [
                  for (final t in data ?? const <Track>[])
                    if (seen.add(t.id)) t,
                ];
                // A glimpse of the history: three rows, from top to bottom.
                return LayoutBuilder(
                  key: const ValueKey('library.recent'),
                  builder: (context, box) {
                    const rows = 3, gap = 20.0;
                    final columns = ((box.maxWidth + gap) / (300 + gap))
                        .floor()
                        .clamp(1, 4);
                    final shown = items.take(rows * columns).toList();
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: gap,
                      children: [
                        for (var column = 0; column < columns; column++)
                          Expanded(
                            child: Column(
                              spacing: 6,
                              children: [
                                for (
                                  var i = column * rows;
                                  i < (column + 1) * rows && i < shown.length;
                                  i++
                                )
                                  _RecentRow(
                                    track: shown[i],
                                    onTap: () => onPlay?.call(shown, i),
                                    actions: trackActions?.call(shown[i]),
                                  ),
                              ],
                            ),
                          ),
                      ],
                    );
                  },
                );
              },
              ),
            ),
          ],
          if (part == 'numbers' && store != null)
            LibraryNumbers(
              store: store!,
              tracks: tracks,
              favorites: favorites,
              onStats: () => onNavigate(AppSection.insights),
              onPlaylist: onPlaylist,
            ),
            ],
        ],
      );
    },
  );
}


/// A song of the history: its cover, its name and who sings it.
/// The right button opens its menu, whose button shows under the pointer.
class _RecentRow extends StatefulWidget {
  const _RecentRow({required this.track, required this.onTap, this.actions});
  final Track track;
  final VoidCallback onTap;
  final Widget? actions;

  @override
  State<_RecentRow> createState() => _RecentRowState();
}

class _RecentRowState extends State<_RecentRow> {
  bool hovered = false, focused = false;
  Track get track => widget.track;

  @override
  Widget build(BuildContext context) => ItemActionRegion(
    child: MouseRegion(
      onEnter: (_) => setState(() => hovered = true),
      onExit: (_) => setState(() => hovered = false),
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: (value) => setState(() => focused = value),
        child: row(context),
      ),
    ),
  );

  Widget row(BuildContext context) => InkWell(
    onTap: widget.onTap,
    borderRadius: BorderRadius.circular(20),
    child: Padding(
      padding: const EdgeInsets.all(6),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox.square(
              dimension: 64,
              child: TrackCover(track: track, rounded: false),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 3,
              children: [
                Text(
                  track.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  track.mainArtist,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (widget.actions != null)
            Opacity(
              opacity: hovered || focused ? 1 : 0,
              alwaysIncludeSemantics: true,
              child: widget.actions,
            ),
        ],
      ),
    ),
  );
}

typedef LibraryCounts = ({
  int artists,
  int albums,
  int genres,
  Duration time,
  List<Track> favorites,
  List<Track> recent,
});

/// "Your library in numbers": counts of the collection, each with a way to
/// turn it into a playlist where that makes sense.
class LibraryNumbers extends StatefulWidget {
  const LibraryNumbers({
    super.key,
    required this.store,
    required this.tracks,
    required this.favorites,
    this.onStats,
    this.onPlaylist,
  });
  final LibraryStore store;
  final List<Track> tracks;
  final Set<String> favorites;
  final VoidCallback? onStats;
  final void Function(int)? onPlaylist;
  @override
  State<LibraryNumbers> createState() => _LibraryNumbersState();
}

class _LibraryNumbersState extends State<LibraryNumbers> {
  // The numbers go through the whole library: they are worked out again only
  // when the library or the favorites change, not on every rebuild.
  String countsKey = '';
  LibraryCounts? known;
  Set<String>? neverOf;
  List<Track> neverPlayed = const [];

  List<Track> unheard(Set<String>? heard) {
    if (heard == null) return const [];
    if (!identical(heard, neverOf)) {
      neverOf = heard;
      neverPlayed = [
        for (final t in widget.tracks)
          if (!heard.contains(t.id)) t,
      ]..shuffle(math.Random(widget.tracks.length));
    }
    return neverPlayed;
  }

  LibraryCounts counts() {
    final tracks = widget.tracks;
    final key =
        '${tracks.length}|${widget.favorites.length}|${widget.store.favoritesVersion}|${identityHashCode(tracks.firstOrNull)}|${identityHashCode(tracks.lastOrNull)}';
    if (known != null && key == countsKey) return known!;
    countsKey = key;
    neverOf = null;
    final artists = {for (final t in tracks) ...t.mainArtists}.length;
    final albums = {
      for (final t in tracks)
        if (t.album.isNotEmpty) '${t.albumArtistNames.join(';')}|${t.album}',
    }.length;
    final genres = {for (final t in tracks) ...t.genreNames}.length;
    final time = tracks.fold(Duration.zero, (sum, t) => sum + t.duration);
    final favorites = [
      for (final t in tracks)
        if (widget.favorites.contains(t.id)) t,
    ];
    final cutoff = DateTime.now().subtract(const Duration(days: 30));
    final recent = [
      for (final t in tracks)
        if (t.addedAt != null && t.addedAt!.isAfter(cutoff)) t,
    ]..sort((a, b) => b.addedAt!.compareTo(a.addedAt!));
    return known = (
      artists: artists,
      albums: albums,
      genres: genres,
      time: time,
      favorites: favorites,
      recent: recent,
    );
  }

  Future<Set<String>> load() async {
    try {
      final rows = await widget.store.database.rawQuery(
        'SELECT DISTINCT track_id FROM all_plays',
      );
      return {for (final r in rows) r['track_id'] as String};
    } catch (_) {
      return {};
    }
  }

  Future<void> create(String name, List<Track> values) async {
    if (values.isEmpty) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final label = ui(context, name);
    final created = ui(context, 'Playlist criada');
    try {
      final id = await widget.store.createPlaylist(
        '$label · ${DateTime.now().toIso8601String().substring(0, 10)}',
      );
      await widget.store.appendTracksToPlaylist(id, [
        for (final t in values.take(500)) t.id,
      ]);
      messenger?.showSnackBar(Notice(content: Text('$created: $label')));
      widget.onPlaylist?.call(id);
    } catch (_) {
      messenger?.showSnackBar(
        Notice.error(content: UiText('Não foi possível criar a playlist.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tracks = widget.tracks;
    final counts = this.counts();
    final (:artists, :albums, :genres, :time, :favorites, :recent) = counts;
    return RememberedBuilder<Set<String>>(
      reads: widget.store.remembered,
      name: 'library.played',
      version: widget.store.historyVersion,
      load: load,
      builder: (context, heard) {
        final never = unheard(heard);
        Widget tile(
          String label,
          String value,
          String note,
          Tone tone, {
          String? playlist,
          List<Track> source = const [],
        }) => VividCard(
          tone: tone,
          radius: 32,
          children: [
            Positioned(
              left: 24,
              right: 20,
              top: 22,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    ui(context, label),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: tone.ink,
                    ),
                  ),
                  const SizedBox(height: 8),
                  BigNumber(value, 50, tone.ink),
                  if (playlist == null) ...[
                    const SizedBox(height: 8),
                    Text(
                      note,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14, color: tone.ink),
                    ),
                  ],
                ],
              ),
            ),
            if (playlist != null)
              Positioned(
                left: 24,
                bottom: 20,
                child: FilledButton(
                  key: ValueKey('library.numbers.playlist.$playlist'),
                  style: FilledButton.styleFrom(
                    backgroundColor: mtInk,
                    foregroundColor: mtPaper,
                    disabledBackgroundColor: mtInk.withValues(alpha: .3),
                    disabledForegroundColor: tone.ink,
                    minimumSize: const Size(0, 38),
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    shape: const StadiumBorder(),
                  ),
                  onPressed: source.isEmpty
                      ? null
                      : () => create(playlist, source),
                  child: const UiText('Criar playlist'),
                ),
              ),
          ],
        );
        final heardCount = tracks.length - never.length;
        final tiles = [
          tile(
            'Tempo de música',
            minutesOf(context, time),
            uiFormat(
              context,
              '${time.inDays} dias sem repetir',
              '${time.inDays} days without repeating',
            ),
            nightTone(context),
          ),
          tile(
            'Nunca tocadas',
            heard == null ? '…' : thousands(context, never.length),
            '',
            accentTone(context),
            playlist: 'Nunca tocadas',
            source: never,
          ),
          tile(
            'Favoritas',
            thousands(context, favorites.length),
            '',
            roseTone,
            playlist: 'Favoritas',
            source: favorites,
          ),
          tile(
            'Adicionadas no último mês',
            thousands(context, recent.length),
            '',
            amberTone,
            playlist: 'Adicionadas no último mês',
            source: recent,
          ),
          tile(
            'Já ouvidas',
            heard == null ? '…' : thousands(context, heardCount),
            tracks.isEmpty || heard == null
                ? ''
                : '${wholePercent(heardCount / tracks.length)}% ${ui(context, 'da biblioteca')}',
            tealTone,
          ),
          tile(
            'Artistas e álbuns',
            thousands(context, artists),
            '${thousands(context, albums)} ${ui(context, 'álbuns')} · $genres ${ui(context, 'gêneros')}',
            violetTone,
          ),
        ];
        return Column(
          key: const ValueKey('library.numbers'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionTitle(
              ui(context, 'Sua biblioteca em números'),
              trailing: widget.onStats == null
                  ? null
                  : TextButton(
                      onPressed: widget.onStats,
                      child: const UiText('Abrir estatísticas'),
                    ),
            ),
            EvenGrid(least: 250, most: 3, row: 190, children: tiles),
          ],
        );
      },
    );
  }
}

class _OrganizerDialog extends StatefulWidget {
  const _OrganizerDialog(this.hub);
  final LibraryHub hub;
  @override
  State<_OrganizerDialog> createState() => _OrganizerDialogState();
}

class _OrganizerDialogState extends State<_OrganizerDialog> {
  bool tabs = false;
  @override
  Widget build(BuildContext context) => widget.hub.organizer(
    context,
    tabs: tabs,
    onTabs: (value) => setState(() => tabs = value),
  );
}

/// A section of the library: its name, how much it holds and a drawing of
/// what is inside.
class _HubCard extends StatelessWidget {
  const _HubCard({
    super.key,
    required this.section,
    required this.detail,
    required this.wide,
    required this.scale,
    required this.tracks,
    required this.onTap,
  });
  final AppSection section;
  final String detail;
  final bool wide;
  final double scale;
  final List<Track> tracks;
  final VoidCallback onTap;

  /// Covers from far apart in the library, always the same ones.
  List<Track> samples(int count) {
    if (tracks.isEmpty) return const [];
    final step = math.max(1, tracks.length ~/ 97);
    return coverSamples([
      for (var i = 0; i < 97; i++) tracks[(i * step * 31) % tracks.length],
    ], count);
  }

  Widget? art(Tone tone, Size size) {
    if (wide && section == AppSection.albums) {
      final found = samples(3);
      if (found.isNotEmpty) {
        final width = math.min(size.width * .5, size.height * .96);
        return Positioned(
          right: 14,
          bottom: 20,
          child: CoverFan(found, width),
        );
      }
    }
    if (wide && section == AppSection.artists) {
      final found = samples(3);
      if (found.isNotEmpty) {
        final side = math.min(size.width * .27, size.height * .48);
        return Positioned(
          right: 22,
          bottom: 22,
          child: SizedBox(
            width: side * (1 + .7 * (found.length - 1)),
            height: side,
            child: Stack(
              children: [
                for (final (i, track) in found.indexed)
                  Positioned(
                    left: side * .7 * i,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: tone.paper, width: 5),
                      ),
                      child: ToneCover(track, side - 10, radius: side),
                    ),
                  ),
              ],
            ),
          ),
        );
      }
    }
    final number = switch (section) {
      AppSection.years || AppSection.genres => RegExp(
        r'\d+',
      ).firstMatch(detail)?.group(0),
      _ => null,
    };
    if (number != null) {
      final big = math.min(
        size.height * .64,
        size.width / (number.length * .58),
      );
      return Positioned(
        left: 12,
        bottom: -big * .1,
        child: GhostText(number, big, tone.ghost),
      );
    }
    final big = size.height * (wide ? 1.05 : .64);
    return Positioned(
      right: wide ? -big * .08 : null,
      left: wide ? null : 10,
      bottom: -big * (wide ? .2 : .08),
      child: MtIcon(section.icon, size: big, color: tone.ghost),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tone = LibraryHub.toneOf(context, section);
    return LayoutBuilder(
      builder: (context, box) {
        final size = box.biggest;
        final side = wide ? 28.0 : 20.0;
        return VividCard(
          tone: tone,
          radius: wide ? 36 : 30,
          onTap: onTap,
          art: [?art(tone, size)],
          children: [
            Positioned(
              left: side,
              top: side - 2,
              width: wide ? size.width * .6 : size.width - side - 8,
              child: CardHeading(
                ui(context, section.label),
                detail: detail,
                tone: tone,
                size: (wide ? 36 : 25) * scale.clamp(.75, 1.15),
                detailSize: wide ? 15 : 13,
                maxLines: 1,
              ),
            ),
          ],
        );
      },
    );
  }
}

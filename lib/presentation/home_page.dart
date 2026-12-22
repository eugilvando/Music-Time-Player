import 'remembered_builder.dart';
import 'album_queue_drag.dart';
import 'rounded_select.dart';
import 'design_icon.dart';
import 'mix_artist_picker.dart';
import 'media_card_size.dart';
import 'item_action_region.dart';
import '../persistence/library_store.dart';
import 'artist_portrait.dart';
import 'home_favorite_playlists.dart';
import 'media_details_table.dart';
import 'compact_media_card.dart';
import 'view_style_selector.dart';

import 'dart:async';

import 'ui_language.dart';
import 'home_mix_picker.dart';

import 'dart:convert';
import 'dart:math';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import '../library/home_catalog.dart';
import '../library/artist_selection.dart';

import '../domain/track.dart';
import '../library/catalog.dart';
import '../settings/app_settings.dart';
import 'catalog_browser.dart';
import 'design_tokens.dart';
import 'now_playing_artwork.dart';
import 'first_run_guide.dart';
import 'home_tiles.dart';
import 'made_for_you.dart';
import 'vivid.dart';
import 'vivid_rows.dart';

const legacyHomeSections = {
  'continue': 'Ouvindo agora',
  'again': 'Ouça novamente',
  'recent': 'Adicionados recentemente',
  'favorite_tracks': 'Faixas favoritas',
  'favorite_albums': 'Álbuns favoritos',
  'popular': 'Mais ouvidos',
  'history': 'Últimas reproduções',
  'mixes': 'Feito para você',
  'offline': 'Disponíveis offline',
  'explore': 'Explore sua biblioteca',
};

const homeSections = {
  'continue': 'Ouvindo agora',
  'quick_picks': 'Escolhas rápidas',
  'mixes': 'Feito para você',
  'recent_albums': 'Álbuns adicionados recentemente',
  'favorite_playlists': 'Playlists favoritas',
  'favorite_tracks': 'Faixas favoritas',
  'favorite_albums': 'Álbuns favoritos',
  'favorite_artists': 'Artistas favoritos',
  'discover_albums': 'Descobrir álbuns',
  'discover_artists': 'Descobrir artistas',
  'recent_artists': 'Artistas adicionados recentemente',
  'most_played_artists': 'Artistas mais ouvidos',
  'history': 'Últimas reproduções',
  'numbers': 'Esta semana em números',
};
final allHomeSections = {...legacyHomeSections, ...homeSections};

/// Default order before 3.1. The first run saved it for everyone, so a list
/// that still matches it was never customized and follows the current default.
const _previousHomeOrder = [
  'mixes',
  'continue',
  'favorite_playlists',
  'favorite_tracks',
  'favorite_albums',
  'favorite_artists',
  'discover_albums',
  'discover_artists',
  'recent_artists',
  'recent_albums',
  'most_played_artists',
  'history',
];

List<String> _savedHomeSections(AppSettings settings) {
  final saved = settings.visualList('home_sections', homeSections.keys.toList());
  return listEquals(saved, _previousHomeOrder)
      ? homeSections.keys.toList()
      : saved;
}

/// Sections on Home. Lists saved before 4.0 do not name "This week in
/// numbers"; it stays at the end until it is switched off. Lists saved before
/// 4.3 do not name "Quick picks", which always followed "Now listening".
List<String> homeSectionsShown(AppSettings settings) {
  final values = selectedHomeSections(settings);
  final quick = settings.visualBool('home_quick_picks', fallback: true);
  if (!quick) {
    values.remove('quick_picks');
  } else if (!values.contains('quick_picks')) {
    final after = values.indexOf('continue');
    if (after >= 0) values.insert(after + 1, 'quick_picks');
  }
  return values.contains('numbers') ||
          !settings.visualBool('home_numbers', fallback: true)
      ? values
      : [...values, 'numbers'];
}

/// How many items a Home section shows.
double homeSectionCount(AppSettings settings, String key) => settings
    .visualNumber(
      'home_count_$key',
      key == 'quick_picks'
          ? 8
          : settings.visualNumber(
              key.startsWith('favorite_')
                  ? 'home_count_favorites'
                  : 'home_count',
              12,
            ),
    )
    .clamp(1, 100)
    .toDouble();

/// The layout a Home section has before the user picks one.
String _defaultHomeMode(String key) => switch (key) {
  'history' => 'compact',
  'quick_picks' => 'compact_cards_grid',
  _ => 'grid',
};

List<String> selectedHomeSections(AppSettings settings) =>
    _savedHomeSections(settings)
    .expand(
      (key) =>
          key == 'favorites' ? ['favorite_tracks', 'favorite_albums'] : [key],
    )
    .where(allHomeSections.containsKey)
    .toSet()
    .toList();

const homeViewStyles = {
  'grid': {
    'grid': 'Card grid',
    'compact_grid': 'Compact card grid',
    'compact_cards_grid': 'Compact cards',
  },
  'list': {
    'detailed': 'Detailed',
    'compact': 'Compact list',
    'compact_cards_list': 'Compact cards',
  },
  'carousel': {
    'carousel': 'Cards',
    'carousel_compact': 'Compact cards',
    'carousel_3': '3 lines',
    'carousel_5': '5 lines',
    'carousel_small': 'Small cards',
  },
};
bool homeCompactItem(String mode) =>
    mode.startsWith('compact_cards') ||
    {'carousel_compact', 'carousel_3', 'carousel_5'}.contains(mode);
bool homeListMode(String mode) =>
    {'compact', 'detailed', 'compact_cards_list'}.contains(mode);

class HomeCardGrid extends StatelessWidget {
  const HomeCardGrid({
    super.key,
    required this.children,
    this.covers = false,
    this.compact = false,
  });
  final List<Widget> children;
  final bool covers;
  final bool compact;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final gap = compact ? 16.0 : 20.0;
      final preferred =
          MediaCardSizeScope.cardWidth(context) * (compact ? .75 : 1);
      final columns = max(
        1,
        ((constraints.maxWidth + gap) / (preferred + gap)).floor(),
      );
      final width = (constraints.maxWidth - (columns - 1) * gap) / columns;
      final scaledFont = MediaQuery.textScalerOf(context)
          .scale(Theme.of(context).textTheme.bodyMedium?.fontSize ?? 14);
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final child in children)
            SizedBox(
              width: width,
              height: covers
                  ? width + homeTileText(context)
                  : 120 + scaledFont * 2.8,
              child: ItemActionRegion(child: child),
            ),
        ],
      );
    },
  );
}

String homeSectionMode(AppSettings settings, String key) {
  if (key == 'mixes') return 'grid';
  try {
    final modes = jsonDecode(
      settings.visualChoice('home_modes', '{}'),
    ) as Map<String, dynamic>;
    return modes[key] as String? ??
        (key.startsWith('favorite_') ? modes['favorites'] as String? : null) ??
        _defaultHomeMode(key);
  } catch (_) {
    return _defaultHomeMode(key);
  }
}

class HomeCardLayout extends StatelessWidget {
  const HomeCardLayout({
    super.key,
    required this.mode,
    required this.children,
    this.covers = false,
    this.carouselKey,
  });
  final GlobalKey<HomeCarouselState>? carouselKey;
  final String mode;
  final List<Widget> children;
  final bool covers;
  @override
  Widget build(BuildContext context) {
    if (homeListMode(mode)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          for (final child in children)
            SizedBox(
              height: MediaCardSizeScope.horizontalHeight(context),
              child: child,
            ),
        ],
      );
    }
    if (mode.startsWith('carousel')) {
      return HomeCarousel(
        key: carouselKey,
        showControls: carouselKey == null,
        mode: mode,
        covers: covers,
        children: children,
      );
    }
    if (homeCompactItem(mode)) {
      return LayoutBuilder(
        builder: (context, size) {
          final columns = max(
            1,
            ((size.maxWidth + 12) /
                    (MediaCardSizeScope.horizontalWidth(context) + 12))
                .floor(),
          );
          final width = (size.maxWidth - (columns - 1) * 12) / columns;
          return Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final child in children)
                SizedBox(
                  width: width,
                  height: MediaCardSizeScope.horizontalHeight(context),
                  child: child,
                ),
            ],
          );
        },
      );
    }
    return HomeCardGrid(
      covers: covers,
      compact: mode == 'compact_grid',
      children: children,
    );
  }
}

/// A section of Home in the layout chosen for it.
class HomeEntries extends StatelessWidget {
  const HomeEntries({
    super.key,
    required this.mode,
    required this.entries,
    this.carouselKey,
    this.columns = const [],
    this.cells,
  });
  final String mode;
  final List<HomeEntry> entries;
  final GlobalKey<HomeCarouselState>? carouselKey;

  /// More columns of the detailed list: their names, and what goes in them.
  final List<String> columns;
  final List<String> Function(int index)? cells;

  @override
  Widget build(BuildContext context) {
    if (mode == 'detailed') {
      final extra = cells == null ? const <String>[] : columns;
      return PaperPanel(
        radius: 32,
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
        child: MediaDetailsTable(
          headers: [
            ui(context, 'Título'),
            ui(context, 'Artista'),
            for (final name in extra) ui(context, name),
            '',
          ],
          widths: [320, 240, for (final _ in extra) 150, 64],
          itemCount: entries.length,
          rowBuilder: (i) {
            final entry = entries[i];
            return [
              entry.dragged(
                InkWell(
                  onTap: entry.onTap,
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(
                          entry.round ? 20 : 9,
                        ),
                        child: SizedBox.square(
                          dimension: 36,
                          child: entry.picture,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          entry.title,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Text(entry.subtitle),
              if (cells != null)
                for (final text in cells!(i)) Text(text),
              entry.menu ?? const SizedBox.shrink(),
            ];
          },
        ),
      );
    }
    if (mode == 'compact') return HomeLines(entries);
    final lines = {'carousel_3', 'carousel_5'}.contains(mode);
    return HomeCardLayout(
      carouselKey: carouselKey,
      mode: mode,
      covers: true,
      children: [
        for (final (i, entry) in entries.indexed)
          lines
              ? HomeLine(entry)
              : homeCompactItem(mode)
              ? entry.dragged(
                  CompactMediaCard(
                    artwork: entry.picture,
                    title: entry.title,
                    subtitle: entry.subtitle,
                    actions: entry.menu ?? const SizedBox.shrink(),
                    tone: toneAt(context, i),
                    onTap: entry.onTap,
                    onPlay: entry.onPlay,
                  ),
                )
              : HomeTile(entry),
      ],
    );
  }
}

List<Widget> homeCarouselButtons(
  BuildContext context,
  GlobalKey<HomeCarouselState> key,
) => [
  RowArrow(forward: false, onPressed: () => key.currentState?.move(-1)),
  RowArrow(forward: true, onPressed: () => key.currentState?.move(1)),
];

class HomeCarousel extends StatefulWidget {
  final String mode;
  const HomeCarousel({
    super.key,
    required this.children,
    this.covers = false,
    this.mode = 'carousel',
    this.showControls = true,
  });
  final bool showControls;
  final List<Widget> children;
  final bool covers;
  @override
  State<HomeCarousel> createState() => HomeCarouselState();
}

class HomeCarouselState extends State<HomeCarousel> {
  final controller = ScrollController();
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void move(int direction) {
    if (!controller.hasClients) return;
    controller.animateTo(
      (controller.offset +
              direction * controller.position.viewportDimension * .8)
          .clamp(0.0, controller.position.maxScrollExtent),
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context);
    final font = scale.scale(
      Theme.of(context).textTheme.bodyMedium?.fontSize ?? 14,
    );
    final requestedRows = widget.mode == 'carousel_3'
        ? 3
        : widget.mode == 'carousel_5'
        ? 5
        : 1;
    final rows = min(requestedRows, max(1, widget.children.length));
    final compact = homeCompactItem(widget.mode);
    final small = widget.mode == 'carousel_small';
    final factor = MediaCardSizeScope.scale(context);
    final itemHeight = compact
        ? MediaCardSizeScope.horizontalHeight(context)
        : (widget.covers
                  ? (small ? 132 : 206) * factor + homeTileText(context)
                  : ((small ? 96 : 120) + font * 5.6) * factor.clamp(1, 1.7));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showControls)
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              RowArrow(forward: false, onPressed: () => move(-1)),
              const SizedBox(width: 8),
              RowArrow(forward: true, onPressed: () => move(1)),
            ],
          ),
        SizedBox(
          height: rows * itemHeight + (rows - 1) * 12,
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(context).copyWith(
              dragDevices: PointerDeviceKind.values.toSet(),
              scrollbars: false,
            ),
            child: GridView.builder(
              controller: controller,
              scrollDirection: Axis.horizontal,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: rows,
                mainAxisExtent: compact
                    ? MediaCardSizeScope.horizontalWidth(context)
                    : (widget.covers
                              ? (small ? 132 : 206)
                              : (small ? 180 : 264)) *
                          factor,
                mainAxisSpacing: 20,
                crossAxisSpacing: 12,
              ),
              itemCount: widget.children.length,
              itemBuilder: (_, index) =>
                  ItemActionRegion(child: widget.children[index]),
            ),
          ),
        ),
      ],
    );
  }
}

Completer<void>? _homeEditor;
Future<void> customizeHome(BuildContext context, AppSettings settings) {
  if (_homeEditor != null) return _homeEditor!.future;
  final closed = Completer<void>();
  _homeEditor = closed;
  late OverlayEntry entry;
  void close() {
    entry.remove();
    entry.dispose();
    _homeEditor = null;
    closed.complete();
  }

  entry = OverlayEntry(
    builder: (context) => Positioned(
      top: 0,
      bottom: 0,
      right: 0,
      child: Align(
        alignment: Alignment.centerRight,
        child: SizedBox(
          width: min(440, MediaQuery.sizeOf(context).width * .8),
          child: Navigator(
            onGenerateRoute: (_) => MaterialPageRoute<void>(
              builder: (context) => Padding(
                padding: const EdgeInsets.all(12),
                child: Material(
                color: Theme.of(context).cardColor,
                elevation: 12,
                shadowColor: const Color(0x3316140f),
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(28),
                  side: BorderSide(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
                child: SafeArea(
                  child: MediaCardSizeScope.wrap(
                    settings,
                    AnimatedBuilder(
                      animation: settings,
                      builder: (context, _) {
                        final selected = homeSectionsShown(settings);
                        final order = [
                          ...selected,
                          ...homeSections.keys.where(
                            (k) => !selected.contains(k),
                          ),
                        ];
                        Map<String, dynamic> modes;
                        try {
                          modes = jsonDecode(
                            settings.visualChoice('home_modes', '{}'),
                          ) as Map<String, dynamic>;
                        } catch (_) {
                          modes = {};
                        }
                        return Column(
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                24,
                                20,
                                12,
                                8,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        UiText(
                                          'Personalizar início',
                                          style: TextStyle(
                                            fontFamily: MtDesign.headingFont,
                                            fontWeight: FontWeight.w600,
                                            fontSize: 24,
                                          ),
                                        ),
                                        UiText(
                                          'As mudanças aparecem na hora.',
                                          style: TextStyle(
                                            fontSize: 13,
                                            color: Theme.of(
                                              context,
                                            ).colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: ui(context, 'Fechar'),
                                    icon: const MtIcon(Icons.close),
                                    onPressed: close,
                                  ),
                                ],
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 24,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: UiText(
                                          'Espaçamento entre seções',
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        '${settings.visualNumber('home_section_spacing', 24).round()} px',
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: Theme.of(
                                            context,
                                          ).colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                  Slider(
                                    key: const ValueKey('home.sectionSpacing'),
                                    value: settings
                                        .visualNumber(
                                          'home_section_spacing',
                                          24,
                                        )
                                        .clamp(0, 96)
                                        .toDouble(),
                                    min: 0,
                                    max: 96,
                                    divisions: 24,
                                    onChanged: (v) => settings.updateVisual(
                                      'home_section_spacing',
                                      v,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Expanded(
                              child: ReorderableListView.builder(
                                buildDefaultDragHandles: false,
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  8,
                                  16,
                                  16,
                                ),
                                itemCount: order.length,
                                onReorderItem: (oldIndex, newIndex) {
                                  order.insert(
                                    newIndex,
                                    order.removeAt(oldIndex),
                                  );
                                  settings.updateVisual(
                                    'home_sections',
                                    order.where(selected.contains).toList(),
                                  );
                                },
                                itemBuilder: (context, i) {
                                  final key = order[i];
                                  final count = homeSectionCount(settings, key);
                                  final on = selected.contains(key);
                                  return Padding(
                                    key: ValueKey(key),
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.surfaceContainerLow,
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.outlineVariant,
                                      ),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        6,
                                        6,
                                        12,
                                        10,
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          Row(
                                            children: [
                                              ReorderableDragStartListener(
                                                index: i,
                                                child: const Padding(
                                                  padding: EdgeInsets.all(8),
                                                  child: MtIcon(
                                                    Icons.drag_handle,
                                                    size: 20,
                                                  ),
                                                ),
                                              ),
                                              Expanded(
                                                child: UiText(
                                                  allHomeSections[key]!,
                                                  style: const TextStyle(
                                                    fontSize: 15,
                                                    fontWeight:
                                                        FontWeight.w600,
                                                  ),
                                                ),
                                              ),
                                              Switch(
                                            value: on,
                                            onChanged: (v) {
                                              final next = List<String>.of(
                                                selected,
                                              );
                                              if (v) {
                                                next.add(key);
                                              } else {
                                                next.remove(key);
                                              }
                                              if (key == 'numbers' ||
                                                  key == 'quick_picks') {
                                                settings.updateVisual(
                                                  'home_$key',
                                                  v,
                                                );
                                              }
                                              settings.updateVisual(
                                                'home_sections',
                                                order
                                                    .where(next.contains)
                                                    .toList(),
                                              );
                                            },
                                          ),
                                            ],
                                          ),
                                          if (on &&
                                              key != 'continue' &&
                                              key != 'numbers') ...[
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                left: 10,
                                                top: 4,
                                              ),
                                              child: UiText(
                                                'Quantidade de itens: ${count.round()}',
                                                style: TextStyle(
                                                  fontSize: 13,
                                                  color: Theme.of(
                                                    context,
                                                  ).colorScheme.onSurfaceVariant,
                                                ),
                                              ),
                                            ),
                                            Slider(
                                              value: count,
                                              min: 1,
                                              max: 100,
                                              divisions: 99,
                                              onChanged: (v) =>
                                                  settings.updateVisual(
                                                    'home_count_$key',
                                                    v,
                                                  ),
                                            ),
                                          ],
                                          if (on &&
                                              key != 'continue' &&
                                              key != 'mixes')
                                            MediaCardSizeScope.homeSection(
                                              settings,
                                              key,
                                              ViewStyleSelector(
                                                key: ValueKey(
                                                  'home.style.$key',
                                                ),
                                                value: homeSectionMode(
                                                  settings,
                                                  key,
                                                ),
                                                families: homeViewStyles,
                                                onChanged: (v) {
                                                  modes[key] = v;
                                                  settings.updateVisual(
                                                    'home_modes',
                                                    jsonEncode(modes),
                                                  );
                                                },
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  Overlay.of(context).insert(entry);
  return closed.future;
}

/// Where the mixes prepared by Discover wait for Home, for the same day.
String discoverMixesKey(DateTime now) =>
    'discover:${now.year}-${now.month}-${now.day}';

class HomePage extends StatefulWidget {
  const HomePage({
    this.firstRun = false,
    super.key,
    required this.index,
    required this.tracks,
    required this.settings,
    required this.onAction,
    required this.onPlay,
    this.onPlayNamed,
    this.onArtistSelection,
    required this.trackActions,
    required this.onExplore,
    required this.onAddSource,
    required this.library,
    this.onResume,
    this.onNowPlaying,
    this.resumeTitle,
    this.onFilters,
    this.activeFilters,
    this.lastfmMix,
    this.memory,
    this.jobs,
    this.dailyMixes,
    this.mixKey = '',
    this.cacheKey,
    this.cacheScope = '',
    this.onSources,
    this.resumeTrack,
    this.resumePlaying = false,
    this.upNext = const [],
    this.onLyrics,
    this.store,
    this.playlists = const [],
    this.onPlaylist,
    this.onStats,
  });
  final VoidCallback? onStats;
  final Future<void> Function(List<Track>, int, String)? onPlayNamed;
  final Future<void> Function(String, bool, List<Track>, String)?
  onArtistSelection;
  final Track? resumeTrack;
  final bool resumePlaying;
  final List<Track> upNext;
  final VoidCallback? onLyrics;
  final LibraryStore? store;
  final List<Map<String, Object?>> playlists;
  final void Function(int)? onPlaylist;
  final CatalogIndex index;

  /// The whole library is empty, not only the current selection.
  final bool firstRun;
  final VoidCallback? onSources;
  final Map<String, HomeData>? memory;
  final Map<String, Future<HomeData>>? jobs;
  final Map<String, HomeData>? dailyMixes;
  final String mixKey;
  final String? cacheKey;
  final String cacheScope;
  final List<Track> tracks;
  final AppSettings settings;
  final Future<void> Function(String, List<Track>) onAction;
  final Future<void> Function(List<Track>, int) onPlay;
  final Widget Function(Track) trackActions;
  final void Function(String, CatalogGroup?) onExplore;
  final VoidCallback onAddSource;
  final Widget library;
  final VoidCallback? onResume;
  final VoidCallback? onNowPlaying;
  final String? resumeTitle;
  final VoidCallback? onFilters;
  final Widget? activeFilters;
  final Future<List<Track>> Function(String)? lastfmMix;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final carouselKeys = <String, GlobalKey<HomeCarouselState>>{};
  GlobalKey<HomeCarouselState> carouselKey(String section) =>
      carouselKeys.putIfAbsent(section, () => GlobalKey<HomeCarouselState>());
  bool exploring = false;
  String get quickFilter =>
      widget.settings.visualBool('home_offline_only', fallback: false)
      ? 'offline'
      : 'all';
  String signature = '';
  double get sectionSpacing => widget.settings
      .visualNumber('home_section_spacing', 24)
      .clamp(0, 96)
      .toDouble();
  Map<String, List<Track>> mixes = {};
  String get dataSignature =>
      '${widget.cacheKey ?? '${identityHashCode(widget.index)}:${identityHashCode(widget.tracks)}'}:${widget.settings.visualNumber('home_mix_size', 20)}:${widget.lastfmMix != null}';
  String get snapshotScope => jsonEncode([
    widget.cacheScope,
    quickFilter,
    homeSectionsShown(widget.settings),
  ]);
  String get snapshotKey => '$snapshotScope:$dataSignature';
  String? displayedScope;
  String derivedSignature = '';
  Map<String, List<Track>> derivedLists = {};
  List<(String, CatalogGroup)> exploreGroups = [];
  Map<String, List<CatalogGroup>> preparedCollections = {};
  String? pendingHomeSignature, homeError;
  int homeGeneration = 0;
  Future<HomeData>? activeHomeWork;
  @override
  void dispose() {
    homeGeneration++;
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    regenerate(refresh: false);
  }

  @override
  void didUpdateWidget(covariant HomePage old) {
    super.didUpdateWidget(old);
    if (dataSignature != signature) regenerate(refresh: false);
  }

  /// Mixes, radios and suggestions stay the same during the day. Before, each
  /// song played changed the counts and shuffled the whole page again. The
  /// refresh button and changes in the library still make new ones.
  HomeData keepDailyMixes(HomeData data) {
    final store = widget.dailyMixes;
    if (store == null) return data;
    final now = DateTime.now();
    final key = jsonEncode([
      widget.mixKey,
      snapshotScope,
      '${now.year}-${now.month}-${now.day}',
      homeSectionsShown(widget.settings),
      widget.settings.visualNumber('home_mix_size', 20).round(),
      widget.lastfmMix != null,
    ]);
    final kept = store[key];
    if (kept == null) {
      // Discover may have prepared the mixes of the day before Home opened.
      final shared = store[discoverMixesKey(now)];
      final first = shared == null || data.mixes.isEmpty
          ? data
          : (
              lists: data.lists,
              mixes: shared.mixes,
              explore: data.explore,
              albums: data.albums,
              collections: data.collections,
            );
      store
        ..clear()
        ..[key] = first;
      return first;
    }
    return (
      lists: data.lists,
      mixes: kept.mixes,
      explore: kept.explore,
      albums: data.albums,
      collections: {
        ...data.collections,
        for (final name in ['discover_albums', 'discover_artists'])
          if (kept.collections[name] case final groups?) name: groups,
      },
    );
  }

  void regenerate({bool refresh = true}) {
    if (refresh) {
      widget.memory?.remove(snapshotKey);
      widget.dailyMixes?.clear();
      FavoriteShuffle.renew();
    }
    signature = dataSignature;
    derivedSignature = '';
    pendingHomeSignature = null;
    homeGeneration++;
  }

  void all(String title, List<Track> values) {
    widget.onExplore('songs', CatalogGroup('home:$title', title, values));
    setState(() => exploring = true);
  }

  Future<void> configureMixSize() async {
    var count = widget.settings
        .visualNumber('home_mix_size', 20)
        .clamp(1, 100)
        .toDouble();
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 24,
            vertical: 24,
          ),
          titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
          contentPadding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          title: const UiText('Tamanho dos mixes'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              UiText('Faixas: ${count.round()}'),
              Slider(
                value: count,
                min: 1,
                max: 100,
                divisions: 99,
                onChanged: (value) => update(() => count = value),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const UiText('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const UiText('Salvar'),
            ),
          ],
        ),
      ),
    );
    if (accepted != true || !mounted) return;
    await widget.settings.updateVisual('home_mix_size', count);
    if (mounted) setState(regenerate);
  }

  bool choosingMix = false;
  Future<void> configureMix(
    String name,
    List<Track> initial, {
    String action = 'play',
  }) async {
    if (choosingMix) return;
    choosingMix = true;
    try {
      await selectAndPlayMix(name, initial, action: action);
    } finally {
      choosingMix = false;
    }
  }

  Future<void> selectAndPlayMix(
    String name,
    List<Track> initial, {
    required String action,
  }) async {
    final values = derivedLists['values'] ?? widget.tracks;
    if (homeMixType(name) == 'artists' || homeMixType(name) == 'artist_radio') {
      final artists = suggestedMixArtists(widget.index, values);
      if (artists.isEmpty) return;
      final artist = await pickMixArtist(context, artists);
      if (artist != null && mounted) {
        if (widget.onArtistSelection != null) {
          await widget.onArtistSelection!(
            artist,
            homeMixType(name) == 'artist_radio',
            values,
            action,
          );
        } else if (homeMixType(name) == 'artists') {
          final result = artistSelection(
            values,
            artist,
            count: widget.settings.artistSelectionSize(),
          );
          if (result.isEmpty) return;
          if (widget.onPlayNamed != null) {
            await widget.onPlayNamed!(
              result,
              0,
              '${ui(context, 'Artist mix')} - $artist',
            );
          } else {
            await widget.onPlay(result, 0);
          }
        }
      }
      return;
    }
    final selector = {
      'artists',
      'genres',
      'decades',
    }.contains(homeMixType(name));
    final artists = values.expand((t) => t.artistNames).toSet().toList()
      ..sort();
    String? artist = name.startsWith('Artista · ')
        ? name.substring(10)
        : artists.firstOrNull;
    final genres = values.expand((t) => t.genreNames).toSet().toList()..sort();
    final chosen = <String>{};
    if (name.startsWith('Mix · ')) chosen.add(name.substring(6));
    final years = values.map((t) => t.year).whereType<int>().toList()..sort();
    final useYears = homeMixType(name) == 'decades';
    var range = RangeValues(
      years.isEmpty ? 1900 : years.first.toDouble(),
      years.isEmpty ? 2030 : years.last.toDouble(),
    );
    if (useYears) {
      final decade = int.tryParse(
        RegExp(r'\d{4}').firstMatch(name)?.group(0) ?? '',
      );
      if (decade != null && years.isNotEmpty) {
        range = RangeValues(
          decade.toDouble().clamp(range.start, range.end),
          (decade + 9).toDouble().clamp(range.start, range.end),
        );
      }
    }
    final count = widget.settings
        .visualNumber('home_mix_size', 20)
        .clamp(1, 100);
    final accepted =
        !selector ||
        (await showDialog<bool>(
              context: context,
              builder: (context) => StatefulBuilder(
                builder: (context, update) => AlertDialog(
                  insetPadding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 24,
                  ),
                  titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
                  contentPadding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                  actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                  title: UiText(name),
                  scrollable: true,
                  content: SizedBox(
                    width: 480,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (homeMixType(name) == 'artists')
                          DropdownMenu<String>(
                            label: const UiText('Artista'),
                            initialSelection: artist,
                            enableFilter: true,
                            enableSearch: true,
                            menuHeight: 250,
                            dropdownMenuEntries: [
                              for (final a in artists)
                                DropdownMenuEntry(value: a, label: a),
                            ],
                            onSelected: (value) => update(() => artist = value),
                          ),
                        if (name.startsWith('Mix · ')) ...[
                          const UiText(
                            'Gêneros · nenhum selecionado usa todos',
                          ),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final genre in genres)
                                FilterChip(
                                  label: Text(genre),
                                  selected: chosen.contains(genre),
                                  onSelected: (v) => update(
                                    () => v
                                        ? chosen.add(genre)
                                        : chosen.remove(genre),
                                  ),
                                ),
                            ],
                          ),
                        ],
                        if (useYears && years.isNotEmpty) ...[
                          Text('${range.start.round()} – ${range.end.round()}'),
                          if (years.first != years.last)
                            RangeSlider(
                              values: range,
                              min: years.first.toDouble(),
                              max: years.last.toDouble(),
                              divisions: years.last - years.first,
                              onChanged: (v) => update(() => range = v),
                            ),
                        ],
                      ],
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const UiText('Cancelar'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const UiText('Criar e reproduzir mix'),
                    ),
                  ],
                ),
              ),
            ) ==
            true);
    if (accepted != true || !mounted) return;
    try {
      List<Track> pool;
      if (isTopMix(name)) {
        pool = await widget.lastfmMix!(
          name == monthTopMix ? '1month' : 'overall',
        );
        final ids = values.map((t) => t.id).toSet();
        pool = pool.where((t) => ids.contains(t.id)).toList();
      } else if (selector) {
        pool = values
            .where(
              (t) =>
                  (!name.contains('favoritos') || widget.index.isFavorite(t)) &&
                  (!name.contains('offline') ||
                      widget.index.offline.contains(t.id)) &&
                  (!name.contains('Descobertas') ||
                      widget.index.plays(t) == 0) &&
                  (!name.contains('Redescobertas') ||
                      widget.index.plays(t) > 0) &&
                  (homeMixType(name) != 'artists' ||
                      t.artistNames.contains(artist)) &&
                  (chosen.isEmpty || t.genreNames.any(chosen.contains)) &&
                  (!useYears ||
                      (t.year != null &&
                          t.year! >= range.start &&
                          t.year! <= range.end)),
            )
            .toList();
        pool = widget.index.mix(pool, count.round(), Random());
      } else {
        pool = initial;
      }
      final result = pool.take(count.round()).toList();
      if (!mounted) return;
      if (result.isEmpty) throw StateError('Sem faixas correspondentes');
      if (action == 'play' ||
          (action == 'shuffle' && widget.onPlayNamed != null)) {
        if (action == 'shuffle') result.shuffle();
        final label = [
          homeMixTitle(context, name),
          if (homeMixType(name) == 'artists' && artist != null) artist!,
          if (useYears) '${range.start.round()} – ${range.end.round()}',
          if (chosen.isNotEmpty) chosen.join(', '),
        ].join(' · ');
        if (widget.onPlayNamed != null) {
          await widget.onPlayNamed!(result, 0, label);
        } else {
          await widget.onPlay(result, 0);
        }
      } else {
        await widget.onAction(action, result);
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: UiText(
              isTopMix(name)
                  ? 'Não há dados para este mix. Ouça músicas ou confira as integrações.'
                  : 'Não foi possível criar o mix. Confira os filtros.',
            ),
          ),
        );
      }
    }
  }

  Widget menu(List<Track> values, {String? mixName, String? artistName}) {
    if (mixName != null &&
        {'artists', 'artist_radio'}.contains(homeMixType(mixName))) {
      return PopupMenuButton<String>(
        tooltip: ui(context, 'Selection actions'),
        onSelected: (action) => configureMix(mixName, values, action: action),
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'play', child: UiText('Play')),
          PopupMenuItem(value: 'preview', child: UiText('Preview selection')),
          PopupMenuItem(value: 'regenerate', child: UiText('Regenerate')),
          PopupMenuItem(value: 'save', child: UiText('Save as playlist')),
        ],
      );
    }
    return PopupMenuButton<String>(
      tooltip: ui(context, 'Ações da seleção'),
      onSelected: (v) =>
          artistName != null && (v == 'artist_mix' || v == 'artist_radio')
          ? widget.onArtistSelection?.call(
              artistName,
              v == 'artist_radio',
              derivedLists['values'] ?? widget.tracks,
              'preview',
            )
          : v == 'mix_size'
          ? configureMixSize()
          : mixName != null
          ? configureMix(mixName, values, action: v)
          : widget.onAction(v, List.of(values)),
      itemBuilder: (_) => [
        if (artistName != null && widget.onArtistSelection != null) ...[
          const PopupMenuItem(value: 'artist_mix', child: UiText('Artist mix')),
          const PopupMenuItem(
            value: 'artist_radio',
            child: UiText('Artist radio'),
          ),
        ],
        if (mixName != null)
          const PopupMenuItem(
            value: 'mix_size',
            child: UiText('Tamanho dos mixes'),
          ),
        const PopupMenuItem(value: 'play', child: UiText('Reproduzir')),
        if (mixName == null && artistName == null)
          const PopupMenuItem(
            value: 'mix',
            child: UiText('Iniciar mix a partir deste item'),
          ),
        if (mixName == null && artistName == null)
          const PopupMenuItem(
            value: 'radio',
            child: UiText('Iniciar rádio a partir deste item'),
          ),
        const PopupMenuItem(
          value: 'shuffle',
          child: UiText('Reproduzir aleatoriamente'),
        ),
        const PopupMenuItem(value: 'next', child: UiText('Tocar a seguir')),
        const PopupMenuItem(value: 'queue', child: UiText('Adicionar à fila')),
        const PopupMenuItem(
          value: 'save',
          child: UiText('Salvar seleção como playlist'),
        ),
        const PopupMenuItem(
          value: 'offline',
          child: UiText('Disponibilizar offline'),
        ),
      ],
    );
  }

  /// Sections whose own look replaces the plain grid.
  Widget? ownLook(
    String key,
    List<HomeEntry> entries,
    String title,
    List<Widget> actions, {
    required VoidCallback onPlayAll,
  }) {
    if (homeSectionMode(widget.settings, key) != 'grid' || entries.isEmpty) {
      return null;
    }
    final link = actions.isEmpty
        ? null
        : Row(mainAxisSize: MainAxisSize.min, spacing: 8, children: actions);
    switch (key) {
      case 'favorite_tracks':
        return LovedPanel(
          title: ui(context, title),
          entries: entries,
          onPlayAll: onPlayAll,
          end: link,
        );
      case 'most_played_artists':
        return RankCard(
          title: ui(context, title),
          tone: tealTone,
          entries: entries,
          end: link,
        );
      case 'discover_albums' || 'discover_artists':
        final artists = key == 'discover_artists';
        return LayoutBuilder(
          builder: (context, box) => CardCarousel(
            width: box.maxWidth,
            least: 250,
            most: 420,
            height: (artists ? 260 : 240) * letterGrowth(context),
            heading: (arrows) => HomeTitle(
              title,
              actions: [...actions, if (arrows != null) arrows],
            ),
            cards: [
              for (final (i, entry) in entries.indexed)
                PictureCard(entry, tone: toneAt(context, i + (artists ? 7 : 5))),
            ],
          ),
        );
      default:
        return null;
    }
  }

  Widget sectionFrame(String key, Widget child) => Padding(
    key: ValueKey('home.section.$key'),
    padding: EdgeInsets.only(top: sectionSpacing),
    child: child,
  );

  Widget nothingYet(String key) => sectionFrame(
    key,
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HomeTitle(allHomeSections[key]!),
        const UiText('No items available for this section yet.'),
      ],
    ),
  );

  Widget section(String key, List<Track> values) {
    if (values.isEmpty) {
      if (!homeSections.containsKey(key)) return const SizedBox.shrink();
      return nothingYet(key);
    }
    final limit = widget.settings
        .visualNumber(
          'home_count_$key',
          widget.settings.visualNumber(
            key.startsWith('favorite_') ? 'home_count_favorites' : 'home_count',
            12,
          ),
        )
        .round();
    final tracks = values.take(limit).toList();
    final mode = homeSectionMode(widget.settings, key);
    void play(int i) => widget.onPlay(values, i);
    final entries = [
      for (final (i, t) in tracks.indexed)
        HomeEntry(
          title: t.title,
          subtitle: t.artistNames.join('; '),
          // In "Favorite songs" the heart would be on every cover.
          picture: TrackCover(
            track: t,
            rounded: false,
            indicators: key != 'favorite_tracks',
          ),
          menu: widget.trackActions(t),
          trailing: clock(t.duration),
          value: widget.index.plays(t),
          drag: (child) =>
              AlbumQueueDrag(tracks: [t], title: t.title, child: child),
          onTap: () => play(i),
          onPlay: () => play(i),
        ),
    ];
    final actions = [
      if (values.length > tracks.length || mode.startsWith('carousel'))
        TextButton(
          onPressed: () => all(allHomeSections[key]!, values),
          child: const UiText('Ver tudo'),
        ),
      if (mode.startsWith('carousel'))
        ...homeCarouselButtons(context, carouselKey(key)),
    ];
    final own = ownLook(
      key,
      entries,
      allHomeSections[key]!,
      actions,
      onPlayAll: () => play(0),
    );
    return sectionFrame(
      key,
      own ??
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              HomeTitle(allHomeSections[key]!, actions: actions),
              HomeEntries(
                mode: mode,
                entries: entries,
                carouselKey: carouselKey(key),
                columns: const ['Álbum', 'Duração', 'Reproduções'],
                cells: (i) => [
                  tracks[i].album,
                  ui(context, catalogTime(tracks[i].duration)),
                  '${widget.index.plays(tracks[i])}',
                ],
              ),
            ],
          ),
    );
  }

  Widget collectionSection(String key, List<CatalogGroup> groups, String type) {
    final mode = homeSectionMode(widget.settings, key);
    final quick = key == 'quick_picks';
    final count = quick
        ? homeSectionCount(widget.settings, key).round()
        : widget.settings.visualNumber('home_count_$key', 12).round();
    void open(CatalogGroup group) {
      widget.onExplore(type, group);
      setState(() => exploring = true);
    }

    final albums = type == 'albums';
    // The short cards of Quick picks play on a click.
    final playing = quick && (homeCompactItem(mode) || homeListMode(mode));
    final shown = groups.take(count).toList();
    final entries = [
      for (final group in shown)
        HomeEntry(
          title: group.name,
          subtitle: albums
              ? group.tracks.first.albumArtistNames.join('; ')
              : uiCount(context, group.tracks.length, 'faixa', 'faixas'),
          round: !albums,
          value: key == 'most_played_artists'
              ? group.tracks.fold(0, (sum, t) => sum + widget.index.plays(t))
              : 0,
          picture: albums
              ? TrackCover(
                  album: true,
                  rounded: false,
                  track: group.tracks.firstWhere(
                    (t) => t.hasArtwork,
                    orElse: () => group.tracks.first,
                  ),
                )
              : ArtistPortrait(
                  artist: group.name,
                  fallbackTrack: group.tracks
                      .where((t) => t.hasArtwork)
                      .firstOrNull,
                  enabled: widget.settings.visualBool('artist_photos'),
                  cachedOnly: widget.settings.visualBool(
                    'offline_only',
                    fallback: false,
                  ),
                ),
          menu: menu(group.tracks, artistName: albums ? null : group.name),
          drag: albums
              ? (child) => AlbumQueueDrag(
                  tracks: group.tracks,
                  title: group.name,
                  child: child,
                )
              : null,
          onTap: () => playing ? widget.onPlay(group.tracks, 0) : open(group),
          onPlay: () => widget.onPlay(group.tracks, 0),
        ),
    ];
    final actions = [
      if (key == 'favorite_artists')
        RoundedSelect(
          child: DropdownButton<String>(
            borderRadius: BorderRadius.circular(16),
            value: type,
            items: const [
              DropdownMenuItem(value: 'artists', child: UiText('Artists')),
              DropdownMenuItem(
                value: 'albumArtists',
                child: UiText('Album artists'),
              ),
            ],
            onChanged: (value) async {
              if (value != null) {
                await widget.settings.updateVisual('home_artist_role', value);
                if (mounted) setState(() {});
              }
            },
          ),
        ),
      if (groups.length > shown.length || mode.startsWith('carousel'))
        if (groups.isNotEmpty)
          TextButton(
            onPressed: () => open(
              CatalogGroup(
                'home:$key',
                ui(context, allHomeSections[key]!),
                groups.expand((g) => g.tracks).toList(),
              ),
            ),
            child: const UiText('Ver tudo'),
          ),
      if (mode.startsWith('carousel') && groups.isNotEmpty)
        ...homeCarouselButtons(context, carouselKey(key)),
    ];
    final own = ownLook(
      key,
      entries,
      allHomeSections[key]!,
      actions,
      onPlayAll: () =>
          widget.onPlay([for (final g in shown) ...g.tracks], 0),
    );
    return sectionFrame(
      key,
      own ??
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              HomeTitle(allHomeSections[key]!, actions: actions),
              if (groups.isEmpty)
                const UiText('No items available for this section yet.')
              else if (quick && mode == 'compact_cards_grid')
                quickPickGrid(entries)
              else
                HomeEntries(
                  mode: mode,
                  entries: entries,
                  carouselKey: carouselKey(key),
                ),
            ],
          ),
    );
  }

  /// The next tracks, as many whole rows as the card fits, spread so the
  /// space above and below the list is the same.
  Widget upNextColumn(List<Track> tracks) => LayoutBuilder(
    key: const ValueKey('home.continue.upNext'),
    builder: (context, box) {
      final scale = MediaQuery.textScalerOf(context).scale(1);
      final row = max(44.0, 40 * scale);
      final room = box.maxHeight - 24 * scale - 12;
      final fits = ((room + 8) / (row + 8)).floor().clamp(1, 8);
      final shown = tracks.take(fits).toList();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          UiText(
            'A seguir',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(height: 1.2),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: Column(
              mainAxisAlignment: shown.length < fits
                  ? MainAxisAlignment.start
                  : MainAxisAlignment.spaceBetween,
              spacing: 8,
              children: [
                for (final next in shown)
                  SizedBox(height: row, child: upNextRow(next)),
              ],
            ),
          ),
        ],
      );
    },
  );

  Widget upNextRow(Track next) => Row(
    children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox.square(
          dimension: 44,
          child: TrackCover(track: next, indicators: false),
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              next.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(height: 1.3),
            ),
            Text(
              next.artist,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.3),
            ),
          ],
        ),
      ),
      if (next.duration > Duration.zero)
        Padding(
          padding: const EdgeInsets.only(left: 12),
          child: Text(
            '${next.duration.inMinutes}:${(next.duration.inSeconds % 60).toString().padLeft(2, '0')}',
            key: const ValueKey('home.upNext.duration'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
    ],
  );

  /// "Quick picks": big short cards, each one in a color. A click plays.
  Widget quickPickGrid(List<HomeEntry> entries) => LayoutBuilder(
    builder: (context, box) {
      final columns = box.maxWidth >= 1000
          ? 4
          : box.maxWidth >= 720
          ? 3
          : box.maxWidth >= 460
          ? 2
          : 1;
      final width =
          ((box.maxWidth - 16 * (columns - 1)) / columns).floorToDouble();
      return MediaCardSizeScope(
        value: 'Large',
        onChanged: (_) {},
        child: Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            for (final (i, entry) in entries.indexed)
              SizedBox(
                width: width,
                height: 104 * letterGrowth(context),
                child: entry.dragged(
                  CompactMediaCard(
                    artwork: entry.picture,
                    title: entry.title,
                    subtitle: entry.subtitle,
                    actions: const SizedBox.shrink(),
                    tone: toneAt(context, i),
                    onTap: entry.onTap,
                    onPlay: entry.onPlay,
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );

  String greeting() {
    final hour = DateTime.now().hour;
    return hour < 12
        ? 'Bom dia'
        : hour < 18
        ? 'Boa tarde'
        : 'Boa noite';
  }

  Widget keepListening(List<Track> visible) {
    final track = widget.resumeTrack;
    final available =
        widget.onResume != null &&
        (track == null || visible.any((t) => t.id == track.id));
    final colors = Theme.of(context).colorScheme;
    final ink = colors.onPrimary;
    final playLabel = widget.resumePlaying ? 'Pausar' : 'Reproduzir';
    final playIcon = widget.resumePlaying ? Icons.pause : Icons.play_arrow;
    Widget tag(Widget child, Color background) => DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(14),
      ),
      child: SizedBox(
        height: 28,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Center(widthFactor: 1, child: child),
        ),
      ),
    );
    final hero = Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      elevation: 0,
      color: colors.primary,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(32)),
      child: InkWell(
        onTap: widget.onNowPlaying,
        child: Stack(
          // The same room above and below when the card is taller.
          alignment: AlignmentDirectional.centerStart,
          children: [
            Positioned(
              right: -90,
              top: -90,
              child: Container(
                width: 320,
                height: 320,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: .30),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(32),
              child: LayoutBuilder(
                builder: (context, space) {
                  final narrow = space.maxWidth < 520;
                  final size = narrow ? 96.0 : 236.0;
                  final cover = Transform.rotate(
                    angle: narrow ? 0 : -0.052,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(22),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x73000000),
                            blurRadius: 44,
                            offset: Offset(0, 22),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(22),
                        child: SizedBox.square(
                          dimension: size,
                          child: TrackCover(track: track, indicators: false),
                        ),
                      ),
                    ),
                  );
                  final details = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          tag(
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const MtIcon(
                                  Icons.bar_chart,
                                  size: 14,
                                  color: Color(0xffff5b4a),
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: UiText(
                                  'Ouvindo agora',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                ),
                              ],
                            ),
                            const Color(0xff16140f),
                          ),
                          if (track != null && track.format.isNotEmpty)
                            tag(
                              Text(
                                track.format.toUpperCase(),
                                style: TextStyle(
                                  color: ink,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              ink.withValues(alpha: .12),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Text(
                        track?.title ??
                            widget.resumeTitle ??
                            ui(context, 'Sessão atual'),
                        maxLines: narrow ? 2 : 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: MtDesign.headingFont,
                          fontWeight: FontWeight.w700,
                          fontSize: narrow ? 28 : 52,
                          height: narrow ? 1.1 : 1.04,
                          letterSpacing: -.02 * (narrow ? 28 : 52),
                          color: ink,
                        ),
                      ),
                      if (track != null) ...[
                        const SizedBox(height: 14),
                        Text(
                          track.artist +
                              (track.album.isEmpty ? '' : ' · ${track.album}') +
                              (track.year == null ? '' : ' · ${track.year}'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 17,
                            color: ink.withValues(alpha: .78),
                          ),
                        ),
                      ],
                      if (!available)
                        const UiText('Start a track to keep listening here.'),
                      if (!narrow) ...[
                        const SizedBox(height: 18),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xff16140f),
                                foregroundColor: Colors.white,
                                minimumSize: const Size(0, 48),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 24,
                                ),
                              ),
                              onPressed: available ? widget.onResume : null,
                              icon: MtIcon(playIcon, size: 20),
                              label: UiText(playLabel),
                            ),
                            if (available && widget.onLyrics != null)
                              OutlinedButton.icon(
                                key: const ValueKey('home.continue.lyrics'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: ink,
                                  side: BorderSide(
                                    color: ink.withValues(alpha: .5),
                                  ),
                                  minimumSize: const Size(0, 48),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 20,
                                  ),
                                ),
                                onPressed: widget.onLyrics,
                                icon: const MtIcon(Icons.lyrics, size: 18),
                                label: const UiText('Ver letra'),
                              ),
                          ],
                        ),
                      ],
                    ],
                  );
                  return Row(
                    children: [
                      cover,
                      SizedBox(width: narrow ? 16 : 32),
                      Expanded(child: details),
                      if (narrow) ...[
                        const SizedBox(width: 12),
                        IconButton.filled(
                          style: IconButton.styleFrom(
                            backgroundColor: const Color(0xff16140f),
                            foregroundColor: Colors.white,
                          ),
                          tooltip: ui(context, playLabel),
                          onPressed: available ? widget.onResume : null,
                          icon: MtIcon(playIcon),
                        ),
                      ],
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
    return Padding(
      key: const ValueKey('home.section.continue'),
      padding: EdgeInsets.only(top: sectionSpacing),
      child: LayoutBuilder(
        builder: (context, space) {
          final scale = MediaQuery.textScalerOf(context).scale(1);
          if (space.maxWidth < 1000 * scale ||
              !available ||
              widget.upNext.isEmpty) {
            return hero;
          }
          return SizedBox(
            // Cover (236) plus 32 around it; larger texts make it grow.
            height: 64 + max(236.0, 204 * scale),
            child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: 70, child: hero),
              const SizedBox(width: 20),
              Expanded(
                flex: 30,
                child: Card(
                  margin: EdgeInsets.zero,
                  elevation: 0,
                  color: Theme.of(context).cardColor,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(32),
                    side: BorderSide(color: colors.outlineVariant),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: upNextColumn(widget.upNext),
                  ),
                ),
              ),
            ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (exploring) {
      return Column(
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () {
                widget.onExplore('songs', null);
                setState(() => exploring = false);
              },
              icon: const MtIcon(Icons.arrow_back),
              label: const UiText('Voltar ao início'),
            ),
          ),
          Expanded(child: widget.library),
        ],
      );
    }
    if (widget.tracks.isEmpty && widget.firstRun) {
      return FirstRunGuide(
        settings: widget.settings,
        onAddSource: widget.onAddSource,
      );
    }
    if (widget.tracks.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const UiText(
              'Sua biblioteca reunida em um só lugar',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: widget.onAddSource,
              icon: const MtIcon(Icons.add),
              label: const UiText('Adicionar fonte'),
            ),
          ],
        ),
      );
    }
    final currentSignature = snapshotKey;
    final eligibleIds = widget.tracks
        .where(
          (t) =>
              !t.libraryHidden &&
              (quickFilter != 'offline' || widget.index.offline.contains(t.id)),
        )
        .map((t) => t.id)
        .toSet();
    bool reusable(HomeData data) =>
        data.lists['values']!.every((t) => eligibleIds.contains(t.id));
    if (displayedScope != snapshotScope ||
        (derivedLists.isNotEmpty &&
            !derivedLists['values']!.every(
              (t) => eligibleIds.contains(t.id),
            ))) {
      derivedLists = {};
      mixes = {};
      exploreGroups = [];
      preparedCollections = {};
      derivedSignature = '';
    }
    displayedScope = snapshotScope;
    final saved = widget.memory?[currentSignature];
    if (derivedSignature != currentSignature && saved != null) {
      homeGeneration++;
      derivedSignature = currentSignature;
      derivedLists = saved.lists;
      mixes = saved.mixes;
      exploreGroups = saved.explore;
      preparedCollections = saved.collections;
    }
    // Reuse the latest compatible view while preparing its replacement.
    // Removed/hidden tracks and other filter scopes must never leak back in.
    if (derivedLists.isEmpty && widget.memory?.isNotEmpty == true) {
      final compatible = widget.memory!.entries.where(
        (entry) =>
            entry.key.startsWith('$snapshotScope:') && reusable(entry.value),
      );
      if (compatible.isNotEmpty) {
        final previous = compatible.last.value;
        derivedLists = previous.lists;
        mixes = previous.mixes;
        exploreGroups = previous.explore;
        preparedCollections = previous.collections;
      }
    }
    final background = widget.tracks.length > 1000 || derivedLists.isNotEmpty;
    if (background && derivedSignature != currentSignature) {
      if (pendingHomeSignature != currentSignature) {
        pendingHomeSignature = currentSignature;
        homeError = null;
        final request = ++homeGeneration;
        final work = (
          index: widget.index,
          tracks: widget.tracks,
          quick: quickFilter,
          limit: widget.settings.visualNumber('home_mix_size', 20).round(),
          lastfm: widget.lastfmMix != null,
        );
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          if (!mounted || request != homeGeneration) return;
          Future<HomeData>? job;
          try {
            await Future<void>.delayed(const Duration(milliseconds: 180));
            if (!mounted || request != homeGeneration) return;
            final active = activeHomeWork;
            if (active != null) {
              try {
                await active;
              } catch (_) {}
            }
            if (!mounted || request != homeGeneration) return;
            final sections = homeSectionsShown(widget.settings).toSet();
            Future<HomeData> prepare() =>
                compute(prepareSelectedHome, (work, sections));
            final shared = widget.jobs;
            job = shared == null
                ? prepare()
                : shared.putIfAbsent(
                    currentSignature,
                    () => prepare().whenComplete(() {
                      shared.remove(currentSignature);
                    }),
                  );
            activeHomeWork = job;
            final result = keepDailyMixes(await job);
            // Navigation may unmount this page, but the completed snapshot is
            // still reusable under its exact data/filter key on the next visit.
            final memory = widget.memory;
            if (memory != null) {
              memory[currentSignature] = result;
              while (memory.length > 4) {
                memory.remove(memory.keys.first);
              }
            }
            if (!mounted || request != homeGeneration) return;
            setState(() {
              derivedSignature = currentSignature;
              derivedLists = result.lists;
              mixes = result.mixes;
              exploreGroups = result.explore;
              preparedCollections = result.collections;
            });
          } catch (_) {
            if (mounted && request == homeGeneration) {
              setState(
                () => homeError =
                    'Não foi possível preparar o início. Tente novamente.',
              );
            }
          } finally {
            if (identical(activeHomeWork, job)) activeHomeWork = null;
          }
        });
      }
      if (derivedLists.isEmpty) {
        final initial = prepareHome(
          (
            index: widget.index,
            tracks: widget.tracks,
            quick: quickFilter,
            limit: widget.settings.visualNumber('home_mix_size', 20).round(),
            lastfm: widget.lastfmMix != null,
          ),
          sections: homeSectionsShown(widget.settings).toSet(),
          lightweight: true,
        );
        derivedLists = initial.lists;
      }
    }
    if (!background && derivedSignature != currentSignature) {
      final result = keepDailyMixes(prepareHome((
        index: widget.index,
        tracks: widget.tracks,
        quick: quickFilter,
        limit: widget.settings.visualNumber('home_mix_size', 20).round(),
        lastfm: widget.lastfmMix != null,
      ), sections: homeSectionsShown(widget.settings).toSet()));
      derivedSignature = currentSignature;
      derivedLists = result.lists;
      mixes = result.mixes;
      exploreGroups = result.explore;
      preparedCollections = result.collections;
      final memory = widget.memory;
      if (memory != null) {
        memory[currentSignature] = result;
        while (memory.length > 2) {
          memory.remove(memory.keys.first);
        }
      }
    }
    final values = derivedLists['values']!,
        recent = derivedLists['recent']!,
        history = derivedLists['history']!,
        popular = derivedLists['popular']!;
    final visibleIds = values.map((t) => t.id).toSet();
    final sections = homeSectionsShown(widget.settings);
    return ListView(
      padding: topPadding(context, dockPadding(context)),
      key: const PageStorageKey('home.content'),
      children: [
        if (homeError != null)
          TextButton(
            key: const ValueKey('home.retry'),
            onPressed: () => setState(() {
              homeError = null;
              pendingHomeSignature = null;
            }),
            child: UiText(homeError!),
          ),
        const SizedBox(height: 24),
        LayoutBuilder(
          builder: (context, constraints) {
            final heading = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                UiText(
                  greeting(),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: mtAccentText(context),
                  ),
                ),
                const SizedBox(height: 6),
                UiText(
                  'Sua música, em todo lugar',
                  style: homeHeadline(
                    context,
                    narrow: constraints.maxWidth < 700,
                  ),
                ),
              ],
            );
            final actions = <Widget>[
              if (constraints.maxWidth <
                  960 * MediaQuery.textScalerOf(context).scale(1))
                IconButton(
                  key: const ValueKey('home.customize'),
                  tooltip: ui(context, 'Personalizar início'),
                  onPressed: () => customizeHome(context, widget.settings),
                  icon: const MtIcon(Icons.tune),
                )
              else
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Tooltip(
                    message: ui(context, 'Personalizar início'),
                    child: OutlinedButton.icon(
                      key: const ValueKey('home.customize'),
                      onPressed: () => customizeHome(context, widget.settings),
                      icon: const MtIcon(Icons.tune, size: 18),
                      label: const UiText('Personalizar início'),
                    ),
                  ),
                ),
            ];
            if (constraints.maxWidth <
                700 * MediaQuery.textScalerOf(context).scale(1)) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  heading,
                  const SizedBox(height: 12),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    runSpacing: 8,
                    children: actions,
                  ),
                ],
              );
            }
            return Row(
              children: [
                Expanded(child: heading),
                ...actions,
              ],
            );
          },
        ),
        const SizedBox(height: 8),
        if (widget.activeFilters != null) widget.activeFilters!,
        if (derivedSignature != currentSignature && homeError == null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              children: [
                const SizedBox.square(
                  dimension: 16,
                  child: MtIcon(Icons.history, size: 16),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    uiFormat(
                      context,
                      'Atualizando seleções da biblioteca…',
                      'Updating library selections…',
                    ),
                  ),
                ),
              ],
            ),
          ),
        for (final key in sections) ...[
          MediaCardSizeScope.homeSection(
            widget.settings,
            key,
            key == 'numbers'
                ? widget.store == null
                      ? const SizedBox.shrink(
                          key: ValueKey('home.section.numbers'),
                        )
                      : Padding(
                          key: const ValueKey('home.section.numbers'),
                          padding: EdgeInsets.only(top: sectionSpacing),
                          child: WeekNumbers(
                            store: widget.store!,
                            trackCount: widget.tracks.length,
                            onStats: widget.onStats,
                            photos: widget.settings.visualBool('artist_photos'),
                            sampleOf: (artist) => widget.tracks
                                .where(
                                  (t) =>
                                      t.hasArtwork &&
                                      t.artistNames.contains(artist),
                                )
                                .firstOrNull,
                          ),
                        )
                : key == 'continue'
                ? keepListening(values)
                : (key == 'mixes')
                ? Padding(
                    key: ValueKey('home.section.$key'),
                    padding: EdgeInsets.only(top: sectionSpacing),
                    child: LayoutBuilder(
                      builder: (context, box) => MadeForYou(
                        width: box.maxWidth,
                        prefix: 'home.mixes',
                        mixes: {
                          for (final entry in orderedHomeMixes(
                                mixes,
                                widget.settings,
                              )
                              .entries
                              .map(
                                (entry) => MapEntry(entry.key, [
                                  for (final track in entry.value)
                                    if (visibleIds.contains(track.id)) track,
                                ]),
                              )
                              .where(
                                (e) =>
                                    e.value.isNotEmpty ||
                                    isTopMix(e.key) ||
                                    homeMixType(e.key) == 'artist_radio',
                              )
                              .take(
                                widget.settings
                                    .visualNumber('home_count_mixes', 12)
                                    .round(),
                              ))
                            entry.key: entry.value,
                        },
                        sampleOf: (name) => widget.tracks
                            .where(
                              (t) =>
                                  t.hasArtwork &&
                                  t.artistNames.contains(
                                    homeMixReference(name),
                                  ),
                            )
                            .firstOrNull,
                        menuOf: (name, tracks) =>
                            menu(tracks, mixName: name),
                        onPlay: configureMix,
                        buttons: [
                          RoundButton(
                            tooltip: 'Escolher modelos',
                            icon: Icons.dashboard_customize,
                            size: 40,
                            onPressed: () async {
                              await customizeHomeMixes(
                                context,
                                widget.settings,
                              );
                              if (mounted) setState(() {});
                            },
                          ),
                          RoundButton(
                            tooltip: 'Regenerar mixes',
                            icon: Icons.refresh,
                            size: 40,
                            onPressed: () => setState(regenerate),
                          ),
                        ],
                      ),
                    ),
                  )
                : (key == 'explore')
                ? Padding(
                    padding: EdgeInsets.only(top: sectionSpacing),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const HomeTitle('Explore sua biblioteca'),
                        HomeEntries(
                          mode: homeSectionMode(widget.settings, 'explore'),
                          entries: [
                            for (final item in exploreGroups.take(
                              widget.settings
                                  .visualNumber('home_count_explore', 12)
                                  .round(),
                            ))
                              HomeEntry(
                                title: item.$2.name,
                                subtitle: uiCount(
                                  context,
                                  item.$2.tracks.length,
                                  'faixa',
                                  'faixas',
                                ),
                                picture: TrackCover(
                                  rounded: false,
                                  indicators: false,
                                  track: item.$2.tracks.firstWhere(
                                    (t) => t.hasArtwork,
                                    orElse: () => item.$2.tracks.first,
                                  ),
                                ),
                                menu: menu(item.$2.tracks),
                                onTap: () {
                                  widget.onExplore(item.$1, item.$2);
                                  setState(() => exploring = true);
                                },
                                onPlay: () =>
                                    widget.onPlay(item.$2.tracks, 0),
                              ),
                          ],
                        ),
                      ],
                    ),
                  )
                : (key == 'favorite_playlists')
                ? HomeFavoritePlaylists(
                    settings: widget.settings,
                    store: widget.store,
                    playlists: widget.playlists,
                    tracks: values,
                    mode: homeSectionMode(widget.settings, key),
                    onOpen: widget.onPlaylist,
                    onPlay: widget.onPlay,
                    onPlayNamed: widget.onPlayNamed,
                    onAction: widget.onAction,
                  )
                : (preparedCollections.containsKey(key))
                ? collectionSection(
                    key,
                    key == 'favorite_artists' &&
                            widget.settings.visualChoice(
                                  'home_artist_role',
                                  'albumArtists',
                                ) ==
                                'albumArtists'
                        ? preparedCollections['favorite_album_artists']!
                        : preparedCollections[key]!,
                    key.endsWith('albums') || key == 'quick_picks'
                        ? 'albums'
                        : key == 'favorite_artists'
                        ? widget.settings.visualChoice(
                            'home_artist_role',
                            'albumArtists',
                          )
                        : 'artists',
                  )
                : section(key, switch (key) {
                    'again' || 'history' => history,
                    'recent' => recent,
                    'favorite_tracks' =>
                      values
                          .where((t) => widget.index.favorites.contains(t.id))
                          .toList(),
                    'popular' => popular,
                    'offline' =>
                      values
                          .where((t) => widget.index.offline.contains(t.id))
                          .toList(),
                    _ => [],
                  }),
          ),
        ],
        if (history.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: UiText(
              'Ouça músicas para preencher o histórico e as seções Mais ouvidos e Ouça novamente.',
            ),
          ),
        // Room for the floating player, so the last section is not covered.
        const SizedBox(height: 24),
      ],
    );
  }
}

/// "This week in numbers": four tiles from the listening history.
class WeekNumbers extends StatefulWidget {
  const WeekNumbers({
    super.key,
    required this.store,
    required this.trackCount,
    this.onStats,
    this.photos = true,
    this.sampleOf,
  });

  /// Artist photos are on in Settings; a song lends its cover otherwise.
  final bool photos;
  final Track? Function(String artist)? sampleOf;
  final LibraryStore store;
  final int trackCount;
  final VoidCallback? onStats;
  @override
  State<WeekNumbers> createState() => _WeekNumbersState();
}

class _WeekNumbersState extends State<WeekNumbers> {

  String hours(int ms) {
    final minutes = ms ~/ 60000;
    return minutes < 60
        ? '$minutes min'
        : '${minutes ~/ 60} h ${(minutes % 60).toString().padLeft(2, '0')} min';
  }

  /// The days of the week, one color each.
  static const _days = [
    Color(0xffff8273),
    Color(0xfff2c14e),
    Color(0xffb7e07a),
    Color(0xffc9b6ff),
    Color(0xffffa294),
    Color(0xff7fd1c4),
    Color(0xffffb3d1),
  ];

  @override
  Widget build(
    BuildContext context,
  ) => RememberedBuilder<Map<String, Object?>>(
    reads: widget.store.remembered,
    name: 'home.numbers',
    version: '${widget.store.historyVersion}|${DateTime.now().day}',
    load: widget.store.weekNumbers,
    builder: (context, value) {
      final data = value ?? const <String, Object?>{};
      final week = (data['week_ms'] as num?)?.toInt() ?? 0;
      final previous = (data['previous_ms'] as num?)?.toInt() ?? 0;
      final diff = week - previous;
      final top = data['top_artist'] as String?;
      final plays = (data['top_plays'] as num?)?.toInt() ?? 0;
      final streak = (data['streak'] as num?)?.toInt() ?? 0;
      final days = (data['days'] as List?)?.cast<int>() ?? const <int>[];
      final night = nightTone(context), accent = accentTone(context);
      Widget number(String id, Tone tone, String title, String detail, int n) =>
          VividCard(
            key: ValueKey('home.numbers.$id'),
            tone: tone,
            radius: 32,
            onTap: widget.onStats,
            children: [
              Positioned(
                left: 22,
                right: 16,
                top: 22,
                child: CardHeading(
                  title,
                  tone: tone,
                  size: 22,
                  detail: detail,
                  detailSize: 13,
                ),
              ),
              Positioned(
                left: 20,
                right: 16,
                bottom: 14,
                child: BigNumber(thousands(context, n), 78, tone.ink),
              ),
            ],
          );
      return Column(
        key: const ValueKey('home.numbers'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HomeTitle(
            'Esta semana em números',
            actions: [
              if (widget.onStats != null)
                TextButton(
                  onPressed: widget.onStats,
                  child: const UiText('Abrir estatísticas'),
                ),
            ],
          ),
          LayoutBuilder(
            builder: (context, box) {
              final columns = box.maxWidth >= 1000
                  ? 6
                  : box.maxWidth >= 560
                  ? 4
                  : 2;
              return VividGrid(
                columns: columns,
                row: 224,
                places: flowPlaces(columns, const [2, 2, 1, 1]),
                children: [
                  VividCard(
                    key: const ValueKey('home.numbers.week'),
                    tone: night,
                    onTap: widget.onStats,
                    children: [
                      Positioned(
                        left: 28,
                        right: 28,
                        top: 24,
                        bottom: 24,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            BigNumber(hours(week), 40, night.ink),
                            const SizedBox(height: 8),
                            Text(
                              '${ui(context, 'Ouvido esta semana')} · ${diff >= 0 ? '+' : '−'}${hours(diff.abs())} ${ui(context, 'vs semana passada')}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 14, color: night.ink),
                            ),
                            const SizedBox(height: 14),
                            Expanded(child: WeekBars(days, _days)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  VividCard(
                    key: const ValueKey('home.numbers.artist'),
                    tone: accent,
                    onTap: widget.onStats,
                    art: [
                      if (top != null)
                        Positioned(
                          right: -34,
                          top: -20,
                          child: RingPicture(
                            size: 264,
                            tone: accent,
                            share: .5,
                            child: ArtistPortrait(
                              artist: top,
                              enabled: widget.photos,
                              fallbackTrack: widget.sampleOf?.call(top),
                            ),
                          ),
                        ),
                    ],
                    children: [
                      Positioned(
                        left: 28,
                        top: 26,
                        right: top == null ? 28 : 200,
                        child: CardHeading(
                          top ?? '—',
                          tone: accent,
                          size: 34,
                          detail:
                              '${ui(context, 'Artista do ano')}\n${uiCount(context, plays, 'reprodução', 'reproduções')}',
                        ),
                      ),
                    ],
                  ),
                  number(
                    'streak',
                    amberTone,
                    ui(context, 'Sequência'),
                    ui(context, 'dias seguidos ouvindo'),
                    streak,
                  ),
                  number(
                    'tracks',
                    tealTone,
                    ui(context, 'Músicas na biblioteca'),
                    ui(context, 'na sua coleção'),
                    widget.trackCount,
                  ),
                ],
              );
            },
          ),
        ],
      );
    },
  );
}

/// Seven bars, the last one today.
class WeekBars extends StatelessWidget {
  const WeekBars(this.values, this.colors, {super.key});
  final List<int> values;
  final List<Color> colors;
  @override
  Widget build(BuildContext context) {
    final most = values.fold(0, max);
    if (most == 0) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, box) => Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        spacing: 10,
        children: [
          for (final (i, value) in values.indexed)
            Expanded(
              child: Container(
                height: max(8, box.maxHeight * value / most),
                decoration: BoxDecoration(
                  color: colors[i % colors.length],
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

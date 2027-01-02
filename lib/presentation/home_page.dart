import 'vivid_dialog.dart';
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

import 'dart:async';

import 'ui_language.dart';
import 'home_mix_picker.dart';
import '../application/mood_mixes.dart';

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
import 'page_wait.dart';
import 'past_queues_view.dart';
import 'first_run_guide.dart';
import 'home_editor.dart';
import 'home_tiles.dart';
import '../sources/source_health.dart';
import 'home_month.dart';
import 'made_for_you.dart';
import 'palette.dart';
import 'vivid.dart';
import 'vivid_rows.dart';

export 'home_editor.dart' show customizeHome;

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
/// Sections of 5.0.1, which the lists saved before do not name.
const newHomeSections = {
  'unfinished': 'Continuar ouvindo',
  // Of 5.1: only in the first days of a month.
  'month': 'O mês em música',
};
final allHomeSections = {
  ...legacyHomeSections,
  ...homeSections,
  ...newHomeSections,
};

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
  if (!settings.visualBool('home_month', fallback: true)) {
    values.remove('month');
  } else if (!values.contains('month')) {
    values.insert(0, 'month');
  }
  if (!settings.visualBool('home_unfinished', fallback: true)) {
    values.remove('unfinished');
  } else if (!values.contains('unfinished')) {
    // The queues left before their end come right after the current one.
    final after = values.indexOf('continue');
    if (after >= 0) values.insert(after + 1, 'unfinished');
  }
  final quick = settings.visualBool('home_quick_picks', fallback: true);
  if (!quick) {
    values.remove('quick_picks');
  } else if (!values.contains('quick_picks')) {
    final after = values.indexOf('continue');
    if (after >= 0) {
      final next = values.indexOf('unfinished') == after + 1;
      values.insert(after + (next ? 2 : 1), 'quick_picks');
    }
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
                    round: entry.round,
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
  // The place kept is the one of the page around it.
  final controller = ScrollController(keepScrollOffset: false);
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

/// Where the mixes prepared by Discover wait for Home.
const discoverMixesKey = 'discover';

/// Sections that change with what is played. The others only change with the
/// library, with what is loved or when asked to.
const _playedSections = {
  'history',
  'again',
  'popular',
  'quick_picks',
  'most_played_artists',
};

/// What is read from the whole library, once for each list of songs. Leaving
/// Home and coming back does not read it again.
class _LibraryNotes {
  _LibraryNotes(List<Track> tracks)
    : length = tracks.length,
      ids = {
        for (final t in tracks)
          if (!t.libraryHidden) t.id,
      };
  static final _of = Expando<_LibraryNotes>();
  static _LibraryNotes of(List<Track> tracks) {
    final kept = _of[tracks];
    return kept != null && kept.length == tracks.length
        ? kept
        : _of[tracks] = _LibraryNotes(tracks);
  }

  final int length;
  final Set<String> ids;
  final samples = <String, Track?>{};
}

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
    this.playsKey = '',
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

  /// Changes when a song was played, and nothing else of the library did.
  final String playsKey;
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
  /// Only what plays without the internet is a choice for the whole app
  /// (Settings, Storage), and the tracks already come filtered by it.
  static const quickFilter = 'all';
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
  /// The same whatever was played since.
  String get libraryKey => '$snapshotScope:$dataSignature';
  String get snapshotKey => '$libraryKey:${widget.playsKey}';
  String? displayedScope;
  String derivedSignature = '', derivedLibrary = '';

  /// The filters and sections that what is on the screen was made for.
  String derivedScope = '';
  Map<String, List<Track>> derivedLists = {};
  List<(String, CatalogGroup)> exploreGroups = [];
  Map<String, List<CatalogGroup>> preparedCollections = {};
  String? pendingHomeSignature, homeError;
  int homeGeneration = 0;
  Future<HomeData>? activeHomeWork;

  /// The rest of Home is there already; the mixes take longer.
  bool waitingMixes = false;

  // Home is built again each time a song starts, plays or pauses. What needs
  // the whole library is worked out once for each list, not in every build.
  List<Track>? _checked, _visibleOf;
  Set<String>? _checkedIds;
  Set<String> _visible = {};
  (List<Track>, Set<String>, int, List<Track>)? _loved;

  Set<String> get eligibleIds {
    final ids = _LibraryNotes.of(widget.tracks).ids;
    if (!identical(ids, _checkedIds)) {
      _checkedIds = ids;
      _checked = null;
    }
    return ids;
  }

  /// Every song of [values] is still in the library.
  bool stillHere(List<Track> values) {
    final ids = eligibleIds;
    if (identical(values, _checked)) return true;
    if (!values.every((t) => ids.contains(t.id))) return false;
    _checked = values;
    return true;
  }

  Set<String> visibleOf(List<Track> values) {
    if (!identical(values, _visibleOf)) {
      _visibleOf = values;
      _visible = {for (final t in values) t.id};
    }
    return _visible;
  }

  /// The favorite songs of [values].
  List<Track> lovedOf(List<Track> values) {
    final ids = widget.index.favorites;
    if (_loved case (final from, final by, final count, final found)
        when identical(from, values) &&
            identical(by, ids) &&
            count == ids.length) {
      return found;
    }
    final found = [
      for (final t in values)
        if (ids.contains(t.id)) t,
    ];
    _loved = (values, ids, ids.length, found);
    return found;
  }

  /// A song with a cover that credits [artist], to stand for it.
  Track? sampleOf(String artist) {
    if (artist.isEmpty) return null;
    return _LibraryNotes.of(widget.tracks).samples.putIfAbsent(artist, () {
      // The names are pieces of these texts; only then are they taken apart.
      bool named(Track t) =>
          t.artist.contains(artist) ||
          t.albumArtist.contains(artist) ||
          t.artists.any((a) => a.contains(artist)) ||
          t.albumArtists.any((a) => a.contains(artist));
      for (final t in widget.tracks) {
        if (t.hasArtwork && named(t) && t.creditedArtists.contains(artist)) {
          return t;
        }
      }
      return null;
    });
  }

  @override
  void dispose() {
    homeGeneration++;
    MoodMixes.shared?.removeListener(_moodsCame);
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    regenerate(refresh: false);
    MoodMixes.shared?.addListener(_moodsCame);
  }

  void _moodsCame() {
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(covariant HomePage old) {
    super.didUpdateWidget(old);
    if (dataSignature != signature) {
      regenerate(refresh: false);
    } else if (old.playsKey != widget.playsKey) {
      // Whatever was being prepared answers for the songs of before.
      pendingHomeSignature = null;
    }
  }

  /// Mixes, radios and suggestions stay the same while the app is open. New
  /// ones come with the refresh button or when the app is opened again: what
  /// was played and the sections that are shown do not change them.
  HomeData keepDailyMixes(HomeData data) {
    final store = widget.dailyMixes;
    if (store == null) return data;
    final key = jsonEncode([
      widget.mixKey,
      widget.cacheScope,
      widget.settings.visualNumber('home_mix_size', 20).round(),
      widget.lastfmMix != null,
    ]);
    const suggestions = [
      'discover_albums',
      'discover_artists',
      'discover_album_artists',
    ];
    final kept = store[key];
    // Discover may have prepared the mixes before Home opened.
    final before = kept?.mixes ?? store[discoverMixesKey]?.mixes ?? const {};
    // The songs of now, with what was corrected in them.
    final now = widget.index.byId;
    List<Track> fresh(List<Track> tracks) => [
      for (final t in tracks) ?now[t.id],
    ];
    CatalogGroup? again(CatalogGroup g) {
      final tracks = fresh(g.tracks);
      return tracks.isEmpty ? null : CatalogGroup(g.id, g.name, tracks);
    }

    // A section that was not shown before has nothing kept.
    final result = (
      lists: data.lists,
      mixes: before.isEmpty
          ? data.mixes
          : {
              for (final MapEntry(key: name, value: tracks) in before.entries)
                name: fresh(tracks),
            },
      explore: kept == null || kept.explore.isEmpty
          ? data.explore
          : [
              for (final (type, g) in kept.explore)
                if (again(g) case final left?) (type, left),
            ],
      albums: data.albums,
      collections: {
        ...data.collections,
        for (final name in suggestions)
          if (kept?.collections[name] case final groups?
              when groups.isNotEmpty)
            name: [for (final g in groups) ?again(g)],
      },
    );
    store
      ..clear()
      ..[key] = result;
    return result;
  }

  void regenerate({bool refresh = true}) {
    if (refresh) {
      widget.memory?.clear();
      widget.dailyMixes?.clear();
      FavoriteShuffle.renew();
      MixOrder.renew();
      unawaited(MoodMixes.shared?.read(fresh: true));
      derivedLibrary = derivedScope = '';
    }
    signature = dataSignature;
    derivedSignature = '';
    pendingHomeSignature = null;
    homeGeneration++;
  }

  /// [before] with what [played] says of the songs played since.
  static HomeData withPlays(HomeData before, HomeData played, Set<String> of) =>
      (
        lists: {
          ...before.lists,
          'history': played.lists['history']!,
          if (of.contains('popular')) 'popular': played.lists['popular']!,
        },
        mixes: before.mixes,
        explore: before.explore,
        albums: before.albums,
        collections: {
          ...before.collections,
          for (final name in of)
            if (played.collections[name] case final groups?) name: groups,
        },
      );

  HomeData get shownData => (
    lists: derivedLists,
    mixes: mixes,
    explore: exploreGroups,
    albums: const [],
    collections: preparedCollections,
  );

  void showData(HomeData data) {
    derivedLists = data.lists;
    mixes = data.mixes;
    exploreGroups = data.explore;
    preparedCollections = data.collections;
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
        builder: (context, update) => MtDialog(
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
    final artists = values.expand((t) => t.mainArtists).toSet().toList()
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
                builder: (context, update) => MtDialog(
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
                      trackByArtist(t, artist ?? '')) &&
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
      // A mood is an hour, whatever the size of the others.
      final result = mixMood(name) != null
          ? List.of(pool)
          : pool.take(count.round()).toList();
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
          Notice.error(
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
          subtitle: t.mainArtist,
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

  /// Sections of artists that let the person choose which ones: the setting
  /// and the groups of the artists of the albums.
  static const _artistRoles = {
    'favorite_artists': ('home_artist_role', 'favorite_album_artists'),
    'discover_artists': (
      'home_artist_role_discover',
      'discover_album_artists',
    ),
    'recent_artists': ('home_artist_role_recent', 'recent_album_artists'),
  };

  /// The artist of the album or, without one, the one of the track; or every
  /// artist of the tracks.
  String artistType(String key) => switch (_artistRoles[key]) {
    (final setting, _) => widget.settings.visualChoice(
      setting,
      'albumArtists',
    ),
    null => 'artists',
  };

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
      if (_artistRoles[key] case final role?)
        RoundedSelect(
          child: DropdownButton<String>(
            borderRadius: BorderRadius.circular(16),
            key: ValueKey('home.role.$key'),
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
                await widget.settings.updateVisual(role.$1, value);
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
              next.mainArtist,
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
      // Less than this and the cover and the button leave no room for names.
      final columns = ((box.maxWidth + 16) / (280 + 16)).floor().clamp(1, 4);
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
                    round: entry.round,
                    title: entry.title,
                    subtitle: entry.subtitle,
                    actions: const SizedBox.shrink(),
                    titleLines: 2,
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
                                MtIcon(
                                  Icons.bar_chart,
                                  size: 14,
                                  color: vividColor(const Color(0xffff5b4a)),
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
                          track.mainArtist +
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
    final currentSignature = snapshotKey, currentLibrary = libraryKey;
    bool reusable(HomeData data) => stillHere(data.lists['values']!);
    // Songs left the library: they leave what is on the screen at once, and
    // the rest stays while the new Home is prepared. Making even a small one
    // here would hold the interface in a big library.
    if (displayedScope == widget.cacheScope &&
        derivedLists.isNotEmpty &&
        !stillHere(derivedLists['values']!)) {
      final left = homeWithout(shownData, eligibleIds);
      showData(left);
      if (left.lists['values']!.isEmpty) derivedLists = {};
      derivedSignature = derivedLibrary = '';
    }
    // Another filter has other songs. Choosing other sections does not: what
    // is on the screen stays.
    if (displayedScope != widget.cacheScope) {
      derivedLists = {};
      mixes = {};
      exploreGroups = [];
      preparedCollections = {};
      derivedSignature = derivedLibrary = derivedScope = '';
    }
    displayedScope = widget.cacheScope;
    final saved = widget.memory?[currentSignature];
    if (derivedSignature != currentSignature && saved != null) {
      homeGeneration++;
      derivedSignature = currentSignature;
      derivedLibrary = currentLibrary;
      derivedScope = snapshotScope;
      showData(saved);
    }
    // Coming back after some songs: the same Home, with other counts.
    if (derivedLibrary != currentLibrary) {
      final same = widget.memory?.entries
          .where((entry) => entry.key.startsWith('$currentLibrary:'))
          .lastOrNull;
      if (same != null) {
        derivedLibrary = currentLibrary;
        derivedScope = snapshotScope;
        showData(same.value);
      }
    }
    // Reuse the latest compatible view while preparing its replacement.
    // Removed/hidden tracks and other filter scopes must never leak back in.
    if (derivedLists.isEmpty && widget.memory?.isNotEmpty == true) {
      final compatible = widget.memory!.entries.where(
        (entry) =>
            entry.key.startsWith('$snapshotScope:') && reusable(entry.value),
      );
      if (compatible.isNotEmpty) {
        derivedScope = snapshotScope;
        showData(compatible.last.value);
      }
    }
    final big = widget.tracks.length > 1000;
    final background = big || derivedLists.isNotEmpty;
    final onlyPlays =
        derivedLibrary == currentLibrary && derivedLists.isNotEmpty;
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
        final before = shownData;
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          if (!mounted || request != homeGeneration) return;
          Future<HomeData>? job;
          try {
            // Nobody waits for the counts of the last song: the page arrives
            // and moves first.
            await Future<void>.delayed(
              Duration(milliseconds: onlyPlays ? 900 : 180),
            );
            if (!mounted || request != homeGeneration) return;
            final active = activeHomeWork;
            if (active != null) {
              try {
                await active;
              } catch (_) {}
            }
            if (!mounted || request != homeGeneration) return;
            final shown = homeSectionsShown(widget.settings).toSet();
            final sections = onlyPlays
                ? {'history', ...shown.intersection(_playedSections)}
                : shown;
            // Opened for the first time: the sections that are fast do not wait
            // for the mixes (5.2.5).
            final apart =
                mixes.isEmpty &&
                (widget.dailyMixes?.isEmpty ?? true) &&
                derivedScope != snapshotScope &&
                sections.contains('mixes') &&
                sections.length > 1;
            Future<HomeData> prepare() async {
              if (!apart) return homeInBackground(work, sections);
              final fast = await homeInBackground(
                work,
                sections.difference({'mixes'}),
              );
              if (mounted && request == homeGeneration) {
                setState(() {
                  derivedScope = snapshotScope;
                  waitingMixes = true;
                  showData(fast);
                });
              }
              final late = await homeInBackground(work, {'mixes'});
              return (
                lists: fast.lists,
                mixes: late.mixes,
                explore: fast.explore,
                albums: fast.albums,
                collections: fast.collections,
              );
            }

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
            final made = await job;
            final result = onlyPlays
                ? withPlays(before, made, sections)
                : keepDailyMixes(made);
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
              derivedLibrary = currentLibrary;
              derivedScope = snapshotScope;
              waitingMixes = false;
              showData(result);
            });
          } catch (_) {
            if (mounted && request == homeGeneration) {
              setState(() {
                waitingMixes = false;
                homeError =
                    'Não foi possível preparar o início. Tente novamente.';
              });
            }
          } finally {
            if (identical(activeHomeWork, job)) activeHomeWork = null;
          }
        });
      }
      // Nothing to show yet. Putting the whole library in order here would
      // hold the interface: the sections come when they are ready.
      if (derivedLists.isEmpty) {
        derivedLists = {
          'values': [
            for (final t in widget.tracks)
              if (!t.libraryHidden) t,
          ],
          'recent': const [],
          'history': const [],
          'popular': const [],
        };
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
      derivedLibrary = currentLibrary;
      derivedScope = snapshotScope;
      showData(result);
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
    // What cannot be played now stays out of the mixes.
    final health = SourceHealth.shared?.outages.isEmpty ?? true
        ? null
        : SourceHealth.shared;
    final visibleIds = visibleOf(values);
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
        // What is on the screen stays in its place while it is made again,
        // without a word: only a section that is still missing is waited for.
        if (derivedSignature != currentSignature &&
            derivedScope != snapshotScope &&
            homeError == null)
          const PageBusy(key: ValueKey('home.updating')),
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
                            sampleOf: sampleOf,
                          ),
                        )
                : key == 'continue'
                ? keepListening(values)
                : key == 'month'
                ? HomeMonthCard(
                    key: const ValueKey('home.section.month'),
                    top: sectionSpacing,
                    library: widget.tracks,
                    photos: widget.settings.visualBool('artist_photos'),
                    onPlay: widget.onPlayNamed,
                  )
                : key == 'unfinished'
                ? HomePastQueues(
                    title: allHomeSections[key]!,
                    top: sectionSpacing,
                  )
                : (key == 'mixes')
                ? Padding(
                    key: ValueKey('home.section.$key'),
                    padding: EdgeInsets.only(top: sectionSpacing),
                    child: LayoutBuilder(
                      builder: (context, box) => MadeForYou(
                        width: box.maxWidth,
                        prefix: 'home.mixes',
                        waiting: waitingMixes,
                        mixes: {
                          for (final entry in orderedHomeMixes(
                                {
                                  ...mixes,
                                  // They come together with the others.
                                  if (!waitingMixes)
                                    ...?MoodMixes.shared?.now,
                                },
                                widget.settings,
                              )
                              .entries
                              .map(
                                (entry) => MapEntry(entry.key, [
                                  for (final track in entry.value)
                                    if (visibleIds.contains(track.id) &&
                                        !(health?.unavailable(track) ?? false))
                                      track,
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
                        sampleOf: (name) => sampleOf(homeMixReference(name)),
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
                    preparedCollections[artistType(key) == 'albumArtists'
                            ? _artistRoles[key]!.$2
                            : key] ??
                        preparedCollections[key]!,
                    key.endsWith('albums') || key == 'quick_picks'
                        ? 'albums'
                        : artistType(key),
                  )
                : section(key, switch (key) {
                    'again' || 'history' => history,
                    'recent' => recent,
                    'favorite_tracks' => lovedOf(values),
                    'popular' => popular,
                    // This set changes in its place as files come and go.
                    'offline' => [
                      for (final t in values)
                        if (widget.index.offline.contains(t.id)) t,
                    ],
                    _ => [],
                  }),
          ),
        ],
        if (history.isEmpty && derivedSignature == currentSignature)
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

  String heard(int ms) => minutesOf(context, Duration(milliseconds: ms));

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
                            BigNumber(heard(week), 40, night.ink),
                            const SizedBox(height: 8),
                            Text(
                              '${ui(context, 'Ouvido esta semana')} · ${diff >= 0 ? '+' : '−'}${heard(diff.abs())} ${ui(context, 'vs semana passada')}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 14, color: night.ink),
                            ),
                            const SizedBox(height: 14),
                            Expanded(child: WeekBars(days, [for (final c in _days) vividColor(c)])),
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

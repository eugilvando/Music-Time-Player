import 'cover_grid.dart';
import '../platform/background_mode.dart';
import 'dart:math' as math;
import 'category_artwork.dart';
import 'artist_featured_tracks.dart';
import '../library/artist_ranking.dart';
import '../library/insight_artist_templates.dart';
import 'album_queue_drag.dart';
import 'cover_stack.dart';
import 'home_skeleton.dart';
import 'alphabet_scrollbar.dart';
import 'rounded_select.dart';
import 'catalog_filters_dialog.dart';
import 'design_icon.dart';
import 'design_tokens.dart';
import '../library/favorite_catalog.dart';
import 'media_card_size.dart';
import 'item_action_region.dart';
import 'compact_media_card.dart';
import 'media_details_table.dart';
import 'view_style_selector.dart';
import '../sources/provider_connections.dart';
import 'lastfm_insights.dart';
import '../library/community_data.dart';
import '../library/personal_mix.dart';
import 'metadata_editor.dart';
import 'ui_language.dart';
import 'source_visibility_settings.dart';

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../domain/track.dart';
import '../library/catalog.dart';
import '../library/home_catalog.dart';
import '../library/artist_selection.dart';
import '../library/catalog_query.dart';
import '../library/local_metadata.dart';
import '../offline/download_manager.dart';
import '../persistence/library_store.dart';
import '../settings/app_settings.dart';
import 'artist_portrait.dart';
import 'artist_biography.dart';
import 'collection_browser.dart';
import 'now_playing_artwork.dart';
import 'home_page.dart';
import 'media_indicators.dart';
import 'selection_tools.dart';

class CatalogPageSnapshot {
  CatalogPageSnapshot(this.tracks, this.total, this.offset);
  final List<Track> tracks;
  final int total, offset;
}

/// Mixes of the user's own most played tracks, offered once a statistics
/// service is set up.
Future<List<Track>> Function(String)? ownTopMixes(
  Object? p,
  LibraryStore store,
  List<Track> tracks,
) {
  if (p is! ProviderConnections) return null;
  final lastfm = p.profileIndex.user.isNotEmpty;
  final listenBrainz = p.listenBrainzCatalog.enabled;
  if (!lastfm && !listenBrainz) return null;
  return (period) {
    final month = period == '1month';
    return personalTopMix(
      store: store,
      tracks: tracks,
      month: month,
      priority: p.dataPriority,
      sources: [
        if (lastfm)
          (
            source: DataSource.lastfm,
            load: () => p.profileIndex.tracks(period),
          ),
        if (listenBrainz)
          (
            source: DataSource.listenbrainz,
            load: () => p.listenBrainzCatalog.userTopTracks(
              month ? 'month' : 'all_time',
              offline: !p.integrationReadsAllowed,
            ),
          ),
      ],
    );
  };
}

/// Metadata only; retained by the shell while sections are mounted/unmounted.
class CatalogMemory {
  final pages = <String, CatalogPageSnapshot>{};
  final pageVersions = <String, String>{};
  final letters = <String, Map<String, int>>{};
  final scrollPositions = <String, double>{};
  final derived = <String, CatalogResult>{};
  final home = <String, HomeData>{};
  final homeJobs = <String, Future<HomeData>>{};

  /// Mixes and suggestions of the day, kept while plays change the counts.
  final homeMixes = <String, HomeData>{};
  final derivedJobs = <String, Future<CatalogResult>>{};
  final favorites = <String, FavoriteCatalog>{};
  CatalogIndex? index;
  int indexRevision = -1;
  bool ready = false;
  bool dirty = false;

  /// A download or cached file changed what is available offline.
  bool availabilityDirty = false;

  /// Bumped when only [offline] changed. The index reads the same set, so
  /// only views filtered by it are prepared again.
  int offlineVersion = 0;

  int catalogRevision = -1;
  int revision = 0;

  /// Bumped when only the play statistics changed (a song was played). The
  /// catalog index keeps reading the same [stats] map, so only views ordered
  /// or filtered by plays are prepared again.
  int statsVersion = 0;
  Map<String, Map<String, Object?>> stats = {};
  Map<String, List<Map<String, Object?>>> sources = {};
  List<Map<String, Object?>> playlists = [];
  Set<String> offline = {};
  void save(String key, CatalogPageSnapshot page) {
    pages.remove(key);
    pages[key] = page;
    while (pages.length > 8) {
      final oldest = pages.keys.first;
      pages.remove(oldest);
      pageVersions.remove(oldest);
      scrollPositions.remove(oldest);
      letters.remove(oldest);
    }
  }
}

// Database reads produce new maps even when their values have not changed.
bool sameCatalogData(Object? a, Object? b) {
  if (identical(a, b)) return true;
  if (a is Map && b is Map) {
    return a.length == b.length &&
        a.keys.every(
          (key) => b.containsKey(key) && sameCatalogData(a[key], b[key]),
        );
  }
  if (a is List && b is List) {
    return a.length == b.length &&
        Iterable<int>.generate(a.length)
            .every((i) => sameCatalogData(a[i], b[i]));
  }
  return a == b;
}

const catalogCategories = {
  'songs': 'Músicas',
  'albums': 'Álbuns',
  'artists': 'Artistas',
  'albumArtists': 'Artistas de álbum',
  'genres': 'Gêneros',
  'years': 'Anos',
  'decades': 'Décadas',
  'folders': 'Pastas',
  'playlists': 'Playlists',
  'favorites': 'Favoritos',
  'offline': 'Disponíveis offline',
};
const catalogColumns = {
  'artist': 'Artista',
  'album': 'Álbum',
  'duration': 'Duração',
  'track': 'Faixa / disco',
  'year': 'Ano',
  'genre': 'Gêneros',
  'format': 'Formato',
  'source': 'Fonte / conta',
  'offline': 'Offline',
  'favorite': 'Favorito',
  'plays': 'Reproduções',
  'last': 'Última reprodução',
  'added': 'Data de adição',
};
String catalogTime(Duration v) => v <= Duration.zero
    ? 'Não informada'
    : '${v.inMinutes}:${(v.inSeconds % 60).toString().padLeft(2, '0')}';
String catalogDate(DateTime? v) => v == null
    ? 'Não informada'
    : '${v.toLocal().day.toString().padLeft(2, '0')}/${v.toLocal().month.toString().padLeft(2, '0')}/${v.toLocal().year}';

class CatalogBrowser extends StatefulWidget {
  const CatalogBrowser({
    super.key,
    required this.tracks,
    required this.favorites,
    required this.store,
    required this.settings,
    required this.downloads,
    required this.query,
    required this.onPlay,
    this.onPlayNamed,
    this.onArtistSelection,
    required this.onAction,
    required this.trackActions,
    required this.onAddSource,
    required this.onPlaylist,
    this.initialCategory = 'songs',
    this.pageTitle,
    this.memory,
    this.home = false,
    this.loading = false,
    this.revision = 0,
    this.statsRevision = 0,
    this.onResume,
    this.onNowPlaying,
    this.onStats,
    this.resumeTitle,
    this.resumeTrack,
    this.resumePlaying = false,
    this.upNext = const [],
    this.onLyrics,
  });
  final Future<void> Function(List<Track>, int, String)? onPlayNamed;
  final Future<void> Function(String, bool, List<Track>, String)?
  onArtistSelection;
  final List<Track> tracks;
  final Set<String> favorites;
  final LibraryStore store;
  final AppSettings settings;
  final DownloadManager downloads;
  final int revision;

  /// Changes after each recorded play; [revision] stays for library changes.
  final int statsRevision;
  final VoidCallback? onResume;
  final VoidCallback? onNowPlaying;
  final VoidCallback? onStats;
  final String? resumeTitle;
  final Track? resumeTrack;
  final bool resumePlaying;
  final List<Track> upNext;
  final VoidCallback? onLyrics;
  final String query, initialCategory;
  final String? pageTitle;
  final CatalogMemory? memory;
  final bool home, loading;
  final Future<void> Function(List<Track>, int) onPlay;
  final Future<void> Function(String, List<Track>) onAction;
  final Widget Function(Track) trackActions;
  final VoidCallback onAddSource;
  final void Function(int) onPlaylist;
  @override
  State<CatalogBrowser> createState() => CatalogBrowserState();
}

class CatalogBrowserState extends State<CatalogBrowser> {
  late final memory = widget.memory ?? CatalogMemory();
  late bool mergeArtists, mergeAlbums;
  late String category;
  late CatalogFilters filters;
  late TextEditingController quickInput;
  String quick = '', artistTab = 'albums';

  /// Order of the list of the current category, saved per category.
  String sort = 'title';
  bool descending = false;

  /// Order of the songs of an opened album, artist, genre or year; it starts
  /// from the default of the group (album: disc and track) each time one opens.
  String? detailSortChoice;
  bool detailDescending = false;
  String get detailSort {
    final options = sortOptions(detail: true, all: true);
    final choice = detailSortChoice;
    if (choice != null && options.containsKey(choice)) return choice;
    // An artist's discography starts in release order.
    if (detailGroups == 'albums' && _artistOpen) return 'year';
    return category == 'albums' ? 'track' : 'title';
  }

  bool get _artistOpen =>
      selectedGroup != null && {'artists', 'albumArtists'}.contains(category);

  /// What an opened artist, genre, year or decade is showing, when it is not
  /// songs. The orders offered are the ones of that list.
  String? get detailGroups {
    if (selectedGroup == null) return null;
    if (_artistOpen) return artistTab == 'albums' ? 'albums' : null;
    return {'genres', 'years', 'decades'}.contains(category) &&
            {'albums', 'artists'}.contains(artistTab)
        ? artistTab
        : null;
  }

  /// List whose order is saved. Each tab of Favorites has its own.
  String get sortList => sortListFor(category);
  String sortListFor(String category) =>
      category == 'favorites' && {'albums', 'artists'}.contains(favoriteTab)
      ? 'favorite_$favoriteTab'
      : category;

  String get activeSort => selectedGroup != null ? detailSort : sort;

  /// Statistics version for views whose order or filter uses play counts.
  int get statsKey => statsKeyFor(activeSort, sort, filters.heard);
  bool get activeDescending =>
      selectedGroup != null ? detailDescending : descending;
  bool refreshing = true;

  static const groupCategories = {
    'albums',
    'artists',
    'albumArtists',
    'genres',
    'years',
    'decades',
  };

  /// Orders offered for the current list ([detail]: the songs of an opened
  /// group). Each grouped list gets the orders that make sense for it.
  String _sortFieldsOf = '';
  ({bool added, bool timed, bool dated}) _sortFields = (
    added: false,
    timed: false,
    dated: false,
  );
  Map<String, String> sortOptions({
    required bool detail,
    bool all = false,
    String? list,
  }) {
    final chosen = list ?? (detail ? detailGroups : null) ?? sortList;
    final category = chosen.startsWith('favorite_')
        ? chosen.substring(9)
        : chosen;
    final songs = detail && detailGroups == null;
    // The shell refills the same list object, so its identity is not enough.
    final fieldsOf = '${widget.revision}|${widget.tracks.length}';
    if (_sortFieldsOf != fieldsOf) {
      _sortFieldsOf = fieldsOf;
      _sortFields = (
        added: widget.tracks.any((t) => t.addedAt != null),
        timed: widget.tracks.any((t) => t.duration > Duration.zero),
        dated: widget.tracks.any((t) => (t.year ?? 0) > 0),
      );
    }
    // [all]: every order of the list, also those whose data is still loading
    // (play statistics), so a saved choice is not lost at startup.
    final added = all || _sortFields.added;
    final timed = all || _sortFields.timed;
    final dated = all || _sortFields.dated;
    final played = all || stats.isNotEmpty;
    if (songs || !groupCategories.contains(category)) {
      return {
        if (songs && this.category == 'albums') 'track': 'Disco / faixa',
        'title': 'Título',
        'artist': 'Artista',
        'album': 'Álbum',
        if (dated) 'year': 'Ano',
        if (added) 'added': 'Data de adição',
        if (played) 'last': 'Última reprodução',
        if (played) 'plays': 'Reproduções',
        if (timed) 'duration': 'Duração',
      };
    }
    final albums = category == 'albums';
    return {
      'title': switch (category) {
        'albums' => 'Título',
        'years' => 'Ano',
        'decades' => 'Década',
        _ => 'Nome',
      },
      if (albums) 'artist': 'Artista',
      if (albums && dated) 'year': 'Ano de lançamento',
      if ({'artists', 'albumArtists'}.contains(category))
        'albums': 'Número de álbuns',
      'count': 'Número de faixas',
      if (added) 'added': 'Data de adição',
      if (played) 'last': 'Última reprodução',
      if (played) 'plays': 'Reproduções',
      if (timed) 'duration': 'Duração',
    };
  }

  void loadSort() {
    final (listSort, listDescending) = savedSort(sortList);
    sort = listSort;
    descending = listDescending;
  }

  /// Saved order and direction of a list (also for lists not on screen).
  (String, bool) savedSort(String list) {
    final songs = list == 'songs';
    final saved = widget.settings.visualChoice(
      'sort_$list',
      songs ? widget.settings.visualChoice('songs_sort', 'title') : 'title',
    );
    return (
      sortOptions(detail: false, all: true, list: list).containsKey(saved)
          ? saved
          : 'title',
      widget.settings.visualBool(
        'descending_$list',
        fallback: songs &&
            widget.settings.visualBool('songs_descending', fallback: false),
      ),
    );
  }

  CatalogFilters savedFilters(String list) {
    try {
      return CatalogFilters.fromJson(
        jsonDecode(widget.settings.visualChoice('catalog_filters_$list', '{}'))
            as Map<String, dynamic>,
      );
    } catch (_) {
      return CatalogFilters();
    }
  }

  int statsKeyFor(String active, String listSort, String heard) =>
      {'plays', 'last'}.contains(active) ||
          {'plays', 'last'}.contains(listSort) ||
          heard != 'all'
      ? memory.statsVersion
      : 0;

  /// Zero for lists that do not depend on what is available offline.
  int offlineKeyFor(String list, CatalogFilters listFilters) =>
      list == 'offline' ||
          listFilters.offline ||
          widget.settings.visualBool('offline_only', fallback: false)
      ? memory.offlineVersion
      : 0;

  /// Key of a prepared list in [CatalogMemory.derived].
  String catalogSignature(
    String list,
    String listSort,
    bool listDescending,
    CatalogFilters listFilters, {
    required String active,
    required bool activeDirection,
  }) =>
      '${identityHashCode(index)}|${widget.revision}|$dataRevision|${statsKeyFor(active, listSort, listFilters.heard)}|${offlineKeyFor(list, listFilters)}|${widget.query}|$list|$active|$activeDirection|$listSort|$listDescending|${widget.settings.visualBool('offline_only', fallback: false)}|${jsonEncode(listFilters.toJson())}';

  CatalogFilters effectiveFilters(String list, CatalogFilters listFilters) {
    final effective = CatalogFilters.fromJson(listFilters.toJson());
    if (widget.settings.visualBool('offline_only', fallback: false)) {
      effective.offline = true;
    }
    if (list == 'favorites') effective.favorites = !favoritesPage;
    if (list == 'offline') effective.offline = true;
    if ({'albums', 'artists', 'albumArtists'}.contains(list)) {
      effective.favorites = false;
    }
    return effective;
  }

  /// Prepares the grouped lists (artists, albums, genres…) in the background
  /// after the library loads, with their saved order and filters, so the
  /// first visit to those pages shows them at once.
  Timer? prewarmTimer;
  void schedulePrewarm() {
    if (widget.tracks.length <= 1000) return;
    prewarmTimer?.cancel();
    prewarmTimer = Timer(const Duration(milliseconds: 1500), prewarm);
  }

  Future<void> prewarm() async {
    if (!mounted || derivingCatalog || activeCatalogWork != null) return;
    if (BackgroundMode.instance.active) return;
    final lists = ['artists', 'albumArtists', 'albums', 'genres'];
    final signatures = <String>[];
    final jobs =
        <
          ({
            CatalogFilters filters,
            String text,
            String sort,
            bool descending,
            String category,
          })
        >[];
    for (final list in lists) {
      final (listSort, listDescending) = savedSort(list);
      final listFilters = savedFilters(list);
      final signature = catalogSignature(
        list,
        listSort,
        listDescending,
        listFilters,
        active: listSort,
        activeDirection: listDescending,
      );
      if (memory.derived.containsKey(signature)) continue;
      signatures.add(signature);
      jobs.add((
        filters: effectiveFilters(list, listFilters),
        text: widget.query,
        sort: listSort,
        descending: listDescending,
        category: list,
      ));
    }
    if (jobs.isEmpty) return;
    final target = index;
    try {
      final results = await compute(prepareCatalogsIds, (
        index: target,
        jobs: jobs,
      ));
      if (!mounted || !identical(target, index)) return;
      for (var i = 0; i < results.length; i++) {
        memory.derived[signatures[i]] = target.resolve(results[i]);
      }
      while (memory.derived.length > 16) {
        memory.derived.remove(memory.derived.keys.first);
      }
    } catch (_) {
      // Each page still prepares itself when opened.
    }
  }

  void chooseSort(String value) {
    if (selectedGroup != null) {
      setState(() => detailSortChoice = value);
      return;
    }
    setState(() => sort = value);
    widget.settings.updateVisual('sort_$sortList', value);
  }

  void toggleDescending() {
    if (selectedGroup != null) {
      setState(() => detailDescending = !detailDescending);
      return;
    }
    setState(() => descending = !descending);
    widget.settings.updateVisual('descending_$sortList', descending);
  }
  bool showSelection = false;

  /// Albums, artists, genres or years selected on a page of them, and what
  /// that page shows now.
  Set<String> pickedGroups = {};
  List<CatalogGroup> shownGroups = const [];
  String shownGroupsType = '';

  void clearSelection() {
    selectedIds.clear();
    pickedGroups.clear();
  }

  bool get picking => pickedGroups.isNotEmpty;

  /// Opens a group or, with Ctrl held, selects it.
  void tapGroup(CatalogGroup group, String type) {
    if (selectedGroup == null && selectionClick) {
      pickGroup(group);
    } else {
      openGroup(group, type: type);
    }
  }

  void pickGroup(CatalogGroup group) => setState(() {
    if (!pickedGroups.remove(group.id)) pickedGroups.add(group.id);
  });

  Widget pickable(
    CatalogGroup group,
    Widget child, {
    double radius = 16,
    double outset = 0,
  }) =>
      SelectableItem(
        active: picking,
        selected: pickedGroups.contains(group.id),
        onToggle: () => pickGroup(group),
        radius: radius,
        outset: outset,
        child: child,
      );

  /// Ctrl+A: everything this page lists.
  bool selectEverything() {
    if (widget.home || widget.tracks.isEmpty) return false;
    if (shownGroups.isNotEmpty) {
      setState(() => pickedGroups = {for (final g in shownGroups) g.id});
      return true;
    }
    if (!favoritesPage &&
        selectedGroup == null &&
        {'songs', 'favorites', 'offline'}.contains(category)) {
      unawaited(selectAllPaged());
      return true;
    }
    final songs = selectedGroup != null
        ? selectedGroup!.tracks
        : favoritesPage
        ? favoriteData.tracks
        : const <Track>[];
    if (songs.isEmpty) return false;
    setState(() => selectedIds = {for (final t in songs) t.id});
    return true;
  }

  bool leaveSelection() {
    if (selectedIds.isEmpty && !picking) return false;
    setState(clearSelection);
    return true;
  }

  /// What can be done with everything selected, over the end of the page.
  Widget? selectionBar() {
    final groups = !picking
        ? const <CatalogGroup>[]
        : shownGroups.where((g) => pickedGroups.contains(g.id)).toList();
    final tracks = groups.isNotEmpty
        ? [
            for (final g in groups)
              ...(shownGroupsType == 'albums'
                  ? (List.of(g.tracks)..sort(compareAlbumTracks))
                  : g.tracks),
          ]
        : selectedIds.isEmpty
        ? const <Track>[]
        : widget.tracks.where((t) => selectedIds.contains(t.id)).toList();
    if (tracks.isEmpty) return null;
    final count = groups.isEmpty ? tracks.length : groups.length;
    final kind = groups.isEmpty
        ? 'song'
        : switch (shownGroupsType) {
            'albums' => 'album',
            'artists' || 'albumArtists' => 'artist',
            _ => 'item',
          };
    // Albums and artists have a heart of their own; the others, their songs.
    final collections = {
      for (final g in groups)
        if (collectionKey(g, shownGroupsType) case final key?)
          key: collectionAliases(key, g.tracks).toList(),
    };
    Future<void> favorite(bool value) => collections.isNotEmpty
        ? widget.settings.setCollectionFavorites(collections, value)
        : batch(value ? 'favorite' : 'unfavorite', tracks);
    return SelectionBar(
      label: selectionLabel(context, count, kind),
      onClear: leaveSelection,
      actions: [
        (
          id: 'play',
          icon: Icons.play_arrow,
          label: 'Reproduzir',
          onPressed: () => batch('play', tracks),
        ),
        (
          id: 'queue',
          icon: Icons.queue_music,
          label: 'Adicionar à fila',
          onPressed: () => batch('queue', tracks),
        ),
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
        (
          id: 'playlist',
          icon: Icons.playlist_add,
          label: 'Adicionar à playlist',
          onPressed: () => batch('playlist', tracks),
        ),
      ],
      menu: actions(tracks),
    );
  }

  bool controlsExpanded = false;
  bool refreshingData = false, refreshAgain = false;
  CatalogIndex? cachedIndex;
  String? filteredSignature;
  List<Track> cachedFiltered = [];
  String? groupsSignature;
  List<CatalogGroup> cachedGroups = [];
  String? pendingCatalogSignature;
  int catalogWorkGeneration = 0;
  bool derivingCatalog = false;
  Future<CatalogResult>? activeCatalogWork;
  String? error, anchor;
  String favoriteTab = 'all';
  String favoriteDataKey = '';
  FavoriteCatalog favoriteData = (tracks: [], artists: [], albums: []);
  bool preparingFavorites = false;

  /// Favorites come straight from the favorite marks: only the favorite songs
  /// and the tracks of favorite albums and artists are filtered, sorted and
  /// grouped, so the page fills on its first frame instead of waiting for the
  /// whole catalog to be prepared in the background.
  void prepareFavorites() {
    final full = index;
    final offlineOnly = widget.settings.visualBool(
      'offline_only',
      fallback: false,
    );
    final signature = [
      identityHashCode(full),
      identityHashCode(widget.tracks),
      identityHashCode(stats),
      identityHashCode(offline),
      offlineOnly ? memory.offlineVersion : 0,
      widget.query,
      filters.visibility,
      activeSort,
      activeDescending,
      offlineOnly,
      dataRevision,
      statsKey,
    ].join('|');
    if (favoriteDataKey == signature) return;
    favoriteDataKey = signature;
    final saved = memory.favorites[signature];
    if (saved != null) {
      favoriteData = saved;
      return;
    }
    final artistNames = full.collectionFavorites
        .where((k) => k.startsWith('artist:'))
        .map((k) => artistNameKey(k.substring(7)))
        .toSet();
    final albums = full.collectionFavorites.any((k) => k.startsWith('album:'));
    final candidates = [
      for (final t in widget.tracks)
        if (full.favorites.contains(t.id) ||
            (artistNames.isNotEmpty &&
                [
                  ...t.artistNames,
                  ...t.albumArtistNames,
                ].any((name) => artistNames.contains(artistNameKey(name)))) ||
            (albums && full.isAlbumFavorite(t)))
          t,
    ];
    final small = CatalogIndex(
      tracks: candidates,
      favorites: full.favorites,
      offline: offline,
      stats: stats,
      sources: sources,
      collectionFavorites: full.collectionFavorites,
      mergeArtists: full.mergeArtists,
      mergeAlbums: full.mergeAlbums,
    );
    final effective = CatalogFilters()..visibility = filters.visibility;
    if (offlineOnly) effective.offline = true;
    final values = small.query(
      effective,
      text: widget.query,
      sort: activeSort,
      descending: activeDescending,
    );
    favoriteData = prepareFavoriteCatalog((index: small, tracks: values));
    memory.favorites[signature] = favoriteData;
    while (memory.favorites.length > 8) {
      memory.favorites.remove(memory.favorites.keys.first);
    }
  }

  bool get favoritesPage => widget.initialCategory == 'favorites';
  void setQuickFavorites(bool value) {
    setState(() {
      filters.favorites = value;
      clearSelection();
    });
    saveFilters();
  }

  bool get quickFavorites => filters.favorites;
  CatalogGroup? selectedGroup;
  final groupHistory = <(String, CatalogGroup?, String)>[];
  Set<String> offline = {}, selectedIds = {};
  Map<String, Map<String, Object?>> stats = {};
  Map<String, List<Map<String, Object?>>> sources = {};
  List<Map<String, Object?>> playlists = [];
  int generation = 0;
  List<Track> pageTracks = [];
  final alphabetScroll = ScrollController();
  Map<String, int> pageLetters = {};
  String alphabetSignature = '';
  bool get alphabetEnabled =>
      !widget.home &&
      !favoritesPage &&
      selectedGroup == null &&
      activeSort == 'title' &&
      {'songs', 'albums', 'artists', 'albumArtists'}.contains(category);
  ScrollController get rootScroll => alphabetScroll;
  int pageOffset = 0, pageTotal = 0, pageRequest = 0, dataRevision = 0;
  int loadedOffset = 0;
  bool pageLoading = true;
  bool pageHasData = false;
  String pageSignature = '';
  String pageCriteria = '';
  String? pageError;
  int get pageSize {
    final value = int.tryParse(
      widget.settings.visualChoice('catalog_page_size', '100'),
    );
    return [50, 100, 200].contains(value) ? value! : 100;
  }

  CatalogSqlQuery get sqlQuery {
    final effective = CatalogFilters.fromJson(filters.toJson());
    if (widget.settings.visualBool('offline_only', fallback: false)) {
      effective.offline = true;
    }
    if (category == 'favorites') effective.favorites = true;
    if (category == 'offline') effective.offline = true;
    return CatalogSqlQuery(
      filters: effective,
      text: widget.query,
      sort: activeSort,
      descending: activeDescending,
      offline: offline,
      collectionFavorites: widget.settings.collectionFavorites,
    );
  }

  void loadNearEnd() {
    if (!mounted ||
        pageLoading ||
        pageError != null ||
        !alphabetScroll.hasClients ||
        loadedOffset + pageTracks.length >= pageTotal) {
      return;
    }
    if (alphabetScroll.position.extentAfter < 400) loadPage(append: true);
  }

  Future<void> loadPage({bool append = false, bool prepend = false}) async {
    final offset = append
        ? loadedOffset + pageTracks.length
        : prepend
        ? (loadedOffset - pageSize).clamp(0, pageTotal)
        : pageOffset;
    final previousPixels = alphabetScroll.hasClients
        ? alphabetScroll.position.pixels
        : 0.0;
    final previousExtent = alphabetScroll.hasClients
        ? alphabetScroll.position.maxScrollExtent
        : 0.0;
    final request = ++pageRequest;
    if (mounted) {
      setState(() {
        pageLoading = true;
        pageAdding = append || prepend;
        pageError = null;
      });
    }
    try {
      var result = await widget.store.catalogPage(
        sqlQuery,
        offset: offset,
        limit: prepend ? loadedOffset - offset : pageSize,
        includeCovers: false,
      );
      if (!mounted || request != pageRequest) return;
      if (result.total > 0 && pageOffset >= result.total) {
        pageOffset = ((result.total - 1) ~/ pageSize) * pageSize;
        result = await widget.store.catalogPage(
          sqlQuery,
          offset: pageOffset,
          limit: pageSize,
          includeCovers: false,
        );
      }
      if (!mounted || request != pageRequest) return;
      if (!append &&
          !prepend &&
          loadedOffset == offset &&
          pageTracks.length > pageSize) {
        final retained = pageTracks.length;
        final refreshed = List<Track>.of(result.tracks);
        while (refreshed.length < retained &&
            offset + refreshed.length < result.total) {
          final block = await widget.store.catalogPage(
            sqlQuery,
            offset: offset + refreshed.length,
            limit: pageSize,
            includeCovers: false,
          );
          if (!mounted || request != pageRequest) return;
          if (block.tracks.isEmpty) break;
          refreshed.addAll(block.tracks);
        }
        result.tracks.addAll(refreshed.skip(result.tracks.length));
      }
      if (alphabetEnabled && alphabetSignature != pageSignature) {
        final query = sqlQuery;
        final letters = await widget.store.database.rawQuery(
          "SELECT letter, MIN(position) AS position FROM (SELECT CASE WHEN ltrim(c.title_key) GLOB '[a-z]*' THEN upper(substr(ltrim(c.title_key),1,1)) ELSE '#' END AS letter, ROW_NUMBER() OVER (ORDER BY ${query.order})-1 AS position ${CatalogSqlQuery.from} WHERE ${query.where}) GROUP BY letter",
          query.arguments,
        );
        if (!mounted || request != pageRequest) return;
        pageLetters = {
          for (final row in letters)
            row['letter'] as String: row['position'] as int,
        };
        memory.letters[pageCriteria] = pageLetters;
        alphabetSignature = pageSignature;
      }
      setState(() {
        pageTracks = append
            ? [...pageTracks, ...result.tracks]
            : prepend
            ? [...result.tracks, ...pageTracks]
            : result.tracks;
        pageTotal = result.total;
        pageLoading = false;
        pageHasData = true;
        loadedOffset = append ? loadedOffset : result.offset;
        pageOffset = loadedOffset;
        memory.pageVersions[pageCriteria] = pageSignature;
        memory.save(
          pageCriteria,
          CatalogPageSnapshot(List.of(pageTracks), result.total, loadedOffset),
        );
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => loadNearEnd());
      if (prepend) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && alphabetScroll.hasClients) {
            alphabetScroll.jumpTo(
              (previousPixels +
                      alphabetScroll.position.maxScrollExtent -
                      previousExtent)
                  .clamp(0.0, alphabetScroll.position.maxScrollExtent),
            );
          }
        });
      }
    } catch (_) {
      if (mounted && request == pageRequest) {
        setState(() {
          pageLoading = false;
          if (pageHasData) pageOffset = loadedOffset;
          pageError = 'Não foi possível carregar esta página. Tente novamente.';
        });
      }
    }
  }

  void ensurePage() {
    final criteria = jsonEncode([
      category,
      widget.query,
      filters.toJson(),
      activeSort,
      activeDescending,
      pageSize,
      widget.settings.visualBool('offline_only', fallback: false),
      widget.settings.collectionFavorites.toList(),
    ]);
    // Paged rows show play counts: refetch the page after each play.
    final signature =
        '$criteria:$dataRevision:${widget.revision}:${memory.statsVersion}:${offlineKeyFor(category, filters)}';
    if (signature == pageSignature) return;
    if (pageCriteria.isNotEmpty && alphabetScroll.hasClients) {
      memory.scrollPositions[pageCriteria] = alphabetScroll.offset;
    }
    pageSignature = signature;
    if (criteria != pageCriteria) {
      final saved = memory.pages[criteria];
      pageOffset = saved?.offset ?? 0;
      loadedOffset = pageOffset;
      pageHasData = saved != null;
      if (saved == null) pageTracks = [];
      final visible = saved == null
          ? const <String>{}
          : widget.tracks.map((track) => track.id).toSet();
      if (saved != null) {
        pageTracks = saved.tracks
            .where(
              (track) =>
                  visible.contains(track.id) &&
                  (category != 'favorites' ||
                      widget.favorites.contains(track.id)),
            )
            .toList();
      }
      pageTotal = saved?.total ?? pageTotal;
      clearSelection();
      anchor = null;
    } else {
      selectedIds.retainAll(widget.tracks.map((t) => t.id));
    }
    pageCriteria = criteria;
    pageRequest++;
    if (memory.pageVersions[criteria] == signature &&
        memory.pages.containsKey(criteria)) {
      pageLoading = false;
      pageLetters = memory.letters[criteria] ?? {};
      alphabetSignature = signature;
      final pixels = memory.scrollPositions[criteria] ?? 0;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && alphabetScroll.hasClients) {
          alphabetScroll.jumpTo(
            pixels.clamp(0.0, alphabetScroll.position.maxScrollExtent),
          );
        }
      });
      return;
    }
    pageLoading = true;
    Future.microtask(() {
      if (mounted) loadPage();
    });
  }

  Future<void> selectPaged(Track track, {bool checkbox = false}) async {
    final needsAll =
        HardwareKeyboard.instance.isShiftPressed ||
        (!checkbox &&
            !HardwareKeyboard.instance.isControlPressed &&
            selectedIds.isEmpty);
    final signature = pageSignature;
    final values = needsAll
        ? await widget.store.catalogResult(sqlQuery)
        : pageTracks;
    if (!mounted || signature != pageSignature) return;
    select(track, values, checkbox: checkbox);
  }

  Future<void> selectAllPaged() async {
    final signature = pageSignature;
    final values = await widget.store.catalogResult(sqlQuery);
    if (mounted && signature == pageSignature) {
      setState(() => selectedIds = values.map((t) => t.id).toSet());
    }
  }

  Widget paginatedTracks() {
    ensurePage();
    return Column(
      children: [
        if (pageError != null)
          TextButton(onPressed: () => loadPage(), child: UiText(pageError!)),
        Expanded(
          child: pageLoading && !pageHasData
              ? const Center(child: CircularProgressIndicator())
              : NotificationListener<ScrollNotification>(
                  onNotification: (event) {
                    if (event.depth != 0 ||
                        event.metrics.axis != Axis.vertical ||
                        pageLoading ||
                        pageError != null) {
                      return false;
                    }
                    if (event.metrics.extentAfter < 400 &&
                        loadedOffset + pageTracks.length < pageTotal) {
                      loadPage(append: true);
                    } else if (event is ScrollUpdateNotification &&
                        (event.scrollDelta ?? 0) < 0 &&
                        event.metrics.extentBefore < 80 &&
                        loadedOffset > 0) {
                      loadPage(prepend: true);
                    }
                    return false;
                  },
                  child: trackList(pageTracks, paged: true),
                ),
        ),
        SizedBox(
          height: 28,
          child: Row(
            children: [
              Text(uiCount(context, pageTotal, 'música', 'músicas')),
              const Spacer(),
              if (pageLoading && pageHasData && pageAdding)
                const SizedBox.square(
                  dimension: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// The next block is being added, not the same rows read again.
  bool pageAdding = false;
  Timer? refreshTimer, inputTimer;
  @override
  void initState() {
    super.initState();
    alphabetScroll.addListener(loadNearEnd);
    mergeArtists = widget.settings.visualBool('merge_artists', fallback: true);
    mergeAlbums = widget.settings.visualBool('merge_albums', fallback: true);
    if (memory.ready) {
      stats = memory.stats;
      sources = memory.sources;
      playlists = memory.playlists;
      offline = memory.offline;
      dataRevision = memory.revision;
      refreshing = false;
    }
    category = widget.home
        ? 'songs'
        : widget.initialCategory == 'songs'
        ? 'songs'
        : widget.initialCategory;
    if (!catalogCategories.containsKey(category)) category = 'songs';
    try {
      filters = CatalogFilters.fromJson(
        jsonDecode(
          widget.settings.visualChoice('catalog_filters_$category', '{}'),
        ) as Map<String, dynamic>,
      );
    } catch (_) {
      filters = CatalogFilters();
    }
    quick = widget.settings.visualChoice('quick_$category', '');
    quickInput = TextEditingController(text: quick);
    loadSort();
    if (favoritesPage) {
      pageLoading = false;
      pageHasData = true;
    }
    widget.downloads.addListener(scheduleAvailability);
    cacheFiles = widget.downloads.cache?.filesRevision ?? 0;
    widget.downloads.cache?.addListener(cacheChanged);
    BackgroundMode.instance.addListener(backgroundChanged);
    if (!memory.ready ||
        memory.dirty ||
        memory.catalogRevision != widget.revision) {
      refresh();
    } else if (memory.availabilityDirty) {
      unawaited(refreshAvailability());
    }
  }

  @override
  void didUpdateWidget(covariant CatalogBrowser oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialCategory != widget.initialCategory ||
        oldWidget.home != widget.home) {
      category = widget.home ? 'songs' : widget.initialCategory;
      selectedGroup = null;
      groupHistory.clear();
      loadSort();
      clearSelection();
      controlsExpanded = false;
      try {
        filters = CatalogFilters.fromJson(
          jsonDecode(
            widget.settings.visualChoice('catalog_filters_$category', '{}'),
          ) as Map<String, dynamic>,
        );
      } catch (_) {
        filters = CatalogFilters();
      }
    }
    if (!listEquals(oldWidget.tracks, widget.tracks) ||
        !setEquals(oldWidget.favorites, widget.favorites) ||
        oldWidget.revision != widget.revision ||
        mergeArtists !=
            widget.settings.visualBool('merge_artists', fallback: true) ||
        mergeAlbums !=
            widget.settings.visualBool('merge_albums', fallback: true)) {
      if (!setEquals(oldWidget.favorites, widget.favorites)) {
        dataRevision = ++memory.revision;
      }
      if (category == 'favorites') {
        pageTracks = pageTracks
            .where((track) => widget.favorites.contains(track.id))
            .toList();
      }
      mergeArtists = widget.settings.visualBool(
        'merge_artists',
        fallback: true,
      );
      mergeAlbums = widget.settings.visualBool('merge_albums', fallback: true);
      if (category == 'albums' && selectedGroup != null) {
        final ids = selectedGroup!.tracks.map((t) => t.id).toSet();
        final updated = widget.tracks.where((t) => ids.contains(t.id)).toList();
        if (updated.isNotEmpty) {
          final first = updated.first;
          selectedGroup = CatalogGroup(
            albumKey(first),
            first.album.isEmpty ? 'Sem álbum' : first.album,
            updated,
          );
        }
      }
      cachedIndex = null;
      if (oldWidget.revision != widget.revision ||
          !listEquals(oldWidget.tracks, widget.tracks)) {
        scheduleRefresh();
      }
    }
    if (oldWidget.statsRevision != widget.statsRevision &&
        oldWidget.revision == widget.revision) {
      unawaited(refreshStats());
    }
  }

  /// After a play only the statistics are read again: no file checks, no new
  /// index and the prepared views that do not use play counts stay.
  Future<void> refreshStats() async {
    final request = generation;
    try {
      final next = await widget.store.listeningStats();
      if (!mounted || request != generation) return;
      if (sameCatalogData(stats, next)) return;
      setState(() {
        stats
          ..clear()
          ..addAll(next);
        memory.stats = stats;
        memory.statsVersion++;
      });
    } catch (_) {
      // The next full refresh reads them again.
    }
  }

  @override
  void dispose() {
    catalogWorkGeneration++;
    generation++;
    BackgroundMode.instance.removeListener(backgroundChanged);
    availabilityTimer?.cancel();
    refreshTimer?.cancel();
    prewarmTimer?.cancel();
    inputTimer?.cancel();
    quickInput.dispose();
    if (pageCriteria.isNotEmpty && alphabetScroll.hasClients) {
      memory.scrollPositions[pageCriteria] = alphabetScroll.offset;
    }
    alphabetScroll.dispose();
    widget.downloads.removeListener(scheduleAvailability);
    widget.downloads.cache?.removeListener(cacheChanged);
    super.dispose();
  }

  int cacheFiles = 0;
  void cacheChanged() {
    final files = widget.downloads.cache?.filesRevision ?? 0;
    if (files == cacheFiles) return;
    cacheFiles = files;
    scheduleAvailability();
  }

  void scheduleAvailability() {
    availabilityTimer?.cancel();
    availabilityTimer = Timer(const Duration(milliseconds: 1000), () {
      if (!mounted) return;
      if (widget.downloads.running || widget.downloads.cache?.current != null) {
        scheduleAvailability();
        return;
      }
      unawaited(refreshAvailability());
    });
  }

  Timer? availabilityTimer;
  bool checkingAvailability = false;

  /// Finished availability checks (used by tests).
  int availabilityChecks = 0;

  /// With the window hidden nothing is read; coming back catches up.
  void backgroundChanged() {
    if (!mounted || BackgroundMode.instance.active) return;
    if (memory.dirty) {
      scheduleRefresh();
    } else if (memory.availabilityDirty) {
      scheduleAvailability();
    }
  }

  /// Files kept by downloads and by the playback cache.
  Future<List<Map<String, Object?>>> managedFiles() async => [
    for (final row in await widget.store.downloadTasks(includeCovers: false))
      if (row['status'] == 'complete' &&
          row['download_path'] is String &&
          (row['received'] as int) > 0)
        {
          'id': row['id'],
          'path': row['download_path'],
          'bytes': row['received'],
        },
    for (final row
        in await widget.downloads.cache?.rows(validOnly: true) ??
            <Map<String, Object?>>[])
      {'id': row['track_id'], 'path': row['path'], 'bytes': row['bytes']},
  ];

  /// After a download or a cached cloud track only the offline marks are read
  /// again. A full [refresh] would prepare the whole library after each song
  /// played from the cloud.
  Future<void> refreshAvailability() async {
    if (BackgroundMode.instance.active) {
      memory.availabilityDirty = true;
      return;
    }
    if (refreshingData || checkingAvailability) {
      scheduleAvailability();
      return;
    }
    checkingAvailability = true;
    memory.availabilityDirty = false;
    final request = generation;
    try {
      final available = await compute(validOfflineFiles, await managedFiles());
      if (!mounted) return;
      if (request != generation) {
        // A full refresh started meanwhile and reads the same files.
        return;
      }
      for (final t in widget.tracks) {
        if (t.localPath != null && offline.contains(t.id)) available.add(t.id);
      }
      if (setEquals(offline, available)) return;
      setState(() {
        offline
          ..clear()
          ..addAll(available);
        memory.offline = offline;
        memory.offlineVersion++;
      });
    } catch (_) {
      memory.availabilityDirty = true;
    } finally {
      checkingAvailability = false;
      availabilityChecks++;
    }
  }

  void scheduleRefresh() {
    refreshTimer?.cancel();
    refreshTimer = Timer(const Duration(milliseconds: 250), refresh);
  }

  Future<void> refresh() async {
    if (refreshingData) {
      refreshAgain = true;
      generation++;
      return;
    }
    if (BackgroundMode.instance.active && memory.ready) {
      memory.dirty = true;
      return;
    }
    refreshingData = true;
    if (mounted) setState(() => refreshing = true);
    final request = ++generation;
    try {
      final results = await Future.wait([
        widget.store.listeningStats(),
        widget.store.sourceMemberships(),
        widget.store.playlists(),
      ]);
      final candidates = <Map<String, Object?>>[
        for (final t in widget.tracks)
          if (t.localPath != null) {'id': t.id, 'path': t.localPath},
        ...await managedFiles(),
      ];
      final available = await compute(validOfflineFiles, candidates);
      if (!mounted || request != generation) return;
      final nextStats = results[0] as Map<String, Map<String, Object?>>;
      final nextSources = results[1] as Map<String, List<Map<String, Object?>>>;
      final nextPlaylists = results[2] as List<Map<String, Object?>>;
      final changed =
          !memory.ready ||
          memory.catalogRevision != widget.revision ||
          !sameCatalogData(stats, nextStats) ||
          !sameCatalogData(sources, nextSources) ||
          !setEquals(offline, available);
      setState(() {
        if (changed) {
          stats = nextStats;
          sources = nextSources;
          offline = available;
          cachedIndex = null;
          memory.index = null;
          memory.derived.clear();
          dataRevision = ++memory.revision;
        }
        if (!sameCatalogData(playlists, nextPlaylists)) {
          playlists = nextPlaylists;
        }
        refreshing = false;
        memory
          ..ready = true
          ..dirty = false
          ..availabilityDirty = false
          ..catalogRevision = widget.revision
          ..stats = stats
          ..sources = sources
          ..playlists = playlists
          ..offline = offline;
        error = null;
      });
      schedulePrewarm();
    } catch (_) {
      if (mounted && request == generation) {
        setState(() {
          refreshing = false;
          error = 'Não foi possível atualizar a biblioteca. Tente novamente.';
        });
      }
    } finally {
      refreshingData = false;
      if (refreshAgain && mounted) {
        refreshAgain = false;
        scheduleRefresh();
      }
    }
  }

  CatalogIndex get index {
    final favorites = widget.settings.collectionFavorites;
    cachedIndex ??= memory.indexRevision == widget.revision
        ? memory.index
        : null;
    if (cachedIndex != null &&
        listEquals(cachedIndex!.tracks, widget.tracks) &&
        setEquals(cachedIndex!.collectionFavorites, favorites) &&
        setEquals(cachedIndex!.favorites, widget.favorites) &&
        cachedIndex!.mergeArtists == mergeArtists &&
        cachedIndex!.mergeAlbums == mergeAlbums) {
      return cachedIndex!;
    }
    memory.derived.clear();
    memory.favorites.clear();
    memory.indexRevision = widget.revision;
    return memory.index = cachedIndex = CatalogIndex(
      tracks: widget.tracks,
      favorites: widget.favorites,
      offline: offline,
      stats: stats,
      sources: sources,
      collectionFavorites: favorites,
      mergeArtists: widget.settings.visualBool('merge_artists', fallback: true),
      mergeAlbums: widget.settings.visualBool('merge_albums', fallback: true),
    );
  }

  String get viewCategory => selectedGroup != null && category == 'albums'
      ? 'album_tracks'
      : selectedGroup != null &&
            artistTab == 'albums' &&
            {'artists', 'albumArtists'}.contains(category)
      ? 'albums'
      : detailGroups ??
            (category == 'favorites' &&
                    selectedGroup == null &&
                    {'albums', 'artists'}.contains(favoriteTab)
                ? favoriteTab
                : category);
  String get view => widget.settings.visualChoice(
    '${viewCategory}_view',
    widget.settings.visualChoice('songs_view', 'compact'),
  );
  String get densityKey =>
      viewCategory == 'album_tracks' ? 'album_tracks_dense' : 'catalog_dense';
  String get cardSizeKey => viewCategory == 'album_tracks'
      ? 'album_tracks_card_size'
      : 'media_card_size';
  MediaCardSizeScope get cardSizes =>
      viewCategory != 'album_tracks' && MediaCardSizeScope.of(context) != null
      ? MediaCardSizeScope.of(context)!
      : MediaCardSizeScope(
          value: widget.settings.visualChoice(cardSizeKey, 'Medium'),
          settings: widget.settings,
          contextKey: viewCategory,
          onChanged: (value) =>
              widget.settings.updateVisual(cardSizeKey, value),
          child: const SizedBox(),
        );
  double get cardHeight =>
      (cardSizes.compactArtwork + 16) *
      MediaQuery.textScalerOf(context).scale(1);
  bool get dense => widget.settings.visualBool(densityKey, fallback: false);
  List<String> get columns =>
      (widget.settings.preferences.getStringList('visual.songs_columns') ??
              ['artist', 'album', 'duration', 'source', 'offline'])
          .where(catalogColumns.containsKey)
          .toList();
  Future<void> saveFilters() => widget.settings.updateVisual(
    'catalog_filters_$category',
    jsonEncode(filters.toJson()),
  );
  int homeReset = 0;
  void resetRoot(String value) {
    chooseCategory(value);
    setState(() {
      groupHistory.clear();
      homeReset++;
      if (value == 'songs') {
        sort = 'title';
        descending = false;
        widget.settings.updateVisual('sort_songs', 'title');
        widget.settings.updateVisual('descending_songs', false);
      }
    });
  }

  void chooseCategory(String value) {
    setState(() {
      category = value;
      try {
        filters = CatalogFilters.fromJson(
          jsonDecode(
            widget.settings.visualChoice('catalog_filters_$value', '{}'),
          ) as Map<String, dynamic>,
        );
      } catch (_) {
        filters = CatalogFilters();
      }
      selectedGroup = null;
      clearSelection();
      anchor = null;
      loadSort();
      quick = widget.settings.visualChoice('quick_$value', '');
      quickInput.text = quick;
    });
    widget.settings.updateVisual('library_category', value);
  }

  List<Track> filtered() {
    final signature = catalogSignature(
      category,
      sort,
      descending,
      filters,
      active: activeSort,
      activeDirection: activeDescending,
    );
    if (signature == filteredSignature) return cachedFiltered;
    final saved = memory.derived[signature];
    if (saved != null) {
      catalogWorkGeneration++;
      pendingCatalogSignature = null;
      derivingCatalog = false;
      filteredSignature = signature;
      cachedFiltered = saved.tracks;
      cachedGroups = saved.groups
          .where(
            (g) =>
                !filters.favorites ||
                !{'albums', 'artists', 'albumArtists'}.contains(category) ||
                favoriteCollection(collectionKey(g, category)!, g.tracks),
          )
          .toList();
      // Prepared groups follow the list order only outside an opened group.
      groupsSignature = selectedGroup == null
          ? '$category|$sort|$descending|${identityHashCode(cachedFiltered)}'
          : '';
      return cachedFiltered;
    }
    final effective = effectiveFilters(category, filters);
    if (widget.tracks.length > 1000) {
      if (pendingCatalogSignature != signature) {
        pendingCatalogSignature = signature;
        derivingCatalog = true;
        final request = ++catalogWorkGeneration;
        final work = (
          index: index,
          filters: effective,
          text: widget.query,
          sort: activeSort,
          descending: activeDescending,
          category: category,
        );
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          if (!mounted || request != catalogWorkGeneration) return;
          Future<CatalogResult>? job;
          try {
            await Future<void>.delayed(const Duration(milliseconds: 180));
            if (!mounted || request != catalogWorkGeneration) return;
            final active = activeCatalogWork;
            if (active != null) {
              try {
                await active;
              } catch (_) {}
            }
            if (!mounted || request != catalogWorkGeneration) return;
            job = memory.derivedJobs.putIfAbsent(
              signature,
              () {
                final target = work.index;
                return compute(prepareCatalogIds, work)
                    .then(target.resolve)
                    .whenComplete(() {
                      memory.derivedJobs.remove(signature);
                    });
              },
            );
            activeCatalogWork = job;
            final result = await job;
            memory.derived[signature] = result;
            while (memory.derived.length > 16) {
              memory.derived.remove(memory.derived.keys.first);
            }
            if (!mounted || request != catalogWorkGeneration) return;
            setState(() {
              filteredSignature = signature;
              cachedFiltered = result.tracks;
              groupsSignature = selectedGroup == null
                  ? '${work.category}|$sort|$descending|${identityHashCode(cachedFiltered)}'
                  : '';
              cachedGroups = result.groups
                  .where(
                    (g) =>
                        !filters.favorites ||
                        !{
                          'albums',
                          'artists',
                          'albumArtists',
                        }.contains(category) ||
                        favoriteCollection(
                          collectionKey(g, category)!,
                          g.tracks,
                        ),
                  )
                  .toList();
              derivingCatalog = false;
              pendingCatalogSignature = null;
            });
          } catch (_) {
            if (mounted && request == catalogWorkGeneration) {
              setState(() {
                error = 'Não foi possível preparar esta visualização. Tente novamente.';
                derivingCatalog = false;
                filteredSignature = signature;
                // Preserve the last successful view after a failed refresh.
                pendingCatalogSignature = null;
              });
            }
          } finally {
            if (identical(activeCatalogWork, job)) activeCatalogWork = null;
          }
        });
      }
      return cachedFiltered;
    }
    filteredSignature = signature;
    return cachedFiltered = index.query(
      effective,
      text: widget.query,
      quick: '',
      sort: activeSort,
      descending: activeDescending,
    );
  }

  List<CatalogGroup> catalogGroups(List<Track> values) {
    if (derivingCatalog) return cachedGroups;
    final signature =
        '$category|$sort|$descending|$statsKey|${identityHashCode(values)}';
    if (signature != groupsSignature) {
      groupsSignature = signature;
      cachedGroups = index.sortGroups(
        index
            .groups(category, values)
            .where(
              (g) =>
                  !filters.favorites ||
                  !{'albums', 'artists', 'albumArtists'}.contains(category) ||
                  favoriteCollection(collectionKey(g, category)!, g.tracks),
            )
            .toList(),
        sort,
        descending,
        category: category,
      );
    }
    return cachedGroups;
  }

  void select(Track track, List<Track> visible, {bool checkbox = false}) {
    final shift = HardwareKeyboard.instance.isShiftPressed;
    final control = HardwareKeyboard.instance.isControlPressed;
    if (shift && anchor != null) {
      final start = visible.indexWhere((t) => t.id == anchor),
          end = visible.indexWhere((t) => t.id == track.id);
      if (start >= 0 && end >= 0) {
        setState(
          () => selectedIds.addAll(
            visible
                .sublist(
                  start < end ? start : end,
                  (start > end ? start : end) + 1,
                )
                .map((t) => t.id),
          ),
        );
      }
    } else if (checkbox || control || selectedIds.isNotEmpty) {
      setState(() {
        if (!selectedIds.remove(track.id)) selectedIds.add(track.id);
        anchor = track.id;
      });
    } else {
      widget.onPlay(visible, visible.indexWhere((t) => t.id == track.id));
    }
  }

  Future<void> batch(String action, List<Track> values) async {
    await widget.onAction(action, List.of(values));
    if ({
      'favorite',
      'unfavorite',
      'playlist',
      'save',
      'edit',
      'merge',
      'hide',
      'unhide',
    }.contains(action)) {
      await refresh();
    }
  }

  Iterable<String> collectionAliases(String collection, List<Track> values) =>
      collection.startsWith('album:') && values.isNotEmpty
      ? values.expand(albumFavoriteAliases).toSet()
      : collection.startsWith('artist:')
      ? widget.settings.collectionFavorites.where(
          (key) =>
              key.startsWith('artist:') &&
              artistNameKey(key.substring(7)) ==
                  artistNameKey(collection.substring(7)),
        )
      : const [];

  bool favoriteCollection(String collection, List<Track> values) =>
      widget.settings.collectionFavorites.contains(collection) ||
      collectionAliases(
        collection,
        values,
      ).any(widget.settings.collectionFavorites.contains);

  Widget actions(
    List<Track> values, {
    String? collection,
  }) => PopupMenuButton<String>(
    tooltip: ui(context, 'Ações da coleção'),
    onSelected: (action) async {
      if ((action == 'artist_mix' || action == 'artist_radio') &&
          collection != null) {
        await widget.onArtistSelection?.call(
          collection.substring(7),
          action == 'artist_radio',
          filtered(),
          'preview',
        );
      } else if (action == 'collection' && collection != null) {
        await widget.settings.favoriteCollection(
          collection,
          aliases: collectionAliases(collection, values),
        );
      } else {
        await batch(action, values);
      }
    },
    itemBuilder: (_) => [
      const PopupMenuItem(value: 'play', child: UiText('Reproduzir')),
      if (collection?.startsWith('artist:') == true &&
          widget.onArtistSelection != null) ...[
        const PopupMenuItem(value: 'artist_mix', child: UiText('Artist mix')),
        const PopupMenuItem(
          value: 'artist_radio',
          child: UiText('Artist radio'),
        ),
      ],
      if (collection?.startsWith('artist:') != true)
        const PopupMenuItem(
          value: 'mix',
          child: UiText('Iniciar mix a partir deste item'),
        ),
      if (collection?.startsWith('artist:') != true)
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
      const PopupMenuItem(value: 'favorite', child: UiText('Favoritar faixas')),
      const PopupMenuItem(
        value: 'unfavorite',
        child: UiText('Remover favoritos das faixas'),
      ),
      if (collection != null)
        PopupMenuItem(
          value: 'collection',
          child: UiText(
            favoriteCollection(collection, values)
                ? 'Remover favorito da coleção'
                : 'Favoritar coleção',
          ),
        ),
      const PopupMenuItem(
        value: 'playlist',
        child: UiText('Adicionar à playlist'),
      ),
      const PopupMenuItem(
        value: 'save',
        child: UiText('Salvar seleção como playlist'),
      ),
      const PopupMenuItem(
        value: 'offline',
        child: UiText('Disponibilizar offline'),
      ),
      PopupMenuItem(
        value: values.every((t) => t.libraryHidden) ? 'unhide' : 'hide',
        child: UiText(
          values.every((t) => t.libraryHidden)
              ? 'Reexibir na biblioteca'
              : 'Ocultar da biblioteca',
        ),
      ),
    ],
  );
  List<Track> get catalogItems => widget.tracks
      .where(
        (t) =>
            filters.visibility == 'all' ||
            t.libraryHidden == (filters.visibility == 'hidden'),
      )
      .toList();

  String cell(Track t, String column) => switch (column) {
    'artist' => t.artistNames.join('; '),
    'album' => t.album.isEmpty ? 'Sem álbum' : t.album,
    'duration' => catalogTime(t.duration),
    'track' => '${t.trackNumber ?? '—'} / ${effectiveDiscNumber(t) ?? '—'}',
    'year' => t.year?.toString() ?? 'Não informado',
    'genre' => t.genreNames.isEmpty ? 'Não informado' : t.genreNames.join('; '),
    'format' => trackFormat(t).isEmpty ? 'Não informado' : trackFormat(t),
    'source' =>
      '${t.provider == 'local' ? 'Local' : t.provider} · ${t.account}',
    'offline' => offline.contains(t.id) ? 'Disponível' : 'Indisponível',
    'favorite' => index.isFavorite(t) ? 'Sim' : 'Não',
    'plays' => index.plays(t).toString(),
    'last' => catalogDate(index.lastPlayed(t)),
    'added' => catalogDate(t.addedAt),
    _ => '',
  };
  Widget trackDetails(
    List<Track> values, {
    bool paged = false,
    List<Track>? queue,
  }) => MediaDetailsTable(
    onChooseColumns: chooseColumns,
    columnKey: 'catalog_tracks',
    controller: rootScroll,
    headers: [
      if (category == 'albums') '#',
      ui(context, 'Título'),
      ...columns.map((c) => ui(context, catalogColumns[c] ?? c)),
      '',
    ],
    widths: [
      if (category == 'albums') 64,
      340,
      ...columns.map((_) => 175.0),
      72,
    ],
    itemCount: values.length,
    rowBuilder: (i) {
      final t = values[i];
      return [
        if (category == 'albums')
          Text(t.trackNumber?.toString() ?? (i + 1).toString()),
        dragTrack(
          t,
          paged ? widget.tracks : queue ?? values,
          InkWell(
            onTap: () => paged ? selectPaged(t) : select(t, queue ?? values),
            child: Row(
              children: [
                if (showSelection || selectedIds.isNotEmpty)
                  Checkbox(
                    value: selectedIds.contains(t.id),
                    onChanged: (_) => paged
                        ? selectPaged(t, checkbox: true)
                        : select(t, queue ?? values, checkbox: true),
                  ),
                SizedBox.square(dimension: 32, child: TrackCover(track: t)),
                const SizedBox(width: 12),
                Expanded(child: Text(t.title)),
              ],
            ),
          ),
        ),
        ...columns.map(
          (c) => InkWell(
            onTap: c == 'artist'
                ? () => openArtist(t.artistNames.first)
                : c == 'album' && t.album.isNotEmpty
                ? () => openTrackCollection(t, true)
                : null,
            child: Text(
              {'duration', 'offline', 'favorite'}.contains(c) ||
                      {'Sem álbum', 'Não informado'}.contains(cell(t, c))
                  ? ui(context, cell(t, c))
                  : cell(t, c),
            ),
          ),
        ),
        widget.trackActions(t),
      ];
    },
  );
  Widget trackList(List<Track> values, {bool paged = false}) {
    if (values.isEmpty) return empty();
    if (view == 'compact_card') {
      return GridView.builder(
        padding: dockPadding(context),
        controller: rootScroll,
        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: cardSizes.compactWidth,
          mainAxisExtent: cardHeight,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
        ),
        itemCount: values.length,
        itemBuilder: (_, i) => compactTrack(values, i, paged: paged),
      );
    }
    Widget check(Track t) => !showSelection && selectedIds.isEmpty
        ? const SizedBox.shrink()
        : Checkbox(
            value: selectedIds.contains(t.id),
            onChanged: (_) => paged
                ? selectPaged(t, checkbox: true)
                : select(t, values, checkbox: true),
          );
    final rows = view == 'detailed'
        ? trackDetails(values, paged: paged)
        : ListView.builder(
            padding: dockPadding(context),
            controller: rootScroll,
            itemCount: values.length,
            itemBuilder: (context, i) {
              final t = values[i];
              return dragTrack(
                t,
                paged ? widget.tracks : values,
                ItemActionRegion(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
                      ),
                    ),
                    child: ListTile(
                    tileColor: selectedIds.contains(t.id)
                        ? Theme.of(context).colorScheme.secondaryContainer
                        : null,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                    dense: dense,
                    selected: false,
                    leading: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        check(t),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: SizedBox.square(
                            dimension: dense ? 32 : 40,
                            child: TrackCover(track: t),
                          ),
                        ),
                      ],
                    ),
                    title: Text(
                      t.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      '${t.artistNames.join('; ')}${t.album.isEmpty ? '' : ' · ${t.album}'}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: widget.trackActions(t),
                    onTap: () => paged ? selectPaged(t) : select(t, values),
                  ),
                  ),
                ),
              );
            },
          );
    return Column(
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              spacing: 8,
              children: [
                IconButton(
                  tooltip: ui(context, 'Selecionar faixas'),
                  isSelected: showSelection,
                  onPressed: () =>
                      setState(() => showSelection = !showSelection),
                  icon: const MtIcon(Icons.checklist),
                ),
                Text(
                  uiFormat(
                    context,
                    '${paged ? pageTotal : values.length} músicas · ${selectedIds.length} selecionadas',
                    '${paged ? pageTotal : values.length} tracks · ${selectedIds.length} selected',
                  ),
                ),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    textStyle: TextStyle(
                      fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily,
                      fontSize: 13,
                    ),
                  ),
                  onPressed: paged
                      ? selectAllPaged
                      : () => setState(
                          () => selectedIds = values.map((t) => t.id).toSet(),
                        ),
                  child: const UiText('Selecionar todas'),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: KeyedSubtree(
            key: ValueKey(paged ? '$pageSignature:$pageOffset' : 'collection'),
            child: rows,
          ),
        ),
      ],
    );
  }

  void openTrackCollection(
    Track track,
    bool album, {
    bool preferAlbumArtist = false,
  }) {
    chooseCategory(
      album
          ? 'albums'
          : preferAlbumArtist
          ? 'albumArtists'
          : 'artists',
    );
    final artist = preferAlbumArtist
        ? navigationArtistName(track)
        : track.artistNames.first;
    final groups = index.groups(category, catalogItems);
    final group = groups
        .where(
          (g) => album
              ? g.tracks.any((t) => albumKey(t) == albumKey(track))
              : artistNameKey(g.name) == artistNameKey(artist),
        )
        .firstOrNull;
    if (group != null) setState(() => selectedGroup = group);
  }

  Widget empty() => Center(
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const MtIcon(Icons.library_music, size: 48),
          const SizedBox(height: 16),
          Text(
            widget.tracks.isEmpty
                ? 'Adicione uma fonte para começar sua biblioteca.'
                : 'Nenhum resultado. Ajuste a busca e os filtros.',
            textAlign: TextAlign.center,
          ),
          if (widget.tracks.isEmpty)
            TextButton(
              onPressed: widget.onAddSource,
              child: const UiText('Adicionar fonte'),
            ),
        ],
      ),
    ),
  );
  void openGroup(CatalogGroup g, {String? type}) => setState(() {
    if (selectedGroup != null) {
      groupHistory.add((category, selectedGroup, artistTab));
    }
    if (type != null) category = type;
    selectedGroup = g;
    clearSelection();
    artistTab = 'albums';
    detailSortChoice = null;
    detailDescending = false;
  });
  Widget groupImage(CatalogGroup g, String type, {bool offline = false}) =>
      {'artists', 'albumArtists'}.contains(type)
      ? ArtistPortrait(
          artist: g.name,
          enabled: widget.settings.visualBool('artist_photos'),
          offline: offline,
          fallbackTrack: g.tracks.where((t) => t.hasArtwork).firstOrNull,
          cachedOnly: widget.settings.visualBool(
            'offline_only',
            fallback: false,
          ),
        )
      : type == 'albums'
      ? TrackCover(
          album: true,
          offline: offline,
          track:
              g.tracks.where((t) => t.hasArtwork).firstOrNull ?? g.tracks.first,
        )
      : {'genres', 'years', 'decades'}.contains(type)
      ? MediaBadges(
          offline: offline,
          child: CategoryArtwork(label: g.name, kind: type),
        )
      : MtIcon(switch (type) {
          'genres' => Icons.piano,
          'years' || 'decades' => Icons.calendar_month,
          _ => Icons.folder,
        }, size: 44);
  static bool roundCovers(String type) =>
      type == 'artists' || type == 'albumArtists';

  String? collectionKey(CatalogGroup g, String type) => type == 'albums'
      ? 'album:${g.id}'
      : {'artists', 'albumArtists'}.contains(type)
      ? 'artist:${g.name}'
      : null;
  Widget groupActions(CatalogGroup group, String type) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (type == 'albums')
        IconButton(
          tooltip: ui(context, 'Reproduzir'),
          onPressed: () => batch('play', ordered(group.tracks)),
          icon: const MtIcon(Icons.play_arrow),
        ),
      actions(group.tracks, collection: collectionKey(group, type)),
    ],
  );
  Widget dragAlbum(CatalogGroup group, String type, Widget child) =>
      AlbumQueueDrag(
        tracks: type == 'albums' ? group.tracks : null,
        title: group.name,
        child: child,
      );
  /// Year and genre tiles of the 4.0 design: soft two-tone gradient, big
  /// name in the bottom-left corner and the track count under it.
  Widget pastelGroup(CatalogGroup group, String type, int position) {
    const palettes = [
      (Color(0xffFFE1E1), Color(0xffF5D5EF)),
      (Color(0xffFCE7A9), Color(0xffF7D8C6)),
      (Color(0xffD3EBD4), Color(0xffF6DFC0)),
      (Color(0xffF1D5EE), Color(0xffE3DFCD)),
      (Color(0xffF5D6CA), Color(0xffFFD8CF)),
      (Color(0xffFFDBC0), Color(0xffFFE3DA)),
      (Color(0xffE5E0C8), Color(0xffFBE5A5)),
    ];
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final pair = palettes[position % palettes.length];
    Color tone(Color c) => dark
        ? Color.alphaBlend(c.withValues(alpha: .22), theme.colorScheme.surface)
        : c;
    final year = type != 'genres';
    final ink = theme.colorScheme.onSurface;
    return dragAlbum(
      group,
      type,
      ItemActionRegion(
        child: Material(
          key: ValueKey('collection.${group.id}'),
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: theme.colorScheme.outlineVariant),
          ),
          child: Ink(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [tone(pair.$1), tone(pair.$2)],
              ),
            ),
            child: InkWell(
              onTap: () => tapGroup(group, type),
              child: Stack(
                children: [
                  if (!year)
                    Positioned(
                      right: -12,
                      top: -12,
                      child: Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(
                            alpha: dark ? .06 : .28,
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    left: 16,
                    right: 12,
                    bottom: 14,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          group.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: MtDesign.headingFont,
                            fontSize: year ? 32 : 21,
                            height: 1.1,
                            letterSpacing: year ? -.5 : -.2,
                            fontWeight: year ? FontWeight.w700 : FontWeight.w600,
                            color: ink,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          uiCount(context, group.tracks.length, 'faixa', 'faixas'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: ink.withValues(alpha: .75),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget compactGroup(CatalogGroup group, String type) => CompactMediaCard(
    dragTracks: type == 'albums' ? group.tracks : null,
    key: ValueKey('collection.${group.id}'),
    artwork: groupImage(group, type),
    title: group.name,
    subtitle: uiCount(context, group.tracks.length, 'faixa', 'faixas'),
    actions: groupActions(group, type),
    onTap: () => tapGroup(group, type),
  );
  Widget groupDetails(List<CatalogGroup> values, String type) =>
      MediaDetailsTable(
        controller: rootScroll,
        columnKey: 'catalog_groups_$type',
        headers: [
          ui(context, 'Título'),
          ui(context, 'Artista'),
          ui(context, 'Músicas'),
          ui(context, 'Duração'),
          '',
        ],
        widths: const [300, 220, 110, 130, 128],
        itemCount: values.length,
        rowBuilder: (i) {
          final g = values[i];
          return [
            dragAlbum(
              g,
              type,
              InkWell(
                onTap: () => picking ? pickGroup(g) : tapGroup(g, type),
                child: Row(
                  children: [
                    if (picking)
                      Checkbox(
                        value: pickedGroups.contains(g.id),
                        onChanged: (_) => pickGroup(g),
                      ),
                    SizedBox.square(dimension: 32, child: groupImage(g, type)),
                    const SizedBox(width: 8),
                    Expanded(child: Text(g.name)),
                  ],
                ),
              ),
            ),
            Text(g.tracks.first.albumArtistNames.join('; ')),
            Text(g.tracks.length.toString()),
            Text(
              catalogTime(
                g.tracks.fold(Duration.zero, (sum, t) => sum + t.duration),
              ),
            ),
            groupActions(g, type),
          ];
        },
      );
  Widget groups(List<CatalogGroup> values, String type) {
    if (values.isEmpty) return empty();
    shownGroups = values;
    shownGroupsType = type;
    final smallCards =
        widget.settings.visualChoice('${type}_view', '') == 'compact_card';
    if (!smallCards &&
        !widget.settings.visualBool('${type}_grid') &&
        view == 'detailed') {
      return groupDetails(values, type);
    }
    if (!smallCards &&
        widget.settings.visualBool('${type}_grid') &&
        {'years', 'decades', 'genres'}.contains(type)) {
      final scale = MediaQuery.textScalerOf(context).scale(1);
      // The size chosen in View; Medium keeps the measures of the design.
      final factor = (cardSizes.gridWidth / 196).clamp(.7, 1.7);
      return GridView.builder(
        controller: rootScroll,
        padding: dockPadding(context, const EdgeInsets.only(bottom: 24)),
        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 200 * factor,
          mainAxisExtent: 130 * factor.clamp(.8, 1.4) + 20 * (scale - 1),
          mainAxisSpacing: 16,
          crossAxisSpacing: 20,
        ),
        itemCount: values.length,
        itemBuilder: (_, i) =>
            pickable(values[i], pastelGroup(values[i], type, i), radius: 24),
      );
    }
    if (smallCards) {
      return GridView.builder(
        padding: dockPadding(context),
        controller: rootScroll,
        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: cardSizes.compactWidth,
          mainAxisExtent: cardHeight,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
        ),
        itemCount: values.length,
        itemBuilder: (_, i) =>
            pickable(values[i], compactGroup(values[i], type)),
      );
    }
    final grid = widget.settings.visualBool('${type}_grid');
    final size = smallCards ? 120.0 : cardSizes.gridWidth;
    final scale = MediaQuery.textScalerOf(context).scale(1);
    if (!grid) {
      return ListView.builder(
        padding: dockPadding(context),
        controller: rootScroll,
        itemCount: values.length,
        itemBuilder: (context, i) {
          final g = values[i];
          return pickable(
            g,
            dragAlbum(
            g,
            type,
            ItemActionRegion(
              child: ListTile(
                dense: dense,
                leading: SizedBox.square(
                  dimension: view == 'detailed' ? 64 : 40,
                  child: groupImage(g, type),
                ),
                title: Text(
                  g.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  view == 'detailed'
                      ? '${uiCount(context, g.tracks.length, 'música', 'músicas')} · ${uiCount(context, index.groups('albums', g.tracks).length, 'álbum', 'álbuns')} · ${catalogTime(g.tracks.fold(Duration.zero, (sum, t) => sum + t.duration))}'
                      : uiCount(context, g.tracks.length, 'música', 'músicas'),
                ),
                trailing: actions(g.tracks, collection: collectionKey(g, type)),
                onTap: () => tapGroup(g, type),
              ),
            ),
          ),
            radius: 12,
          );
        },
      );
    }
    return GridView.builder(
      padding: dockPadding(context),
      controller: rootScroll,
      gridDelegate: CoverGridDelegate(
        maxCrossAxisExtent: size + 50,
        textExtent: 10 + 40 * scale,
        crossAxisSpacing: 20,
        mainAxisSpacing: 28,
      ),
      itemCount: values.length,
      itemBuilder: (context, i) {
        final g = values[i];
        return pickable(
          outset: 5,
          g,
          dragAlbum(
          g,
          type,
          ItemActionRegion(
            child: InkWell(
              // Cards react to hover on the artwork (CoverStack), not with a box.
              hoverColor: Colors.transparent,
              highlightColor: Colors.transparent,
              splashFactory: NoSplash.splashFactory,
              onTap: () => tapGroup(g, type),
              borderRadius: BorderRadius.circular(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AspectRatio(
                    aspectRatio: 1,
                    child: _CoverClip(
                      round: roundCovers(type),
                      child: CoverStack(
                      cover: groupImage(
                        g,
                        type,
                        offline: g.tracks.every((t) => offline.contains(t.id)),
                      ),
                      actions: [
                        (
                          Alignment.topLeft,
                          IconButton(
                            tooltip: ui(context, 'Reproduzir'),
                            onPressed: () => widget.onPlay(g.tracks, 0),
                            icon: const MtIcon(Icons.play_arrow),
                          ),
                        ),
                        (
                          Alignment.bottomRight,
                          actions(
                            g.tracks,
                            collection: collectionKey(g, type),
                          ),
                        ),
                      ],
                    ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    g.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    type == 'albums'
                        ? g.tracks.first.albumArtistNames.join('; ')
                        : uiCount(context, g.tracks.length, 'música', 'músicas'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          ),
        );
      },
    );
  }

  List<Track> ordered(List<Track> values) =>
      List.of(values)..sort(compareAlbumTracks);
  void openArtist(String name) {
    final values = catalogItems
        .where(
          (t) => [
            ...t.artistNames,
            ...t.albumArtistNames,
          ].any((a) => searchKey(a) == searchKey(name)),
        )
        .toList();
    if (values.isEmpty) return;
    openGroup(CatalogGroup(name, name, values), type: 'albumArtists');
  }

  Widget detailToolbar(bool artist) => Padding(
    padding: const EdgeInsets.only(bottom: 24),
    child: LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: constraints.maxWidth),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            spacing: 24,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  if (artist) ...[
                    for (final item in {
                      'albums': 'Discography',
                      'tracks': 'Tracks',
                    }.entries)
                      ChoiceChip(
                        label: UiText(item.value),
                        selected: artistTab == item.key,
                        onSelected: (_) => setState(() => artistTab = item.key),
                      ),
                  ] else ...[
                    Text(
                      [
                        selectedGroup!.tracks.length,
                        ui(context, 'Músicas'),
                      ].join(' '),
                    ),
                    TextButton.icon(
                      onPressed: () =>
                          setState(() => showSelection = !showSelection),
                      icon: const MtIcon(Icons.checklist),
                      label: const UiText('Select'),
                    ),
                    TextButton(
                      onPressed: () => setState(() {
                        showSelection = true;
                        selectedIds = selectedGroup!.tracks
                            .map((t) => t.id)
                            .toSet();
                      }),
                      child: const UiText('Select all'),
                    ),
                  ],
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  if (artist)
                    for (final entry in {
                      'all': 'All',
                      'favorites': 'Favorites',
                    }.entries)
                      ChoiceChip(
                        label: UiText(entry.value),
                        selected:
                            quick == entry.key ||
                            (quick.isEmpty && entry.key == 'all'),
                        onSelected: (_) => setState(() {
                          quick = entry.key;
                          filters.favorites = quick == 'favorites';
                          filters.offline = quick == 'offline';
                          filters.heard = quick == 'unheard'
                              ? 'unheard'
                              : 'all';
                        }),
                      ),
                  toolbar(detail: true),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget collectionSliver(
    List<CatalogGroup> values,
    String type, {
    bool compact = false,
  }) {
    values = index.sortGroups(
      values,
      activeSort == 'artist' && type != 'albums' ? 'title' : activeSort,
      activeDescending,
      category: type,
    );
    final smallCards =
        !compact &&
        widget.settings.visualChoice('${type}_view', '') == 'compact_card';
    final grid =
        compact || smallCards || widget.settings.visualBool('${type}_grid');
    final size = compact || smallCards ? 140.0 : cardSizes.gridWidth;
    Widget tile(int i) {
      final group = values[i];
      if (smallCards) return compactGroup(group, type);
      if (!grid) {
        return dragAlbum(
          group,
          type,
          ItemActionRegion(
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 8,
              ),
              leading: SizedBox.square(
                dimension: view == 'detailed' ? 64 : 40,
                child: groupImage(group, type),
              ),
              title: Text(
                group.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                view == 'detailed'
                    ? '${uiCount(context, group.tracks.length, 'música', 'músicas')} · ${group.tracks.first.albumArtistNames.join('; ')} · ${catalogTime(group.tracks.fold(Duration.zero, (sum, t) => sum + t.duration))}'
                    : uiCount(context, group.tracks.length, 'música', 'músicas'),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: ui(context, 'Reproduzir'),
                    onPressed: () => batch('play', ordered(group.tracks)),
                    icon: const MtIcon(Icons.play_arrow),
                  ),
                  actions(group.tracks, collection: collectionKey(group, type)),
                ],
              ),
              onTap: () => openGroup(group, type: type),
            ),
          ),
        );
      }
      return dragAlbum(
        group,
        type,
        ItemActionRegion(
          child: InkWell(
            // Cards react to hover on the artwork (CoverStack), not with a box.
            hoverColor: Colors.transparent,
            highlightColor: Colors.transparent,
            splashFactory: NoSplash.splashFactory,
            key: ValueKey('collection.${group.id}'),
            onTap: () => openGroup(group, type: type),
            borderRadius: BorderRadius.circular(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AspectRatio(
                  aspectRatio: 1,
                  child: _CoverClip(
                    round: roundCovers(type),
                    child: CoverStack(
                      cover: groupImage(group, type),
                      actions: [
                        (
                          Alignment.topLeft,
                          IconButton(
                            tooltip: ui(context, 'Reproduzir'),
                            onPressed: () =>
                                batch('play', ordered(group.tracks)),
                            icon: const MtIcon(Icons.play_arrow),
                          ),
                        ),
                        (
                          Alignment.bottomRight,
                          actions(
                            group.tracks,
                            collection: collectionKey(group, type),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                // A long word gets smaller instead of breaking in the middle.
                FittedTitle(
                  group.name,
                  maxLines: 2,
                  minSize: 12,
                  style: Theme.of(context).textTheme.titleMedium!,
                ),
                if (group.tracks.first.year != null)
                  Text(
                    '${group.tracks.first.year}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
              ],
            ),
          ),
        ),
      );
    }

    if (!grid && view == 'detailed') {
      return SliverToBoxAdapter(child: groupDetails(values, type));
    }
    return grid
        ? SliverGrid.builder(
            gridDelegate: smallCards
                ? SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: cardSizes.compactWidth,
                    mainAxisExtent: cardHeight,
                    crossAxisSpacing: 24,
                    mainAxisSpacing: 24,
                  )
                : CoverGridDelegate(
                    maxCrossAxisExtent: size + 40,
                    textExtent: groupTextExtent(context),
                    crossAxisSpacing: 24,
                    mainAxisSpacing: 24,
                  ),
            itemCount: values.length,
            itemBuilder: (_, i) => tile(i),
          )
        : SliverList.builder(
            itemCount: values.length,
            itemBuilder: (_, i) => tile(i),
          );
  }

  /// Two title lines and the year, at the sizes chosen in Settings.
  double groupTextExtent(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scaler = MediaQuery.textScalerOf(context);
    return 12 +
        (scaler.scale(text.titleMedium?.fontSize ?? 16) * 2 +
                scaler.scale(text.bodySmall?.fontSize ?? 12)) *
            1.45;
  }

  Widget dragTrack(Track t, List<Track> order, Widget child) {
    final data = selectedIds.contains(t.id)
        ? order.where((item) => selectedIds.contains(item.id)).toList()
        : [t];
    return Draggable<List<Track>>(
      data: data,
      feedback: Material(
        elevation: 4,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Text(data.length == 1 ? t.title : '${data.length} ♪'),
        ),
      ),
      child: child,
    );
  }

  Widget compactTrack(
    List<Track> values,
    int i, {
    bool paged = false,
    List<Track>? queue,
  }) {
    final t = values[i];
    return dragTrack(
      t,
      paged ? widget.tracks : queue ?? values,
      ItemActionRegion(
        child: Card(
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              if (showSelection || selectedIds.isNotEmpty) {
                if (paged) {
                  selectPaged(t);
                } else {
                  select(t, queue ?? values);
                }
              } else {
                final playback = queue ?? values;
                widget.onPlay(
                  playback,
                  playback.indexWhere((track) => track.id == t.id),
                );
              }
            },
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  if (showSelection || selectedIds.isNotEmpty)
                    Checkbox(
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                      value: selectedIds.contains(t.id),
                      onChanged: (_) => setState(() {
                        if (!selectedIds.remove(t.id)) {
                          selectedIds.add(t.id);
                        }
                      }),
                    ),
                  if (category == 'albums')
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Text(
                        t.trackNumber?.toString() ?? (i + 1).toString(),
                      ),
                    ),
                  SizedBox.square(
                    dimension: cardSizes.compactArtwork,
                    child: TrackCover(track: t),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                        ),
                        Text(
                          t.artist,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(fontSize: 12),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  widget.trackActions(t),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> detailTracks(
    List<Track> values, {
    List<Track>? queue,
    bool showToolbar = true,
  }) => [
    if (showToolbar && (category != 'albums' || selectedIds.isNotEmpty))
      SliverToBoxAdapter(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            spacing: 8,
            children: [
              IconButton(
                tooltip: ui(context, 'Selecionar faixas'),
                isSelected: showSelection,
                onPressed: () => setState(() => showSelection = !showSelection),
                icon: const MtIcon(Icons.checklist),
              ),
              Text(uiCount(context, (queue ?? values).length, 'música', 'músicas')),
              TextButton(
                onPressed: () => setState(
                  () =>
                      selectedIds = (queue ?? values).map((t) => t.id).toSet(),
                ),
                child: const UiText('Selecionar todas'),
              ),
            ],
          ),
        ),
      ),
    if (view == 'detailed')
      SliverToBoxAdapter(child: trackDetails(values, queue: queue))
    else if (view == 'compact_card')
      SliverGrid.builder(
        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: cardSizes.compactWidth,
          mainAxisExtent: cardHeight,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
        ),
        itemCount: values.length,
        itemBuilder: (_, i) => compactTrack(values, i, queue: queue),
      )
    else
      SliverList.builder(
        itemCount: values.length,
        itemBuilder: (context, i) {
          final track = values[i];
          return dragTrack(
            track,
            queue ?? values,
            ItemActionRegion(
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                // The album header already shows the cover, so its rows only
                // number the tracks.
                leading: category == 'albums'
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 32,
                            child: Text(
                              track.trackNumber?.toString() ??
                                  (i + 1).toString(),
                              textAlign: TextAlign.end,
                            ),
                          ),
                          if (showSelection || selectedIds.isNotEmpty) ...[
                            const SizedBox(width: 12),
                            Checkbox(
                              value: selectedIds.contains(track.id),
                              onChanged: (_) =>
                                  select(track, values, checkbox: true),
                            ),
                          ],
                        ],
                      )
                    : showSelection || selectedIds.isNotEmpty
                    ? Checkbox(
                        value: selectedIds.contains(track.id),
                        onChanged: (_) => select(track, values, checkbox: true),
                      )
                    : SizedBox.square(
                        dimension: 44,
                        child: TrackCover(track: track),
                      ),
                title: Text(
                  track.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  view == 'detailed'
                      ? columns
                            .map(
                              (c) =>
                                  '${ui(context, catalogColumns[c] ?? c)}: ${cell(track, c)}',
                            )
                            .join(' · ')
                      : track.artistNames.join('; '),
                ),
                selected: selectedIds.contains(track.id),
                trailing: widget.trackActions(track),
                onTap: () => select(track, queue ?? values),
              ),
            ),
          );
        },
      ),
  ];

  List<Widget> albumDiscSections(List<Track> values) {
    final discs = <int?, List<Track>>{};
    for (final track in values) {
      discs.putIfAbsent(effectiveDiscNumber(track), () => []).add(track);
    }
    if (discs.length <= 1 && (discs.keys.firstOrNull ?? 1) == 1) {
      return detailTracks(values);
    }
    final numbers = discs.keys.toList()
      ..sort((a, b) => (a ?? 0x7fffffff).compareTo(b ?? 0x7fffffff));
    final queue = [for (final disc in numbers) ...discs[disc]!];
    return [
      for (var i = 0; i < numbers.length; i++) ...[
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 12),
            child: Text(
              numbers[i] == null
                  ? ui(context, 'Disco não informado')
                  : '${ui(context, 'Disco')} ${numbers[i]}',
              key: ValueKey('album.disc.${numbers[i] ?? 'unknown'}'),
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
          ),
        ),
        ...detailTracks(discs[numbers[i]]!, queue: queue, showToolbar: i == 0),
      ],
    ];
  }

  Widget detail(List<Track> visible) {
    final original = selectedGroup!;
    final ids = original.tracks.map((t) => t.id).toSet();
    final values = visible.where((t) => ids.contains(t.id)).toList();
    final artist = {'artists', 'albumArtists'}.contains(category);
    final album = category == 'albums';
    final collection = collectionKey(original, category);
    final artists = values.isEmpty
        ? const <String>[]
        : values.first.albumArtistNames;
    final releaseYear = albumReleaseYear(original);
    final genres = original.tracks
        .expand((t) => t.genreNames)
        .where((v) => v.trim().isNotEmpty)
        .toSet()
        .toList();
    final headers = <Widget>[
      LayoutBuilder(
        builder: (context, constraints) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconButton(
                tooltip: ui(context, 'Voltar'),
                style: IconButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.surfaceContainerLow,
                  minimumSize: const Size(36, 36),
                ),
                icon: const MtIcon(Icons.chevron_left),
                onPressed: () => setState(() {
                  if (groupHistory.isNotEmpty) {
                    final previous = groupHistory.removeLast();
                    category = previous.$1;
                    selectedGroup = previous.$2;
                    artistTab = previous.$3;
                  } else {
                    selectedGroup = null;
                  }
                  clearSelection();
                }),
              ),
              SizedBox.square(
                dimension:
                    (constraints.maxWidth < 650
                        ? 96.0
                        : album
                        ? 240.0
                        : 256.0) *
                    (artist || album
                        ? 1.0
                        : widget.settings
                              .visualNumber('cover_scale', 1)
                              .clamp(.7, 1.8)),
                child: artist
                    ? groupImage(original, category)
                    : ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: groupImage(original, category),
                      ),
              ),
              SizedBox(width: constraints.maxWidth < 650 ? 16 : 28),
              Expanded(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: constraints.maxWidth < 650
                        ? 0
                        : album
                        ? 240
                        : 256,
                  ),
                  child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.end,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      original.name,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.headlineLarge
                          ?.copyWith(
                            fontWeight: FontWeight.w700,
                            fontSize: constraints.maxWidth < 650 ? 32 : 56,
                            height: constraints.maxWidth < 650 ? 1.2 : 60 / 56,
                          ),
                    ),
                    if (album) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 12,
                        children: [
                          for (final name in artists)
                            InkWell(
                              borderRadius: BorderRadius.circular(6),
                              onTap: () => openArtist(name),
                              child: Text(
                                name,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      DefaultTextStyle.merge(
                        style: TextStyle(
                          fontSize: 14,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                        child: Wrap(
                          spacing: 6,
                          children: [
                            Text(
                              '${original.tracks.fold<int>(0, (sum, t) => sum + t.duration.inSeconds) ~/ 60} min',
                            ),
                            if (releaseYear != null) ...[
                              const Text('•'),
                              Text(
                                releaseYear.toString(),
                                key: const ValueKey('album.releaseYear'),
                              ),
                            ],
                            if (genres.isNotEmpty) ...[
                              const Text('•'),
                              Text(
                                genres.join(' • '),
                                key: const ValueKey('album.genres'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                    SizedBox(height: album ? 14 : 16),
                    Theme(
                      data: Theme.of(context).copyWith(
                        filledButtonTheme: FilledButtonThemeData(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 40),
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            shape: const StadiumBorder(),
                            textStyle: TextStyle(
                              fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily,
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        iconButtonTheme: IconButtonThemeData(
                          style: IconButton.styleFrom(
                            backgroundColor: Theme.of(
                              context,
                            ).colorScheme.surfaceContainerLow,
                            minimumSize: const Size(36, 36),
                          ),
                        ),
                        outlinedButtonTheme: OutlinedButtonThemeData(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: mtAccentText(context),
                            side: BorderSide(
                              color: Theme.of(context).colorScheme.primary,
                            ),
                            minimumSize: const Size(0, 40),
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            shape: const StadiumBorder(),
                            textStyle: TextStyle(
                              fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily,
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                      child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        FilledButton.icon(
                          onPressed: values.isEmpty
                              ? null
                              : () => batch(
                                  'play',
                                  album ? ordered(values) : values,
                                ),
                          icon: const MtIcon(Icons.play_arrow),
                          label: const UiText('Reproduzir'),
                        ),
                        OutlinedButton.icon(
                          onPressed: values.isEmpty
                              ? null
                              : () => batch('shuffle', values),
                          icon: const MtIcon(Icons.shuffle),
                          label: const UiText('Aleatório'),
                        ),
                        if (collection != null)
                          IconButton(
                            isSelected: favoriteCollection(collection, values),
                            tooltip: ui(
                              context,
                              favoriteCollection(collection, values)
                                  ? 'Remover favorito da coleção'
                                  : 'Favoritar coleção',
                            ),
                            icon: MtIcon(
                              favoriteCollection(collection, values)
                                  ? Icons.favorite
                                  : Icons.favorite_border,
                            ),
                            onPressed: () => widget.settings.favoriteCollection(
                              collection,
                              aliases: collectionAliases(collection, values),
                            ),
                          ),
                        IconButton(
                          key: const ValueKey('collection.download'),
                          tooltip: ui(context, 'Disponibilizar offline'),
                          onPressed: values.isEmpty
                              ? null
                              : () => batch('offline', values),
                          icon: const MtIcon(Icons.download),
                        ),
                        PopupMenuButton<String>(
                          tooltip: ui(context, 'Ações da coleção'),
                          onSelected: (action) async {
                            if (album &&
                                {
                                  'album_metadata',
                                  'album_cover',
                                  'album_cover_reset',
                                }.contains(action)) {
                              final keys = original.tracks
                                  .map(albumKey)
                                  .toSet();
                              final albumTracks =
                                  widget.tracks
                                      .where((t) => keys.contains(albumKey(t)))
                                      .toList()
                                    ..sort(compareAlbumTracks);
                              var changed = false;
                              if (action == 'album_metadata') {
                                changed = await editAlbumMetadata(
                                  context,
                                  widget.store,
                                  albumTracks,
                                );
                              } else if (action == 'album_cover') {
                                changed = await chooseAlbumCover(
                                  context,
                                  widget.store,
                                  albumTracks,
                                );
                              } else {
                                await widget.store.setCatalogAlbumCover(
                                  albumTracks.map((t) => t.id).toList(),
                                  null,
                                );
                                changed = true;
                              }
                              if (changed && mounted) {
                                await widget.onAction('refresh', []);
                                await refresh();
                              }
                            } else if (action == 'image') {
                              if (await customizeArtistImage(
                                    context,
                                    original.name,
                                  ) &&
                                  mounted) {
                                setState(() {});
                              }
                            } else if (action == 'merge') {
                              if (await mergeCatalogCollection(
                                    context,
                                    widget.store,
                                    values,
                                    album: album,
                                    albumArtistRole: category == 'albumArtists',
                                    originName: original.name,
                                  ) &&
                                  mounted) {
                                await widget.onAction('refresh', []);
                                await refresh();
                              }
                            } else if (action == 'artist_mix' ||
                                action == 'artist_radio') {
                              await widget.onArtistSelection?.call(
                                original.name,
                                action == 'artist_radio',
                                filtered(),
                                'preview',
                              );
                            } else {
                              await batch(action, values);
                            }
                          },
                          itemBuilder: (_) => [
                            if (artist && widget.onArtistSelection != null) ...[
                              const PopupMenuItem(
                                value: 'artist_mix',
                                child: UiText('Artist mix'),
                              ),
                              const PopupMenuItem(
                                value: 'artist_radio',
                                child: UiText('Artist radio'),
                              ),
                            ],
                            if (!artist)
                              const PopupMenuItem(
                                value: 'mix',
                                child: UiText(
                                  'Iniciar mix a partir deste item',
                                ),
                              ),
                            if (!artist)
                              const PopupMenuItem(
                                value: 'radio',
                                child: UiText(
                                  'Iniciar rádio a partir deste item',
                                ),
                              ),
                            const PopupMenuDivider(),
                            const PopupMenuItem(
                              value: 'queue',
                              child: UiText('Adicionar à fila'),
                            ),
                            const PopupMenuItem(
                              value: 'playlist',
                              child: UiText('Adicionar à playlist'),
                            ),
                            const PopupMenuItem(
                              value: 'offline',
                              child: UiText('Disponibilizar offline'),
                            ),
                            const PopupMenuDivider(),
                            if (album) ...[
                              const PopupMenuItem(
                                value: 'album_cover',
                                child: UiText('Escolher capa do álbum'),
                              ),
                              const PopupMenuItem(
                                value: 'album_cover_reset',
                                child: UiText('Restaurar capa da fonte'),
                              ),
                              const PopupMenuItem(
                                value: 'album_metadata',
                                child: UiText('Revisar metadados do álbum'),
                              ),
                            ],
                            if (artist)
                              const PopupMenuItem(
                                value: 'image',
                                child: UiText('Personalizar imagem do artista'),
                              ),
                            if (artist || album)
                              const PopupMenuItem(
                                value: 'merge',
                                child: UiText('Mesclar'),
                              ),
                            PopupMenuItem(
                              value: values.every((t) => t.libraryHidden)
                                  ? 'unhide'
                                  : 'hide',
                              child: UiText(
                                values.every((t) => t.libraryHidden)
                                    ? 'Reexibir na biblioteca'
                                    : 'Ocultar da biblioteca',
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    ),
                    if (artist)
                      ArtistBiography(
                        key: ValueKey('bio:${original.name}'),
                        artist: original.name,
                        offline: widget.settings.visualBool(
                          'offline_only',
                          fallback: false,
                        ),
                        enabled: widget.settings.visualBool(
                          'artist_biographies',
                        ),
                      ),
                  ],
                ),
                ),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 32),
      detailToolbar(artist),
    ];
    final content = <Widget>[];
    if (artist && artistTab == 'albums') {
      final albums = index
          .groups('albums', values)
          .where(
            (g) =>
                !filters.favorites ||
                favoriteCollection('album:${g.id}', g.tracks),
          )
          .toList();
      final eligible = eligibleArtistTracks(
        values,
        offline,
        offlineOnly: widget.settings.visualBool(
          'offline_only',
          fallback: false,
        ),
      );
      content.add(
        SliverToBoxAdapter(
          child: ArtistFeaturedTracks(
            compact: true,
            artist: original.name,
            tracks: eligible,
            stats: stats,
            offline: widget.settings.visualBool(
              'offline_only',
              fallback: false,
            ),
            load: (artist, tracks, limit, refresh) async {
              final remote = widget.downloads.remote;
              if (remote is ProviderConnections) {
                return InsightArtistTemplates(
                  widget.store,
                  remote.lastfm,
                  community: remote.community,
                ).rankedArtist(
                  artist,
                  tracks,
                  limit,
                  offline: widget.settings.visualBool(
                    'offline_only',
                    fallback: false,
                  ),
                  refresh: refresh,
                );
              }
              return rankArtistTracks(
                artist: artist,
                eligible: tracks,
                stats: stats,
                limit: limit,
              );
            },
            actions: widget.trackActions,
            onPlay: (tracks, i) => widget.onAction('ranked_play', [
              ...tracks.skip(i),
              ...tracks.take(i),
            ]),
            onShuffle: (tracks) => widget.onAction('shuffle', tracks),
          ),
        ),
      );
      content.add(collectionSliver(albums, 'albums'));
    } else if ({'genres', 'years', 'decades'}.contains(category)) {
      headers.add(
        Wrap(
          spacing: 8,
          children: [
            for (final type in ['tracks', 'albums', 'artists'])
              ChoiceChip(
                label: Text(
                  ui(
                    context,
                    {
                      'tracks': 'Músicas',
                      'albums': 'Álbuns',
                      'artists': 'Artistas',
                    }[type]!,
                  ),
                ),
                selected: artistTab == type,
                onSelected: (_) => setState(() => artistTab = type),
              ),
          ],
        ),
      );
      if (artistTab == 'tracks') {
        content.addAll(detailTracks(values));
      } else {
        content.add(
          collectionSliver(
            index.groups(artistTab == 'albums' ? 'albums' : 'artists', values),
            artistTab == 'albums' ? 'albums' : 'artists',
          ),
        );
      }
    } else {
      content.addAll(
        album
            ? albumDiscSections(values)
            : detailTracks(
                artistTab == 'participations'
                    ? values
                          .where(
                            (t) =>
                                (t.albumArtist.isNotEmpty ||
                                    t.albumArtists.isNotEmpty) &&
                                !t.albumArtistNames.any(
                                  (n) =>
                                      searchKey(n) == searchKey(original.name),
                                ),
                          )
                          .toList()
                    : values,
              ),
      );
    }
    if (album && artists.isNotEmpty) {
      final names = artists.map(searchKey).toSet();
      final other = catalogItems
          .where(
            (t) => t.albumArtistNames.any((n) => names.contains(searchKey(n))),
          )
          .toList();
      final albums = index
          .groups('albums', other)
          .where((g) => g.id != original.id)
          .toList();
      if (albums.isNotEmpty) {
        content.add(
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.only(top: 48, bottom: 48),
              child: UiText(
                'More by this artist',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              ),
            ),
          ),
        );
        content.add(collectionSliver(albums, 'albums', compact: true));
      }
    }
    if ((artist || album) && widget.downloads.remote is ProviderConnections) {
      content.add(
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: 48),
            child: LastFmInsights(
              key: ValueKey('insights:${original.id}:$category'),
              providers: widget.downloads.remote as ProviderConnections,
              artist: artist
                  ? original.name
                  : artists.firstOrNull ?? values.firstOrNull?.artist ?? '',
              album: album ? original.name : null,
              catalog: artist ? catalogItems : values,
              onArtist: openArtist,
            ),
          ),
        ),
      );
    }
    content.add(const SliverToBoxAdapter(child: SizedBox(height: 48)));
    return CustomScrollView(
      key: ValueKey('detail:$category:${original.id}'),
      slivers: [
        // Albums and artists scroll under the top bar.
        SliverToBoxAdapter(child: SizedBox(height: TopInset.of(context) + 12)),
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ItemActionRegion(child: headers.first),
              ...headers.skip(1),
            ],
          ),
        ),
        ...content,
        SliverToBoxAdapter(
          child: SizedBox(height: DockInset.of(context) + 24),
        ),
      ],
    );
  }

  Widget folders(List<Track> values) {
    final providers = values.map((t) => t.provider).toSet().toList()..sort();
    return ListView(
      padding: dockPadding(context),
      children: [
        for (final provider in providers)
          ExpansionTile(
            leading: MtIcon(provider == 'local' ? Icons.computer : Icons.cloud),
            title: Text(provider == 'local' ? 'Arquivos locais' : provider),
            children: [
              for (final account
                  in values
                      .where((t) => t.provider == provider)
                      .map((t) => t.account)
                      .toSet())
                ExpansionTile(
                  title: Text(
                    account,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  children: [
                    for (final g in index.groups(
                      'folders',
                      values
                          .where(
                            (t) =>
                                t.provider == provider && t.account == account,
                          )
                          .toList(),
                    ))
                      ListTile(
                        leading: const MtIcon(Icons.folder),
                        title: Text(
                          trackFolder(g.tracks.first),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          uiCount(context, g.tracks.length, 'arquivo', 'arquivos'),
                        ),
                        trailing: actions(g.tracks),
                        onTap: () => openGroup(g, type: 'folders'),
                      ),
                  ],
                ),
            ],
          ),
      ],
    );
  }

  Future<void> chooseColumns() async {
    final selected = columns.toSet();
    final value = await showDialog<List<String>>(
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
          title: const UiText('Colunas da lista detalhada'),
          content: SizedBox(
            width: 420,
            height: 360,
            child: ListView(
              padding: dockPadding(context),
              children: [
                const UiText('Capa e título sempre visíveis.'),
                for (final e in catalogColumns.entries)
                  CheckboxListTile(
                    title: UiText(e.value),
                    value: selected.contains(e.key),
                    onChanged: (v) => update(() {
                      if (v == true) {
                        selected.add(e.key);
                      } else {
                        selected.remove(e.key);
                      }
                    }),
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
              onPressed: () => Navigator.pop(context, selected.toList()),
              child: const UiText('Aplicar'),
            ),
          ],
        ),
      ),
    );
    if (value != null) {
      await widget.settings.updateVisual('songs_columns', value);
    }
  }

  Future<void> editFilters() async {
    final result = await showDialog<CatalogFilters>(
      context: context,
      builder: (_) => CatalogFiltersDialog(
        index: index,
        initial: filters,
        category: category,
        categoryLabel: catalogCategories[category]!,
        query: widget.query,
      ),
    );
    if (result != null) {
      setState(() {
        filters = result;
        clearSelection();
      });
      await saveFilters();
    }
  }

  Widget toolbar({bool detail = false}) {
    final sorts = {
      ...sortOptions(detail: detail),
      // Keep the active order visible while its data loads.
      if (!sortOptions(detail: detail).containsKey(activeSort) &&
          sortOptions(detail: detail, all: true).containsKey(activeSort))
        activeSort: sortOptions(detail: detail, all: true)[activeSort]!,
    };
    final collections = selectedGroup == null
        ? groupCategories.contains(viewCategory)
        : detailGroups != null;
    // Folders, playlists and the summary of Favorites have a fixed layout.
    final fixed =
        selectedGroup == null &&
        ({'folders', 'playlists'}.contains(category) ||
            favoritesPage && favoriteTab == 'all');
    final ordered = !{'folders', 'playlists'}.contains(category) || detail;
    final cover = cardSizes.gridWidth;
    final selectedView = view == 'compact_card'
        ? view
        : collections && widget.settings.visualBool('${viewCategory}_grid')
        ? 'grid:${[96, 144, 196, 256, 320].reduce((a, b) => (a - cover).abs() < (b - cover).abs() ? a : b)}'
        : view == 'detailed'
        ? 'detailed'
        : 'compact';
    return SingleChildScrollView(
      key: const ValueKey('catalog.controls'),
      scrollDirection: Axis.horizontal,
      reverse: true,
      child: IconButtonTheme(
        data: IconButtonThemeData(
          style: IconButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.surfaceContainerLow,
            minimumSize: const Size(36, 36),
          ),
        ),
        child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 12,
        children: [
          if (!detail && !favoritesPage)
            SizedBox(
              width: 220,
              child: RoundedSelect(
                child: DropdownButton<String>(
                  borderRadius: BorderRadius.circular(16),
                  isExpanded: true,
                  value: category,
                  items: [
                    for (final e in catalogCategories.entries)
                      DropdownMenuItem(
                        value: e.key,
                        child: UiText(e.value, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) chooseCategory(v);
                  },
                ),
              ),
            ),
          if (ordered)
          SizedBox(
            width: detail ? 160 : 220,
            child: RoundedSelect(
              child: DropdownButton<String>(
                borderRadius: BorderRadius.circular(16),
                isExpanded: true,
                key: const ValueKey('catalog.sort'),
                value: sorts.containsKey(activeSort) ? activeSort : 'title',
                items: [
                  for (final e in sorts.entries)
                    DropdownMenuItem(
                      value: e.key,
                      child: UiText(e.value, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) {
                  if (v != null) chooseSort(v);
                },
              ),
            ),
          ),
          if (ordered)
          IconButton(
            key: const ValueKey('catalog.direction'),
            tooltip: ui(
              context,
              activeDescending ? 'Ordem decrescente' : 'Ordem crescente',
            ),
            icon: MtIcon(
              activeDescending ? Icons.arrow_downward : Icons.arrow_upward,
            ),
            onPressed: toggleDescending,
          ),
          if (!fixed)
          ViewStyleButton(
            key: const ValueKey('catalog.view'),
            sizeScope: viewCategory == 'album_tracks' ? cardSizes : null,
            value: selectedView,
            actions: {
              // Only what changes the layout in use.
              if (!collections && selectedView == 'detailed')
                'columns': 'Escolher colunas',
              if (selectedView == 'compact')
                'dense': dense ? 'Densidade confortável' : 'Densidade compacta',
            },
            families: {
              'list': const {
                'compact': 'Lista compacta',
                'detailed': 'Lista detalhada',
              },
              if (collections)
                'grid': const {
                  'grid:96': 'Extra Small',
                  'grid:144': 'Small',
                  'grid:196': 'Medium',
                  'grid:256': 'Large',
                  'grid:320': 'Extra Large',
                },
              'cards': const {'compact_card': 'Compact cards'},
            },
            onChanged: (value) {
              if (value == 'columns') {
                chooseColumns();
                return;
              }
              if (value == 'dense') {
                widget.settings.updateVisual(densityKey, !dense);
                return;
              }
              final grid = value.startsWith('grid:');
              widget.settings.updateVisual(
                '${viewCategory}_view',
                grid ? 'grid' : value,
              );
              widget.settings.updateVisual(
                '${viewCategory}_grid',
                grid || value == 'compact_card',
              );
              if (grid) {
                final size = double.parse(value.split(':').last);
                final label = mediaCardSizes.entries
                    .firstWhere((e) => (e.value * 196 - size).abs() < .1)
                    .key;
                MediaCardSizeScope.change(widget.settings, cardSizeKey, label);
                widget.settings.updateVisual(
                  'catalog_cover_size',
                  double.parse(value.split(':').last),
                );
              }
            },
          ),

          IconButton(
            tooltip: ui(context, 'Atualizar biblioteca e offline'),
            onPressed: refresh,
            icon: const MtIcon(Icons.refresh),
          ),
        ],
      ),
      ),
    );
  }

  Future<List<Track>> Function(String)? topMixLoader() =>
      ownTopMixes(widget.downloads.remote, widget.store, widget.tracks);

  Widget filtersBar() => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      spacing: 8,
      children: [
        FilterChip(
          label: const UiText('Favoritos'),
          selected: filters.favorites,
          onSelected: (v) {
            setState(() {
              filters.favorites = v;
              clearSelection();
            });
            saveFilters();
          },
        ),
        if (!{'artists', 'albumArtists'}.contains(category))
          FilterChip(
            label: const UiText('Offline'),
            selected: filters.offline,
            onSelected: (v) {
              setState(() {
                filters.offline = v;
                clearSelection();
              });
              saveFilters();
            },
          ),
        for (final e in filters.toJson().entries.where(
          (e) =>
              e.value is String &&
              (e.value as String).isNotEmpty &&
              e.value != 'all' &&
              !(e.key == 'visibility' && e.value == 'visible'),
        ))
          InputChip(
            label: Text(
              switch (e.key) {
                'source' => index.sourceOptions[e.value] ?? e.value.toString(),
                'album' =>
                  index
                          .groups('albums', widget.tracks)
                          .where((g) => g.id == e.value)
                          .firstOrNull
                          ?.name ??
                      'Álbum',
                'visibility' => ui(context, 'Somente itens ocultos'),
                'heard' => ui(
                  context,
                  e.value == 'heard' ? 'Ouvidas' : 'Não ouvidas',
                ),
                _ => e.value.toString(),
              },
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            onDeleted: () {
              final data = filters.toJson();
              data[e.key] = e.key == 'heard' ? 'all' : '';
              setState(() {
                filters = CatalogFilters.fromJson(data);
                clearSelection();
              });
              saveFilters();
            },
          ),
        if (filters.active || quick.isNotEmpty)
          TextButton(
            onPressed: () async {
              setState(() {
                filters = CatalogFilters();
                quick = '';
                quickInput.clear();
                clearSelection();
              });
              await saveFilters();
              await widget.settings.updateVisual('quick_$category', '');
            },
            child: const UiText('Limpar filtros'),
          ),
      ],
    ),
  );
  Widget favoriteResults() {
    prepareFavorites();
    final songs = favoriteData.tracks,
        albums = favoriteData.albums,
        artists = favoriteData.artists;
    if (favoriteTab == 'songs') return trackList(songs);
    if ({'albums', 'artists'}.contains(favoriteTab)) {
      return groups(
        index.sortGroups(
          favoriteTab == 'albums' ? albums : artists,
          sort,
          descending,
          category: favoriteTab,
        ),
        favoriteTab,
      );
    }
    if (songs.isEmpty && artists.isEmpty && albums.isEmpty) return empty();
    final theme = Theme.of(context);
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 16),
      child: UiText(
        text,
        style: theme.textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w700,
          fontSize: 26,
          letterSpacing: -.26,
        ),
      ),
    );
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        double width(int columns, double gap) =>
            ((w - gap * (columns - 1)) / columns).floorToDouble();
        final trackWidth = width(
          w >= 1200 ? 4 : w >= 900 ? 3 : w >= 560 ? 2 : 1,
          16,
        );
        final groupColumns = math.max(2, ((w + 24) / (190 + 24)).floor());
        final groupWidth = width(groupColumns, 24);
        Widget group(CatalogGroup g, String type) => SizedBox(
          key: ValueKey('collection.${g.id}'),
          width: groupWidth,
          child: dragAlbum(
            g,
            type,
            InkWell(
              // Cards react to hover on the artwork (CoverStack), not with a box.
              hoverColor: Colors.transparent,
              highlightColor: Colors.transparent,
              splashFactory: NoSplash.splashFactory,
              borderRadius: BorderRadius.circular(16),
              onTap: () => openGroup(g, type: type),
              child: Column(
                crossAxisAlignment: type == 'albums'
                    ? CrossAxisAlignment.start
                    : CrossAxisAlignment.center,
                children: [
                  AspectRatio(
                    aspectRatio: 1,
                    child: type == 'albums'
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: groupImage(g, type),
                          )
                        // Round by itself; cutting it would cut the heart.
                        : groupImage(g, type),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    g.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: type == 'albums'
                        ? TextAlign.start
                        : TextAlign.center,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (type == 'albums')
                    Text(
                      g.tracks.first.albumArtistNames.join('; '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
        return ListView(
          key: const ValueKey('favorites.all'),
          padding: dockPadding(context, const EdgeInsets.only(bottom: 24)),
          children: [
            if (songs.isNotEmpty) ...[
              Row(
                children: [
                  FilledButton.icon(
                    onPressed: () => widget.onPlay(songs, 0),
                    icon: const MtIcon(Icons.play_arrow, size: 18),
                    label: const UiText('Reproduzir tudo'),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: () => batch('shuffle', songs),
                    icon: const MtIcon(Icons.shuffle, size: 18),
                    label: const UiText('Aleatório'),
                  ),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Text(
                      '•  ${uiCount(context, songs.length, 'faixa', 'faixas')}',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 16,
                runSpacing: 12,
                children: [
                  for (var i = 0; i < songs.length; i++)
                    SizedBox(
                      width: trackWidth,
                      height: 64,
                      child: SelectableItem(
                        active: selectedIds.isNotEmpty,
                        selected: selectedIds.contains(songs[i].id),
                        onToggle: () =>
                            select(songs[i], songs, checkbox: true),
                        child: CompactMediaCard(
                          artwork: TrackCover(track: songs[i]),
                          title: songs[i].title,
                          subtitle: songs[i].artist,
                          actions: actions([songs[i]]),
                          onTap: () => select(songs[i], songs),
                        ),
                      ),
                    ),
                ],
              ),
            ],
            if (artists.isNotEmpty) ...[
              heading('Artistas'),
              Wrap(
                spacing: 24,
                runSpacing: 24,
                children: [for (final g in artists) group(g, 'artists')],
              ),
            ],
            if (albums.isNotEmpty) ...[
              heading('Álbuns'),
              Wrap(
                spacing: 24,
                runSpacing: 24,
                children: [for (final g in albums) group(g, 'albums')],
              ),
            ],
          ],
        );
      },
    );
  }

  Widget playlistResults() {
    final q = searchKey(widget.query).trim();
    final lists = playlists
        .where((p) => q.isEmpty || searchKey(p['name'] as String).contains(q))
        .toList();
    return lists.isEmpty
        ? const Center(
            child: UiText(
              'Nenhuma playlist encontrada. Crie ou importe na página Playlists.',
            ),
          )
        : ListView(
            padding: dockPadding(context),
            children: [
              for (final list in lists)
                ListTile(
                  leading: const MtIcon(Icons.playlist_play),
                  title: Text(list['name'] as String),
                  onTap: () => widget.onPlaylist(list['id'] as int),
                ),
            ],
          );
  }

  @override
  Widget build(BuildContext context) {
    final paged =
        !favoritesPage &&
        !widget.home &&
        selectedGroup == null &&
        {'songs', 'favorites', 'offline'}.contains(category);
    // Home owns its section rankings. Do not sort the complete catalog before
    // its first frame when no user filter requires a query.
    final directHome =
        widget.home &&
        widget.query.trim().isEmpty &&
        !filters.active &&
        !widget.settings.visualBool('offline_only', fallback: false);
    shownGroups = const [];
    // The favorites page prepares its own small list (prepareFavorites).
    final values = paged || (favoritesPage && selectedGroup == null)
        ? <Track>[]
        : directHome
        ? widget.tracks
        : filtered();
    Widget body = favoritesPage && selectedGroup == null
        ? favoriteResults()
        : derivingCatalog && values.isEmpty
        ? const Center(child: CircularProgressIndicator())
        : selectedGroup != null
        ? detail(values)
        : category == 'playlists'
        ? playlistResults()
        : {'songs', 'favorites', 'offline'}.contains(category)
        ? (paged ? paginatedTracks() : trackList(values))
        : category == 'folders'
        ? folders(values)
        : groups(catalogGroups(values), category);
    if (viewCategory == 'album_tracks') {
      body = MediaCardSizeScope(
        value: cardSizes.value,
        onChanged: cardSizes.onChanged,
        settings: widget.settings,
        contextKey: viewCategory,
        child: body,
      );
    }
    if (alphabetEnabled) {
      final names = paged
          ? pageTracks.map((t) => t.title).toList()
          : category == 'songs'
          ? values.map((t) => t.title).toList()
          : catalogGroups(values).map((g) => g.name).toList();
      body = AlphabetScrollbar(
        controller: alphabetScroll,
        positions: paged
            ? (pageLoading ? const {} : pageLetters)
            : alphabetPositions(names),
        itemCount: paged ? pageTotal : names.length,
        onSelect: paged
            ? (letter) async {
                final rank = pageLetters[letter];
                if (rank == null) return null;
                final signature = pageSignature;
                final target = (rank ~/ pageSize) * pageSize;
                if (rank < loadedOffset ||
                    rank >= loadedOffset + pageTracks.length) {
                  setState(() => pageOffset = target);
                  await loadPage();
                }
                if (!mounted ||
                    signature != pageSignature ||
                    pageError != null) {
                  return null;
                }
                return rank - loadedOffset;
              }
            : null,
        child: body,
      );
    }
    // Home and an opened album or artist scroll under the top bar. The other
    // pages keep their heading fixed below it.
    final under = widget.home || selectedGroup != null;
    final inset = TopInset.of(context);
    return SelectionKeys(
      onSelectAll: selectEverything,
      onClear: leaveSelection,
      child: SelectionPage(
        bar: widget.home ? null : selectionBar(),
        child: Padding(
      padding: EdgeInsets.fromLTRB(24, under ? 0 : inset + 12, 24, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (under && inset > 0 && (widget.tracks.isEmpty || error != null))
            SizedBox(height: inset),
          if (widget.tracks.isEmpty &&
              (widget.loading ||
                  refreshing ||
                  derivingCatalog ||
                  preparingFavorites))
            const LinearProgressIndicator(),
          if (error != null)
            TextButton(onPressed: refresh, child: UiText(error!)),
          if (!widget.home && selectedGroup == null) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: UiText(
                      widget.pageTitle ?? catalogCategories[category]!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(
                            fontWeight: FontWeight.w600,
                            fontSize: 40,
                            height: 52 / 40,
                            letterSpacing: 0,
                          ),
                    ),
                  ),
                  if (favoritesPage)
                    Flexible(
                      flex: 4,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: MtSegments<String>(
                          value: favoriteTab,
                          items: const {
                            'all': 'All',
                            'songs': 'Songs',
                            'artists': 'Artists',
                            'albums': 'Albums',
                          },
                          keyPrefix: 'favorites',
                          onChanged: (value) => setState(() {
                            favoriteTab = value;
                            clearSelection();
                            loadSort();
                          }),
                        ),
                      ),
                    ),
                  if (!favoritesPage)
                    Flexible(
                      flex: 2,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: MtSegments<bool>(
                          key: const ValueKey('catalog.quickFavorites'),
                          value: quickFavorites,
                          items: const {false: 'All', true: 'Favorites'},
                          onChanged: setQuickFavorites,
                        ),
                      ),
                    ),
                  if (controlsExpanded)
                    Flexible(flex: 3, fit: FlexFit.tight, child: toolbar()),
                  IconButton.filledTonal(
                    key: const ValueKey('catalog.controls.toggle'),
                    tooltip: ui(context, 'Visualização e ordenação'),
                    isSelected: controlsExpanded,
                    onPressed: () =>
                        setState(() => controlsExpanded = !controlsExpanded),
                    icon: MtIcon(
                      controlsExpanded ? Icons.chevron_right : Icons.tune,
                    ),
                  ),
                ],
              ),
            ),
            if (filters.active && !favoritesPage) filtersBar(),
            const SizedBox(height: 24),
          ],
          if (widget.home)
            Expanded(
              child: widget.loading && widget.tracks.isEmpty
                  ? const HomeSkeleton()
                  : HomePage(
                      key: ValueKey('home.$homeReset'),
                      onArtistSelection: widget.onArtistSelection,
                      onSources: widget.downloads.remote is ProviderConnections
                          ? () => showDialog<void>(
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
                                title: const UiText('Fontes'),
                                content: SizedBox(
                                  width: 520,
                                  child: SingleChildScrollView(
                                    child: SourceVisibilitySettings(
                                      providers:
                                          widget.downloads.remote
                                              as ProviderConnections,
                                      onChanged: () async {
                                        await widget.onAction('refresh', []);
                                        await refresh();
                                      },
                                    ),
                                  ),
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(context),
                                    child: const UiText('Fechar'),
                                  ),
                                ],
                              ),
                            )
                          : null,
                      memory: memory.home,
                      jobs: memory.homeJobs,
                      dailyMixes: memory.homeMixes,
                      mixKey: '${widget.revision}|$mergeArtists|$mergeAlbums',
                      cacheScope: jsonEncode([
                        widget.query,
                        filters.toJson(),
                        widget.settings.visualBool(
                          'offline_only',
                          fallback: false,
                        ),
                        mergeArtists,
                        mergeAlbums,
                      ]),
                      cacheKey: jsonEncode([
                        widget.revision,
                        dataRevision,
                        memory.statsVersion,
                        offlineKeyFor(category, filters),
                        widget.query,
                        filters.toJson(),
                        // The order of an opened group is not Home's.
                        sort,
                        descending,
                        widget.settings.visualBool(
                          'offline_only',
                          fallback: false,
                        ),
                        widget.favorites.toList()..sort(),
                        widget.settings.collectionFavorites.toList()..sort(),
                        // The prepared catalog may still be replacing its result.
                        derivingCatalog,
                        values.length,
                      ]),
                      index: index,
                      tracks: values,
                      settings: widget.settings,
                      compactMixes: true,
                      firstRun: widget.tracks.isEmpty,
                      lastfmMix: topMixLoader(),
                      onFilters: editFilters,
                      activeFilters: filters.active ? filtersBar() : null,
                      onAction: batch,
                      onPlay: widget.onPlay,
                      onPlayNamed: widget.onPlayNamed,
                      trackActions: widget.trackActions,
                      onExplore: (type, g) {
                        setState(() {
                          category = type;
                          selectedGroup = g;
                        });
                      },
                      onAddSource: widget.onAddSource,
                      onResume:
                          values.any(
                            (t) => widget.resumeTrack != null
                                ? t.id == widget.resumeTrack!.id
                                : t.title == widget.resumeTitle,
                          )
                          ? widget.onResume
                          : null,
                      resumeTitle: widget.resumeTitle,
                      resumeTrack: widget.resumeTrack,
                      resumePlaying: widget.resumePlaying,
                      upNext: widget.upNext,
                      onLyrics: widget.onLyrics,
                      onNowPlaying: widget.onNowPlaying,
                      onStats: widget.onStats,
                      store: widget.store,
                      playlists: playlists,
                      onPlaylist: widget.onPlaylist,
                      library: body,
                    ),
            )
          else
            Expanded(child: body),
        ],
      ),
        ),
      ),
    );
  }
}

/// Keeps a square cover inside its corners while it grows under the pointer.
/// A round picture is not cut: the square would flatten its sides.
class _CoverClip extends StatelessWidget {
  const _CoverClip({required this.round, required this.child});
  final bool round;
  final Widget child;
  @override
  Widget build(BuildContext context) => round
      ? child
      : ClipRRect(borderRadius: BorderRadius.circular(16), child: child);
}

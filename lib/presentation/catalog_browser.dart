import 'vivid_dialog.dart';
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
import 'mix_exclusions_panel.dart';
import 'design_tokens.dart';
import '../library/artist_book.dart';
import '../library/favorite_catalog.dart';
import 'media_card_size.dart';
import 'page_scrollbar.dart';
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
import '../library/library_desk.dart';
import '../library/mix_exclusions.dart';
import '../library/home_catalog.dart';
import '../library/artist_selection.dart';
import '../library/catalog_query.dart';
import '../library/local_metadata.dart';
import '../offline/download_manager.dart';
import '../persistence/library_store.dart';
import '../persistence/ready_lists.dart';
import '../settings/app_settings.dart';
import 'artist_portrait.dart';
import 'artist_biography.dart';
import 'collection_browser.dart';
import 'now_playing_artwork.dart';
import 'home_page.dart';
import 'media_indicators.dart';
import 'selection_tools.dart';
import 'vivid.dart';
import 'vivid_rows.dart';
import 'page_wait.dart';

part 'catalog_vivid.dart';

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

  /// Mixes and suggestions, kept while the app is open.
  final homeMixes = <String, HomeData>{};
  final derivedJobs = <String, Future<CatalogResult>>{};
  final favorites = <String, FavoriteCatalog>{};
  final favoriteJobs = <String, Future<FavoriteCatalog>>{};

  /// What the page waits for, while it is only being prepared.
  String? wanted;

  /// Who is in each song, of one list of songs.
  (List<Track>, ArtistBook)? artistBook;
  (List<Track>, Future<ArtistBook>)? artistBookJob;

  /// Groups of the cards over the lists of albums and artists.
  final tops = <String, (String, List<(CatalogGroup, int)>)>{};
  CatalogIndex? index;
  int indexRevision = -1;

  /// Changes with the songs and with how they are put together, and not with
  /// what is loved: the lists prepared for one serve the other.
  int shape = 0;

  /// The lists are being prepared before anyone asks for them.
  bool preparing = false;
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

  /// Songs played since [stats] was read; null when it can be any of them.
  Set<String>? played = {};
  Map<String, Map<String, Object?>> stats = {};
  Map<String, List<Map<String, Object?>>> sources = {};
  List<Map<String, Object?>> playlists = [];
  Set<String> offline = {};

  Set<String>? _favorites;
  int _favoritesCount = 0, _favoritesVersion = 0;

  /// A short name for these favorites: Home asks for it in every build, and
  /// writing all of them each time was slow with many.
  int favoritesKey(Set<String> favorites) {
    final before = _favorites;
    if (!identical(favorites, before) || favorites.length != _favoritesCount) {
      // Read again and equal: Home stays as it is.
      if (before == null ||
          favorites.length != _favoritesCount ||
          !setEquals(favorites, before)) {
        _favoritesVersion++;
      }
      _favorites = favorites;
      _favoritesCount = favorites.length;
    }
    return _favoritesVersion;
  }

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

typedef CatalogPlace = ({
  String category,
  CatalogGroup? group,
  String tab,
  List<(String, CatalogGroup?, String)> history,
  bool arrived,
});

class CatalogBrowserState extends State<CatalogBrowser> {
  /// The open album or artist was asked for in another page.
  bool arrived = false;

  late final memory = widget.memory ?? CatalogMemory();
  late bool mergeArtists, mergeAlbums;
  late String category;
  late CatalogFilters filters;
  late TextEditingController quickInput;
  String quick = '', artistTab = 'albums';

  /// Places in the row of colors of the cards already drawn, so the page of a
  /// genre or an artist opens with the color of its card.
  final groupTones = <String, int>{};

  /// What the pages count over the library, kept until something changes.
  String factsKey = '';
  ({List<Track> unheard, List<Track> recent, Duration time})? facts;
  CollectionOverview? overview;
  (String, List<CatalogGroup>)? appearances;

  /// Choices of an opened page: the view and the order are shown, the albums
  /// of a genre or a year by plays, date or never played, and only the albums
  /// of an artist with something to hear.
  bool detailControls = false, unheardAlbums = false;
  String albumPick = 'plays';

  void change(VoidCallback update) => setState(update);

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

  /// The usual order of what is open: a discography starts with the newest.
  void startDetailOrder() {
    detailSortChoice = null;
    detailDescending = _artistOpen && detailGroups == 'albums';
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
    final order =
        sortOptions(detail: false, all: true, list: list).containsKey(saved)
        ? saved
        : 'title';
    return (
      order,
      widget.settings.visualBool(
        'descending_$list',
        fallback: songs
            ? widget.settings.visualBool('songs_descending', fallback: false)
            // The newest year comes first.
            : order == 'title' && {'years', 'decades'}.contains(list),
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
      '${_shape()}|${widget.revision}|${_lovedKey(list, listFilters)}|${statsKeyFor(active, listSort, listFilters.heard)}|${offlineKeyFor(list, listFilters)}|${widget.query}|$list|$active|$activeDirection|$listSort|$listDescending|${widget.settings.visualBool('offline_only', fallback: false)}|${jsonEncode(listFilters.toJson())}';

  int _shape() {
    // Asked for first, so that it is the one of now.
    index;
    return memory.shape;
  }

  /// Only for the lists that choose by what is loved.
  String _lovedKey(String list, CatalogFilters listFilters) =>
      listFilters.favorites || list == 'favorites'
      ? '$dataRevision.${memory.favoritesKey(widget.favorites)}.${identityHashCode(index)}'
      : '';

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
    if (!mounted || memory.preparing) return;
    // Coming back to the window asks again.
    if (BackgroundMode.instance.active) return;
    // What is on the screen comes first; this waits for its turn.
    if (derivingCatalog || activeCatalogWork != null || refreshingData) {
      schedulePrewarm();
      return;
    }
    // The most used pages first.
    final lists = [
      'artists',
      'albumArtists',
      'albums',
      'genres',
      'years',
      'decades',
    ];
    final signatures = <String>[];
    final jobs = <CatalogJob>[];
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
    final (lovedSort, lovedDescending) = savedSort('favorites');
    final lovedFilters = savedFilters('favorites');
    final lovedKey = _favoriteKey(lovedFilters, lovedSort, lovedDescending);
    if (!memory.favorites.containsKey(lovedKey)) {
      unawaited(
        _askFavorites(
          lovedKey,
          _favoriteJob(lovedFilters, lovedSort, lovedDescending),
          ahead: true,
        ).then((_) {}, onError: (Object _) {
          // The page does it when it opens.
        }),
      );
    }
    unawaited(
      artistBook(ahead: true).then((_) {}, onError: (Object _) {
        // The page of an artist asks for it.
      }),
    );
    if (jobs.isEmpty) return;
    // From here on it belongs to the app, not to this page: it goes on in the
    // others, and stops only when the songs change.
    final target = index, shape = memory.shape, kept = memory;
    memory.preparing = true;
    try {
      for (final (i, job) in jobs.indexed) {
        final signature = signatures[i];
        // Opened meanwhile, it is already there.
        if (kept.derived.containsKey(signature)) continue;
        // Whoever opens this page now waits for this same work.
        final result = await kept.derivedJobs.putIfAbsent(
          signature,
          () => _askList(target, job, 'list:$signature', ahead: true)
              .whenComplete(() {
                kept.derivedJobs.remove(signature);
              }),
        );
        if (kept.shape != shape) {
          if (mounted) schedulePrewarm();
          return;
        }
        kept.derived[signature] = result;
      }
      while (memory.derived.length > 20) {
        memory.derived.remove(memory.derived.keys.first);
      }
    } catch (_) {
      // Each page still prepares itself when opened.
    } finally {
      kept.preparing = false;
    }
  }

  void chooseSort(String value) {
    if (selectedGroup != null) {
      setState(() {
        if (value != detailSort) detailDescending = false;
        detailSortChoice = value;
      });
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

  /// The page [cachedGroups] belongs to.
  String groupsCategory = '';

  /// The list of this page is being prepared and what is at hand is of
  /// another one: an album must not appear as a year.
  bool get awaitingGroups =>
      derivingCatalog &&
      selectedGroup == null &&
      groupCategories.contains(category) &&
      groupsCategory != category;
  String? pendingCatalogSignature;
  int catalogWorkGeneration = 0;
  bool derivingCatalog = false;
  Future<CatalogResult>? activeCatalogWork;
  String? error, anchor;
  String favoriteTab = 'all';
  String favoriteDataKey = '';
  FavoriteCatalog favoriteData = (tracks: [], artists: [], albums: []);
  bool preparingFavorites = false;

  String _favoriteKey(CatalogFilters filters, String sort, bool descending) => [
    identityHashCode(index),
    identityHashCode(widget.tracks),
    identityHashCode(stats),
    identityHashCode(offline),
    memory.favoritesKey(widget.favorites),
    widget.settings.visualBool('offline_only', fallback: false)
        ? memory.offlineVersion
        : -1,
    widget.query,
    filters.visibility,
    sort,
    descending,
    dataRevision,
    statsKeyFor(sort, sort, filters.heard),
  ].join('|');

  FavoriteJob _favoriteJob(CatalogFilters filters, String sort, bool descending) {
    final effective = CatalogFilters()..visibility = filters.visibility;
    if (widget.settings.visualBool('offline_only', fallback: false)) {
      effective.offline = true;
    }
    return (
      filters: effective,
      text: widget.query,
      sort: sort,
      descending: descending,
    );
  }

  void _keepFavorites(String key, FavoriteCatalog value) {
    memory.favorites[key] = value;
    while (memory.favorites.length > 8) {
      memory.favorites.remove(memory.favorites.keys.first);
    }
  }

  /// A list of the library, in the places it had in another opening of the
  /// app when nothing changed since: most of the days nothing is added.
  Future<CatalogResult> _askList(
    CatalogIndex target,
    CatalogJob job,
    String name, {
    bool ahead = false,
  }) async {
    final kept = memory;
    final usual = CatalogFilters.fromJson(job.filters.toJson())
      ..visibility = 'visible';
    return target.resolve(
      await ReadyLists(widget.store).once(
        'list:${job.category}',
        target.tracks,
        catalogMarks(target, job),
        from: catalogFrom,
        to: catalogKept,
        // Of each page only the usual one: a filter is for a moment.
        keep: ahead || !usual.active,
        make: () => LibraryDesk.shared.ask(
          target,
          placeCatalog,
          job,
          ahead: ahead && kept.wanted != name,
          name: name,
        ),
      ),
    );
  }

  /// Away from the interface: it goes through every song (5.2.5).
  Future<FavoriteCatalog> _askFavorites(
    String key,
    FavoriteJob job, {
    bool ahead = false,
  }) {
    final target = index, kept = memory, name = 'favorites:$key';
    if (!ahead) kept.wanted = name;
    Future<FavoriteCatalog> make() async {
      final places = await ReadyLists(widget.store).once(
        'favorites',
        target.tracks,
        favoriteMarks(target, job),
        from: favoritesFrom,
        to: favoritesKept,
        make: () => LibraryDesk.shared.ask(
          target,
          favoritePlaces,
          job,
          ahead: ahead && kept.wanted != name,
          name: name,
        ),
      );
      final found = favoritesAt(target, places);
      _keepFavorites(key, found);
      return found;
    }

    final found = kept.favoriteJobs.putIfAbsent(
      key,
      () => make().whenComplete(() {
        kept.favoriteJobs.remove(key);
      }),
    );
    // Already asked for, and now the page is open.
    if (!ahead) LibraryDesk.shared.hurry(name);
    return found;
  }

  /// Null until it is made.
  ArtistBook? get readyArtistBook => switch (memory.artistBook) {
    (final tracks, final book) when identical(tracks, widget.tracks) => book,
    _ => null,
  };

  Future<ArtistBook> artistBook({bool ahead = false}) {
    if (readyArtistBook case final book?) return Future.value(book);
    final tracks = widget.tracks, kept = memory;
    if (kept.artistBookJob case (
      final of,
      final job,
    ) when identical(of, tracks)) {
      if (!ahead) {
        kept.wanted = 'artists.book';
        LibraryDesk.shared.hurry('artists.book');
      }
      return job;
    }
    final target = index;
    if (!ahead) kept.wanted = 'artists.book';
    final job = ReadyLists(widget.store)
        .once(
          'artists.book',
          tracks,
          const [],
          from: artistsFrom,
          to: artistsKept,
          make: () => LibraryDesk.shared.ask(
            target,
            artistPlaces,
            null,
            ahead: ahead && kept.wanted != 'artists.book',
            name: 'artists.book',
          ),
        )
        .then((places) {
          final book = ArtistBook(tracks, places);
          kept.artistBook = (tracks, book);
          return book;
        })
        .whenComplete(() => kept.artistBookJob = null);
    kept.artistBookJob = (tracks, job);
    return job;
  }

  /// The favorites are ready when the page opens; if not, they come from
  /// another isolate, with the ones of before on the screen meanwhile.
  void prepareFavorites() {
    final key = _favoriteKey(filters, activeSort, activeDescending);
    if (favoriteDataKey == key) return;
    favoriteDataKey = key;
    preparingFavorites = false;
    final saved = memory.favorites[key];
    if (saved != null) {
      favoriteData = saved;
      return;
    }
    final job = _favoriteJob(filters, activeSort, activeDescending);
    // Hearts of songs are found at once; the ones of artists and albums need
    // the names of the whole library.
    if (widget.tracks.length <= 1000 ||
        !index.collectionFavorites.any(
          (k) => k.startsWith('artist:') || k.startsWith('album:'),
        )) {
      favoriteData = favoriteCatalog(index, job);
      _keepFavorites(key, favoriteData);
      return;
    }
    preparingFavorites = true;
    void show(FavoriteCatalog? found) {
      if (!mounted || favoriteDataKey != key) return;
      setState(() {
        preparingFavorites = false;
        if (found != null) favoriteData = found;
      });
    }

    _askFavorites(key, job).then(show, onError: (Object _) => show(null));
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
  final alphabetScroll = _PlacedScroll();
  Map<String, int> pageLetters = {};
  String alphabetSignature = '';
  bool get alphabetEnabled =>
      !widget.home &&
      !favoritesPage &&
      selectedGroup == null &&
      activeSort == 'title' &&
      {'songs', 'albums', 'artists', 'albumArtists'}.contains(category);
  ScrollController get rootScroll => alphabetScroll;

  /// The list of the page carries the heading with it. Songs and the tables
  /// have a list that moves by itself, under a heading that stays.
  bool headingInside = false;

  /// Where each list was when something of it was opened.
  String get listPlace => 'list.$category.$favoriteTab';
  void keepPlace() {
    if (selectedGroup != null || !headingInside) return;
    if (alphabetScroll.positions.length != 1) return;
    memory.scrollPositions[listPlace] = alphabetScroll.offset;
  }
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
      if (!append && !prepend && !pageHasData) {
        // The first songs at once; how many there are and where each letter
        // starts come right after.
        final start = await widget.store.catalogStart(
          sqlQuery,
          offset: offset,
          limit: pageSize,
        );
        if (!mounted || request != pageRequest) return;
        if (start.isNotEmpty) {
          setState(() {
            pageTracks = start;
            loadedOffset = offset;
            pageTotal = math.max(pageTotal, offset + start.length);
            pageHasData = true;
          });
        }
      }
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
              ? const PageWait.rows()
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
    } else {
      // Songs that ended while another page was open.
      if (memory.played?.isNotEmpty ?? true) unawaited(refreshStats());
      if (memory.availabilityDirty) unawaited(refreshAvailability());
      // The page before may have left before they were ready.
      schedulePrewarm();
    }
  }

  @override
  void didUpdateWidget(covariant CatalogBrowser oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialCategory != widget.initialCategory ||
        oldWidget.home != widget.home) {
      category = widget.home ? 'songs' : widget.initialCategory;
      selectedGroup = null;
      arrived = false;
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
      if (memory.ready && memory.catalogRevision == widget.revision) {
        // Only some songs changed, and they are already in the list: the
        // plays, the sources and the files are the same.
        schedulePrewarm();
      } else if (oldWidget.revision != widget.revision ||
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
    final played = memory.played;
    memory.played = {};
    try {
      if (played != null && played.isNotEmpty && memory.ready) {
        final rows = await widget.store.statsOf(played);
        if (!mounted || request != generation) {
          memory.played = null;
          return;
        }
        if (rows.entries.every((e) => sameCatalogData(stats[e.key], e.value))) {
          return;
        }
        setState(() {
          stats.addAll(rows);
          memory.stats = stats;
          memory.statsVersion++;
          memory.index?.forgetPlays(rows.keys);
          cachedIndex?.forgetPlays(rows.keys);
          LibraryDesk.shared.played(stats, rows);
        });
        return;
      }
      final next = await widget.store.listeningStats();
      if (!mounted || request != generation) {
        memory.played = null;
        return;
      }
      if (sameCatalogData(stats, next)) return;
      setState(() {
        stats
          ..clear()
          ..addAll(next);
        memory.stats = stats;
        memory.statsVersion++;
        memory.index?.forgetPlays(next.keys);
        cachedIndex?.forgetPlays(next.keys);
        LibraryDesk.shared.played(stats);
      });
    } catch (_) {
      memory.played = null;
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
    if (prewarmTimer?.isActive ?? false) {
      prewarmTimer!.cancel();
      // Whoever leaves at once finds the other pages ready all the same.
      if (memory.ready && !memory.dirty) unawaited(prewarm());
      prewarmTimer!.cancel();
    }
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
    } else {
      if (memory.availabilityDirty) scheduleAvailability();
      schedulePrewarm();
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
          // The index of the songs of now may be there already.
          memory.indexRevision != widget.revision ||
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
          ..played = memory.played ?? {}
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
        setEquals(
          cachedIndex!.outOfMixes,
          MixExclusions.shared?.ids ?? const {},
        ) &&
        cachedIndex!.mergeArtists == mergeArtists &&
        cachedIndex!.mergeAlbums == mergeAlbums) {
      return cachedIndex!;
    }
    final before = cachedIndex;
    // A heart changes no list that does not choose by it. The prepared ones
    // hold the same songs, so nothing that left the library stays in them.
    final same = before != null &&
        memory.indexRevision == widget.revision &&
        identical(before.stats, stats) &&
        identical(before.sources, sources) &&
        before.mergeArtists == mergeArtists &&
        before.mergeAlbums == mergeAlbums &&
        listEquals(before.tracks, widget.tracks);
    if (!same) {
      memory.shape++;
      memory.derived.clear();
    }
    memory.favorites.clear();
    // A heart changed: the page of favorites is made again before it opens.
    if (same) schedulePrewarm();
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
      outOfMixes: MixExclusions.shared?.ids ?? const {},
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
    memory.scrollPositions.removeWhere((key, _) => key.startsWith('list.'));
    chooseCategory(value);
    setState(() {
      arrived = false;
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
    final saved = memory.derived.remove(signature);
    if (saved != null) {
      // The one used last is the last one to go.
      memory.derived[signature] = saved;
      catalogWorkGeneration++;
      pendingCatalogSignature = null;
      derivingCatalog = false;
      filteredSignature = signature;
      cachedFiltered = saved.tracks;
      groupsCategory = category;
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
          ? groupsKey(category, cachedFiltered)
          : '';
      return cachedFiltered;
    }
    final effective = effectiveFilters(category, filters);
    if (widget.tracks.length > 1000) {
      if (pendingCatalogSignature != signature) {
        pendingCatalogSignature = signature;
        derivingCatalog = true;
        final request = ++catalogWorkGeneration;
        final sameList = groupsCategory == category;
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
            // The wait is for who is typing; a page just opened starts now.
            if (sameList) {
              await Future<void>.delayed(const Duration(milliseconds: 180));
              if (!mounted || request != catalogWorkGeneration) return;
            }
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
                return _askList(target, (
                  filters: work.filters,
                  text: work.text,
                  sort: work.sort,
                  descending: work.descending,
                  category: work.category,
                ), 'list:$signature').whenComplete(() {
                  memory.derivedJobs.remove(signature);
                });
              },
            );
            // It may have been asked for before anyone needed it.
            memory.wanted = 'list:$signature';
            LibraryDesk.shared.hurry('list:$signature');
            activeCatalogWork = job;
            final result = await job;
            memory.derived[signature] = result;
            while (memory.derived.length > 20) {
              memory.derived.remove(memory.derived.keys.first);
            }
            if (!mounted || request != catalogWorkGeneration) return;
            setState(() {
              filteredSignature = signature;
              cachedFiltered = result.tracks;
              groupsSignature = selectedGroup == null
                  ? groupsKey(work.category, cachedFiltered)
                  : '';
              groupsCategory = work.category;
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

  /// One key for the groups of a list, wherever they were prepared: with two,
  /// each visit grouped the whole library again on the screen's own time.
  String groupsKey(String list, List<Track> values) =>
      '$list|$sort|$descending|$statsKey|${identityHashCode(values)}';

  List<CatalogGroup> catalogGroups(List<Track> values) {
    if (awaitingGroups) return const [];
    if (derivingCatalog) return cachedGroups;
    final signature = groupsKey(category, values);
    if (signature != groupsSignature) {
      groupsSignature = signature;
      groupsCategory = category;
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
      ? widget.settings.favoriteArtists[artistNameKey(
              collection.substring(7),
            )] ??
            const []
      : const [];

  bool favoriteCollection(String collection, List<Track> values) =>
      widget.settings.collectionFavorites.contains(collection) ||
      collectionAliases(
        collection,
        values,
      ).any(widget.settings.collectionFavorites.contains);

  List<MixException> exclusionOf(String? collection, List<Track> values) => [
    if (collection?.startsWith('artist:') ?? false)
      MixException.artist(collection!.substring(7))
    else if (values.isNotEmpty && (collection?.startsWith('album:') ?? false))
      MixException.album(values.first),
  ];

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
      } else if (action == 'mix_exclusion') {
        await MixExclusions.shared?.onToggle?.call(
          exclusionOf(collection, values),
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
      if (MixExclusions.shared != null &&
          exclusionOf(collection, values).isNotEmpty)
        mixExclusionItem(exclusionOf(collection, values)),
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
    'artist' => t.mainArtist,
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
                SizedBox.square(dimension: 36, child: TrackCover(track: t)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    t.title,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ),
        ...columns.map(
          (c) => c == 'genre' && t.genreNames.isNotEmpty
              ? Align(
                  alignment: Alignment.centerLeft,
                  child: TonePill(
                    t.genreNames.first,
                    toneFor(context, t.genreNames.first),
                  ),
                )
              : InkWell(
            onTap: c == 'artist'
                ? () => openArtist(t.mainArtists.first)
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
  void openTrackCollection(
    Track track,
    bool album, {
    bool preferAlbumArtist = false,
    bool fromPage = false,
  }) {
    final before = (category, selectedGroup, artistTab);
    chooseCategory(
      album
          ? 'albums'
          : 'albumArtists',
    );
    final artist = preferAlbumArtist
        ? navigationArtistName(track)
        : track.mainArtists.first;
    final groups = index.groups(category, catalogItems);
    final group = groups
        .where(
          (g) => album
              ? g.tracks.any((t) => albumKey(t) == albumKey(track))
              : artistNameKey(g.name) == artistNameKey(artist),
        )
        .firstOrNull;
    if (group != null) {
      setState(() {
        selectedGroup = group;
        if (!fromPage) groupHistory.add(before);
      });
    } else if (!album) {
      // Not in the list: a guest, or who performs a song of a compilation.
      openArtist(artist);
    }
  }

  Widget empty() => EmptyState(
    icon: Icons.library_music,
    text: widget.tracks.isEmpty
        ? 'Adicione uma fonte para começar sua biblioteca.'
        : 'Nenhum resultado. Ajuste a busca e os filtros.',
    action: widget.tracks.isEmpty ? 'Adicionar fonte' : null,
    onAction: widget.onAddSource,
  );
  void openGroup(CatalogGroup g, {String? type}) => setState(() {
    keepPlace();
    if (selectedGroup == null) arrived = false;
    if (selectedGroup != null || type != null && type != category) {
      groupHistory.add((category, selectedGroup, artistTab));
    }
    if (type != null) category = type;
    selectedGroup = g;
    showSelection = false;
    clearSelection();
    artistTab = {'genres', 'years', 'decades'}.contains(category)
        ? 'overview'
        : 'albums';
    startDetailOrder();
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
  Widget compactGroup(CatalogGroup group, String type) => CompactMediaCard(
    dragTracks: type == 'albums' ? group.tracks : null,
    key: ValueKey('collection.${group.id}'),
    artwork: groupImage(group, type),
    round: CatalogBrowserState.roundCovers(type),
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
    final grid = widget.settings.visualBool('${type}_grid');
    if (!smallCards && !grid && view == 'detailed') {
      return PaperPanel(
        radius: 32,
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
        child: groupDetails(values, type),
      );
    }
    headingInside = true;
    if (!smallCards && grid) {
      if (type == 'genres') return genrePage(values);
      if (type == 'years' || type == 'decades') return yearPage(values, type);
    }
    final size = cardSizes.gridWidth;
    return LayoutBuilder(
      builder: (context, box) => groupScroll(
        switch (type) {
          'artists' || 'albumArtists' => artistTop(values, type, box.maxWidth),
          'albums' => albumTop(values, box.maxWidth),
          _ => const [],
        },
        [
          if (smallCards)
            SliverGrid.builder(
              gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: cardSizes.compactWidth,
                mainAxisExtent: cardHeight,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
              ),
              itemCount: values.length,
              itemBuilder: (_, i) =>
                  pickable(
                    values[i],
                    compactGroup(values[i], type),
                    radius: CatalogBrowserState.roundCovers(type) ? 60 : 24,
                  ),
            )
          else if (grid)
            SliverGrid.builder(
              gridDelegate: CoverGridDelegate(
                maxCrossAxisExtent: size + 40,
                textExtent: tileText,
                crossAxisSpacing: 20,
                mainAxisSpacing: 26,
              ),
              itemCount: values.length,
              itemBuilder: (_, i) => pickable(
                values[i],
                coverTile(values[i], type),
                outset: 5,
                radius: 28,
              ),
            )
          else
            PanelSliver(
              sliver: SliverList.builder(
                itemCount: values.length,
                itemBuilder: (_, i) => groupLine(
                  values[i],
                  type,
                  last: i == values.length - 1,
                ),
              ),
            ),
        ],
      ),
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

  /// Albums or artists of an opened page, in the view chosen for them.
  Widget collectionSliver(List<CatalogGroup> values, String type) {
    values = index.sortGroups(
      values,
      activeSort == 'artist' && type != 'albums' ? 'title' : activeSort,
      activeDescending,
      category: type,
    );
    final smallCards =
        widget.settings.visualChoice('${type}_view', '') == 'compact_card';
    final grid = widget.settings.visualBool('${type}_grid');
    if (!smallCards && !grid && view == 'detailed') {
      return SliverToBoxAdapter(
        child: PaperPanel(
          radius: 32,
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
          child: groupDetails(values, type),
        ),
      );
    }
    if (smallCards) {
      return SliverGrid.builder(
        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: cardSizes.compactWidth,
          mainAxisExtent: cardHeight,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
        ),
        itemCount: values.length,
        itemBuilder: (_, i) => compactGroup(values[i], type),
      );
    }
    if (grid) {
      return SliverGrid.builder(
        gridDelegate: CoverGridDelegate(
          maxCrossAxisExtent: cardSizes.gridWidth + 40,
          textExtent: tileText,
          crossAxisSpacing: 20,
          mainAxisSpacing: 26,
        ),
        itemCount: values.length,
        itemBuilder: (_, i) => coverTile(
          values[i],
          type,
          onTap: () => openGroup(values[i], type: type),
        ),
      );
    }
    return PanelSliver(
      sliver: SliverList.builder(
        itemCount: values.length,
        itemBuilder: (_, i) =>
            groupLine(values[i], type, last: i == values.length - 1),
      ),
    );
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
      CompactMediaCard(
        artwork: TrackCover(track: t, rounded: false),
        title: t.title,
        subtitle: t.mainArtist,
        actions: widget.trackActions(t),
        // One color for each album.
        tone: toneFor(context, t.album.isEmpty ? t.mainArtist : t.album),
        lead: choosing || category == 'albums'
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (choosing)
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
                      padding: const EdgeInsets.only(right: 10),
                      child: Text('${t.trackNumber ?? i + 1}'),
                    ),
                ],
              )
            : null,
        onTap: () {
          if (choosing) {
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
      ),
    );
  }

  Widget folders(List<Track> values) {
    headingInside = true;
    final providers = values.map((t) => t.provider).toSet().toList()..sort();
    return ListView(
      padding: dockPadding(context),
      children: [
        ...scrolledHeading(),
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
        builder: (context, update) => MtDialog(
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
    return OwnPlace(child: SingleChildScrollView(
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

          if (!collections && category != 'playlists')
            IconButton(
              key: const ValueKey('catalog.select'),
              tooltip: ui(context, 'Selecionar faixas'),
              isSelected: showSelection,
              onPressed: () => setState(() {
                showSelection = !showSelection;
                if (!showSelection) clearSelection();
              }),
              icon: const MtIcon(Icons.checklist),
            ),
          IconButton(
            tooltip: ui(context, 'Atualizar biblioteca e offline'),
            onPressed: refresh,
            icon: const MtIcon(Icons.refresh),
          ),
        ],
      ),
      ),
    ));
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
    if (preparingFavorites &&
        favoriteData.tracks.isEmpty &&
        favoriteData.artists.isEmpty &&
        favoriteData.albums.isEmpty) {
      return const PageWait.rows();
    }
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
    return favoriteOverview();
  }

  Widget playlistResults() {
    final q = searchKey(widget.query).trim();
    final lists = playlists
        .where((p) => q.isEmpty || searchKey(p['name'] as String).contains(q))
        .toList();
    headingInside = lists.isNotEmpty;
    return lists.isEmpty
        ? const Center(
            child: UiText(
              'Nenhuma playlist encontrada. Crie ou importe na página Playlists.',
            ),
          )
        : ListView(
            padding: dockPadding(context),
            children: [
              ...scrolledHeading(),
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
    headingInside = false;
    // The favorites page prepares its own small list (prepareFavorites).
    final values = paged || (favoritesPage && selectedGroup == null)
        ? <Track>[]
        : directHome
        ? widget.tracks
        : filtered();
    Widget body = favoritesPage && selectedGroup == null
        ? favoriteResults()
        : awaitingGroups && !paged && !directHome
        ? GroupsSkeleton(tall: !{'years', 'genres'}.contains(category))
        : derivingCatalog && values.isEmpty
        ? const PageWait.rows()
        : selectedGroup != null
        ? detail(values)
        : category == 'playlists'
        ? playlistResults()
        : {'songs', 'favorites', 'offline'}.contains(category)
        ? (paged ? paginatedTracks() : trackList(values))
        : category == 'folders'
        ? folders(values)
        : groups(catalogGroups(values), category);
    if (widget.home || selectedGroup != null) headingInside = false;
    // Read only by a list that is just appearing.
    alphabetScroll.from = headingInside
        ? memory.scrollPositions[listPlace] ?? 0
        : 0;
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
        top: headingInside ? TopInset.of(context) + 12 : 0,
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
    // What scrolls whole goes under the top bar; a heading that stays is
    // below it.
    final under = widget.home || selectedGroup != null || headingInside;
    final inset = TopInset.of(context);
    return SelectionKeys(
      onSelectAll: selectEverything,
      onClear: leaveSelection,
      child: SelectionPage(
        bar: widget.home ? null : selectionBar(),
        child: PageScrollbar(child: Padding(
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
            const PageBusy(),
          if (error != null)
            TextButton(onPressed: refresh, child: UiText(error!)),
          if (!widget.home && selectedGroup == null && !headingInside)
            ...headingParts(),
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
                              builder: (context) => MtDialog(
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
                      mixKey: '$mergeArtists|$mergeAlbums',
                      playsKey: '${memory.statsVersion}',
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
                        memory.favoritesKey(widget.favorites),
                        widget.settings.collectionFavorites.toList()..sort(),
                        // The prepared catalog may still be replacing its result.
                        derivingCatalog,
                        values.length,
                      ]),
                      index: index,
                      tracks: values,
                      settings: widget.settings,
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
        )),
      ),
    );
  }
}

/// Starts each new list from a place of its own.
class _PlacedScroll extends ScrollController {
  double from = 0;
  @override
  double get initialScrollOffset => from;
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
      : ClipRRect(borderRadius: BorderRadius.circular(24), child: child);
}

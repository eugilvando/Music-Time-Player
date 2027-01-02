import 'dart:math';
import 'dart:typed_data';
import 'dart:convert';

import 'package:path/path.dart' as path;

import '../domain/track.dart';
import '../persistence/ready_lists.dart';
import 'local_metadata.dart';

final _accentCharacters = RegExp('[áàâãäåéèêëíìîïóòôõöúùûüçñ]');
String searchKey(String value) {
  const from = 'áàâãäåéèêëíìîïóòôõöúùûüçñ';
  const to = 'aaaaaaeeeeiiiiooooouuuucn';
  return value.toLowerCase().replaceAllMapped(
    _accentCharacters,
    (match) => to[from.indexOf(match[0]!)],
  );
}

final _numbers = RegExp(r'\d+');

/// Sort form of a name: [searchKey] with numbers compared by value, so
/// "Track 2" comes before "Track 10" and "Vol. 9" before "Vol. 10".
String sortKey(String value) => searchKey(value).replaceAllMapped(
  _numbers,
  (m) => m[0]!.length >= 10 ? m[0]! : m[0]!.padLeft(10, '0'),
);

/// Online catalogs use typographic punctuation ("Don’t", "Esqueça‐me") where
/// file tags usually have the keyboard characters.
String plainPunctuation(String value) => value
    .replaceAll(RegExp('[\u2018\u2019\u201a\u201b\u2032\u02bc\u00b4`]'), "'")
    .replaceAll(RegExp('[\u201c\u201d\u201e\u201f\u2033]'), '"')
    .replaceAll(RegExp('[\u2010-\u2015\u2212]'), '-')
    .replaceAll('\u2026', '...');

/// Compares an online name or title with a library one.
String matchKey(String value) => searchKey(
  plainPunctuation(value).trim().replaceAll(RegExp(r'\s+'), ' '),
);

typedef CatalogWork = ({
  CatalogIndex index,
  CatalogFilters filters,
  String text,
  String sort,
  bool descending,
  String category,
});
typedef CatalogResult = ({List<Track> tracks, List<CatalogGroup> groups});
CatalogResult prepareCatalog(CatalogWork work) {
  final tracks = work.index.query(
    work.filters,
    text: work.text,
    sort: work.sort,
    descending: work.descending,
  );
  return (
    tracks: tracks,
    groups:
        {
          'albums',
          'artists',
          'albumArtists',
          'genres',
          'years',
          'decades',
        }.contains(work.category)
        ? work.index.sortGroups(
            work.index.groups(work.category, tracks),
            work.sort,
            work.descending,
            category: work.category,
          )
        : <CatalogGroup>[],
  );
}

/// Lighter result of [prepareCatalog] for the background: the places of the
/// songs in the library, which [CatalogIndex.resolve] turns into the app's own
/// tracks, so no second copy of the library is kept in memory.
typedef CatalogPlaces = ({
  Uint32List tracks,
  List<(String, String, Uint32List)> groups,
});

typedef CatalogJob = ({
  CatalogFilters filters,
  String text,
  String sort,
  bool descending,
  String category,
});

/// One list of the library, for the [LibraryDesk].
CatalogPlaces placeCatalog(CatalogIndex index, CatalogJob job) {
  final result = prepareCatalog((
    index: index,
    filters: job.filters,
    text: job.text,
    sort: job.sort,
    descending: job.descending,
    category: job.category,
  ));
  return (
    tracks: index.placesOf(result.tracks),
    groups: [
      for (final g in result.groups) (g.id, g.name, index.placesOf(g.tracks)),
    ],
  );
}

/// What a list is made of besides the songs of the library; null when it also
/// depends on what was heard, typed or downloaded.
List<String>? catalogMarks(CatalogIndex index, CatalogJob job) =>
    job.text.isNotEmpty ||
        job.filters.offline ||
        job.filters.heard != 'all' ||
        job.category == 'offline' ||
        {'plays', 'last'}.contains(job.sort)
    ? null
    : [
        job.category,
        job.sort,
        '${job.descending}|${index.mergeArtists}|${index.mergeAlbums}',
        jsonEncode(job.filters.toJson()),
        if (job.filters.favorites || job.category == 'favorites') ...[
          ...index.favorites.toList()..sort(),
          '',
          ...index.collectionFavorites.toList()..sort(),
        ],
      ];

Map<String, Object?> catalogKept(CatalogPlaces found) => {
  'tracks': placesText(found.tracks),
  'groups': groupsKept(found.groups),
};
CatalogPlaces catalogFrom(Map<String, dynamic> kept) => (
  tracks: placesOfText(kept['tracks']),
  groups: groupsFrom(kept['groups']),
);

/// Everything a song has written about its artists: two with the same text
/// have the same names.
String creditsText(Track t) => [
  t.artist,
  t.albumArtist,
  t.artists.join('\u0001'),
  t.albumArtists.join('\u0001'),
].join('\u0000');

String artistNameKey(String value) =>
    value.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

int? albumReleaseYear(CatalogGroup album) {
  final years = album.tracks
      .map((t) => t.year)
      .whereType<int>()
      .where((y) => y > 0);
  return years.isEmpty ? null : years.reduce(min);
}

List<CatalogGroup> chronologicalAlbums(List<CatalogGroup> albums) {
  final position = {for (var i = 0; i < albums.length; i++) albums[i].id: i};
  return List.of(albums)..sort((a, b) {
    final x = albumReleaseYear(a), y = albumReleaseYear(b);
    if (x == null && y != null) return 1;
    if (y == null && x != null) return -1;
    final year = (x ?? 0).compareTo(y ?? 0);
    return year != 0 ? year : position[a.id]!.compareTo(position[b.id]!);
  });
}

String trackFormat(Track t) => t.format.isNotEmpty
    ? t.format
    : path
          .extension(t.localPath ?? t.title)
          .replaceFirst('.', '')
          .toUpperCase();
String trackFolder(Track t) => t.localPath != null
    ? path.dirname(t.localPath!)
    : t.sourcePath.isEmpty
    ? 'Pasta não informada'
    : t.sourcePath;

class CatalogFilters {
  String source = '',
      account = '',
      folder = '',
      artist = '',
      album = '',
      genre = '',
      year = '',
      format = '',
      heard = 'all',
      visibility = 'visible';
  bool favorites = false, offline = false;
  Map<String, Object> toJson() => {
    'source': source,
    'account': account,
    'folder': folder,
    'artist': artist,
    'album': album,
    'genre': genre,
    'year': year,
    'format': format,
    'heard': heard,
    'visibility': visibility,
    'favorites': favorites,
    'offline': offline,
  };
  CatalogFilters();
  CatalogFilters.fromJson(Map<String, dynamic> values) {
    source = values['source'] as String? ?? '';
    account = values['account'] as String? ?? '';
    folder = values['folder'] as String? ?? '';
    artist = values['artist'] as String? ?? '';
    album = values['album'] as String? ?? '';
    genre = values['genre'] as String? ?? '';
    year = values['year'] as String? ?? '';
    format = values['format'] as String? ?? '';
    heard = values['heard'] as String? ?? 'all';
    visibility = {'all', 'hidden'}.contains(values['visibility'])
        ? values['visibility'] as String
        : 'visible';
    favorites = values['favorites'] == true;
    offline = values['offline'] == true;
  }
  /// Number of filters in use, shown on the filter button.
  int get activeCount => [
    source.isNotEmpty,
    account.isNotEmpty,
    folder.isNotEmpty,
    artist.isNotEmpty,
    album.isNotEmpty,
    genre.isNotEmpty,
    year.isNotEmpty,
    format.isNotEmpty,
    heard != 'all',
    visibility != 'visible',
    favorites,
    offline,
  ].where((on) => on).length;

  bool get active =>
      source.isNotEmpty ||
      account.isNotEmpty ||
      folder.isNotEmpty ||
      artist.isNotEmpty ||
      album.isNotEmpty ||
      genre.isNotEmpty ||
      year.isNotEmpty ||
      format.isNotEmpty ||
      heard != 'all' ||
      visibility != 'visible' ||
      favorites ||
      offline;
}

class CatalogGroup {
  CatalogGroup(this.id, this.name, this.tracks);
  final String id, name;
  final List<Track> tracks;
  Duration get duration =>
      tracks.fold(Duration.zero, (value, track) => value + track.duration);
}

class CatalogIndex {
  CatalogIndex({
    required this.tracks,
    required this.favorites,
    required this.offline,
    required this.stats,
    required this.sources,
    this.collectionFavorites = const {},
    this.mergeArtists = false,
    this.mergeAlbums = false,
    this.outOfMixes = const {},
  });
  final List<Track> tracks;

  /// Songs that the app does not choose for mixes and suggestions.
  final Set<String> outOfMixes;
  final Set<String> favorites, offline, collectionFavorites;
  final Map<String, Map<String, Object?>> stats;
  final Map<String, List<Map<String, Object?>>> sources;
  final bool mergeArtists, mergeAlbums;
  String artistIdentity(String value) => mergeArtists
      ? value.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase()
      : value;
  int plays(Track track) => stats[track.id]?['play_count'] as int? ?? 0;
  /// Read from its text once: ordering a library by it asks thousands of times.
  final _last = <String, DateTime?>{};
  DateTime? lastPlayed(Track track) {
    final row = stats[track.id];
    if (row == null) return null;
    return _last.putIfAbsent(
      track.id,
      () => DateTime.tryParse(row['last_played'] as String? ?? ''),
    );
  }

  /// The counts of [ids] changed in [stats].
  void forgetPlays(Iterable<String> ids) => ids.forEach(_last.remove);
  List<String> sourceIds(Track t) => t.provider == 'local'
      ? (sources[t.id]?.map((s) => s['id'] as String).toList() ?? ['local'])
      : [t.provider, ...?sources[t.id]?.map((s) => s['id'] as String)];
  Map<String, String> get sourceOptions {
    final result = <String, String>{};
    for (final t in tracks) {
      for (final id in sourceIds(t)) {
        final source = sources[t.id]?.where((s) => s['id'] == id).firstOrNull;
        result[id] =
            source?['label'] as String? ??
            (t.provider == 'local'
                ? (source?['label'] as String? ?? 'Arquivos locais')
                : t.provider == 'onedrive'
                ? 'OneDrive'
                : t.provider);
      }
    }
    return result;
  }

  bool isFavorite(Track t) => favorites.contains(t.id);

  late final byId = {for (final t in tracks) t.id: t};

  late final _places = () {
    final result = Map<Track, int>.identity();
    for (final (i, track) in tracks.indexed) {
      result[track] = i;
    }
    return result;
  }();
  late final _placesById = {for (final (i, t) in tracks.indexed) t.id: i};

  /// Where each of [songs] is in [tracks]; the ones of elsewhere are left out.
  Uint32List placesOf(Iterable<Track> songs) => Uint32List.fromList([
    for (final track in songs) ?(_places[track] ?? _placesById[track.id]),
  ]);

  /// Tracks and groups of a background result, with this index's tracks.
  CatalogResult resolve(CatalogPlaces found) {
    List<Track> take(Uint32List places) => [
      for (final i in places)
        if (i < tracks.length) tracks[i],
    ];
    return (
      tracks: take(found.tracks),
      groups: [
        for (final (id, name, members) in found.groups)
          CatalogGroup(id, name, take(members)),
      ],
    );
  }

  late final favoriteAlbumKeys = canonicalAlbumFavorites(
    tracks,
    collectionFavorites,
  );
  late final previousAlbumKeys = {
    for (final track in tracks)
      albumKey(track, combineDiscs: false): albumKey(track),
  };
  late final _maybeFavorite = albumFavoriteGuess(collectionFavorites);
  bool isAlbumFavorite(Track t) =>
      (_maybeFavorite?.call(t) ?? false) &&
      favoriteAlbumKeys.contains('album:${albumKey(t)}');
  late final sortKeys = {
    for (final t in tracks)
      t.id: (
        title: sortKey(t.title),
        artist: sortKey(t.mainArtist),
        album: sortKey(t.album),
        albumIdentity: albumKey(t),
      ),
  };
  /// Whether a track passes [filters] and the search texts; shared by the
  /// lists and the live count of the filters dialog.
  bool Function(Track) matcher(
    CatalogFilters filters, {
    String text = '',
    String quick = '',
  }) {
    final albumFilter = filters.album.isEmpty
        ? ''
        : previousAlbumKeys[filters.album] ?? filters.album;
    final queries = [
      text,
      quick,
    ].map(searchKey).where((q) => q.isNotEmpty).toList();
    final artist = artistNameKey(filters.artist);
    return (t) {
      final searchable = queries.isEmpty
          ? ''
          : searchKey(
              [
                t.title,
                t.artist,
                ...t.artistNames,
                ...t.albumArtistNames,
                t.album,
                ...t.genreNames,
                trackFolder(t),
              ].join(' '),
            );
      return (filters.visibility == 'all' ||
              t.libraryHidden == (filters.visibility == 'hidden')) &&
          queries.every(searchable.contains) &&
          (filters.source.isEmpty || sourceIds(t).contains(filters.source)) &&
          (filters.account.isEmpty || t.account == filters.account) &&
          (filters.folder.isEmpty ||
              trackFolder(t) == filters.folder ||
              trackFolder(t).startsWith(filters.folder + path.separator) ||
              trackFolder(t).startsWith('${filters.folder}/')) &&
          (!filters.favorites || favorites.contains(t.id)) &&
          (!filters.offline || offline.contains(t.id)) &&
          (filters.artist.isEmpty ||
              t.mainArtists
                  .followedBy(t.artistNames)
                  .any((a) => artistNameKey(a) == artist)) &&
          (albumFilter.isEmpty || albumKey(t) == albumFilter) &&
          (filters.genre.isEmpty || t.genreNames.contains(filters.genre)) &&
          (filters.year.isEmpty || t.year?.toString() == filters.year) &&
          (filters.format.isEmpty || trackFormat(t) == filters.format) &&
          (filters.heard == 'all' ||
              (filters.heard == 'heard' ? plays(t) > 0 : plays(t) == 0));
    };
  }

  int count(CatalogFilters filters, {String text = ''}) =>
      tracks.where(matcher(filters, text: text)).length;

  List<Track> query(
    CatalogFilters filters, {
    String text = '',
    String quick = '',
    String sort = 'title',
    bool descending = false,
  }) {
    final values = tracks
        .where(matcher(filters, text: text, quick: quick))
        .toList();
    values.sort((a, b) => compareCatalogTracks(a, b, sort, descending));
    return values;
  }

  /// Track order of the library lists. The chosen field follows [descending];
  /// empty values always go last and the tie-breakers (album, disc, track)
  /// stay ascending, so an artist's or album's songs keep their album order.
  int compareCatalogTracks(Track a, Track b, String sort, bool descending) {
    final x = sortKeys[a.id]!, y = sortKeys[b.id]!;
    int directed(int value) => descending ? -value : value;
    int text(String first, String second) {
      if (first.isEmpty != second.isEmpty) return first.isEmpty ? 1 : -1;
      return directed(first.compareTo(second));
    }

    int ascending(String first, String second) =>
        first.isEmpty != second.isEmpty
        ? (first.isEmpty ? 1 : -1)
        : first.compareTo(second);

    int albumOrder() {
      final album = ascending(x.album, y.album);
      if (album != 0) return album;
      final identity = x.albumIdentity.compareTo(y.albumIdentity);
      return identity != 0 ? identity : compareAlbumTracks(a, b);
    }

    int then(int first, int Function() next) => first != 0 ? first : next();
    final result = switch (sort) {
      'track' => directed(compareAlbumTracks(a, b)),
      'artist' => then(text(x.artist, y.artist), albumOrder),
      'album' => then(text(x.album, y.album), albumOrder),
      'year' => then(
        (a.year ?? 0) > 0 && (b.year ?? 0) > 0
            ? directed(a.year!.compareTo(b.year!))
            : ((a.year ?? 0) > 0 ? -1 : 0) + ((b.year ?? 0) > 0 ? 1 : 0),
        () => then(ascending(x.artist, y.artist), albumOrder),
      ),
      'duration' => directed(a.duration.compareTo(b.duration)),
      'added' => directed(
        (a.addedAt?.microsecondsSinceEpoch ?? 0).compareTo(
          b.addedAt?.microsecondsSinceEpoch ?? 0,
        ),
      ),
      'last' => directed(
        (lastPlayed(a)?.microsecondsSinceEpoch ?? 0).compareTo(
          lastPlayed(b)?.microsecondsSinceEpoch ?? 0,
        ),
      ),
      'plays' => directed(plays(a).compareTo(plays(b))),
      _ => text(x.title, y.title),
    };
    if (result != 0) return result;
    final title = x.title.compareTo(y.title);
    if (title != 0) return title;
    // Title order breaks ties by ID in the chosen direction, like the SQL
    // pages (which keep the title index usable that way).
    final id = a.id.compareTo(b.id);
    const ascendingTies = {
      'artist',
      'album',
      'year',
      'duration',
      'added',
      'last',
      'plays',
    };
    return ascendingTies.contains(sort) ? id : directed(id);
  }

  List<CatalogGroup> groups(String category, List<Track> values) {
    final result = <String, CatalogGroup>{};
    for (final t in values) {
      final names = switch (category) {
        'albums' => {albumKey(t): t.album.isEmpty ? 'Sem álbum' : t.album},
        'artists' => {
          for (final a in t.artistNames) artistIdentity(a): a.trim(),
        },
        'albumArtists' => {
          for (final a in t.albumArtistNames) artistIdentity(a): a.trim(),
        },
        'genres' => {for (final g in t.genreNames) g: g},
        'years' =>
          t.year == null
              ? <String, String>{'unknown': 'Ano não informado'}
              : {t.year.toString(): t.year.toString()},
        'decades' =>
          t.year == null
              ? <String, String>{'unknown': 'Década não informada'}
              : {
                  (t.year! ~/ 10 * 10).toString():
                      '${t.year! ~/ 10 * 10}–${t.year! ~/ 10 * 10 + 9}',
                },
        'folders' => {
          '${t.provider}|${t.account}|${trackFolder(t)}':
              '${t.provider == 'local' ? 'Local' : t.provider} → ${t.account} → ${trackFolder(t)}',
        },
        _ => <String, String>{},
      };
      for (final entry in names.entries) {
        result
            .putIfAbsent(
              entry.key,
              () => CatalogGroup(entry.key, entry.value, []),
            )
            .tracks
            .add(t);
      }
    }
    var groups = result.values.toList();
    if (category == 'albums' && mergeAlbums) {
      final unique = <String, CatalogGroup>{};
      for (final group in groups) {
        final first = group.tracks.first;
        final reliable =
            first.album.isNotEmpty &&
            first.artist.isNotEmpty &&
            group.tracks.every(
              (t) => t.trackNumber != null && t.duration > Duration.zero,
            );
        if (!reliable) {
          unique[group.id] = group;
          continue;
        }
        final songs = <String, Track>{};
        for (final track in group.tracks) {
          final signature = jsonEncode([
            effectiveDiscNumber(track),
            track.trackNumber,
            track.title.trim().toLowerCase(),
            track.artistNames.map(artistIdentity).toList(),
            track.duration.inMilliseconds,
            track.format,
          ]);
          final previous = songs[signature];
          if (previous == null ||
              offline.contains(track.id) && !offline.contains(previous.id)) {
            songs[signature] = track;
          }
        }
        final signatures = songs.keys.toList()..sort();
        final identity = jsonEncode([
          first.album.trim().toLowerCase(),
          first.albumArtistNames.map(artistIdentity).toList(),
          first.year,
          first.edition,
          first.albumId,
          signatures,
        ]);
        final previous = unique[identity];
        if (previous == null) {
          unique[identity] = CatalogGroup(
            group.id,
            group.name,
            songs.values.toList(),
          );
        } else if (group.tracks.any((t) => offline.contains(t.id)) &&
            !previous.tracks.any((t) => offline.contains(t.id))) {
          unique[identity] = CatalogGroup(
            previous.id,
            previous.name,
            songs.values.toList(),
          );
        }
      }
      groups = unique.values.toList();
    }
    if (category == 'albums') {
      for (final group in groups) {
        group.tracks.sort(compareAlbumTracks);
      }
    }
    return groups
      ..sort((a, b) => searchKey(a.name).compareTo(searchKey(b.name)));
  }

  /// Order of grouped lists (albums, artists, genres, years, decades).
  /// Counts and dates follow [descending]; the name breaks ties in A–Z order
  /// and groups without the value (no year, empty name) go last.
  List<CatalogGroup> sortGroups(
    List<CatalogGroup> groups,
    String sort,
    bool descending, {
    String category = 'albums',
  }) {
    int? number(String name) => int.tryParse(
      RegExp(r'^\d+').firstMatch(name.trim())?.group(0) ?? '',
    );
    final chronological = {'years', 'decades'}.contains(category);
    final keys = <String, Object?>{};
    for (final g in groups) {
      keys[g.id] = switch (sort) {
        'artist' when category == 'albums' => sortKey(
          g.tracks.first.albumArtistNames.join('; '),
        ),
        'year' => albumReleaseYear(g),
        'count' => g.tracks.length,
        'albums' => g.tracks.map(albumKey).toSet().length,
        'duration' => g.tracks.fold<int>(
          0,
          (sum, t) => sum + t.duration.inMilliseconds,
        ),
        'plays' => g.tracks.fold<int>(0, (sum, t) => sum + plays(t)),
        'added' => g.tracks.fold<int>(
          0,
          (latest, t) => max(latest, t.addedAt?.millisecondsSinceEpoch ?? 0),
        ),
        'last' => g.tracks.fold<int>(
          0,
          (latest, t) =>
              max(latest, lastPlayed(t)?.millisecondsSinceEpoch ?? 0),
        ),
        _ when chronological => number(g.name),
        _ => sortKey(g.name),
      };
    }
    bool missing(Object? value) =>
        value == null || value == '' || (sort == 'year' && value == 0);
    return List<CatalogGroup>.of(groups)..sort((a, b) {
      final x = keys[a.id], y = keys[b.id];
      if (missing(x) != missing(y)) return missing(x) ? 1 : -1;
      var result = missing(x)
          ? 0
          : x is int && y is int
          ? x.compareTo(y)
          : '$x'.compareTo('$y');
      if (descending) result = -result;
      if (result == 0) result = sortKey(a.name).compareTo(sortKey(b.name));
      return result != 0 ? result : a.id.compareTo(b.id);
    });
  }

  List<Track> mix(List<Track> values, int limit, Random random) {
    final buckets = <String, List<Track>>{};
    final unique = <String>{};
    for (final track in values) {
      if (unique.add(track.id)) {
        buckets.putIfAbsent(track.mainArtists.first, () => []).add(track);
      }
    }
    for (final bucket in buckets.values) {
      bucket.shuffle(random);
    }
    final artists = buckets.keys.toList()..shuffle(random);
    final result = <Track>[];
    while (artists.isNotEmpty && result.length < limit) {
      for (final artist in List.of(artists)) {
        final bucket = buckets[artist]!;
        result.add(bucket.removeLast());
        if (bucket.isEmpty) artists.remove(artist);
        if (result.length >= limit) break;
      }
    }
    return result;
  }
}

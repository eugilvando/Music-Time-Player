import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../domain/track.dart';
import 'catalog.dart';
import 'library_desk.dart';
import 'artist_selection.dart';
import 'local_metadata.dart';

const homeSectionLabels = {
  'continue': 'Now listening',
  'quick_picks': 'Quick picks',
  'mixes': 'Made for you',
  'recent_albums': 'Recently added albums',
  'favorite_playlists': 'Favorite playlists',
  'favorite_tracks': 'Favorite songs',
  'favorite_albums': 'Favorite albums',
  'favorite_artists': 'Favorite artists',
  'discover_albums': 'Discover albums',
  'discover_artists': 'Discover artists',
  'recent_artists': 'Recently added artists',
  'most_played_artists': 'Most played artists',
  'history': 'Recently played',
  'numbers': 'This week in numbers',
};

/// Mixes of the user's own listening, filled when opened.
const overallTopMix = 'Suas mais ouvidas';
const monthTopMix = 'Suas mais ouvidas · Último mês';
bool isTopMix(String name) => name == overallTopMix || name == monthTopMix;

typedef HomeWork = ({
  CatalogIndex index,
  List<Track> tracks,
  String quick,
  int limit,
  bool lastfm,
});
typedef HomeData = ({
  Map<String, List<Track>> lists,
  Map<String, List<Track>> mixes,
  List<(String, CatalogGroup)> explore,
  List<CatalogGroup> albums,
  Map<String, List<CatalogGroup>> collections,
});

HomeData prepareSelectedHome((HomeWork, Set<String>) request) =>
    prepareHome(request.$1, sections: request.$2);

typedef _Group = (String, String, Uint32List);

/// [HomeData] with the places of the songs in the list of the library.
typedef HomePlaces = ({
  Map<String, Uint32List> lists,
  Map<String, Uint32List> mixes,
  List<(String, _Group)> explore,
  Map<String, List<_Group>> collections,
});

typedef _HomeJob = ({
  Uint32List? tracks,
  String quick,
  int limit,
  bool lastfm,
  Set<String> sections,
});

HomePlaces _placeHome(CatalogIndex index, _HomeJob job) {
  final songs = job.tracks;
  final data = prepareSelectedHome((
    (
      index: index,
      tracks: songs == null
          ? index.tracks
          : [for (final i in songs) index.tracks[i]],
      quick: job.quick,
      limit: job.limit,
      lastfm: job.lastfm,
    ),
    job.sections,
  ));
  _Group group(CatalogGroup g) => (g.id, g.name, index.placesOf(g.tracks));
  Map<String, Uint32List> put(Map<String, List<Track>> lists) =>
      lists.map((name, tracks) => MapEntry(name, index.placesOf(tracks)));
  return (
    lists: put(data.lists),
    mixes: put(data.mixes),
    explore: [for (final (type, g) in data.explore) (type, group(g))],
    collections: data.collections.map(
      (name, groups) => MapEntry(name, [for (final g in groups) group(g)]),
    ),
  );
}

/// Works out Home away from the interface and answers with the app's own
/// songs: before, a second copy of the whole library came back with it.
Future<HomeData> homeInBackground(
  HomeWork work,
  Set<String> sections, {
  LibraryDesk? desk,
}) async {
  final index = work.index, own = List.of(index.tracks);
  final found = await (desk ?? LibraryDesk.shared).ask(index, _placeHome, (
    tracks: listEquals(work.tracks, own) ? null : index.placesOf(work.tracks),
    quick: work.quick,
    limit: work.limit,
    lastfm: work.lastfm,
    sections: sections,
  ));
  List<Track> take(Uint32List places) => [for (final i in places) own[i]];
  CatalogGroup group(_Group g) => CatalogGroup(g.$1, g.$2, take(g.$3));
  final collections = found.collections.map(
    (name, groups) => MapEntry(name, [for (final g in groups) group(g)]),
  );
  return (
    lists: found.lists.map((name, places) => MapEntry(name, take(places))),
    mixes: found.mixes.map((name, places) => MapEntry(name, take(places))),
    explore: [for (final (type, g) in found.explore) (type, group(g))],
    albums: collections['favorite_albums']!,
    collections: collections,
  );
}

/// [data] with only the songs of [ids], in the same order.
HomeData homeWithout(HomeData data, Set<String> ids) {
  List<Track> keep(List<Track> tracks) => [
    for (final t in tracks)
      if (ids.contains(t.id)) t,
  ];
  CatalogGroup? group(CatalogGroup g) {
    final tracks = keep(g.tracks);
    return tracks.isEmpty ? null : CatalogGroup(g.id, g.name, tracks);
  }

  return (
    lists: data.lists.map((name, t) => MapEntry(name, keep(t))),
    mixes: data.mixes.map((name, t) => MapEntry(name, keep(t))),
    explore: [
      for (final (type, g) in data.explore)
        if (group(g) case final left?) (type, left),
    ],
    albums: [for (final g in data.albums) ?group(g)],
    collections: data.collections.map(
      (name, groups) =>
          MapEntry(name, [for (final g in groups) ?group(g)]),
    ),
  );
}

HomeData prepareHome(
  HomeWork work, {
  Set<String>? sections,
  bool lightweight = false,
}) {
  bool wanted(String key) => sections == null || sections.contains(key);
  final needsMixes = !lightweight && wanted('mixes');
  final needsExplore = !lightweight && wanted('explore');
  final needsArtists =
      !lightweight &&
      (needsMixes ||
          needsExplore ||
          [
            'favorite_artists',
            'discover_artists',
            'recent_artists',
            'most_played_artists',
          ].any(wanted));
  final needsAlbums =
      !lightweight &&
      [
        'favorite_albums',
        'discover_albums',
        'recent_albums',
        'quick_picks',
      ].any(wanted);
  final index = work.index;
  final values = work.tracks
      .where(
        (t) =>
            !t.libraryHidden &&
            switch (work.quick) {
              'favorites' => index.isFavorite(t),
              'offline' => index.offline.contains(t.id),
              'recent' => t.addedAt != null,
              'unheard' => index.plays(t) == 0,
              _ => true,
            },
      )
      .toList();
  final recent =
      (wanted('recent') ? values : <Track>[])
          .where((t) => t.addedAt != null)
          .toList()
        ..sort((a, b) => b.addedAt!.compareTo(a.addedAt!));
  final history =
      (wanted('history') || wanted('again') || needsMixes ? values : <Track>[])
          .where((t) => index.lastPlayed(t) != null)
          .toList()
        ..sort((a, b) => index.lastPlayed(b)!.compareTo(index.lastPlayed(a)!));
  final popular =
      (wanted('popular') ? values : <Track>[])
          .where((t) => index.plays(t) > 0)
          .toList()
        ..sort((a, b) => index.plays(b).compareTo(index.plays(a)));
  final groups = {
    for (final type in ['genres', 'decades', 'artists'])
      type:
          ((type == 'artists' ? needsArtists : needsMixes || needsExplore)
                  ? index.groups(type, values)
                  : <CatalogGroup>[])
              .where((g) => g.id != 'unknown')
              .toList(),
  };
  final explore = <(String, CatalogGroup)>[];
  for (var i = 0; needsExplore && i < 100 && explore.length < 100; i++) {
    for (final type in groups.keys) {
      if (i < groups[type]!.length && explore.length < 100) {
        explore.add((type, groups[type]![i]));
      }
    }
  }
  final random = Random();
  final albums =
      (needsAlbums ? index.groups('albums', values) : <CatalogGroup>[])
          .where((g) => g.tracks.any((t) => t.album.isNotEmpty))
          .toList();
  final artists = groups['artists']!;
  final albumArtists =
      (!lightweight &&
                  [
                    'favorite_album_artists',
                    'favorite_artists',
                    'discover_artists',
                    'recent_artists',
                  ].any(wanted)
              ? index.groups('albumArtists', values)
              : <CatalogGroup>[])
          .where((g) => g.id != 'unknown')
          .toList();
  final favoriteArtists = {
    for (final key in index.collectionFavorites)
      if (key.startsWith('artist:')) artistNameKey(key.substring(7)),
  };
  bool artistFavorite(CatalogGroup g) =>
      favoriteArtists.contains(artistNameKey(g.name));
  bool unheard(CatalogGroup g) => g.tracks.every((t) => index.plays(t) == 0);
  bool suggests(CatalogGroup g) =>
      index.outOfMixes.isEmpty ||
      g.tracks.any((t) => !index.outOfMixes.contains(t.id));
  List<CatalogGroup> recentGroups(List<CatalogGroup> groups) =>
      index.sortGroups(
        groups.where((g) => g.tracks.any((t) => t.addedAt != null)).toList(),
        'added',
        true,
      );
  // "Quick picks": the albums heard most recently, each in album order.
  List<CatalogGroup> quickPicks() {
    final heard = <(DateTime, CatalogGroup)>[];
    for (final g in albums) {
      DateTime? last;
      for (final t in g.tracks) {
        final played = index.lastPlayed(t);
        if (played != null && (last == null || played.isAfter(last))) {
          last = played;
        }
      }
      if (last != null) heard.add((last, g));
    }
    heard.sort((a, b) => b.$1.compareTo(a.$1));
    return [
      for (final (_, g) in heard.take(100))
        CatalogGroup(
          g.id,
          g.name,
          List.of(g.tracks)..sort(compareAlbumTracks),
        ),
    ];
  }

  final collections = <String, List<CatalogGroup>>{
    'quick_picks': wanted('quick_picks') ? quickPicks() : <CatalogGroup>[],
    'favorite_albums': albums
        .where((g) => g.tracks.any(index.isAlbumFavorite))
        .toList(),
    'favorite_artists': wanted('favorite_artists')
        ? artists.where(artistFavorite).toList()
        : <CatalogGroup>[],
    'favorite_album_artists':
        (wanted('favorite_album_artists') || wanted('favorite_artists'))
        ? albumArtists.where(artistFavorite).toList()
        : <CatalogGroup>[],
    'discover_albums': albums.where(suggests).where(unheard).toList()..shuffle(random),
    'discover_artists': artists.where(suggests).where(unheard).toList()..shuffle(random),
    'discover_album_artists': wanted('discover_artists')
        ? (albumArtists.where(suggests).where(unheard).toList()..shuffle(random))
        : <CatalogGroup>[],
    'recent_artists': wanted('recent_artists')
        ? recentGroups(artists)
        : <CatalogGroup>[],
    'recent_album_artists': wanted('recent_artists')
        ? recentGroups(albumArtists)
        : <CatalogGroup>[],
    'recent_albums': wanted('recent_albums')
        ? recentGroups(albums)
        : <CatalogGroup>[],
    'most_played_artists': index.sortGroups(
      artists.where((g) => g.tracks.any((t) => index.plays(t) > 0)).toList(),
      'plays',
      true,
    ),
  };
  // What the app chooses by itself leaves out what the person asked to.
  bool wantedInMixes(Track t) => !index.outOfMixes.contains(t.id);
  List<Track> usable(List<Track> tracks) => index.outOfMixes.isEmpty
      ? tracks
      : tracks.where(wantedInMixes).toList();
  final chosen = usable(values);
  List<Track> mix(List<Track> tracks) =>
      index.mix(usable(tracks), work.limit, random);
  final suggestions = needsMixes && chosen.isNotEmpty && artists.isNotEmpty
      ? suggestedMixArtists(index, chosen)
      : const <String>[];
  final suggested = suggestions.firstOrNull;
  final mixes = !needsMixes
      ? <String, List<Track>>{}
      : <String, List<Track>>{
          if (work.lastfm) overallTopMix: [],
          if (work.lastfm) monthTopMix: [],
          'Mix de favoritos': mix(values.where(index.isFavorite).toList()),
          'Descobertas da biblioteca': mix(
            values.where((t) => index.plays(t) == 0).toList(),
          ),
          'Redescobertas': mix(history.reversed.take(work.limit * 2).toList()),
          'Mix offline': mix(
            values.where((t) => index.offline.contains(t.id)).toList(),
          ),
          'Mix pessoal': mix(values),
          for (final g in groups['genres']!.take(4))
            'Mix · ${g.name}': mix(g.tracks),
          if (groups['decades']!.isNotEmpty) 'Mixes por década': mix(values),
          if (suggested != null)
            'Artist mix · $suggested': artistSelection(
              chosen,
              suggested,
              count: 40,
            ),
          if (suggested != null) 'Artist radio · $suggested': [],
          ...homeRadios(
            index,
            chosen,
            usable(history),
            work.limit,
            random,
            suggested: suggestions,
          ),
        };
  return (
    lists: {
      'values': values,
      'recent': recent,
      'history': history,
      'popular': popular,
    },
    mixes: mixes,
    explore: explore,
    albums: collections['favorite_albums']!,
    collections: collections,
  );
}


/// Prefixes of the radios built from the library on Home.
const homeRadioPrefixes = {
  'genre_radio': 'Rádio de gênero',
  'decade_radio': 'Rádio da década',
  'track_radio': 'Rádio da faixa',
  'album_radio': 'Rádio do álbum',
  'favorites_radio': 'Rádio dos favoritos',
  'discovery_radio': 'Rádio de descoberta',
};

/// Radios that need no online service: they grow from a seed (a genre, a
/// decade, the last track or album, the favorites) into artists that share
/// its genres, keeping the seed near the start.
Map<String, List<Track>> homeRadios(
  CatalogIndex index,
  List<Track> values,
  List<Track> history,
  int limit,
  Random random, {
  /// The artists of the person, when they are known already.
  List<String>? suggested,
}) {
  if (values.isEmpty) return {};
  final count = limit.clamp(10, 100);
  // Each radio goes through the whole library: the genres are read once.
  final lowered = Map<Track, List<String>>.identity();
  List<String> genresIn(Track t) => lowered[t] ??= [
    for (final g in t.genreNames) g.toLowerCase(),
  ];
  Set<String> genresOf(Iterable<Track> tracks) => {
    for (final t in tracks) ...genresIn(t),
  };
  int? decade(Track t) => t.year == null || t.year! < 1900
      ? null
      : t.year! ~/ 10 * 10;
  // Artists sharing a genre with the seed, weighted by how much they share.
  List<Track> around(
    Iterable<Track> seed, {
    bool Function(Track)? keep,
    int? era,
  }) {
    final genres = genresOf(seed);
    final seedIds = {for (final t in seed) t.id};
    final pool = [
      for (final t in values)
        if (!seedIds.contains(t.id) &&
            (keep == null || keep(t)) &&
            (era == null || decade(t) == null || (decade(t)! - era).abs() <= 10) &&
            genresIn(t).any(genres.contains))
          t,
    ];
    return index.mix(pool, count, random);
  }

  List<Track> blend(List<Track> seed, List<Track> rest) {
    final result = <Track>[];
    final ids = <String>{};
    var a = 0, b = 0;
    // Two from the seed, then three around it.
    while (result.length < count && (a < seed.length || b < rest.length)) {
      for (var i = 0; i < 2 && a < seed.length; i++, a++) {
        if (ids.add(seed[a].id)) result.add(seed[a]);
      }
      for (var i = 0; i < 3 && b < rest.length; i++, b++) {
        if (ids.add(rest[b].id)) result.add(rest[b]);
      }
    }
    return result.take(count).toList();
  }

  final radios = <String, List<Track>>{};
  final listened = history.isNotEmpty ? history : <Track>[];
  // Genre: the most present genre among what you listen to.
  final genreCounts = <String, int>{};
  for (final t in (listened.isNotEmpty ? listened : values).take(500)) {
    for (final g in t.genreNames) {
      genreCounts[g] = (genreCounts[g] ?? 0) + 1;
    }
  }
  if (genreCounts.isNotEmpty) {
    final genre = (genreCounts.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value)))
        .first
        .key;
    final seed = index.mix(
      [
        for (final t in values)
          if (t.genreNames.any((g) => g.toLowerCase() == genre.toLowerCase()))
            t,
      ],
      count,
      random,
    );
    radios['${homeRadioPrefixes['genre_radio']} · $genre'] = blend(
      seed,
      around(seed.take(20)),
    );
  }
  // Decade: a decade of the library, changed on every refresh.
  final decades = {
    for (final t in values)
      if (decade(t) != null) decade(t)!,
  }.toList();
  if (decades.isNotEmpty) {
    final era = decades[random.nextInt(decades.length)];
    final seed = [
      for (final t in values)
        if (decade(t) == era) t,
    ];
    radios['${homeRadioPrefixes['decade_radio']} · ${era}s'] = index.mix(
      seed,
      count,
      random,
    );
  }
  if (listened.isNotEmpty) {
    // Track: the last one you played, its artist and what sounds like it.
    final last = listened.first;
    final artist = [
      for (final t in values)
        if (t.id != last.id &&
            t.creditedArtists.any(last.mainArtists.contains))
          t,
    ]..shuffle(random);
    radios['${homeRadioPrefixes['track_radio']} · ${last.title}'] = [
      last,
      ...blend(artist.take(count ~/ 4).toList(), around([last], era: decade(last))),
    ].take(count).toList();
    // Album: the last album, in order, then albums close to it.
    if (last.album.isNotEmpty) {
      final album = [
        for (final t in values)
          if (t.album == last.album &&
              t.albumArtistNames.join(';') == last.albumArtistNames.join(';'))
            t,
      ]..sort((a, b) => (a.trackNumber ?? 0).compareTo(b.trackNumber ?? 0));
      if (album.length > 1) {
        radios['${homeRadioPrefixes['album_radio']} · ${last.album}'] = [
          ...album,
          ...around(
            album,
            keep: (t) => t.album != last.album,
            era: decade(last),
          ),
        ].take(count + album.length).toList();
      }
    }
  }
  final favorites = [
    for (final t in values)
      if (index.isFavorite(t)) t,
  ];
  if (favorites.isNotEmpty) {
    favorites.shuffle(random);
    radios[homeRadioPrefixes['favorites_radio']!] = blend(
      favorites,
      around(favorites.take(40), keep: (t) => index.plays(t) < 3),
    );
  }
  final top = (suggested ?? suggestedMixArtists(index, values))
      .take(5)
      .toSet();
  final known = [
    for (final t in values)
      if (t.creditedArtists.any(top.contains)) t,
  ];
  final discovery = around(
    known.take(200),
    keep: (t) => index.plays(t) == 0 && !t.creditedArtists.any(top.contains),
  );
  if (discovery.isNotEmpty) {
    radios[homeRadioPrefixes['discovery_radio']!] = discovery;
  }
  return radios;
}

import 'dart:typed_data';

import '../domain/track.dart';
import '../persistence/ready_lists.dart';
import 'catalog.dart';

typedef FavoriteCatalog = ({
  List<Track> tracks,
  List<CatalogGroup> artists,
  List<CatalogGroup> albums,
});
FavoriteCatalog prepareFavoriteCatalog(
  ({CatalogIndex index, List<Track> tracks}) work,
) {
  final index = work.index;
  final collections = index.collectionFavorites;
  final names = collections
      .where((k) => k.startsWith('artist:'))
      .map((k) => artistNameKey(k.substring(7)))
      .toSet();
  // Include both artist roles without creating duplicate artist cards.
  final artists = <String, CatalogGroup>{};
  for (final role in ['artists', 'albumArtists']) {
    for (final g in index.groups(role, work.tracks)) {
      final key = artistNameKey(g.name);
      if (!names.contains(key)) continue;
      final existing = artists[key];
      if (existing == null) {
        artists[key] = g;
      } else {
        final ids = existing.tracks.map((t) => t.id).toSet();
        existing.tracks.addAll(g.tracks.where((t) => ids.add(t.id)));
      }
    }
  }
  return (
    tracks: work.tracks.where((t) => index.favorites.contains(t.id)).toList(),
    artists: artists.values.toList()
      ..sort((a, b) => searchKey(a.name).compareTo(searchKey(b.name))),
    albums: index
        .groups('albums', work.tracks)
        .where((g) => g.tracks.any(index.isAlbumFavorite))
        .toList(),
  );
}

/// How the page of favorites is asked for.
typedef FavoriteJob = ({
  CatalogFilters filters,
  String text,
  String sort,
  bool descending,
});

/// The page in places of the library, to come back from another isolate.
typedef FavoritePlaces = ({
  Uint32List tracks,
  List<(String, String, Uint32List)> artists,
  List<(String, String, Uint32List)> albums,
});

/// Favorites come from the marks: only the favorite songs and the ones of
/// favorite albums and artists are filtered, sorted and grouped. Finding them
/// goes through every song of the library.
FavoriteCatalog favoriteCatalog(CatalogIndex full, FavoriteJob job) {
  final names = {
    for (final key in full.collectionFavorites)
      if (key.startsWith('artist:')) artistNameKey(key.substring(7)),
  };
  final albums = full.collectionFavorites.any((k) => k.startsWith('album:'));
  // The same names come many times.
  final loved = <String, bool>{};
  bool artist(String name) =>
      loved.putIfAbsent(name, () => names.contains(artistNameKey(name)));
  // And the same artists are written in every song of an album.
  final credits = <String, bool>{};
  bool credited(Track t) => credits.putIfAbsent(
    creditsText(t),
    () => t.artistNames.any(artist) || t.albumArtistNames.any(artist),
  );
  final tracks = [
    for (final t in full.tracks)
      if (full.favorites.contains(t.id) ||
          names.isNotEmpty && credited(t) ||
          albums && full.isAlbumFavorite(t))
        t,
  ];
  final small = CatalogIndex(
    tracks: tracks,
    favorites: full.favorites,
    offline: full.offline,
    stats: full.stats,
    sources: full.sources,
    collectionFavorites: full.collectionFavorites,
    mergeArtists: full.mergeArtists,
    mergeAlbums: full.mergeAlbums,
  );
  return prepareFavoriteCatalog((
    index: small,
    tracks: small.query(
      job.filters,
      text: job.text,
      sort: job.sort,
      descending: job.descending,
    ),
  ));
}

FavoritePlaces favoritePlaces(CatalogIndex index, FavoriteJob job) {
  final found = favoriteCatalog(index, job);
  List<(String, String, Uint32List)> places(List<CatalogGroup> groups) => [
    for (final g in groups) (g.id, g.name, index.placesOf(g.tracks)),
  ];
  return (
    tracks: index.placesOf(found.tracks),
    artists: places(found.artists),
    albums: places(found.albums),
  );
}

FavoriteCatalog favoritesAt(CatalogIndex index, FavoritePlaces places) {
  List<CatalogGroup> groups(List<(String, String, Uint32List)> found) =>
      index.resolve((tracks: Uint32List(0), groups: found)).groups;
  return (
    tracks: index
        .resolve((tracks: places.tracks, groups: const []))
        .tracks,
    artists: groups(places.artists),
    albums: groups(places.albums),
  );
}

/// What the page is made of besides the songs of the library; null when it
/// also depends on what was heard or is on this computer.
List<String>? favoriteMarks(CatalogIndex index, FavoriteJob job) =>
    job.text.isNotEmpty ||
        job.filters.offline ||
        {'plays', 'last'}.contains(job.sort)
    ? null
    : [
        job.filters.visibility,
        job.sort,
        '${job.descending}|${index.mergeArtists}|${index.mergeAlbums}',
        ...index.favorites.toList()..sort(),
        '',
        ...index.collectionFavorites.toList()..sort(),
      ];

Map<String, Object?> favoritesKept(FavoritePlaces places) {
  List<List<String>> groups(List<(String, String, Uint32List)> found) => [
    for (final (id, name, songs) in found) [id, name, placesText(songs)],
  ];
  return {
    'tracks': placesText(places.tracks),
    'artists': groups(places.artists),
    'albums': groups(places.albums),
  };
}

FavoritePlaces favoritesFrom(Map<String, dynamic> kept) {
  List<(String, String, Uint32List)> groups(Object? found) => [
    for (final group in found! as List)
      (group[0] as String, group[1] as String, placesOfText(group[2])),
  ];
  return (
    tracks: placesOfText(kept['tracks']),
    artists: groups(kept['artists']),
    albums: groups(kept['albums']),
  );
}

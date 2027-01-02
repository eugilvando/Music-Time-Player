import '../domain/track.dart';
import '../persistence/ready_lists.dart';
import 'catalog.dart';
import 'library_desk.dart';

/// How much there is in the library.
typedef LibrarySums = ({
  int artists,

  /// By the artist of the album as written, and by each of its artists.
  int albums,
  int albumsByArtists,
  int genres,
  int years,
  Duration time,
});

LibrarySums sumLibrary(List<Track> tracks) {
  final artists = <String>{}, albums = <String>{}, byArtists = <String>{};
  final genres = <String>{}, years = <int>{};
  var time = Duration.zero;
  for (final track in tracks) {
    artists.addAll(track.mainArtists);
    genres.addAll(track.genreNames);
    if (track.year case final year?) years.add(year);
    time += track.duration;
    if (track.album.isEmpty) continue;
    albums.add('${track.albumArtist}|${track.album}');
    byArtists.add('${track.albumArtistNames.join(';')}|${track.album}');
  }
  return (
    artists: artists.length,
    albums: albums.length,
    albumsByArtists: byArtists.length,
    genres: genres.length,
    years: years.length,
    time: time,
  );
}

LibrarySums _sum(CatalogIndex index, Object? _) => sumLibrary(index.tracks);

/// The sums of a list of songs, worked out once. The library only changes
/// when it is synchronized, and then it is another list.
class LibraryTotals {
  LibraryTotals._();
  static final _of = Expando<(int, LibrarySums)>();

  static LibrarySums? _kept(List<Track> tracks) {
    final kept = _of[tracks];
    return kept != null && kept.$1 == tracks.length ? kept.$2 : null;
  }

  static LibrarySums of(List<Track> tracks) {
    final kept = _kept(tracks);
    if (kept != null) return kept;
    final sums = sumLibrary(tracks);
    _of[tracks] = (tracks.length, sums);
    return sums;
  }

  /// Before the page opens, and away from the interface.
  static Future<void> prepare(List<Track> tracks, [ReadyLists? lists]) async {
    if (tracks.isEmpty || _kept(tracks) != null) return;
    final length = tracks.length;
    Future<LibrarySums> make() =>
        LibraryDesk.shared.askTracks(tracks, _sum, null, ahead: true);
    final sums = lists == null
        ? await make()
        : await lists.once(
            'totals',
            tracks,
            const [],
            from: (kept) => (
              artists: kept['artists'] as int,
              albums: kept['albums'] as int,
              albumsByArtists: kept['albumsByArtists'] as int,
              genres: kept['genres'] as int,
              years: kept['years'] as int,
              time: Duration(milliseconds: kept['time'] as int),
            ),
            to: (sums) => {
              'artists': sums.artists,
              'albums': sums.albums,
              'albumsByArtists': sums.albumsByArtists,
              'genres': sums.genres,
              'years': sums.years,
              'time': sums.time.inMilliseconds,
            },
            make: make,
          );
    if (tracks.length == length) _of[tracks] = (length, sums);
  }
}

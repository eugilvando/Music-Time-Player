import '../domain/track.dart';
import 'artist_selection.dart';
import 'catalog.dart';
import 'library_desk.dart';
import 'playlist_maker.dart';

/// What orders the songs of a radio: the titles of each artist
/// ([artistNameKey]), the most played in the world first, the plays of this
/// app and the favorites.
typedef RadioKnown = ({
  Map<String, List<String>> rankings,
  Map<String, Map<String, Object?>> stats,
  Set<String> favorites,
});

/// Finds [RadioKnown] for some artists; the second value asks only for what
/// is already on this computer.
typedef RadioLoader = Future<RadioKnown> Function(List<String>, bool);

typedef RankedRadioWork = ({
  ArtistPreviewWork work,
  List<Track> seeds,
  RadioKnown known,
  int seed,
});

/// How many similar artists a radio has.
const radioArtists = 12;

/// A radio with the most popular songs of the artist and of the similar ones
/// that are in the library, in turn. Songs without a ranking follow the plays
/// and the favorites. With [RankedRadioWork.seeds], the first one opens it.
ArtistPreviewWork _with(List<Track> tracks, ArtistPreviewWork work) => (
  tracks: tracks,
  artist: work.artist,
  count: work.count,
  radio: work.radio,
  local: work.local,
  similar: work.similar,
);

/// The songs for an artist, a radio or an item, with the library sent to the
/// worker in parts, or already there.
Future<ArtistPreview> previewAway(
  ArtistPreviewWork work,
  List<Track> seeds, {
  RadioKnown? known,
  int seed = 0,
}) => LibraryDesk.shared.askTracks(work.tracks, _preview, (
  work: _with(const [], work),
  seeds: seeds,
  known: known,
  seed: seed,
));

ArtistPreview _preview(
  CatalogIndex index,
  ({ArtistPreviewWork work, List<Track> seeds, RadioKnown? known, int seed})
  input,
) {
  final work = _with(index.tracks, input.work);
  if (input.known case final known?) {
    return prepareRankedRadio((
      work: work,
      seeds: input.seeds,
      known: known,
      seed: input.seed,
    ));
  }
  return input.seeds.isEmpty
      ? prepareArtistPreview(work)
      : prepareItemPreview((work: work, seeds: input.seeds));
}

ArtistPreview prepareRankedRadio(RankedRadioWork input) {
  final work = input.work;
  final plain = input.seeds.isEmpty
      ? prepareArtistPreview(work)
      : prepareItemPreview((work: work, seeds: input.seeds));
  // Without a similar artist it is a mix of the same one.
  if (!work.radio || plain.fallbackMix || plain.tracks.isEmpty) return plain;
  final main = artistNameKey(work.artist);
  final here = {
    for (final track in work.tracks)
      for (final name in [...track.artistNames, ...track.albumArtistNames])
        artistNameKey(name),
  };
  final names = plain.local
      ? localSimilarArtists(work.tracks, work.artist)
      : work.similar;
  final used = <String>{main}, similar = <String>[];
  for (final name in names) {
    final key = artistNameKey(name);
    if (here.contains(key) && used.add(key)) similar.add(name);
    if (similar.length == radioArtists) break;
  }
  final made = makePlaylist(
    CatalogIndex(
      tracks: work.tracks,
      favorites: input.known.favorites,
      offline: const {},
      stats: input.known.stats,
      sources: const {},
    ),
    (
      recipe: PlaylistRecipe(
        from: MadeFrom.artist,
        values: [work.artist],
        radio: true,
        count: work.count,
      ),
      similar: similar,
      rankings: input.known.rankings,
      without: const {},
      kept: const [],
      seed: input.seed,
    ),
  );
  final result = <Track>[], ids = <String>{}, songs = <String>{};
  void add(Track track) {
    if (result.length < work.count &&
        !ids.contains(track.id) &&
        songs.add(songKey(track))) {
      ids.add(track.id);
      result.add(track);
    }
  }

  if (input.seeds.isNotEmpty) add(plain.tracks.first);
  made.tracks.forEach(add);
  // A long radio goes on with other songs of the same artists.
  plain.tracks.forEach(add);
  return (
    tracks: result,
    similar: plain.similar,
    matched: plain.matched,
    local: plain.local,
    fallbackMix: false,
  );
}

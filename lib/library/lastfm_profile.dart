import '../domain/track.dart';
import '../infrastructure/lastfm.dart';
import 'catalog.dart';
import 'library_desk.dart';
import 'm3u8.dart';
import 'scrobble_match.dart';

PlaylistImportReport matchLastFmProfile(
  (List<LastFmTrack>, List<Track>) input,
) => matchPlayed(input.$1, LibraryMatcher(input.$2));

/// The same with the library sent to the worker in parts, or already there.
Future<PlaylistImportReport> matchProfileAway(
  List<LastFmTrack> played,
  List<Track> tracks,
) => LibraryDesk.shared.askTracks(tracks, _matchAway, played);

PlaylistImportReport _matchAway(CatalogIndex index, List<LastFmTrack> played) =>
    matchLastFmProfile((played, index.tracks));

PlaylistImportReport matchPlayed(
  List<LastFmTrack> played,
  LibraryMatcher matcher,
) {
  return PlaylistImportReport([
    for (var i = 0; i < played.length; i++)
      (() {
        final remote = played[i];
        final matches = matcher.find(remote);
        return PlaylistImportEntry(
          i + 1,
          '${remote.artist} — ${remote.title}${remote.playedAt == null ? '' : ' • ${remote.playedAt!.toLocal()}'}',
          matches.map((t) => t.id).toSet().toList(),
          const [],
          title: remote.title,
          artist: remote.artist,
        );
      })(),
  ]);
}

import '../domain/track.dart';
import '../infrastructure/lastfm.dart';
import 'm3u8.dart';
import 'scrobble_match.dart';

PlaylistImportReport matchLastFmProfile(
  (List<LastFmTrack>, List<Track>) input,
) {
  final matcher = LibraryMatcher(input.$2);
  return PlaylistImportReport([
    for (var i = 0; i < input.$1.length; i++)
      (() {
        final remote = input.$1[i];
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

import '../domain/track.dart';

bool _same(List<String> a, List<String> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Whether two readings of a song say the same.
bool sameTrack(Track a, Track b) =>
    identical(a, b) ||
    a.id == b.id &&
        a.title == b.title &&
        a.artist == b.artist &&
        a.album == b.album &&
        a.duration == b.duration &&
        a.albumArtist == b.albumArtist &&
        a.genre == b.genre &&
        a.sourcePath == b.sourcePath &&
        a.revision == b.revision &&
        a.fileName == b.fileName &&
        a.available == b.available &&
        a.libraryHidden == b.libraryHidden &&
        a.year == b.year &&
        a.trackNumber == b.trackNumber &&
        a.discNumber == b.discNumber &&
        identical(a.cover, b.cover) &&
        a.localPath == b.localPath &&
        a.driveId == b.driveId &&
        a.itemId == b.itemId &&
        _same(a.artists, b.artists) &&
        _same(a.albumArtists, b.albumArtists) &&
        _same(a.genres, b.genres) &&
        a.albumId == b.albumId &&
        a.edition == b.edition &&
        a.sourceProvider == b.sourceProvider &&
        a.sourceAccount == b.sourceAccount &&
        a.format == b.format &&
        a.addedAt == b.addedAt &&
        a.coverAvailable == b.coverAvailable &&
        a.cloudTagsVersion == b.cloudTagsVersion &&
        a.cloudCoverEmbedded == b.cloudCoverEmbedded;

/// [next] with the songs of [before] that did not change, so that what was
/// worked out for them is kept. [before] itself when nothing changed.
List<Track> keepUnchanged(List<Track> before, List<Track> next) {
  final old = {for (final track in before) track.id: track};
  var changed = before.length != next.length;
  final result = <Track>[];
  for (var i = 0; i < next.length; i++) {
    final kept = old[next[i].id];
    final track = kept != null && sameTrack(kept, next[i]) ? kept : next[i];
    result.add(track);
    changed = changed || !identical(before[i], track);
  }
  return changed ? result : before;
}

/// [before] with the songs of [fresh] in their places. Null when one of [ids]
/// entered or left the library: then it has to be read again.
List<Track>? replaceTracks(
  List<Track> before,
  Set<String> ids,
  List<Track> fresh,
) {
  final by = {for (final track in fresh) track.id: track};
  final result = List.of(before);
  var found = 0;
  for (var i = 0; i < result.length; i++) {
    final id = result[i].id;
    if (!ids.contains(id)) continue;
    final track = by[id];
    if (track == null) return null;
    found++;
    if (!sameTrack(result[i], track)) result[i] = track;
  }
  return found == by.length ? result : null;
}

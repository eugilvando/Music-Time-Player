import '../domain/track.dart';
import '../infrastructure/lastfm.dart';
import 'catalog.dart';
import 'local_metadata.dart';
import 'lastfm_profile.dart';
import 'listening_insights.dart';
import 'm3u8.dart';

typedef ListeningSelectionWork = ({
  ListeningReport report,
  List<Track> catalog,
  String criterion,
  int limit,
  int perArtist,
});

class ListeningCatalogMatches {
  ListeningCatalogMatches(this.matches, this.byId, this.artists, this.albums);
  final PlaylistImportReport matches;
  final Map<String, Track> byId;
  final Map<String, List<String>> artists, albums;
}

ListeningCatalogMatches resolveListeningCatalog(
  (ListeningReport, List<Track>) input,
) {
  final artists = <String, List<String>>{}, albums = <String, List<String>>{};
  final byId = <String, Track>{};
  for (final track in input.$2) {
    byId[track.id] = track;
    for (final artist in {
      ...track.artistNames,
      ...track.albumArtistNames,
      track.artist,
      track.mainArtist,
    }) {
      artists.putIfAbsent(searchKey(artist), () => []).add(track.id);
      albums
          .putIfAbsent(listeningTrackKey(artist, track.album), () => [])
          .add(track.id);
    }
  }
  return ListeningCatalogMatches(
    matchLastFmProfile((
      input.$1.tracks
          .map((r) => LastFmTrack(r.title, r.artist, r.album, null))
          .toList(),
      input.$2,
    )),
    byId,
    artists,
    albums,
  );
}

/// Criteria that compare this period with the previous one; they need the
/// complete history of both.
const comparisonCriteria = {'rediscover', 'rising', 'new'};

bool canCompareListening(ListeningReport report) =>
    report.complete && report.invalid == 0 && report.previousScrobbles > 0;

PlaylistImportReport prepareListeningPlaylist(ListeningSelectionWork work) {
  if (work.limit < 1 || work.perArtist < 1) {
    throw ArgumentError('Invalid selection size');
  }
  if (comparisonCriteria.contains(work.criterion) &&
      (!work.report.complete || work.report.invalid != 0)) {
    throw StateError('Incomplete history');
  }
  if (work.criterion == 'albums') return _periodAlbums(work);
  if (work.criterion == 'deep_cuts') return _deepCuts(work);
  var ranks = List<ListeningRank>.of(work.report.tracks);
  if (work.criterion == 'rising') {
    // Played more than in the previous period, biggest growth first.
    int growth(ListeningRank r) =>
        r.count - (work.report.previousTracks[r.key] ?? 0);
    ranks = ranks.where((r) => growth(r) > 0).toList()
      ..sort((a, b) {
        final g = growth(b).compareTo(growth(a));
        return g != 0 ? g : b.count.compareTo(a.count);
      });
  } else if (work.criterion == 'new') {
    // First heard in this period: not played in the previous one.
    ranks = ranks
        .where((r) => !work.report.previousTracks.containsKey(r.key))
        .toList();
  } else if (work.criterion == 'rediscover') {
    final current = ranks.map((r) => r.key).toSet();
    ranks = [
      for (final row in work.report.previousTracks.entries)
        if (!current.contains(row.key))
          ListeningRank(
            row.key.split('\u0000').last,
            row.key.split('\u0000').first,
            '',
            row.value,
          ),
    ]..sort((a, b) => b.count.compareTo(a.count));
  } else if (work.criterion == 'balanced') {
    final byArtist = <String, List<ListeningRank>>{};
    for (final rank in ranks) {
      byArtist.putIfAbsent(searchKey(rank.artist), () => []).add(rank);
    }
    ranks = [];
    for (var round = 0; round < work.perArtist; round++) {
      for (final rows in byArtist.values) {
        if (round < rows.length) ranks.add(rows[round]);
      }
      if (ranks.length >= work.limit) break;
    }
  }
  final counts = <String, int>{};
  final selected = <LastFmTrack>[];
  for (final rank in ranks) {
    final artist = searchKey(rank.artist);
    if ((counts[artist] ?? 0) >= work.perArtist) continue;
    counts.update(artist, (v) => v + 1, ifAbsent: () => 1);
    selected.add(LastFmTrack(rank.title, rank.artist, rank.album, null));
    if (selected.length >= work.limit) break;
  }
  return matchLastFmProfile((selected, work.catalog));
}

Set<String> _artistKeys(Track track) => {
  for (final name in {track.artist, ...track.artistNames, ...track.albumArtistNames})
    searchKey(name),
};

LastFmTrack _asListening(Track t) =>
    LastFmTrack(t.title, t.artist, t.album, null);

/// Whole albums most played in the period, in track order.
PlaylistImportReport _periodAlbums(ListeningSelectionWork work) {
  final byAlbum = <String, List<Track>>{};
  for (final track in work.catalog) {
    final album = searchKey(track.album.trim());
    if (album.isNotEmpty) byAlbum.putIfAbsent(album, () => []).add(track);
  }
  final selected = <LastFmTrack>[];
  final seen = <String>{};
  for (final rank in work.report.albums) {
    final artist = searchKey(rank.artist);
    final tracks =
        (byAlbum[searchKey(rank.title.trim())] ?? const <Track>[])
            .where((t) => _artistKeys(t).contains(artist))
            .toList()
          ..sort(compareAlbumTracks);
    for (final track in tracks) {
      if (!seen.add(track.id)) continue;
      selected.add(_asListening(track));
      if (selected.length >= work.limit) {
        return matchLastFmProfile((selected, work.catalog));
      }
    }
  }
  return matchLastFmProfile((selected, work.catalog));
}

/// Library songs of the period's top artists that were not played in it,
/// alternating artists and albums so it does not stay on one record.
PlaylistImportReport _deepCuts(ListeningSelectionWork work) {
  final played = {for (final r in work.report.tracks) r.key};
  final top = [
    for (final rank in work.report.artists.take(25)) searchKey(rank.title),
  ];
  final wanted = top.toSet();
  final byArtist = <String, Map<String, List<Track>>>{};
  for (final track in work.catalog) {
    if (played.contains(listeningTrackKey(track.artist, track.title))) {
      continue;
    }
    for (final artist in _artistKeys(track).where(wanted.contains)) {
      byArtist
          .putIfAbsent(artist, () => {})
          .putIfAbsent(searchKey(track.album), () => [])
          .add(track);
    }
  }
  final perArtist = <List<Track>>[];
  for (final artist in top) {
    final albums = byArtist[artist]?.values.toList();
    if (albums == null) continue;
    for (final tracks in albums) {
      tracks.sort(compareAlbumTracks);
    }
    final picks = <Track>[];
    for (var round = 0; picks.length < work.perArtist; round++) {
      var added = false;
      for (final tracks in albums) {
        if (round < tracks.length && picks.length < work.perArtist) {
          picks.add(tracks[round]);
          added = true;
        }
      }
      if (!added) break;
    }
    perArtist.add(picks);
  }
  final selected = <LastFmTrack>[];
  final seen = <String>{};
  for (var round = 0; selected.length < work.limit; round++) {
    var added = false;
    for (final picks in perArtist) {
      if (round >= picks.length) continue;
      added = true;
      if (seen.add(picks[round].id)) selected.add(_asListening(picks[round]));
      if (selected.length >= work.limit) break;
    }
    if (!added) break;
  }
  return matchLastFmProfile((selected, work.catalog));
}

import 'dart:math' as math;

import '../domain/track.dart';
import '../persistence/scrobble_archive.dart';
import 'catalog.dart';
import 'listening_insights.dart';
import 'scrobble_match.dart';

/// A play of the year. With [id] the song is known; otherwise it is looked for
/// in the library by its names.
typedef YearPlay = ({
  String title,
  String artist,
  String album,
  DateTime at,
  Duration listened,
  String id,
});

typedef YearWork = ({
  int year,
  DateTime now,

  /// The plays of the year and of the one before.
  List<YearPlay> plays,

  /// Names of the artists heard before the year, besides the ones in [plays].
  Set<String> known,

  /// Whether [known] and [plays] have everything heard before the year.
  bool sinceEver,
  List<Track> library,
});

/// One line of a ranking of the year.
class YearRank {
  const YearRank({
    required this.title,
    required this.artist,
    required this.plays,
    required this.listened,
    this.id = '',
  });
  final String title, artist;
  final int plays;
  final Duration listened;

  /// A song of the library that stands for it, for the picture and to play.
  final String id;
}

/// Without anything heard before the year, nothing can be called new.
enum NewTo { nothing, yearBefore, ever }

/// A year or a month, for the pictures and cards that serve both.
abstract interface class HeardPeriod {
  int get year;

  /// From 1; null for a whole year.
  int? get month;
  int get plays;
  Duration get listened;

  /// Time heard in each month of the year or in each day of the month. The
  /// days that did not come yet are not there.
  List<Duration> get parts;
  List<YearRank> get tracks;
  List<YearRank> get artists;
  List<YearRank> get albums;
}

/// What was heard in a month.
class MonthReview implements HeardPeriod {
  const MonthReview({
    required this.year,
    required this.month,
    required this.plays,
    required this.listened,
    required this.parts,
    required this.tracks,
    required this.artists,
    required this.albums,
  });
  @override
  final int year, month, plays;
  @override
  final Duration listened;
  @override
  final List<Duration> parts;

  /// The first ones of each ranking.
  @override
  final List<YearRank> tracks, artists, albums;

  /// How many days the month has.
  int get days => DateTime(year, month + 1, 0).day;

  /// A month with less than this says little.
  bool get enough => listened.inHours >= 5;
}

typedef MonthWork = ({int year, int month, DateTime now, List<YearPlay> plays});

/// The month of [work], over the songs of a library.
MonthReview? reviewMonth(CatalogIndex index, MonthWork work) {
  final start = DateTime(work.year, work.month);
  final end = DateTime(work.year, work.month + 1);
  final today = work.now.toLocal();
  final matcher = matcherOf(index);
  final found = <String, Track?>{};
  final parts = List.filled(
    today.isBefore(end) ? today.day : DateTime(end.year, end.month, 0).day,
    Duration.zero,
  );
  final tracks = <String, _Sum>{}, artists = <String, _Sum>{};
  final albums = <String, _Sum>{};
  var plays = 0, listened = Duration.zero;
  for (final play in work.plays) {
    final at = play.at.toLocal();
    if (at.isBefore(start) || !at.isBefore(end) || at.day > parts.length) {
      continue;
    }
    final track = play.id.isNotEmpty
        ? index.byId[play.id]
        : found.putIfAbsent(
            '${play.artist}\u0000${play.title}\u0000${play.album}',
            () => matcher
                .find(
                  Scrobble(
                    play.title,
                    play.artist,
                    play.album,
                    play.at,
                    duration: play.listened,
                  ),
                )
                .firstOrNull,
          );
    final time = play.listened > Duration.zero
        ? play.listened
        : track != null && track.duration > Duration.zero
        ? track.duration
        : _usual;
    plays++;
    listened += time;
    parts[at.day - 1] += time;
    final artist = track?.mainArtist ?? play.artist.trim();
    final title = track?.title ?? play.title.trim();
    final id = track?.id ?? '';
    if (title.isEmpty || artist.isEmpty) continue;
    tracks
        .putIfAbsent(listeningTrackKey(artist, title), () => _Sum(title, artist))
        .add(time, id);
    artists
        .putIfAbsent(searchKey(artist), () => _Sum(artist, artist))
        .add(time, id);
    final album = (track?.album ?? play.album).trim();
    if (album.isEmpty) continue;
    albums
        .putIfAbsent(listeningTrackKey(artist, album), () => _Sum(album, artist))
        .add(time, id);
  }
  if (plays == 0) return null;
  return MonthReview(
    year: work.year,
    month: work.month,
    plays: plays,
    listened: listened,
    parts: parts,
    tracks: _sorted(tracks).take(300).toList(),
    artists: _sorted(artists).take(5).toList(),
    albums: _sorted(albums).take(5).toList(),
  );
}

/// What was heard in a year.
class YearReview implements HeardPeriod {
  const YearReview({
    required this.year,
    required this.from,
    required this.until,
    required this.plays,
    required this.listened,
    required this.estimated,
    required this.previous,
    required this.months,
    required this.tracks,
    required this.artists,
    required this.albums,
    required this.discoveries,
    required this.monthTracks,
    this.newTo = NewTo.nothing,
    this.bestDay,
    this.bestDayListened = Duration.zero,
    this.streak = 0,
    this.streakFrom,
    this.streakUntil,
    this.genre = '',
    this.genreShare = 0,
    this.differentTracks = 0,
    this.differentArtists = 0,
  });
  @override
  final int year;
  @override
  int? get month => null;
  @override
  List<Duration> get parts => months;

  /// The first and the last day with something played.
  final DateTime from, until;
  @override
  final int plays;
  @override
  final Duration listened;
  final Duration previous;

  /// The service does not say how long each play was.
  final bool estimated;

  /// Twelve, from January.
  final List<Duration> months;
  @override
  final List<YearRank> tracks, artists, albums;

  /// Artists heard for the first time, with the song heard the most of each.
  final List<YearRank> discoveries;

  /// The song of each month; null in the ones without plays.
  final List<YearRank?> monthTracks;

  /// What [discoveries] are new to.
  final NewTo newTo;
  final DateTime? bestDay, streakFrom, streakUntil;
  final Duration bestDayListened;
  final int streak;
  final String genre;
  final double genreShare;
  final int differentTracks, differentArtists;

  int get hours => listened.inHours;

  /// Against the same days of the year before; null when it had too little.
  double? get growth => previous.inHours < 5
      ? null
      : (listened - previous).inSeconds / previous.inSeconds;

  /// A year with less than this says little.
  bool get enough => listened.inHours >= 10;
}

class _Sum {
  _Sum(this.title, this.artist);
  final String title, artist;
  int plays = 0;
  Duration listened = Duration.zero;

  /// Songs behind the line and how many times each one played.
  final ids = <String, int>{};
  void add(Duration time, String id) {
    plays++;
    listened += time;
    if (id.isNotEmpty) ids.update(id, (n) => n + 1, ifAbsent: () => 1);
  }

  String get id {
    var best = '', most = 0;
    for (final entry in ids.entries) {
      if (entry.value > most) (best, most) = (entry.key, entry.value);
    }
    return best;
  }

  YearRank get rank => YearRank(
    title: title,
    artist: artist,
    plays: plays,
    listened: listened,
    id: id,
  );
}

List<YearRank> _sorted(Map<String, _Sum> values) => [
  for (final sum
      in values.values.toList()
        ..sort((a, b) {
          final plays = b.plays.compareTo(a.plays);
          if (plays != 0) return plays;
          final time = b.listened.compareTo(a.listened);
          return time != 0 ? time : a.title.compareTo(b.title);
        }))
    sum.rank,
];

/// Songs without a length count as a usual one.
const _usual = Duration(minutes: 3, seconds: 40);

YearReview? reviewYear(YearWork work) {
  final byId = {for (final track in work.library) track.id: track};
  final matcher = LibraryMatcher(work.library);
  final found = <String, Track?>{};
  Track? songOf(YearPlay play) {
    if (play.id.isNotEmpty) return byId[play.id];
    return found.putIfAbsent(
      '${play.artist}\u0000${play.title}\u0000${play.album}',
      () => matcher
          .find(
            Scrobble(
              play.title,
              play.artist,
              play.album,
              play.at,
              duration: play.listened,
            ),
          )
          .firstOrNull,
    );
  }

  final start = DateTime(work.year), end = DateTime(work.year + 1);
  final today = work.now.toLocal();
  // An unfinished year is compared with the same days of the one before.
  final until = today.isBefore(end) ? today : end;
  final previousUntil = DateTime(
    work.year - 1,
    until.month,
    until.day,
    until.hour,
    until.minute,
  );
  final previousEnd = until == end ? start : previousUntil;
  final tracks = <String, _Sum>{}, artists = <String, _Sum>{};
  final albums = <String, _Sum>{};
  final monthly = List.generate(12, (_) => <String, _Sum>{});
  final months = List.filled(12, Duration.zero);
  final days = <DateTime, Duration>{};
  final genres = <String, Duration>{}, genreNames = <String, String>{};
  final before = {for (final name in work.known) searchKey(name)};
  final firsts = <String, Map<String, _Sum>>{};
  var plays = 0, estimated = false;
  var listened = Duration.zero, previous = Duration.zero;
  var tagged = Duration.zero;
  DateTime? first, last;
  for (final play in work.plays) {
    final at = play.at.toLocal();
    if (!at.isBefore(end)) continue;
    final track = songOf(play);
    var time = play.listened;
    if (time <= Duration.zero) {
      estimated = true;
      time = track != null && track.duration > Duration.zero
          ? track.duration
          : _usual;
    }
    final artist = track?.mainArtist ?? play.artist.trim();
    if (at.isBefore(start)) {
      before.add(searchKey(artist));
      if (at.year == work.year - 1 && at.isBefore(previousEnd)) {
        previous += time;
      }
      continue;
    }
    final title = track?.title ?? play.title.trim();
    final id = track?.id ?? '';
    if (title.isEmpty || artist.isEmpty) continue;
    plays++;
    listened += time;
    if (first == null || at.isBefore(first)) first = at;
    if (last == null || at.isAfter(last)) last = at;
    final day = DateTime(at.year, at.month, at.day);
    days.update(day, (sum) => sum + time, ifAbsent: () => time);
    months[at.month - 1] += time;
    final song = listeningTrackKey(artist, title);
    tracks.putIfAbsent(song, () => _Sum(title, artist)).add(time, id);
    monthly[at.month - 1]
        .putIfAbsent(song, () => _Sum(title, artist))
        .add(time, id);
    final who = searchKey(artist);
    artists.putIfAbsent(who, () => _Sum(artist, artist)).add(time, id);
    firsts
        .putIfAbsent(who, () => {})
        .putIfAbsent(song, () => _Sum(title, artist))
        .add(time, id);
    final album = (track?.album ?? play.album).trim();
    if (album.isNotEmpty) {
      albums
          .putIfAbsent(
            listeningTrackKey(artist, album),
            () => _Sum(album, artist),
          )
          .add(time, id);
    }
    final named = track?.genreNames ?? const <String>[];
    if (named.isNotEmpty) {
      tagged += time;
      for (final genre in named) {
        final key = genre.toLowerCase();
        genreNames.putIfAbsent(key, () => genre);
        genres.update(key, (sum) => sum + time, ifAbsent: () => time);
      }
    }
  }
  if (plays == 0) return null;
  final best = days.entries.reduce((a, b) => b.value > a.value ? b : a);
  final (count, from, to) = _streak(days.keys);
  final genre = genres.isEmpty
      ? null
      : genres.entries.reduce((a, b) => b.value > a.value ? b : a);
  final ranked = _sorted(artists);
  return YearReview(
    year: work.year,
    from: first!,
    until: last!,
    plays: plays,
    listened: listened,
    estimated: estimated,
    previous: previous,
    months: months,
    tracks: _sorted(tracks),
    artists: ranked,
    albums: _sorted(albums),
    newTo: before.isEmpty
        ? NewTo.nothing
        : work.sinceEver
        ? NewTo.ever
        : NewTo.yearBefore,
    discoveries: [
      if (before.isNotEmpty)
      for (final artist in ranked)
        if (!before.contains(searchKey(artist.title)))
          _sorted(firsts[searchKey(artist.title)]!).first,
    ],
    monthTracks: [for (final month in monthly) _sorted(month).firstOrNull],
    bestDay: best.key,
    bestDayListened: best.value,
    streak: count,
    streakFrom: from,
    streakUntil: to,
    genre: genre == null ? '' : genreNames[genre.key]!,
    genreShare: genre == null || tagged == Duration.zero
        ? 0
        : genre.value.inSeconds / math.max(1, tagged.inSeconds),
    differentTracks: tracks.length,
    differentArtists: artists.length,
  );
}

/// The most days in a row, and where they start and end.
(int, DateTime?, DateTime?) _streak(Iterable<DateTime> days) {
  final sorted = days.toList()..sort();
  var best = 0, run = 0;
  DateTime? start, bestStart, bestEnd, last;
  for (final day in sorted) {
    // Dates and not hours: some days have 23 or 25 of them.
    final follows =
        last != null &&
        day == DateTime(last.year, last.month, last.day + 1);
    if (follows) {
      run++;
    } else {
      run = 1;
      start = day;
    }
    last = day;
    if (run > best) {
      best = run;
      bestStart = start;
      bestEnd = day;
    }
  }
  return (best, bestStart, bestEnd);
}

/// The songs of a playlist of the year: the most heard, the best of each new
/// artist, or one for each month. Only what is in the library.
List<String> yearPlaylist(YearReview review, String kind, int size) {
  final rows = switch (kind) {
    'discoveries' => review.discoveries,
    'months' => review.monthTracks.nonNulls,
    _ => review.tracks,
  };
  final seen = <String>{};
  return [
    for (final row in rows)
      if (row.id.isNotEmpty && seen.add(row.id)) row.id,
  ].take(kind == 'months' ? 12 : size).toList();
}

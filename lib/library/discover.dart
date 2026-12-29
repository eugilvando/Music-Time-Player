import 'dart:convert';
import 'dart:math' as math;


import '../domain/track.dart';
import '../persistence/library_store.dart';
import '../persistence/scrobble_archive.dart';
import 'catalog.dart';
import 'library_desk.dart';
import 'mix_exclusions.dart';
import 'local_metadata.dart' show albumKey, compareAlbumTracks;
import 'scrobble_match.dart';

/// Plays of a track: in the app and in the listening service, whichever saw
/// more of them. What is played here is usually sent there too, so adding the
/// two would count it twice.
class TrackPlays {
  TrackPlays();
  int count = 0;
  DateTime? last;
  final byYear = <int, int>{};

  void merge(TrackPlays other) {
    count = math.max(count, other.count);
    if (other.last != null && (last == null || other.last!.isAfter(last!))) {
      last = other.last;
    }
    for (final entry in other.byYear.entries) {
      byYear[entry.key] = math.max(byYear[entry.key] ?? 0, entry.value);
    }
  }
}

/// Plays grouped by the database: one row for each name and year.
typedef PlayedName = ({Scrobble play, int year, int count, DateTime last});
typedef PlayedTrack = ({String id, int year, int count, DateTime last});

typedef DiscoverInput = ({
  List<Track> tracks,
  List<PlayedTrack> local,
  List<PlayedName> online,
  Set<String> favoriteArtists,
  int seed,
  DateTime now,

  /// Plays of this same week in the years before.
  List<PlayedTrack> weekLocal,
  List<PlayedName> weekOnline,
});

/// Part of the library: songs of a genre in a decade.
class DiscoverCell {
  const DiscoverCell(this.genre, this.decade, this.total, this.heard, this.unheard);
  final String genre;
  final int decade, total, heard;

  /// Some of the songs never played, ready to play.
  final List<String> unheard;
  double get share => total == 0 ? 0 : heard / total;

  Map<String, Object?> toJson() => {
    'g': genre,
    'd': decade,
    't': total,
    'h': heard,
    'u': unheard,
  };
  static DiscoverCell fromJson(Map<String, dynamic> json) => DiscoverCell(
    json['g'] as String,
    json['d'] as int,
    json['t'] as int,
    json['h'] as int,
    (json['u'] as List).cast<String>(),
  );
}

class DiscoverAlbum {
  const DiscoverAlbum(
    this.tracks, {
    this.heard = 0,
    this.plays = 0,
    this.year,
    this.yearPlays = 0,
    this.last,
    this.added,
    this.unheard = const [],
  });

  /// Songs never played, for an album almost finished.
  final List<String> unheard;

  /// Track IDs in album order.
  final List<String> tracks;
  final int heard, plays;

  /// Year it was played the most.
  final int? year;
  final int yearPlays;
  final DateTime? last, added;

  Map<String, Object?> toJson() => {
    't': tracks,
    'h': heard,
    'p': plays,
    'y': year,
    'c': yearPlays,
    'l': last?.toIso8601String(),
    'a': added?.toIso8601String(),
    if (unheard.isNotEmpty) 'u': unheard,
  };
  static DiscoverAlbum fromJson(Map<String, dynamic> json) => DiscoverAlbum(
    (json['t'] as List).cast<String>(),
    heard: json['h'] as int,
    plays: json['p'] as int,
    year: json['y'] as int?,
    yearPlays: json['c'] as int,
    last: DateTime.tryParse('${json['l']}'),
    added: DateTime.tryParse('${json['a']}'),
    unheard: ((json['u'] as List?) ?? const []).cast<String>(),
  );
}

class DiscoverArtist {
  const DiscoverArtist(this.name, this.total, this.heard, this.unheard, this.sample);
  final String name;
  final int total, heard;
  final List<String> unheard;

  /// A track that lends the cover and opens the artist.
  final String sample;

  Map<String, Object?> toJson() => {
    'n': name,
    't': total,
    'h': heard,
    'u': unheard,
    's': sample,
  };
  static DiscoverArtist fromJson(Map<String, dynamic> json) => DiscoverArtist(
    json['n'] as String,
    json['t'] as int,
    json['h'] as int,
    (json['u'] as List).cast<String>(),
    json['s'] as String,
  );
}

/// An artist with some albums known and others never opened.
class DiscoverDiscography {
  const DiscoverDiscography(this.artist, this.albums);
  final String artist;

  /// In release order.
  final List<DiscoverAlbum> albums;

  Map<String, Object?> toJson() => {
    'n': artist,
    'a': [for (final album in albums) album.toJson()],
  };
  static DiscoverDiscography fromJson(Map<String, dynamic> json) =>
      DiscoverDiscography(json['n'] as String, [
        for (final album in json['a'] as List)
          DiscoverAlbum.fromJson(album as Map<String, dynamic>),
      ]);
}

/// An artist of the library and the one played lately that it resembles.
typedef NearbyArtist = ({DiscoverArtist artist, String like});

class DiscoverResult {
  const DiscoverResult({
    required this.total,
    required this.heard,
    required this.albums,
    required this.genres,
    required this.decades,
    required this.cells,
    required this.unheardByDecade,
    required this.fresh,
    required this.recentArtists,
    this.artists = const {},
    this.nearby = const [],
    required this.forgotten,
    required this.discographies,
    this.almost = const [],
    this.sameWeek = const [],
  });
  final int total, heard;

  /// Albums never or barely played, drawn for the day.
  final List<DiscoverAlbum> albums;
  final List<String> genres;
  final List<int> decades;
  final List<DiscoverCell> cells;

  /// Songs of a decade never played. Its genre is empty.
  final List<DiscoverCell> unheardByDecade;

  /// About an hour of songs never played.
  final List<String> fresh;

  /// Artists played the most lately, to look for similar ones.
  final List<String> recentArtists;

  /// Artists with many songs never played, by [artistNameKey]. Only while
  /// the page is prepared: what is kept is [nearby].
  final Map<String, DiscoverArtist> artists;
  final List<NearbyArtist> nearby;
  final List<DiscoverAlbum> forgotten;
  final List<DiscoverDiscography> discographies;

  /// Albums with one to four songs left to hear.
  final List<DiscoverAlbum> almost;

  /// The album played the most in this week of each earlier year, the last
  /// year first: [DiscoverAlbum.year] and [DiscoverAlbum.yearPlays].
  final List<DiscoverAlbum> sameWeek;

  double get share => total == 0 ? 0 : heard / total;
  DiscoverCell? cell(String genre, int decade) {
    for (final cell in cells) {
      if (cell.genre == genre && cell.decade == decade) return cell;
    }
    return null;
  }

  DiscoverResult withNearby(List<NearbyArtist> values) => DiscoverResult(
    total: total,
    heard: heard,
    albums: albums,
    genres: genres,
    decades: decades,
    cells: cells,
    unheardByDecade: unheardByDecade,
    fresh: fresh,
    recentArtists: recentArtists,
    nearby: values,
    forgotten: forgotten,
    discographies: discographies,
    almost: almost,
    sameWeek: sameWeek,
  );

  Map<String, Object?> toJson() => {
    'total': total,
    'heard': heard,
    'albums': [for (final a in albums) a.toJson()],
    'genres': genres,
    'decades': decades,
    'cells': [for (final c in cells) c.toJson()],
    'unheard': [for (final c in unheardByDecade) c.toJson()],
    'fresh': fresh,
    'recent': recentArtists,
    'nearby': [
      for (final n in nearby) {'a': n.artist.toJson(), 'l': n.like},
    ],
    'forgotten': [for (final a in forgotten) a.toJson()],
    'discographies': [for (final d in discographies) d.toJson()],
    'almost': [for (final a in almost) a.toJson()],
    'week': [for (final a in sameWeek) a.toJson()],
  };

  static DiscoverResult fromJson(Map<String, dynamic> json) {
    List<T> list<T>(String key, T Function(Map<String, dynamic>) read) => [
      for (final item in json[key] as List) read(item as Map<String, dynamic>),
    ];
    return DiscoverResult(
      total: json['total'] as int,
      heard: json['heard'] as int,
      albums: list('albums', DiscoverAlbum.fromJson),
      genres: (json['genres'] as List).cast<String>(),
      decades: (json['decades'] as List).cast<int>(),
      cells: list('cells', DiscoverCell.fromJson),
      unheardByDecade: list('unheard', DiscoverCell.fromJson),
      fresh: (json['fresh'] as List).cast<String>(),
      recentArtists: (json['recent'] as List).cast<String>(),
      nearby: list(
        'nearby',
        (n) => (
          artist: DiscoverArtist.fromJson(n['a'] as Map<String, dynamic>),
          like: n['l'] as String,
        ),
      ),
      forgotten: list('forgotten', DiscoverAlbum.fromJson),
      discographies: list('discographies', DiscoverDiscography.fromJson),
      almost: list('almost', DiscoverAlbum.fromJson),
      sameWeek: list('week', DiscoverAlbum.fromJson),
    );
  }
}

/// The page of the day, kept between openings of the app, so it is worked
/// out once a day and shows at once in all the others.
class DiscoverMemory {
  const DiscoverMemory(this.store, {this.offline = false});

  /// The page of the offline mode has other songs: it stays only in memory,
  /// and the one of the day comes back after it.
  final bool offline;
  final LibraryStore store;
  String get _read => offline ? 'discover.offline' : 'discover';

  static String day(DateTime now) => '${now.year}-${now.month}-${now.day}';

  Future<void> _table() => store.database.execute(
    'CREATE TABLE IF NOT EXISTS discover_page(id INTEGER PRIMARY KEY CHECK(id=1),day TEXT NOT NULL,body TEXT NOT NULL)',
  );

  /// What is already in memory, for the first frame of the page.
  DiscoverResult? peek(DateTime now) {
    final kept = store.remembered.peek<(String, DiscoverResult)>(_read);
    return kept?.$1 == day(now) ? kept!.$2 : null;
  }

  /// The page of the day, if it still matches the library: an import or a
  /// new source changes the number of songs too much to keep it.
  Future<DiscoverResult?> load(DateTime now, int songs) async {
    bool fits(DiscoverResult value) =>
        (value.total - songs).abs() <= math.max(20, songs * .03);
    final known = peek(now);
    if (known != null) return fits(known) ? known : null;
    if (offline) return null;
    try {
      await _table();
      final row = (await store.database.query('discover_page')).firstOrNull;
      if (row == null || row['day'] != day(now)) return null;
      final value = DiscoverResult.fromJson(
        jsonDecode(row['body'] as String) as Map<String, dynamic>,
      );
      if (!fits(value)) return null;
      store.remembered.put(_read, (day(now), value));
      return value;
    } catch (_) {
      return null; // Saved by another version: worked out again.
    }
  }

  Future<void> save(DateTime now, DiscoverResult value) async {
    store.remembered.put(_read, (day(now), value));
    if (offline) return;
    await _table();
    await store.database.rawInsert(
      'INSERT OR REPLACE INTO discover_page(id,day,body) VALUES(1,?,?)',
      [day(now), jsonEncode(value.toJson())],
    );
  }
}

/// Works out the page of the day before anyone opens it.
Future<void> warmDiscover(
  LibraryStore store,
  List<Track> tracks, {
  Set<String> favoriteArtists = const {},
  required Future<List<String>> Function(String artist) similar,
  DateTime? now,
}) async {
  final day = now ?? DateTime.now(), memory = DiscoverMemory(store);
  final shown = tracks.where((track) => !track.libraryHidden).length;
  if (await memory.load(day, shown) != null) return;
  final result = await loadDiscover(
    store,
    tracks,
    favoriteArtists: favoriteArtists,
    seed: day.year * 10000 + day.month * 100 + day.day,
    now: day,
  );
  final near = await nearbyArtists(result, similar);
  // The page may have been opened, and drawn anew, in the meantime.
  if (memory.peek(day) == null) {
    await memory.save(day, result.withNearby(near));
  }
}

/// Reads the plays. Only names and counts leave the database.
///
/// With [week], only the plays of the seven days around that date in each of
/// the fifteen years before it.
Future<(List<PlayedTrack>, List<PlayedName>)> readPlays(
  LibraryStore store, {
  DateTime? week,
}) async {
  final weeks = [
    if (week != null)
      for (var back = 1; back <= 15; back++)
        (
          DateTime(week.year - back, week.month, week.day - 3).toUtc(),
          DateTime(week.year - back, week.month, week.day + 4).toUtc(),
        ),
  ];
  String within(String column) => weeks.isEmpty
      ? ''
      : ' WHERE ${[for (final _ in weeks) '($column>=? AND $column<?)'].join(' OR ')}';
  DateTime date(Object? value) =>
      DateTime.tryParse('$value')?.toUtc() ?? DateTime.utc(1970);
  // Once put together, the history already has what came from the services.
  final together = (await store.database.rawQuery(
    "SELECT 1 FROM outside_state WHERE signature<>''",
  )).isNotEmpty;
  final local = [
    for (final row in await store.database.rawQuery(
      "SELECT track_id, CAST(strftime('%Y',started_at) AS INTEGER) AS year, COUNT(*) AS plays, MAX(started_at) AS last FROM ${together ? 'all_plays' : 'history'}${within('started_at')} GROUP BY track_id, year",
      [
        for (final (from, to) in weeks) ...[
          from.toIso8601String(),
          to.toIso8601String(),
        ],
      ],
    ))
      (
        id: row['track_id'] as String,
        year: (row['year'] as int?) ?? 0,
        count: row['plays'] as int,
        last: date(row['last']),
      ),
  ];
  if (together) return (local, <PlayedName>[]);
  final known = await store.database.rawQuery(
    "SELECT 1 FROM sqlite_master WHERE type='table' AND name='scrobble_archive'",
  );
  if (known.isEmpty) return (local, <PlayedName>[]);
  // Who sends to both services has each play twice: one of them is enough.
  const alone =
      "a.source<>'lastfm' OR NOT EXISTS (SELECT 1 FROM scrobble_archive AS b WHERE b.source='listenbrainz' AND b.user IN (SELECT DISTINCT user FROM scrobble_archive WHERE source='listenbrainz') AND b.at BETWEEN a.at-60 AND a.at+60)";
  final online = [
    for (final row in await store.database.rawQuery(
      "SELECT artist,title,album,MAX(duration_ms) AS duration_ms,mapped_title,mapped_artist,CAST(strftime('%Y',at,'unixepoch') AS INTEGER) AS year,COUNT(*) AS plays,MAX(at) AS last FROM (SELECT * FROM scrobble_archive AS a WHERE $alone)${within('at')} GROUP BY artist,title,album,mapped_title,mapped_artist,year",
      [
        for (final (from, to) in weeks) ...[
          from.millisecondsSinceEpoch ~/ 1000,
          to.millisecondsSinceEpoch ~/ 1000,
        ],
      ],
    ))
      () {
        final last = DateTime.fromMillisecondsSinceEpoch(
          (row['last'] as int) * 1000,
          isUtc: true,
        );
        return (
          play: Scrobble(
            row['title'] as String,
            row['artist'] as String,
            row['album'] as String,
            last,
            duration: Duration(milliseconds: row['duration_ms'] as int),
            mappedTitle: row['mapped_title'] as String,
            mappedArtist: row['mapped_artist'] as String,
          ),
          year: row['year'] as int,
          count: row['plays'] as int,
          last: last,
        );
      }(),
  ];
  return (local, online);
}

/// Everything the Discover page shows. Runs in another isolate.
Future<DiscoverResult> loadDiscover(
  LibraryStore store,
  List<Track> tracks, {
  Set<String> favoriteArtists = const {},
  required int seed,
  DateTime? now,
}) async {
  final date = now ?? DateTime.now();
  final (local, online) = await readPlays(store);
  final (weekLocal, weekOnline) = await readPlays(store, week: date);
  return LibraryDesk.shared.askTracks(tracks, _discover, ((
    tracks: const <Track>[],
    local: local,
    online: online,
    favoriteArtists: favoriteArtists,
    seed: seed,
    now: date,
    weekLocal: weekLocal,
    weekOnline: weekOnline,
  ), MixExclusions.shared?.ids ?? const <String>{}));
}

Map<String, TrackPlays> _plays(
  List<Track> tracks,
  List<PlayedTrack> local,
  List<PlayedName> online,
) {
  void add(TrackPlays plays, int year, int count, DateTime last) {
    plays.count += count;
    plays.byYear[year] = (plays.byYear[year] ?? 0) + count;
    if (plays.last == null || last.isAfter(plays.last!)) plays.last = last;
  }

  final result = <String, TrackPlays>{};
  for (final row in local) {
    add(
      result.putIfAbsent(row.id, TrackPlays.new),
      row.year,
      row.count,
      row.last,
    );
  }
  if (online.isEmpty) return result;
  final matcher = LibraryMatcher(tracks);
  final names = <String, String?>{};
  final remote = <String, TrackPlays>{};
  for (final row in online) {
    final play = row.play;
    final id = names.putIfAbsent(
      '${play.artist}\u0000${play.title}\u0000${play.album}',
      () => matcher.find(play).firstOrNull?.id,
    );
    if (id == null) continue;
    add(
      remote.putIfAbsent(id, TrackPlays.new),
      row.year,
      row.count,
      row.last,
    );
  }
  for (final entry in remote.entries) {
    result.putIfAbsent(entry.key, TrackPlays.new).merge(entry.value);
  }
  return result;
}

/// The songs are the ones the worker already has.
DiscoverResult _discover(
  CatalogIndex index,
  (DiscoverInput, Set<String>) work,
) {
  final (input, out) = work;
  return prepareDiscover((
    tracks: [
      for (final track in index.tracks)
        if (!track.libraryHidden) track,
    ],
    local: input.local,
    online: input.online,
    favoriteArtists: input.favoriteArtists,
    seed: input.seed,
    now: input.now,
    weekLocal: input.weekLocal,
    weekOnline: input.weekOnline,
  ), out: out);
}

/// Songs of [out] count in the numbers, but are not suggested.
DiscoverResult prepareDiscover(
  DiscoverInput input, {
  Set<String> out = const {},
}) {
  bool suggests(Track track) => !out.contains(track.id);
  final plays = _plays(input.tracks, input.local, input.online);
  final random = math.Random(input.seed);
  bool heard(Track track) => (plays[track.id]?.count ?? 0) > 0;
  int playsOf(Track track) => plays[track.id]?.count ?? 0;
  List<T> drawn<T>(Iterable<T> values, int count) =>
      (values.toList()..shuffle(random)).take(count).toList();

  // Albums.
  final albums = <String, List<Track>>{};
  for (final track in input.tracks) {
    if (track.album.trim().isEmpty) continue;
    (albums[albumKey(track)] ??= []).add(track);
  }
  DiscoverAlbum describe(List<Track> tracks) {
    final byYear = <int, int>{};
    DateTime? last, added;
    for (final track in tracks) {
      final own = plays[track.id];
      for (final entry in own?.byYear.entries ?? const <MapEntry<int, int>>[]) {
        byYear[entry.key] = (byYear[entry.key] ?? 0) + entry.value;
      }
      if (own?.last != null && (last == null || own!.last!.isAfter(last))) {
        last = own!.last;
      }
      final date = track.addedAt;
      if (date != null && (added == null || date.isBefore(added))) {
        added = date;
      }
    }
    final best = byYear.entries.fold<MapEntry<int, int>?>(
      null,
      (best, entry) => best == null || entry.value > best.value ? entry : best,
    );
    return DiscoverAlbum(
      [for (final t in List.of(tracks)..sort(compareAlbumTracks)) t.id],
      heard: tracks.where(heard).length,
      plays: tracks.fold(0, (sum, t) => sum + playsOf(t)),
      year: best?.key,
      yearPlays: best?.value ?? 0,
      last: last,
      added: added,
    );
  }

  final whole = [
    for (final tracks in albums.values)
      if (tracks.length >= 4) tracks,
  ];
  final artwork = whole.where((tracks) => tracks.any((t) => t.hasArtwork));
  final candidates = (artwork.isEmpty ? whole : artwork)
      .where((tracks) => tracks.any(suggests))
      .toList();
  final untouched = candidates.where((tracks) => !tracks.any(heard)).toList();
  final barely = candidates
      .where(
        (tracks) =>
            tracks.any(heard) &&
            tracks.where(heard).length <= tracks.length * .25,
      )
      .toList();
  final picks = [...drawn(untouched, 30), ...drawn(barely, 12)];
  // The first one is always an album never played, when there is one.
  final rest = picks.skip(1).toList()..shuffle(random);

  final yearAgo = input.now.subtract(const Duration(days: 365));
  final loved = [
    for (final tracks in whole)
      if (describe(tracks) case final album
          when album.plays >= math.max(8, tracks.length) &&
              album.last != null &&
              album.last!.isBefore(yearAgo))
        album,
  ]..sort((a, b) => b.plays.compareTo(a.plays));

  // Almost there: few songs left in an album that was really listened to.
  final almost = [
    for (final tracks in whole)
      if (tracks.where((t) => !heard(t)).toList() case final left
          when tracks.length >= 6 &&
              left.isNotEmpty &&
              left.length <= math.min(4, tracks.length * .4))
        (describe(tracks), left..sort(compareAlbumTracks)),
  ]..sort((a, b) {
      final left = a.$2.length.compareTo(b.$2.length);
      return left != 0 ? left : b.$1.plays.compareTo(a.$1.plays);
    });

  // This week in other years.
  final weekPlays = _plays(input.tracks, input.weekLocal, input.weekOnline);
  final sameWeek = <int, DiscoverAlbum>{};
  if (weekPlays.isNotEmpty) {
    for (final tracks in albums.values) {
      final years = <int, int>{};
      for (final track in tracks) {
        for (final entry
            in weekPlays[track.id]?.byYear.entries ??
                const <MapEntry<int, int>>[]) {
          years[entry.key] = (years[entry.key] ?? 0) + entry.value;
        }
      }
      for (final entry in years.entries) {
        // One play is not what the week was about.
        if (entry.key >= input.now.year ||
            entry.value < 2 ||
            entry.value <= (sameWeek[entry.key]?.yearPlays ?? 0)) {
          continue;
        }
        sameWeek[entry.key] = DiscoverAlbum(
          [for (final t in List.of(tracks)..sort(compareAlbumTracks)) t.id],
          year: entry.key,
          yearPlays: entry.value,
        );
      }
    }
  }
  final weekYears = sameWeek.keys.toList()..sort((a, b) => b.compareTo(a));

  // Genres by decade.
  final genreCount = <String, int>{}, decadeCount = <int, int>{};
  int? decadeOf(Track track) => (track.year ?? 0) >= 1900 ? track.year! ~/ 10 * 10 : null;
  for (final track in input.tracks) {
    if (decadeOf(track) case final decade?) {
      decadeCount[decade] = (decadeCount[decade] ?? 0) + 1;
    }
    for (final genre in track.genreNames) {
      if (genre.trim().isEmpty) continue;
      genreCount[genre] = (genreCount[genre] ?? 0) + 1;
    }
  }
  List<K> top<K>(Map<K, int> counts, int length) =>
      ((counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
              .take(length))
          .map((entry) => entry.key)
          .toList();
  final genres = top(genreCount, 5);
  final decades = top(decadeCount, 7)..sort();
  final cellTracks = <(String, int), List<Track>>{};
  for (final track in input.tracks) {
    final decade = decadeOf(track);
    if (decade == null || !decades.contains(decade)) continue;
    for (final genre in track.genreNames) {
      if (genres.contains(genre)) (cellTracks[(genre, decade)] ??= []).add(track);
    }
  }
  final cells = [
    for (final genre in genres)
      for (final decade in decades)
        if (cellTracks[(genre, decade)] case final tracks?)
          DiscoverCell(
            genre,
            decade,
            tracks.length,
            tracks.where(heard).length,
            [
              for (final t in drawn(tracks.where((t) => !heard(t)), 60)) t.id,
            ],
          ),
  ];

  final unheardByDecade = [
    for (final decade in decadeCount.keys)
      if (input.tracks
              .where((t) => decadeOf(t) == decade && !heard(t))
              .toList()
          case final tracks when tracks.length >= 10)
        DiscoverCell('', decade, tracks.length, 0, [
          for (final t in drawn(tracks, 60)) t.id,
        ]),
  ]..shuffle(random);

  // An hour of songs never played, few of the same artist.
  final fresh = <String>[], perArtist = <String, int>{};
  var time = Duration.zero;
  for (final track in input.tracks.where((t) => !heard(t) && suggests(t)).toList()
    ..shuffle(random)) {
    if (time >= const Duration(minutes: 60)) break;
    final artist = artistNameKey(track.mainArtist);
    if ((perArtist[artist] ?? 0) >= 2) continue;
    perArtist[artist] = (perArtist[artist] ?? 0) + 1;
    fresh.add(track.id);
    time += track.duration > Duration.zero
        ? track.duration
        : const Duration(minutes: 4);
  }

  // Artists.
  final artistTracks = <String, List<Track>>{}, artistNames = <String, String>{};
  for (final track in input.tracks) {
    for (final name in track.mainArtists) {
      final key = artistNameKey(name);
      if (key.isEmpty) continue;
      artistNames.putIfAbsent(key, () => name);
      (artistTracks[key] ??= []).add(track);
    }
  }
  const various = {'various artists', 'varios artistas', 'vários artistas'};
  final season = input.now.subtract(const Duration(days: 90));
  int lately(List<Track> tracks) => tracks.fold(0, (sum, track) {
    final own = plays[track.id];
    return own?.last != null && own!.last!.isAfter(season)
        ? sum + math.min(own.count, 20)
        : sum;
  });
  final recent = {
    for (final entry in artistTracks.entries)
      if (!various.contains(entry.key))
        if (lately(entry.value) case final value when value > 0)
          entry.key: value,
  };
  final artists = {
    for (final entry in artistTracks.entries)
      if (!various.contains(entry.key))
        if (entry.value.where(heard).length case final known
            when entry.value.any(suggests) &&
                entry.value.length >= 5 && known <= entry.value.length * .35)
          entry.key: DiscoverArtist(
            artistNames[entry.key]!,
            entry.value.length,
            known,
            [
              for (final t in drawn(entry.value.where((t) => !heard(t)), 40))
                t.id,
            ],
            (entry.value.where((t) => t.hasArtwork).firstOrNull ??
                    entry.value.first)
                .id,
          ),
  };

  // A discography already begun: some albums known, others never opened.
  final started = <(String, List<List<Track>>)>[];
  for (final entry in artistTracks.entries) {
    if (various.contains(entry.key) || !entry.value.any(suggests)) continue;
    final own = <String, List<Track>>{};
    for (final track in entry.value) {
      if (track.album.trim().isEmpty) continue;
      (own[albumKey(track)] ??= []).add(track);
    }
    final records = own.values.where((t) => t.length >= 4).toList();
    if (records.length < 3 || records.length > 24) continue;
    bool known(List<Track> t) => t.where(heard).length >= t.length * .5;
    final done = records.where(known).length;
    if (done == 0 || done == records.length) continue;
    final favorite = input.favoriteArtists.contains(entry.key);
    if (!favorite && done / records.length < .34) continue;
    records.sort((a, b) => (a.first.year ?? 0).compareTo(b.first.year ?? 0));
    started.add((entry.key, records));
  }
  started.sort((a, b) {
    int weight((String, List<List<Track>>) item) =>
        (input.favoriteArtists.contains(item.$1) ? 10000 : 0) +
        item.$2.fold(0, (sum, t) => sum + t.fold(0, (s, x) => s + playsOf(x)));
    return weight(b).compareTo(weight(a));
  });
  // The first one comes from the favorites and most played.
  final chosen = started.isEmpty
      ? started
      : [started.removeAt(random.nextInt(math.min(8, started.length)))];
  chosen.addAll(drawn(started.take(24), 9));

  return DiscoverResult(
    total: input.tracks.length,
    heard: input.tracks.where(heard).length,
    albums: [
      for (final tracks in [...picks.take(1), ...rest]) describe(tracks),
    ],
    genres: genres,
    decades: decades,
    cells: cells,
    unheardByDecade: unheardByDecade,
    fresh: fresh,
    recentArtists: [for (final key in top(recent, 8)) artistNames[key]!],
    artists: artists,
    forgotten: drawn(loved.take(20), 4),
    almost: [
      for (final (album, left) in drawn(almost.take(40), 12))
        DiscoverAlbum(
          album.tracks,
          heard: album.heard,
          plays: album.plays,
          last: album.last,
          unheard: [for (final t in left) t.id],
        ),
    ],
    sameWeek: [for (final year in weekYears.take(8)) sameWeek[year]!],
    discographies: [
      for (final (key, records) in chosen)
        DiscoverDiscography(artistNames[key]!, [
          for (final record in records) describe(record),
        ]),
    ],
  );
}

/// Library artists close to the ones played lately. [similar] answers with
/// the names related to an artist; what is asked first weighs more.
Future<List<NearbyArtist>> nearbyArtists(
  DiscoverResult data,
  Future<List<String>> Function(String artist) similar, {
  int count = 16,
}) async {
  final found = <String, NearbyArtist>{};
  final known = {for (final name in data.recentArtists) artistNameKey(name)};
  final lists = <(String, List<String>)>[];
  for (final artist in data.recentArtists) {
    try {
      lists.add((artist, await similar(artist)));
    } catch (_) {
      /* Without this one, the others still answer. */
    }
  }
  // One suggestion of each artist at a time, so they come from all of them.
  for (var turn = 0; turn < 40 && found.length < count; turn++) {
    for (final (artist, names) in lists) {
      if (turn >= names.length || found.length >= count) continue;
      final key = artistNameKey(names[turn]);
      final match = data.artists[key];
      if (match != null && !known.contains(key)) {
        found.putIfAbsent(key, () => (artist: match, like: artist));
      }
    }
  }
  return found.values.toList();
}

import 'dart:convert';
import 'dart:math';

import '../domain/track.dart';
import 'catalog.dart';
import 'listening_dates.dart';
import 'scrobble_match.dart';

/// Which songs come first.
enum PickBy { popular, mine, discover }

/// What a playlist is made from.
enum MadeFrom { artist, genre, decade, song, favorites, played, period, mood }

/// What to take from a period.
enum PeriodPick {
  top,
  rising,
  fresh,
  albums,
  forgotten,
  deepCuts;

  /// Looks at the period before too.
  bool get compares => this == rising || this == fresh || this == forgotten;
}

/// How a playlist was made, kept with it so that it can be made again.
class PlaylistRecipe {
  const PlaylistRecipe({
    required this.from,
    this.values = const [],
    this.radio = false,
    this.by = PickBy.popular,
    this.count = 50,
    this.oneVersion = true,
    this.fewOfSimilar = true,
    this.offline = false,
    this.pick = PeriodPick.top,
    this.period = '30',
    this.days,
    this.source = '',
  });
  final MadeFrom from;

  /// Artists, genres, decades ("1990"), a mood or the id of a song. The
  /// artists of a period; none for all of them.
  final List<String> values;

  /// Only what plays without a connection.
  final bool offline;

  /// Of a period: what to take, its name ("30", "last_month") or its days,
  /// and where the plays are read from. "Last 30 days" are always the ones of
  /// when the playlist is made.
  final PeriodPick pick;
  final String period, source;
  final DaySpan? days;

  /// Similar artists too.
  final bool radio;
  final PickBy by;
  final int count;

  /// Without other recordings of the same song.
  final bool oneVersion;

  /// At most [ofSimilar] songs of each similar artist.
  final bool fewOfSimilar;
  static const ofSimilar = 3, smallest = 5, largest = 200;

  PlaylistRecipe copyWith({
    MadeFrom? from,
    List<String>? values,
    bool? radio,
    PickBy? by,
    int? count,
    bool? oneVersion,
    bool? fewOfSimilar,
    bool? offline,
    PeriodPick? pick,
    String? source,
  }) => PlaylistRecipe(
    offline: offline ?? this.offline,
    pick: pick ?? this.pick,
    source: source ?? this.source,
    period: period,
    days: days,
    from: from ?? this.from,
    values: values ?? this.values,
    radio: radio ?? this.radio,
    by: by ?? this.by,
    count: count ?? this.count,
    oneVersion: oneVersion ?? this.oneVersion,
    fewOfSimilar: fewOfSimilar ?? this.fewOfSimilar,
  );

  /// The same in another period; [days] only when it has no name.
  PlaylistRecipe during(String period, [DaySpan? days]) => PlaylistRecipe(
    from: from,
    values: values,
    radio: radio,
    by: by,
    count: count,
    oneVersion: oneVersion,
    fewOfSimilar: fewOfSimilar,
    offline: offline,
    // Before everything there is nothing to compare with.
    pick: period == 'all' && pick.compares ? PeriodPick.top : pick,
    source: source,
    period: period,
    days: days,
  );

  static String _day(DateTime day) => day.toIso8601String().substring(0, 10);

  String encode() => jsonEncode({
    if (offline) 'offline': true,
    if (from == MadeFrom.period) ...{
      'pick': pick.name,
      'period': period,
      'source': source,
      if (days case final days?) 'days': [_day(days.from), _day(days.to)],
    },
    'from': from.name,
    'values': values,
    'radio': radio,
    'by': by.name,
    'count': count,
    'version': oneVersion,
    'few': fewOfSimilar,
  });

  /// Null for something that this version does not know.
  static PlaylistRecipe? decode(String? text) {
    if (text == null || text.isEmpty) return null;
    try {
      final map = jsonDecode(text);
      if (map is! Map) return null;
      final from = MadeFrom.values.asNameMap()[map['from']];
      if (from == null) return null;
      DaySpan? days;
      if (map['days'] case [final String a, final String b]) {
        days = (from: DateTime.parse(a), to: DateTime.parse(b));
      }
      final period = '${map['period'] ?? '30'}';
      if (from == MadeFrom.period &&
          days == null &&
          period != 'all' &&
          spanOf(period, DateTime(2026)) == null) {
        return null;
      }
      return PlaylistRecipe(
        offline: map['offline'] == true,
        pick: PeriodPick.values.asNameMap()[map['pick']] ?? PeriodPick.top,
        period: period,
        source: '${map['source'] ?? ''}',
        days: days,
        from: from,
        values: [for (final v in map['values'] as List? ?? const []) '$v'],
        radio: map['radio'] == true,
        by: PickBy.values.asNameMap()[map['by']] ?? PickBy.popular,
        count: (map['count'] as num? ?? 50).round().clamp(smallest, 500),
        oneVersion: map['version'] != false,
        fewOfSimilar: map['few'] != false,
      );
    } catch (_) {
      return null;
    }
  }
}

/// Why a song was chosen: its place in the ranking of the services, how many
/// times it was heard, that it is a favorite, or none of it.
typedef PickReason = ({int rank, int plays, bool favorite});
typedef MadePlaylist = ({List<Track> tracks, List<PickReason> reasons});

/// What is known of the artists besides the library.
typedef MakerQuestion = ({
  PlaylistRecipe recipe,

  /// Similar artists of the ones asked for, the most similar first. For a
  /// mood, the ids of the songs that have it, the most played first.
  List<String> similar,

  /// Titles of each artist ([artistNameKey]), the most played in the world
  /// first.
  Map<String, List<String>> rankings,

  /// Songs that cannot be used: out of the mixes, or that cannot play now.
  Set<String> without,

  /// Songs that stay, with the place where they were.
  List<(int, String)> kept,
  int seed,
});

/// The answer of the desk, with the ids of the songs.
typedef MadePlaces = ({List<String> ids, List<PickReason> reasons});

MadePlaces makePlaces(CatalogIndex index, MakerQuestion question) {
  final made = makePlaylist(index, question);
  return (ids: [for (final t in made.tracks) t.id], reasons: made.reasons);
}

/// The identity of a song whatever its recording or edition.
String songKey(Track track) =>
    '${artistNameKey(track.mainArtist)}\u0000${looseTitle(track.title).base}';

MadePlaylist makePlaylist(CatalogIndex index, MakerQuestion question) {
  final recipe = question.recipe, random = Random(question.seed);
  final kept = {for (final (_, id) in question.kept) id};
  final pool = [
    for (final track in index.tracks)
      if (!track.libraryHidden && !question.without.contains(track.id)) track,
  ];
  int plays(Track t) => index.plays(t);

  final ranks = <String, Map<String, int>>{
    for (final MapEntry(:key, :value) in question.rankings.entries)
      key: {
        for (final (i, title) in value.indexed.toList().reversed)
          matchKey(title): i + 1,
      },
  };
  final looseRanks = <String, Map<String, int>>{
    for (final MapEntry(:key, :value) in question.rankings.entries)
      key: {
        for (final (i, title) in value.indexed.toList().reversed)
          looseTitle(title).base: i + 1,
      },
  };
  int rankOf(Track t, [String? artist]) {
    for (final key in artist == null
        ? {for (final name in t.mainArtists) artistNameKey(name)}
        : {artist}) {
      final exact = ranks[key]?[matchKey(t.title)];
      if (exact != null) return exact;
      final title = looseTitle(t.title);
      // A live recording is not the song that the world plays.
      if (title.kind.isEmpty) {
        if (looseRanks[key]?[title.base] case final near?) return near;
      }
    }
    return 0;
  }

  PickReason why(Track t, [String? artist]) =>
      (rank: rankOf(t, artist), plays: plays(t), favorite: index.isFavorite(t));

  /// The songs of one artist or list, the best first.
  List<Track> order(List<Track> songs, [String? artist]) {
    final draw = {for (final t in songs) t.id: random.nextDouble()};
    final rank = {for (final t in songs) t.id: rankOf(t, artist)};
    final other = {
      for (final t in songs) t.id: looseTitle(t.title).kind.isEmpty ? 0 : 1,
    };
    int compare(Track a, Track b) {
      final ra = rank[a.id]!, rb = rank[b.id]!;
      final pa = plays(a), pb = plays(b);
      final fa = index.isFavorite(a) ? 0 : 1, fb = index.isFavorite(b) ? 0 : 1;
      int byRank() => ra == rb
          ? 0
          : ra == 0
          ? 1
          : rb == 0
          ? -1
          : ra.compareTo(rb);
      final steps = switch (recipe.by) {
        PickBy.popular => [byRank, () => pb.compareTo(pa), () => fa.compareTo(fb)],
        PickBy.mine => [() => pb.compareTo(pa), () => fa.compareTo(fb), byRank],
        PickBy.discover => [
          () => min(pa, 3).compareTo(min(pb, 3)),
          byRank,
          () => pa.compareTo(pb),
        ],
      };
      for (final step in steps) {
        final result = step();
        if (result != 0) return result;
      }
      final studio = other[a.id]!.compareTo(other[b.id]!);
      return studio != 0 ? studio : draw[a.id]!.compareTo(draw[b.id]!);
    }

    final sorted = List.of(songs)..sort(compare);
    // The same song twice in the order counts once, with its best recording.
    final result = <Track>[], songsSeen = <String>{};
    for (final t in sorted) {
      if (recipe.oneVersion && !songsSeen.add(songKey(t))) continue;
      result.add(t);
    }
    return result;
  }

  /// A light draw among the first ones, so that two playlists are not equal.
  List<Track> stir(List<Track> songs, int needed) {
    final reach = (needed * .6).clamp(2.0, 8.0);
    final place = {
      for (final (i, t) in songs.indexed) t.id: i + random.nextDouble() * reach,
    };
    return List.of(songs)
      ..sort((a, b) => place[a.id]!.compareTo(place[b.id]!));
  }

  final count = recipe.count;
  final chosen = <Track>[], reasons = <String, PickReason>{};
  final used = <String>{}, songsUsed = <String>{};
  bool take(Track t, [String? artist]) {
    if (used.contains(t.id) ||
        recipe.oneVersion && songsUsed.contains(songKey(t))) {
      return false;
    }
    used.add(t.id);
    songsUsed.add(songKey(t));
    chosen.add(t);
    reasons[t.id] = why(t, artist);
    return true;
  }

  // What stays counts first, so that nothing repeats it.
  final stays = <(int, Track)>[];
  if (kept.isNotEmpty) {
    final byId = index.byId;
    for (final (place, id) in question.kept) {
      final track = byId[id];
      if (track == null || !used.add(id)) continue;
      songsUsed.add(songKey(track));
      reasons[id] = why(track);
      stays.add((place, track));
    }
  }
  final needed = max(0, count - stays.length);

  /// One of each in turn, [most] of each one that has it.
  void around(List<(String?, List<Track>, int?)> groups) {
    final queues = [
      for (final (artist, songs, most) in groups)
        (artist, stir(order(songs, artist), needed ~/ max(1, groups.length) + 1), most),
    ];
    final at = List.filled(queues.length, 0), taken = List.filled(queues.length, 0);
    var more = true;
    while (more && chosen.length < needed) {
      more = false;
      for (final (i, (artist, songs, most)) in queues.indexed) {
        if (chosen.length >= needed) break;
        if (most != null && taken[i] >= most) continue;
        while (at[i] < songs.length) {
          if (!take(songs[at[i]++], artist)) continue;
          taken[i]++;
          more = true;
          break;
        }
      }
    }
  }

  Map<String, List<Track>> byArtist(Iterable<Track> songs, {bool guests = true}) {
    final result = <String, List<Track>>{};
    for (final t in songs) {
      for (final key in {
        for (final name in guests
            ? [...t.artistNames, ...t.albumArtistNames]
            : t.mainArtists.take(1))
          artistNameKey(name),
      }) {
        (result[key] ??= []).add(t);
      }
    }
    return result;
  }

  void radio(List<String> artists) {
    final groups = byArtist(pool);
    final mains = [
      for (final name in artists)
        if (groups[artistNameKey(name)] != null) artistNameKey(name),
    ];
    final similar = [
      for (final name in question.similar)
        if (artistNameKey(name) case final key
            when !mains.contains(key) && groups[key] != null)
          key,
    ];
    final most = recipe.fewOfSimilar ? PlaylistRecipe.ofSimilar : null;
    around([
      for (final key in mains) (key, groups[key]!, null),
      for (final key in similar.toSet()) (key, groups[key]!, most),
    ]);
  }

  /// Songs of a genre or of a decade: the artists in turn, the ones heard the
  /// most first.
  void collection(List<Track> songs) {
    final groups = byArtist(songs, guests: false);
    final weight = {
      for (final MapEntry(:key, :value) in groups.entries)
        key:
            value.fold(0, (sum, t) => sum + plays(t)) +
            value.where(index.isFavorite).length * 5 +
            (ranks[key]?.length ?? 0) +
            random.nextDouble() * 4,
    };
    final keys = groups.keys.toList()
      ..sort((a, b) => weight[b]!.compareTo(weight[a]!));
    if (recipe.by == PickBy.discover) keys.shuffle(random);
    // Few of each at first; when that is not enough, the rest of them.
    for (final most in [recipe.fewOfSimilar ? PlaylistRecipe.ofSimilar : null, null]) {
      if (chosen.length >= needed) break;
      around([for (final key in keys) (key, groups[key]!, most)]);
    }
  }

  switch (recipe.from) {
    case MadeFrom.artist when recipe.radio:
      radio(recipe.values);
    case MadeFrom.artist:
      final groups = byArtist(pool);
      around([
        for (final name in recipe.values)
          if (groups[artistNameKey(name)] case final songs?)
            (artistNameKey(name), songs, null),
      ]);
    case MadeFrom.genre:
      final wanted = recipe.values.map(artistNameKey).toSet();
      collection([
        for (final t in pool)
          if (t.genreNames.any((g) => wanted.contains(artistNameKey(g)))) t,
      ]);
    case MadeFrom.decade:
      final wanted = recipe.values.map(int.tryParse).nonNulls.toSet();
      collection([
        for (final t in pool)
          if (t.year case final year? when wanted.contains(year ~/ 10 * 10)) t,
      ]);
    case MadeFrom.song:
      final song = index.byId[recipe.values.firstOrNull];
      if (song != null) {
        if (needed > 0) take(song);
        radio(song.mainArtists.take(1).toList());
        // Without similar artists, songs of the same genre go on.
        if (chosen.length < needed) {
          final genres = song.genreNames.map(artistNameKey).toSet();
          collection([
            for (final t in pool)
              if (t.genreNames.any((g) => genres.contains(artistNameKey(g)))) t,
          ]);
        }
      }
    case MadeFrom.mood:
      final byId = index.byId, out = question.without;
      final place = {
        for (final (i, id) in question.similar.indexed) id: i,
      };
      final songs = [
        for (final id in place.keys)
          if (byId[id] case final t? when !t.libraryHidden && !out.contains(id)) t,
      ];
      int heard(Track t) => switch (recipe.by) {
        PickBy.popular => 0,
        PickBy.mine => -plays(t),
        PickBy.discover => min(plays(t), 3),
      };
      songs.sort((a, b) {
        final first = heard(a).compareTo(heard(b));
        return first != 0 ? first : place[a.id]!.compareTo(place[b.id]!);
      });
      final drawn = stir(songs, needed);
      final many = <String, int>{};
      for (final most in [recipe.fewOfSimilar ? PlaylistRecipe.ofSimilar : null, null]) {
        for (final t in drawn) {
          if (chosen.length >= needed) break;
          final artist = artistNameKey(t.mainArtist);
          if (most != null && (many[artist] ?? 0) >= most) continue;
          if (take(t)) many[artist] = (many[artist] ?? 0) + 1;
        }
      }
    // Made by [periodPlaces], with the plays of the period.
    case MadeFrom.period:
      break;
    case MadeFrom.favorites:
      around([(null, pool.where(index.isFavorite).toList(), null)]);
    case MadeFrom.played:
      final heard = pool.where((t) => plays(t) > 0).toList()
        ..sort((a, b) => plays(b).compareTo(plays(a)));
      // Among twice as many as asked for: more would not be the most played.
      around([(null, heard.take(max(needed * 2, 20)).toList(), null)]);
  }

  final tracks = List.of(chosen);
  stays.sort((a, b) => a.$1.compareTo(b.$1));
  for (final (place, track) in stays) {
    tracks.insert(place.clamp(0, tracks.length), track);
  }
  return (tracks: tracks, reasons: [for (final t in tracks) reasons[t.id]!]);
}

/// Another song in the place of one that was turned down.
Track? anotherSong(
  CatalogIndex index,
  MakerQuestion question,
  List<Track> now,
  Track out,
) {
  final made = makePlaylist(index, (
    recipe: question.recipe.copyWith(
      count: now.length + 12,
    ),
    similar: question.similar,
    rankings: question.rankings,
    without: {...question.without, out.id, for (final t in now) t.id},
    kept: const [],
    seed: question.seed,
  ));
  final songs = {for (final t in now) songKey(t)};
  return made.tracks
      .where((t) => !question.recipe.oneVersion || !songs.contains(songKey(t)))
      .firstOrNull;
}

/// What a new list does to the one of today.
class PlaylistDifference {
  PlaylistDifference(List<String> now, List<String> then)
    : this._(_count(now), _count(then));
  PlaylistDifference._(Map<String, int> now, Map<String, int> then)
    : stay = now.entries.fold(0, (n, e) => n + min(e.value, then[e.key] ?? 0)),
      _now = now.values.fold(0, (a, b) => a + b),
      _then = then.values.fold(0, (a, b) => a + b);
  static Map<String, int> _count(List<String> ids) {
    final result = <String, int>{};
    for (final id in ids) {
      result[id] = (result[id] ?? 0) + 1;
    }
    return result;
  }

  final int stay, _now, _then;
  int get enter => _then - stay;
  int get leave => _now - stay;
  bool get none => enter == 0 && leave == 0;
}

final _copyNumber = RegExp(r'\s*\((?:\d+|app|backup)\)\s*$');
final _about = RegExp(r'^(?:de|do|da|dos|das|of)\s+');
final _madeName = RegExp(
  r'^(mix de artista|artist mix|mix|radio de artista|artist radio|radio)\s*(?:·|-|:)?\s+(?:(?:de|do|da|dos|das|of)\s+)?(.+)$',
);

/// Names that a person reads as the same: accents, capitals, "de" and "(2)".
String playlistNameKey(String name) {
  var key = matchKey(name);
  while (_copyNumber.hasMatch(key)) {
    key = key.replaceFirst(_copyNumber, '');
  }
  final made = _madeName.firstMatch(key);
  if (made == null) return key.trim();
  return '${made[1]!.contains('radio') ? 'radio' : 'mix'} ${made[2]!.trim()}';
}

/// How a playlist of before 5.1 was made, from its name: "Mix X", "Rádio X".
/// Null when it does not say, or names nothing of the library.
PlaylistRecipe? recipeFromName(
  String name,
  CatalogIndex index, {
  required int count,
}) {
  final key = playlistNameKey(name);
  final radio = key.startsWith('radio ');
  if (!radio && !key.startsWith('mix ')) return null;
  final about = key.substring(key.indexOf(' ') + 1);
  final size = count.clamp(PlaylistRecipe.smallest, 500);
  for (final track in index.tracks) {
    for (final artist in track.artistNames.followedBy(track.albumArtistNames)) {
      final key = matchKey(artist);
      if (key == about || key.replaceFirst(_about, '') == about) {
        return PlaylistRecipe(
          from: MadeFrom.artist,
          values: [artist],
          radio: radio,
          count: size,
        );
      }
    }
  }
  for (final track in index.tracks) {
    for (final genre in track.genreNames) {
      if (matchKey(genre) == about) {
        return PlaylistRecipe(from: MadeFrom.genre, values: [genre], count: size);
      }
    }
  }
  return null;
}

/// The orders of the page that edits a playlist.
enum PlaylistOrder { artist, title, year, played, added, shuffle, apart }

List<T> orderPlaylist<T>(
  List<T> items,
  PlaylistOrder order, {
  required Track? Function(T) track,
  required int Function(Track) plays,
  Random? random,
}) {
  final rng = random ?? Random();
  if (order == PlaylistOrder.shuffle) return List.of(items)..shuffle(rng);
  if (order == PlaylistOrder.apart) {
    return _apart(items, (item) => artistNameKey(track(item)?.mainArtist ?? ''), rng);
  }
  // The keys once for each song, not at every comparison.
  final keys = {
    for (final (i, item) in items.indexed)
      i: switch (track(item)) {
        null => const <Comparable<dynamic>>[],
        final t => <Comparable<dynamic>>[
          ...switch (order) {
            PlaylistOrder.artist => [
              sortKey(t.mainArtist),
              t.year ?? 9999,
              sortKey(t.album),
              t.discNumber ?? 0,
              t.trackNumber ?? 0,
            ],
            PlaylistOrder.title => [sortKey(t.title), sortKey(t.mainArtist)],
            PlaylistOrder.year => [
              t.year ?? 9999,
              sortKey(t.mainArtist),
              sortKey(t.album),
              t.trackNumber ?? 0,
            ],
            PlaylistOrder.played => [-plays(t), sortKey(t.title)],
            _ => [
              -(t.addedAt?.millisecondsSinceEpoch ?? 0),
              sortKey(t.album),
              t.trackNumber ?? 0,
            ],
          },
        ],
      },
  };
  final places = [for (var i = 0; i < items.length; i++) i]
    ..sort((a, b) {
      final x = keys[a]!, y = keys[b]!;
      // Songs that are not in the library go last.
      if (x.isEmpty || y.isEmpty) {
        return x.isEmpty == y.isEmpty ? a.compareTo(b) : (x.isEmpty ? 1 : -1);
      }
      for (var i = 0; i < x.length; i++) {
        final result = x[i].compareTo(y[i]);
        if (result != 0) return result;
      }
      return a.compareTo(b);
    });
  return [for (final i in places) items[i]];
}

/// Drawn, and the same artist does not come twice in a row while there is
/// another one.
List<T> _apart<T>(List<T> items, String Function(T) artist, Random random) {
  final groups = <String, List<T>>{};
  for (final item in List.of(items)..shuffle(random)) {
    (groups[artist(item)] ??= []).add(item);
  }
  final result = <T>[];
  String? last;
  var left = items.length;
  while (left > 0) {
    // One that has more than half of what is left cannot wait.
    String? next;
    for (final MapEntry(:key, :value) in groups.entries) {
      if (key != last && value.length * 2 > left) next = key;
    }
    if (next == null) {
      final others = groups.keys.where((k) => k != last).toList();
      if (others.isEmpty) {
        next = last;
      } else {
        // By how many each one has, as in an ordinary draw.
        var place = random.nextInt(
          others.fold(0, (sum, k) => sum + groups[k]!.length),
        );
        for (final key in others) {
          place -= groups[key]!.length;
          if (place < 0) {
            next = key;
            break;
          }
        }
      }
    }
    final group = groups[next]!;
    result.add(group.removeLast());
    if (group.isEmpty) groups.remove(next);
    last = next;
    left--;
  }
  return result;
}

/// Places of the same song in a playlist: the one that stays and the others.
typedef Repeated = ({int stays, List<int> leave, bool sameFile});

/// The same song more than once and, with [versions], other recordings of it.
/// Of the same file the first stays; of the recordings, the most played.
List<Repeated> repeatedSongs(
  List<Track?> songs, {
  required int Function(Track) plays,
  bool versions = true,
}) {
  final result = <Repeated>[];
  final byId = <String, List<int>>{};
  for (final (i, track) in songs.indexed) {
    if (track != null) (byId[track.id] ??= []).add(i);
  }
  for (final places in byId.values) {
    if (places.length > 1) {
      result.add((
        stays: places.first,
        leave: places.sublist(1),
        sameFile: true,
      ));
    }
  }
  if (versions) {
    final bySong = <String, List<int>>{};
    for (final places in byId.values) {
      (bySong[songKey(songs[places.first]!)] ??= []).add(places.first);
    }
    for (final places in bySong.values) {
      if (places.length < 2) continue;
      final best = places.reduce(
        (a, b) => plays(songs[b]!) > plays(songs[a]!) ? b : a,
      );
      result.add((
        stays: best,
        leave: [for (final place in places) if (place != best) place],
        sameFile: false,
      ));
    }
  }
  return result..sort((a, b) => a.stays.compareTo(b.stays));
}

/// Playlists one after the other, or one song of each in turn.
List<T> joinLists<T>(
  List<List<T>> lists, {
  bool alternate = false,
  Object? Function(T)? once,
}) {
  final seen = <Object?>{}, result = <T>[];
  void add(T item) {
    if (once != null) {
      final key = once(item);
      if (key != null && !seen.add(key)) return;
    }
    result.add(item);
  }

  if (!alternate) {
    for (final list in lists) {
      list.forEach(add);
    }
    return result;
  }
  final longest = lists.fold(0, (n, list) => max(n, list.length));
  for (var i = 0; i < longest; i++) {
    for (final list in lists) {
      if (i < list.length) add(list[i]);
    }
  }
  return result;
}

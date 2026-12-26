import 'dart:math';

import '../domain/track.dart';
import 'catalog.dart';
import 'playlist_maker.dart';
import 'scrobble_match.dart';

/// A mood: the words the services know it by, the kinds of music that have it
/// and the ones that never do. Kinds as wide as rock or pop say nothing about
/// a mood, and are in neither.
typedef Mood = ({
  Set<String> words,
  Set<String> genres,
  Set<String> against,
});

const _heavy = {
  'metal', 'heavy metal', 'thrash metal', 'death metal', 'black metal',
  'nu metal', 'metalcore', 'hardcore', 'hardcore punk', 'hard rock',
  'grindcore', 'industrial metal', 'power metal', 'progressive metal',
};
const _dancing = {
  'dance', 'dance pop', 'disco', 'house', 'eurodance', 'edm', 'techno',
  'trance', 'funk', 'funk carioca', 'axe', 'forro', 'samba', 'pagode',
  'sertanejo', 'salsa', 'reggaeton', 'cumbia', 'frevo',
};

/// The moods a person can choose, in the order they are shown.
const moods = <String, Mood>{
  'calm': (
    words: {'calm', 'relaxing', 'chill', 'mellow', 'chillout', 'soothing'},
    genres: {
      'bossa nova', 'folk', 'jazz', 'classical', 'ambient', 'acoustic',
      'new age', 'easy listening', 'downtempo', 'soft rock', 'dream pop',
      'indie folk', 'folk rock', 'folk pop', 'lounge', 'chamber pop',
      'singer songwriter', 'trip hop',
    },
    against: {..._heavy, ..._dancing, 'punk', 'punk rock', 'hip hop', 'rap'},
  ),
  'happy': (
    words: {'happy', 'feel good', 'fun', 'cheerful', 'summer'},
    genres: {
      'reggae', 'samba', 'pagode', 'forro', 'axe', 'ska', 'sunshine pop',
      'power pop', 'surf rock', 'doo wop', 'motown', 'bubblegum pop',
      'swing', 'frevo',
    },
    against: {..._heavy, 'gothic rock', 'doom metal', 'classical', 'blues'},
  ),
  'energetic': (
    words: {'energetic', 'workout', 'upbeat', 'motivational', 'uplifting'},
    genres: {
      'punk', 'punk rock', 'pop punk', 'dance', 'electronic', 'hip hop',
      'rap', 'garage rock', 'dance punk', 'dance rock', 'big beat',
      'drum and bass', 'house', 'edm', 'electro', 'hard rock', 'ska punk',
    },
    against: {
      'classical', 'ambient', 'bossa nova', 'new age', 'easy listening',
      'lounge', 'chillout', 'downtempo',
    },
  ),
  'aggressive': (
    words: {'aggressive', 'angry', 'heavy', 'intense'},
    genres: {..._heavy, 'punk', 'punk rock', 'grunge', 'industrial', 'rapcore'},
    against: {
      ..._dancing, 'bossa nova', 'classical', 'jazz', 'folk', 'mpb', 'reggae',
      'gospel', 'christian', 'country', 'soul', 'r&b', 'pop', 'ambient',
    },
  ),
  'focus': (
    words: {'focus', 'study', 'instrumental', 'concentration'},
    genres: {
      'classical', 'soundtrack', 'jazz', 'ambient', 'post rock', 'minimalism',
      'modern classical', 'film score', 'cool jazz', 'new age', 'downtempo',
      'math rock', 'idm', 'score', 'video game music',
    },
    against: {
      ..._heavy, ..._dancing, 'punk', 'punk rock', 'hip hop', 'rap',
      'country',
    },
  ),
  'party': (
    words: {'party', 'danceable', 'club', 'dancing'},
    genres: {..._dancing, 'electropop', 'nu disco', 'synth funk'},
    against: {..._heavy, 'classical', 'ambient', 'folk', 'blues', 'soundtrack'},
  ),
  'romantic': (
    words: {'romantic', 'love', 'love songs', 'sensual', 'ballad'},
    genres: {
      'r&b', 'soul', 'bossa nova', 'quiet storm', 'soft rock', 'neo soul',
      'bolero', 'smooth soul', 'torch song', 'romantic',
    },
    against: {..._heavy, 'punk', 'punk rock', 'rap', 'hip hop', 'soundtrack'},
  ),
  'melancholic': (
    words: {'melancholic', 'sad', 'melancholy', 'dark', 'gloomy'},
    genres: {
      'blues', 'slowcore', 'sadcore', 'gothic rock', 'darkwave', 'post punk',
      'shoegaze', 'emo', 'coldwave', 'dark ambient', 'fado',
    },
    against: {..._dancing, 'reggae', 'ska'},
  ),
};

/// Moods of before, and the one that received each of them.
const _former = {
  'relax': 'calm',
  'chillout': 'calm',
  'sleep': 'calm',
  'meditation': 'calm',
  'dreamy': 'calm',
  'workout': 'energetic',
  'uplifting': 'energetic',
  'study': 'focus',
  'dance': 'party',
  'dark': 'melancholic',
};

/// The mood of now for one that a playlist may have kept from before.
String moodOf(String name) => _former[name] ?? name;

/// Not offered any more, and still known for the playlists made with it.
const Mood _nostalgic = (
  words: {'nostalgic', 'nostalgia'},
  genres: {},
  against: {},
);
Mood moodNamed(String name) =>
    moods[moodOf(name)] ??
    (name == 'nostalgic'
        ? _nostalgic
        : (words: {name}, genres: const {}, against: const {}));

/// Songs of these days are for their days.
const _never = {'holiday', 'christmas', 'natal'};

/// The kinds of music written in one genre: "Forró/Axé" is two of them.
Set<String> genreKinds(String genre) => {
  for (final part in searchKey(genre).split(RegExp(r'[/;,]|\s&\s|\s+e\s+')))
    if (part.trim().replaceAll('-', ' ').replaceAll(RegExp(r'\s+'), ' ')
        case final kind when kind.isNotEmpty)
      kind,
};

/// A song or an artist that the services give a mood to.
typedef MoodTag = ({String title, String artist, bool ofArtist});

enum MoodWhy { none, song, artist, genre, near }

/// Why a song has the mood. [text] is the genre, or the artist it is like.
typedef MoodNote = ({MoodWhy why, String text});

typedef MoodQuestion = ({
  PlaylistRecipe recipe,

  /// What the services say, the most played first.
  List<MoodTag> tags,

  /// Finer genres of some artists ([artistNameKey]).
  Map<String, List<String>> artistGenres,

  /// Artists like the ones that have the mood ([artistNameKey]), with who
  /// each one is like, to fill what is missing.
  Map<String, String> near,
  Set<String> without,
  List<(int, String)> kept,
  int seed,
});

typedef MoodPlaces = ({
  List<String> ids,
  List<PickReason> reasons,
  List<MoodNote> notes,

  /// How many different songs of the library have the mood.
  int fits,
});

/// The songs of the library that have a mood. Runs away from the interface.
MoodPlaces moodPlaces(CatalogIndex index, MoodQuestion question) {
  final recipe = question.recipe, random = Random(question.seed);
  final mood = moodNamed(recipe.values.firstOrNull ?? 'calm');

  String songOf(String artist, String title) =>
      '$artist\u0000${looseTitle(title).base}';
  final songs = <String, int>{}, artists = <String, int>{};
  final songsOf = <String, Set<String>>{};
  for (final (i, tag) in question.tags.indexed) {
    for (final artist in artistKeys([tag.artist])) {
      if (tag.ofArtist) {
        artists.putIfAbsent(artist, () => i);
      } else {
        songs.putIfAbsent(songOf(artist, tag.title), () => i);
        (songsOf[artist] ??= {}).add(looseTitle(tag.title).base);
      }
    }
  }
  // Two songs of the same artist with the mood say it of the artist.
  for (final MapEntry(:key, :value) in songsOf.entries) {
    if (value.length > 1) artists.putIfAbsent(key, () => question.tags.length);
  }

  // The same genres and artists come thousands of times.
  final kinds = <String, Set<String>>{};
  Set<String> kindsOf(String genre) =>
      kinds.putIfAbsent(genre, () => genreKinds(genre));
  final known = <String, Set<String>>{};
  Set<String> keysOf(String artist) =>
      known.putIfAbsent(artist, () => artistKeys([artist]));
  final finer = {
    for (final MapEntry(:key, :value) in question.artistGenres.entries)
      if (value.any((g) => kindsOf(g).any(mood.genres.contains))) key,
  };

  bool against(Track t) => t.genreNames.any(
    (g) => kindsOf(g).any((k) => mood.against.contains(k) || _never.contains(k)),
  );

  /// How well [t] fits, and why; null when it does not.
  (double, MoodNote)? fit(Track t) {
    if (songs.isNotEmpty) {
      for (final artist in t.mainArtists.expand(keysOf)) {
        if (!songsOf.containsKey(artist)) continue;
        if (songs[songOf(artist, t.title)] case final place?) {
          return (
            4 - place / max(1, question.tags.length),
            (why: MoodWhy.song, text: ''),
          );
        }
      }
    }
    if (against(t)) return null;
    final genres = [
      for (final g in t.genreNames)
        if (kindsOf(g).any(mood.genres.contains)) g,
    ];
    final sung =
        t.mainArtists.take(1).expand(keysOf).any(artists.containsKey) ||
        finer.contains(artistNameKey(t.mainArtist));
    if (sung) {
      return (2 + min(genres.length, 2) * .4, (why: MoodWhy.artist, text: ''));
    }
    return genres.isEmpty
        ? null
        : (
            1 + min(genres.length - 1, 2) * .3,
            (why: MoodWhy.genre, text: genres.first),
          );
  }

  final found = <String, (double, MoodNote)>{};
  final byId = index.byId;
  final used = <String>{}, sung = <String>{};
  final stays = <(int, Track)>[];
  for (final (place, id) in question.kept) {
    final track = byId[id];
    if (track == null || !used.add(id)) continue;
    sung.add(songKey(track));
    stays.add((place, track));
    if (fit(track) case final why?) found[id] = why;
  }
  final needed = max(0, recipe.count - stays.length);

  final fitting = <Track>[], nearby = <Track>[], different = <String>{};
  for (final t in index.tracks) {
    if (t.libraryHidden || question.without.contains(t.id)) continue;
    if (fit(t) case final why?) {
      found[t.id] = why;
      fitting.add(t);
      different.add(recipe.oneVersion ? songKey(t) : t.id);
    } else if (question.near[artistNameKey(t.mainArtist)] case final like?
        when !against(t)) {
      found.putIfAbsent(t.id, () => (0, (why: MoodWhy.near, text: like)));
      nearby.add(t);
    }
  }

  List<Track> order(List<Track> tracks) {
    final draw = {for (final t in tracks) t.id: random.nextDouble()};
    int heard(Track t) => switch (recipe.by) {
      PickBy.popular => 0,
      PickBy.mine => -index.plays(t),
      PickBy.discover => min(index.plays(t), 3),
    };
    // Whole steps: a small difference in how well it fits counts less than
    // what the person hears.
    int step(Track t) => found[t.id]!.$1.floor();
    int liked(Track t) => -index.plays(t) - (index.isFavorite(t) ? 5 : 0);
    int studio(Track t) => looseTitle(t.title).kind.isEmpty ? 0 : 1;
    return List.of(tracks)..sort((a, b) {
      for (final result in [
        heard(a).compareTo(heard(b)),
        step(b).compareTo(step(a)),
        studio(a).compareTo(studio(b)),
        if (recipe.by != PickBy.discover) liked(a).compareTo(liked(b)),
        found[b.id]!.$1.compareTo(found[a.id]!.$1),
      ]) {
        if (result != 0) return result;
      }
      return draw[a.id]!.compareTo(draw[b.id]!);
    });
  }

  final picked = <Track>[];
  final many = <String, int>{};
  for (final (i, tracks) in [fitting, nearby].indexed) {
    // What is only similar completes what has the mood, when asked to.
    if (i > 0 && !recipe.near) break;
    final sorted = order(tracks);
    // A light draw among the first ones, so that two lists are not equal.
    final reach = (needed * .6).clamp(2.0, 12.0);
    final place = {
      for (final (n, t) in sorted.indexed) t.id: n + random.nextDouble() * reach,
    };
    sorted.sort((a, b) => place[a.id]!.compareTo(place[b.id]!));
    for (final most in [
      recipe.fewOfSimilar ? PlaylistRecipe.ofSimilar : null,
      null,
    ]) {
      for (final t in sorted) {
        if (picked.length >= needed) break;
        final artist = artistNameKey(t.mainArtist);
        if (most != null && (many[artist] ?? 0) >= most ||
            used.contains(t.id) ||
            recipe.oneVersion && sung.contains(songKey(t))) {
          continue;
        }
        used.add(t.id);
        sung.add(songKey(t));
        many[artist] = (many[artist] ?? 0) + 1;
        picked.add(t);
      }
    }
  }
  final result = List.of(picked);
  stays.sort((a, b) => a.$1.compareTo(b.$1));
  for (final (place, track) in stays) {
    result.insert(place.clamp(0, result.length), track);
  }
  return (
    ids: [for (final t in result) t.id],
    reasons: [
      for (final t in result)
        (rank: 0, plays: index.plays(t), favorite: index.isFavorite(t)),
    ],
    notes: [
      for (final t in result)
        found[t.id]?.$2 ?? (why: MoodWhy.none, text: ''),
    ],
    fits: different.length,
  );
}

import 'dart:math';
import 'dart:typed_data';

import '../domain/track.dart';
import '../persistence/library_store.dart';
import 'catalog.dart';
import 'discover.dart';
import 'mood_playlist.dart';
import 'playlist_maker.dart';

/// A mood on Discover: the songs its button plays, and how many different
/// ones of the library have it.
typedef MoodPick = ({String mood, List<String> ids, int fits});

/// How long the queue of a mood plays.
const moodTime = Duration(minutes: 60);

/// How long [track] plays; the ones without a time count as a usual song.
Duration _lasts(Track track) => track.duration > Duration.zero
    ? track.duration
    : const Duration(minutes: 4);

typedef MomentQuestion = ({
  /// What the services say of each mood, in the order of [moods].
  List<List<MoodTag>> tags,

  /// Finer genres of some artists ([artistNameKey]).
  Map<String, List<String>> artistGenres,
});

/// The different songs of each mood, by their places in the library. Runs
/// away from the interface, and reads the library only once for all.
List<Uint32List> moodSongs(CatalogIndex index, MomentQuestion question) {
  final reader = MoodReader();
  return [
    for (final (i, mood) in moods.values.indexed)
      _songsOf(
        index.tracks,
        MoodJudge(mood, question.tags[i], question.artistGenres, reader),
      ),
  ];
}

Uint32List _songsOf(List<Track> tracks, MoodJudge judge) {
  final reader = judge.reader;
  // One of each song, rather the one of the studio.
  final songs = <String, int>{};
  for (final (i, track) in tracks.indexed) {
    if (track.libraryHidden || judge.fit(track) == null) continue;
    final key = reader.songOf(track), other = songs[key];
    if (other == null ||
        reader.titleOf(tracks[other].title).kind.isNotEmpty &&
            reader.titleOf(track.title).kind.isEmpty) {
      songs[key] = i;
    }
  }
  return Uint32List.fromList(songs.values.toList());
}

/// An hour of each mood, drawn among all of its [songs].
List<MoodPick> drawMoments(
  List<Track> tracks,
  List<Uint32List> songs, {
  required int seed,
  Set<String> without = const {},
}) => [
  for (final (i, mood) in moods.keys.indexed)
    _hour(mood, tracks, songs[i], without, Random(seed + i)),
];

MoodPick _hour(
  String name,
  List<Track> tracks,
  Uint32List songs,
  Set<String> without,
  Random random,
) {
  final all = [
    for (final place in songs)
      if (place < tracks.length && !without.contains(tracks[place].id))
        tracks[place],
  ]..shuffle(random);
  const most = Duration(minutes: 2);
  final picked = <Track>{}, many = <String, int>{};
  var time = Duration.zero;
  // A few of each artist, and no whole concert in one song; only when that
  // does not fill the hour, the others.
  for (final strict in [true, false]) {
    for (final track in all) {
      if (time >= moodTime - most) break;
      final lasts = _lasts(track);
      if (time + lasts > moodTime + most ||
          strict && lasts > const Duration(minutes: 12) ||
          picked.contains(track)) {
        continue;
      }
      final artist = artistNameKey(track.mainArtist);
      if (strict && (many[artist] ?? 0) >= PlaylistRecipe.ofSimilar) continue;
      picked.add(track);
      many[artist] = (many[artist] ?? 0) + 1;
      time += lasts;
    }
  }
  return (mood: name, ids: [for (final t in picked) t.id], fits: all.length);
}

/// A mood with fewer songs than this says little, and is left out.
const moodLeast = 15;

/// The moods worth showing. One alone is not a choice.
List<MoodPick> shownMoods(List<MoodPick> all) {
  final shown = [
    for (final pick in all)
      if (pick.fits >= moodLeast && pick.ids.isNotEmpty) pick,
  ];
  return shown.length < 2 ? const [] : shown;
}

/// [found] with the moods the services know more songs of; the others stay
/// as they were on the screen.
List<MoodPick> widerMoods(List<MoodPick> found, List<MoodPick> more) => [
  for (final (i, pick) in more.indexed)
    i < found.length && found[i].fits >= pick.fits ? found[i] : pick,
];

/// Keeps the moods while the app is open, as the mixes of Home: others come
/// when it is opened again, on another day or with the button of the page.
class MomentMemory {
  const MomentMemory(this.store, {this.offline = false});
  final LibraryStore store;
  final bool offline;
  String get _read => offline ? 'discover.moods.offline' : 'discover.moods';

  static int seed() => Random().nextInt(1 << 30);

  /// What is known already, for the first frame of the page.
  List<MoodPick>? peek(DateTime now, int songs) {
    final kept = store.moments.peek<(String, int, List<MoodPick>)>(_read);
    return kept != null &&
            kept.$1 == DiscoverMemory.day(now) &&
            _fits(kept.$2, songs)
        ? kept.$3
        : null;
  }

  static bool _fits(int before, int songs) =>
      (before - songs).abs() <= max(20, songs * .03);

  void save(DateTime now, int songs, List<MoodPick> value) =>
      store.moments.put(_read, (DiscoverMemory.day(now), songs, value));
}

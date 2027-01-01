import 'dart:convert';
import 'dart:math';

import '../persistence/library_store.dart';
import 'discover.dart';

/// A mood on Discover: the songs its button plays, and how many different
/// ones of the library have it.
typedef MoodPick = ({String mood, List<String> ids, int fits});

/// How many songs the button of a mood plays.
const moodSongs = 30;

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

/// Keeps the moods of the day, as [DiscoverMemory] keeps the page.
class MomentMemory {
  const MomentMemory(this.store, {this.offline = false});
  final LibraryStore store;
  final bool offline;
  String get _read => offline ? 'discover.moods.offline' : 'discover.moods';

  /// The same moods all day; others the next.
  static int seed(DateTime now) =>
      now.year * 10000 + now.month * 100 + now.day;

  Future<void> _table() => store.database.execute(
    'CREATE TABLE IF NOT EXISTS discover_moods(id INTEGER PRIMARY KEY CHECK(id=1),day TEXT NOT NULL,songs INTEGER NOT NULL,body TEXT NOT NULL)',
  );

  /// What is already in memory, for the first frame of the page.
  List<MoodPick>? peek(DateTime now, int songs) {
    final kept = store.remembered.peek<(String, int, List<MoodPick>)>(_read);
    return kept != null &&
            kept.$1 == DiscoverMemory.day(now) &&
            _fits(kept.$2, songs)
        ? kept.$3
        : null;
  }

  static bool _fits(int before, int songs) =>
      (before - songs).abs() <= max(20, songs * .03);

  Future<List<MoodPick>?> load(DateTime now, int songs) async {
    final known = peek(now, songs);
    if (known != null || offline) return known;
    try {
      await _table();
      final row = (await store.database.query('discover_moods')).firstOrNull;
      if (row == null ||
          row['day'] != DiscoverMemory.day(now) ||
          !_fits(row['songs'] as int, songs)) {
        return null;
      }
      final value = <MoodPick>[
        for (final pick in jsonDecode(row['body'] as String) as List)
          (
            mood: (pick as Map)['mood'] as String,
            ids: (pick['ids'] as List).cast<String>(),
            fits: pick['fits'] as int,
          ),
      ];
      store.remembered.put(_read, (DiscoverMemory.day(now), songs, value));
      return value;
    } catch (_) {
      return null; // Worked out again.
    }
  }

  Future<void> save(DateTime now, int songs, List<MoodPick> value) async {
    store.remembered.put(_read, (DiscoverMemory.day(now), songs, value));
    if (offline) return;
    await _table();
    await store.database.rawInsert(
      'INSERT OR REPLACE INTO discover_moods(id,day,songs,body) VALUES(1,?,?,?)',
      [
        DiscoverMemory.day(now),
        songs,
        jsonEncode([
          for (final pick in value)
            {'mood': pick.mood, 'ids': pick.ids, 'fits': pick.fits},
        ]),
      ],
    );
  }
}

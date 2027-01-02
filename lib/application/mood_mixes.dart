import 'package:flutter/foundation.dart';

import '../domain/track.dart';
import '../library/library_desk.dart';
import '../library/moment_moods.dart';
import '../persistence/library_store.dart';
import 'playlist_workshop.dart';

typedef MomentMaker =
    Future<List<MoodPick>> Function({
      required int seed,
      bool Function()? ahead,
    });

/// The moods as mixes of "Made for you", the same on Home and in Discover.
/// Like the other mixes, they stay while the app is open and others come when
/// it is opened again, on another day or when the page is made again.
class MoodMixes extends ChangeNotifier {
  MoodMixes({
    required this.store,
    required this.tracks,
    required this.make,
    required this.offline,
    this.clock = DateTime.now,
  });
  final LibraryStore store;
  final List<Track> Function() tracks;
  final MomentMaker make;
  final bool Function() offline;
  final DateTime Function() clock;

  /// The one of the open app.
  static MoodMixes? shared;

  /// By the name of each mix; empty until they are known.
  Map<String, List<Track>> now = const {};

  Future<Map<String, List<Track>>>? _job;
  bool _wanted = false, _closed = false;

  /// With [fresh], others are drawn. With [ahead], nobody waits for them yet.
  Future<Map<String, List<Track>>> read({
    bool fresh = false,
    bool ahead = false,
  }) {
    if (!ahead) {
      _wanted = true;
      LibraryDesk.shared.hurry(PlaylistWorkshop.moodsName);
    }
    final running = _job;
    if (running != null) return running;
    late final Future<Map<String, List<Track>>> job;
    job = _read(fresh).whenComplete(() {
      if (identical(_job, job)) _job = null;
      _wanted = false;
    });
    return _job = job;
  }

  Future<Map<String, List<Track>>> _read(bool fresh) async {
    try {
      final byId = {
        for (final track in tracks())
          if (!track.libraryHidden) track.id: track,
      };
      if (byId.isEmpty) return now;
      final memory = MomentMemory(store, offline: offline()), day = clock();
      var picks = fresh ? null : memory.peek(day, byId.length);
      if (picks == null) {
        picks = await make(seed: MomentMemory.seed(), ahead: () => !_wanted);
        memory.save(day, byId.length, picks);
      }
      final found = {
        for (final pick in shownMoods(picks))
          '$moodMix${pick.mood}': [for (final id in pick.ids) ?byId[id]],
      }..removeWhere((_, songs) => songs.isEmpty);
      if (!_closed && !_same(found)) {
        now = found;
        notifyListeners();
      }
    } catch (_) {
      // The other mixes do not depend on them.
    }
    return now;
  }

  bool _same(Map<String, List<Track>> found) =>
      found.length == now.length &&
      found.entries.every((e) => listEquals(now[e.key], e.value));

  @override
  void dispose() {
    _closed = true;
    super.dispose();
  }
}

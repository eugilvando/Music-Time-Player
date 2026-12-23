import 'package:flutter/foundation.dart';

import '../domain/track.dart';
import '../infrastructure/lastfm.dart';
import '../persistence/library_store.dart';
import 'community_data.dart';
import 'lastfm_profile.dart';

typedef PersonalTopSource = ({
  DataSource source,
  Future<List<LastFmTrack>> Function() load,
});

/// The user's own most played tracks, from one place at a time: the prioritised
/// service, then the other, then the plays recorded by the app. Counts from
/// different places are never added together.
Future<List<Track>> personalTopMix({
  required LibraryStore store,
  required List<Track> tracks,
  required bool month,
  required List<PersonalTopSource> sources,
  required DataSource priority,
}) async {
  final byId = {for (final t in tracks) t.id: t};
  for (final source in [
    ...sources.where((s) => s.source == priority),
    ...sources.where((s) => s.source != priority),
  ]) {
    try {
      final remote = await source.load();
      if (remote.isEmpty) continue;
      final report = await compute(matchLastFmProfile, (remote, tracks));
      final used = <String>{};
      final found = [
        for (final id in report.ids)
          if (byId[id] != null && used.add(id)) byId[id]!,
      ];
      if (found.isNotEmpty) return found;
    } catch (_) {
      // Missing data or an unavailable service: try the next one.
    }
  }
  final since = DateTime.now().toUtc().subtract(const Duration(days: 30));
  final rows = await store.database.rawQuery(
    'SELECT track_id, COUNT(*) AS total, MAX(started_at) AS latest FROM all_plays'
    '${month ? ' WHERE started_at>=?' : ''}'
    ' GROUP BY track_id ORDER BY total DESC, latest DESC',
    [if (month) since.toIso8601String()],
  );
  return [
    for (final row in rows)
      if (byId[row['track_id']] != null) byId[row['track_id']]!,
  ];
}

import 'dart:convert';
import 'dart:math' as math;

import '../persistence/library_store.dart';
import 'catalog.dart';
import 'catalog_query.dart';

/// Uses the persistent catalog index; never reads audio or cover blobs.
final _indexes = Expando<_LocalSimilarityIndex>();

class _ArtistProfile {
  int tracks = 0;
  double? year;
  final genres = <String, int>{};
}

class _LocalSimilarityIndex {
  Future<void>? ready;

  /// Genre profile of every visible artist, for one catalog generation.
  Map<String, _ArtistProfile>? profiles;
  int profileGeneration = -1;
  int generation = -1;
  final results = <String, List<String>>{};
  final jobs = <String, Future<List<String>>>{};
  Future<void> setup(LibraryStore store) => ready ??= _setup(store);
  Future<void> _setup(LibraryStore store) async {
    final db = store.database;
    await db.execute(
      'CREATE TABLE IF NOT EXISTS local_similarity_revision(id INTEGER PRIMARY KEY CHECK(id=1),generation INTEGER NOT NULL)',
    );
    await db.execute(
      'INSERT OR IGNORE INTO local_similarity_revision VALUES(1,0)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS local_similarity_results(cache_key TEXT PRIMARY KEY,generation INTEGER NOT NULL,payload TEXT NOT NULL,updated_at INTEGER NOT NULL)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS playlist_entries_track_idx ON playlist_entries(track_id,playlist_id)',
    );
    for (final table in [
      'catalog_search',
      'playlist_entries',
      'favorites',
      'local_sources',
      'local_source_tracks',
      'cloud_sources',
      'tracks',
    ]) {
      for (final event in ['INSERT', 'UPDATE', 'DELETE']) {
        await db.execute(
          'CREATE TRIGGER IF NOT EXISTS local_similarity_${table}_$event AFTER $event ON $table BEGIN UPDATE local_similarity_revision SET generation=generation+1 WHERE id=1; END',
        );
      }
    }
  }
}

Future<List<String>> localSimilarArtists(
  LibraryStore store,
  String artist, {
  List<String> additionalGenres = const [],
}) async {
  final index = _indexes[store] ??= _LocalSimilarityIndex();
  await index.setup(store);
  final revision =
      (await store.database.query('local_similarity_revision'))
              .single['generation']
          as int;
  if (index.generation != revision) {
    index.generation = revision;
    index.results.clear();
  }
  final key = artistNameKey(artist);
  final cacheKey = '$key|${jsonEncode(additionalGenres)}';
  final saved = index.results.remove(cacheKey);
  if (saved != null) {
    index.results[cacheKey] = saved;
    return List.of(saved);
  }
  final jobKey = '$revision:$cacheKey';
  return List.of(
    await index.jobs.putIfAbsent(
      jobKey,
      () =>
          _loadSimilar(
            store,
            index,
            key,
            cacheKey,
            revision,
            additionalGenres,
          ).whenComplete(() {
            index.jobs.remove(jobKey);
          }),
    ),
  );
}

Future<List<String>> _loadSimilar(
  LibraryStore store,
  _LocalSimilarityIndex index,
  String key,
  String cacheKey,
  int revision,
  List<String> additionalGenres,
) async {
  final persisted = await store.database.query(
    'local_similarity_results',
    columns: ['payload'],
    where: 'cache_key=? AND generation=?',
    whereArgs: [cacheKey, revision],
  );
  if (persisted.isNotEmpty) {
    try {
      return (jsonDecode(persisted.single['payload'] as String) as List)
          .cast<String>();
    } catch (_) {
      /* Rebuild an invalid optional cache. */
    }
  }
  final result = await _rankSimilar(store, index, revision, key, additionalGenres);
  await store.database.rawInsert(
    'INSERT OR REPLACE INTO local_similarity_results VALUES(?,?,?,?)',
    [
      cacheKey,
      revision,
      jsonEncode(result),
      DateTime.now().millisecondsSinceEpoch,
    ],
  );
  await store.database.execute(
    'DELETE FROM local_similarity_results WHERE cache_key NOT IN (SELECT cache_key FROM local_similarity_results ORDER BY updated_at DESC LIMIT 100)',
  );
  // A library edit while the query was running must not populate a newer cache.
  if (index.generation == revision) index.results[cacheKey] = result;
  if (index.results.length > 100) {
    index.results.remove(index.results.keys.first);
  }
  return List.of(result);
}

const _visibleTracks = """
  WITH visible AS MATERIALIZED (
    SELECT c.* FROM tracks t INDEXED BY tracks_catalog_read_idx
    JOIN catalog_search c ON c.track_id=t.id WHERE %s
  )""";

Future<Map<String, _ArtistProfile>> _profiles(
  LibraryStore store,
  _LocalSimilarityIndex index,
  int revision,
) async {
  if (index.profiles != null && index.profileGeneration == revision) {
    return index.profiles!;
  }
  final visible = _visibleTracks.replaceFirst('%s', catalogVisibility('t'));
  final profiles = <String, _ArtistProfile>{};
  for (final row in await store.database.rawQuery(
    "$visible SELECT a.value AS artist,count(*) AS n,avg(CASE WHEN c.year>0 THEN c.year END) AS year FROM visible c,json_each(c.artists) a WHERE a.value!='' GROUP BY a.value",
  )) {
    profiles[row['artist'] as String] = _ArtistProfile()
      ..tracks = row['n'] as int
      ..year = (row['year'] as num?)?.toDouble();
  }
  for (final row in await store.database.rawQuery(
    "$visible SELECT a.value AS artist,lower(trim(g.value)) AS genre,count(*) AS n FROM visible c,json_each(c.artists) a,json_each(c.genres) g WHERE a.value!='' AND trim(g.value)!='' GROUP BY 1,2",
  )) {
    profiles[row['artist'] as String]?.genres[row['genre'] as String] =
        row['n'] as int;
  }
  index
    ..profiles = profiles
    ..profileGeneration = revision;
  return profiles;
}

/// Ranks library artists by how much of the seed's genre profile they share.
/// Rare genres weigh more than broad ones such as "rock", so a single broad
/// genre in common is not enough; small playlists shared with the seed add
/// a strong signal of their own.
Future<List<String>> _rankSimilar(
  LibraryStore store,
  _LocalSimilarityIndex index,
  int revision,
  String key,
  List<String> additionalGenres,
) async {
  final profiles = await _profiles(store, index, revision);
  final seed = profiles[key];
  final seedGenres = <String, double>{};
  if (seed != null && seed.tracks > 0) {
    for (final entry in seed.genres.entries) {
      seedGenres[entry.key] = entry.value / seed.tracks;
    }
  }
  for (final genre in additionalGenres) {
    final g = genre.trim().toLowerCase();
    if (g.isNotEmpty) seedGenres[g] = seedGenres[g] ?? .5;
  }
  final documents = <String, int>{};
  for (final profile in profiles.values) {
    for (final genre in profile.genres.keys) {
      documents[genre] = (documents[genre] ?? 0) + 1;
    }
  }
  final total = profiles.length.clamp(1, 1 << 30);
  double weight(String genre) =>
      math.log(1 + total / (documents[genre] ?? 1));
  final seedMass = seedGenres.entries.fold<double>(
    0,
    (sum, e) => sum + e.value * weight(e.key),
  );
  final visible = _visibleTracks.replaceFirst('%s', catalogVisibility('t'));
  final playlists = <String, double>{};
  for (final row in await store.database.rawQuery(
    """
    $visible, seed_lists AS (
      SELECT DISTINCT e.playlist_id FROM playlist_entries e
      JOIN visible s ON s.track_id=e.track_id, json_each(s.artists) sa
      WHERE sa.value=?
    ), sizes AS (
      SELECT playlist_id,count(*) AS size FROM playlist_entries
      WHERE playlist_id IN (SELECT playlist_id FROM seed_lists) GROUP BY playlist_id
    )
    SELECT a.value AS artist,sum(1.0/max(1,s.size)) AS share,
      max(s.size) AS largest,count(DISTINCT e.playlist_id) AS lists
    FROM playlist_entries e JOIN sizes s ON s.playlist_id=e.playlist_id
    JOIN visible c ON c.track_id=e.track_id, json_each(c.artists) a
    WHERE a.value!=? GROUP BY a.value
    """,
    [key, key],
  )) {
    final lists = row['lists'] as int;
    final largest = (row['largest'] as num).toDouble();
    playlists[row['artist'] as String] = math.min(
      .9,
      lists / math.sqrt(math.max(2, largest)),
    );
  }
  final scores = <String, double>{};
  for (final entry in profiles.entries) {
    if (entry.key == key) continue;
    final profile = entry.value;
    var genre = 0.0;
    if (seedMass > 0 && profile.tracks > 0) {
      for (final g in seedGenres.entries) {
        final share = (profile.genres[g.key] ?? 0) / profile.tracks;
        if (share > 0) genre += math.min(g.value, share) * weight(g.key);
      }
      genre /= seedMass;
    }
    final affinity = playlists[entry.key] ?? 0;
    if (genre < .35 && affinity < .25) continue;
    final era =
        seed?.year != null &&
            profile.year != null &&
            (seed!.year! - profile.year!).abs() <= 10
        ? .05
        : 0.0;
    scores[entry.key] = genre + affinity + era;
  }
  final ranked = scores.keys.toList()
    ..sort((a, b) {
      final byScore = scores[b]!.compareTo(scores[a]!);
      if (byScore != 0) return byScore;
      return profiles[b]!.tracks.compareTo(profiles[a]!.tracks);
    });
  return ranked.take(60).toList();
}

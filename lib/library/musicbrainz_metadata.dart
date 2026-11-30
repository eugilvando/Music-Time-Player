import 'dart:convert';

import '../infrastructure/brainz.dart';
import '../persistence/library_store.dart';
import 'catalog.dart';

class MusicBrainzMetadata {
  MusicBrainzMetadata(
    this.store,
    this.transport,
    this.enabled, {
    this.idsEnabled,
    this.retryDelay = const Duration(seconds: 2),
  });
  final LibraryStore store;
  final BrainzTransport transport;
  final bool Function() enabled;

  /// Identity lookups needed by a recommendation source, which may be allowed
  /// while the genre option is off.
  final bool Function()? idsEnabled;
  final Duration retryDelay;
  final _jobs = <String, Future<List<String>>>{};
  final _idJobs = <String, Future<String?>>{};
  Future<List<String>> artistGenres(String artist) => _jobs.putIfAbsent(
    artistNameKey(artist),
    () => _load(artist).whenComplete(() {
      _jobs.remove(artistNameKey(artist));
    }),
  );

  /// The MusicBrainz identifier of an artist, only when one artist matches the
  /// name exactly. Null means unknown or ambiguous; a failed query throws, so
  /// it is never remembered as "unknown".
  Future<String?> artistMbid(String artist) => _idJobs.putIfAbsent(
    artistNameKey(artist),
    () => _loadId(artist).whenComplete(() {
      _idJobs.remove(artistNameKey(artist));
    }),
  );

  Future<String?> _loadId(String artist) async {
    await _artistSchema();
    await store.database.execute(
      'CREATE TABLE IF NOT EXISTS musicbrainz_artist_id_cache(artist TEXT PRIMARY KEY,mbid TEXT,updated_at INTEGER NOT NULL)',
    );
    final key = artistNameKey(artist);
    final known = await store.database.query(
      'musicbrainz_artist_cache',
      columns: ['mbid'],
      where: 'artist=? AND mbid IS NOT NULL',
      whereArgs: [key],
    );
    if (known.isNotEmpty) return known.first['mbid'] as String;
    final rows = await store.database.query(
      'musicbrainz_artist_id_cache',
      where: 'artist=?',
      whereArgs: [key],
    );
    final cached = rows.isEmpty ? null : rows.first['mbid'] as String?;
    if (rows.isNotEmpty) {
      final age =
          DateTime.now().millisecondsSinceEpoch -
          (rows.first['updated_at'] as int);
      final limit = Duration(days: cached == null ? 7 : 30).inMilliseconds;
      if (age < limit) return cached;
    }
    if (!(idsEnabled?.call() ?? enabled())) {
      if (rows.isNotEmpty) return cached;
      throw const BrainzFailure(0);
    }
    try {
      final matches = await _matches(artist, matchKey);
      final id = matches.length == 1 ? matches.single['id'] as String : null;
      await store.database.rawInsert(
        'INSERT OR REPLACE INTO musicbrainz_artist_id_cache VALUES(?,?,?)',
        [key, id, DateTime.now().millisecondsSinceEpoch],
      );
      return id;
    } catch (_) {
      if (cached != null) return cached;
      rethrow;
    }
  }

  /// Quoted search, followed by exact normalized name and score checks. The
  /// public server often answers 503 when busy, so that one is repeated.
  Future<List<Map>> _matches(
    String artist,
    String Function(String) normalize,
  ) async {
    final escaped = artist.replaceAll(r'\', r'\\').replaceAll('"', r'\"');
    for (var attempt = 1; ; attempt++) {
      try {
        final result = await transport.request(
          '/ws/2/artist/',
          query: {'query': 'artist:"$escaped"', 'fmt': 'json', 'limit': '10'},
        );
        final key = normalize(artist);
        return (result['artists'] as List? ?? [])
            .whereType<Map>()
            .where(
              (r) =>
                  normalize('${r['name']}') == key &&
                  int.tryParse('${r['score']}') == 100,
            )
            .toList();
      } on BrainzFailure catch (error) {
        if (error.code != 503 || attempt >= 3) rethrow;
        await Future<void>.delayed(retryDelay * attempt);
      }
    }
  }

  Future<void> _artistSchema() => store.database.execute(
    'CREATE TABLE IF NOT EXISTS musicbrainz_artist_cache(artist TEXT PRIMARY KEY,mbid TEXT,genres TEXT NOT NULL,updated_at INTEGER NOT NULL)',
  );

  Future<List<String>> _load(String artist) async {
    await _artistSchema();
    final key = artistNameKey(artist);
    final rows = await store.database.query(
      'musicbrainz_artist_cache',
      where: 'artist=?',
      whereArgs: [key],
    );
    final cached = rows.isEmpty
        ? <String>[]
        : (jsonDecode(rows.first['genres'] as String) as List).cast<String>();
    if (!enabled() ||
        rows.isNotEmpty &&
            DateTime.now().millisecondsSinceEpoch -
                    (rows.first['updated_at'] as int) <
                const Duration(days: 30).inMilliseconds) {
      return cached;
    }
    try {
      final matches = await _matches(artist, artistNameKey);
      String? id;
      var genres = <String>[];
      if (matches.length == 1) {
        id = matches.single['id'] as String;
        final detail = await transport.request(
          '/ws/2/artist/$id',
          query: {'fmt': 'json', 'inc': 'genres'},
        );
        genres = (detail['genres'] as List? ?? [])
            .whereType<Map>()
            .map((g) => '${g['name']}')
            .where((g) => g.isNotEmpty)
            .toList();
      }
      await store.database.rawInsert(
        'INSERT OR REPLACE INTO musicbrainz_artist_cache VALUES(?,?,?,?)',
        [key, id, jsonEncode(genres), DateTime.now().millisecondsSinceEpoch],
      );
      return genres;
    } catch (_) {
      return cached;
    }
  }
}

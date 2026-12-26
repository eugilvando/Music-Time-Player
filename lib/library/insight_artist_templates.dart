import 'artist_ranking.dart';

import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../domain/track.dart';
import '../infrastructure/lastfm.dart';
import '../persistence/library_store.dart';
import 'artist_similarity.dart';
import 'catalog.dart';
import 'community_data.dart';
import 'lastfm_profile.dart';
import 'listening_insights.dart';
import 'm3u8.dart';
import 'mood_playlist.dart' show MoodTag, moodNamed, moodOf;
import 'ranked_radio.dart';

PlaylistImportReport artistPeriodPlaylist(
  (ListeningReport, List<Track>, String, int) work,
) => matchLastFmProfile((
  work.$1.tracks
      .where((r) => artistNameKey(r.artist) == artistNameKey(work.$3))
      .take(work.$4)
      .map((r) => LastFmTrack(r.title, r.artist, r.album, null))
      .toList(),
  work.$2,
));

class InsightArtistTemplates {
  InsightArtistTemplates(this.store, this.api, {this.community});
  final LibraryStore store;
  final Future<LastFmClient> Function() api;
  final CommunityData? community;
  late final similarity = ArtistSimilarity(store, api, community: community);
  DataSource get _priority => community?.priority() ?? DataSource.lastfm;

  /// Artist rankings of every available source, prioritised service first.
  /// A source without data or with an error is left out.
  Future<List<SourceList<LastFmTrack>>> artistRankings(
    String artist, {
    bool offline = false,
    bool refresh = false,
  }) async {
    Future<SourceList<LastFmTrack>> safe(
      DataSource source,
      Future<List<LastFmTrack>> Function() load,
    ) async {
      try {
        return (source: source, values: await load());
      } catch (_) {
        // Missing key, no saved copy or network failure: others still apply.
        return (source: source, values: <LastFmTrack>[]);
      }
    }

    final lists = await Future.wait([
      safe(
        DataSource.lastfm,
        () => topTracks(artist, offline: offline, refresh: refresh),
      ),
      for (final s in community?.artistTop ?? const <ArtistTopSource>[])
        if (s.enabled)
          safe(
            s.source,
            () => s.artistTop(artist, offline: offline, refresh: refresh),
          ),
    ]);
    return bySourcePriority(lists, _priority);
  }

  static String _trackKey(LastFmTrack t) =>
      '${matchKey(t.artist)}\u0000${matchKey(t.title)}';

  /// Only the titles of the ranking of an artist, the first ones first.
  Future<List<String>> topTitles(String artist, {bool offline = false}) async =>
      [
        for (final track in mergeSources(
          await artistRankings(artist, offline: offline),
          _trackKey,
        ).take(200))
          if (artistNameKey(track.artist) == artistNameKey(artist)) track.title,
      ];

  /// [topTitles] of several artists, by [artistNameKey]; the ones without a
  /// ranking are left out.
  Future<Map<String, List<String>>> topTitlesOf(
    List<String> artists, {
    bool offline = false,
  }) async {
    final lists = await Future.wait([
      for (final artist in artists)
        topTitles(artist, offline: offline).catchError(
          (Object _) => <String>[],
        ),
    ]);
    return {
      for (final (i, artist) in artists.indexed)
        if (lists[i].isNotEmpty) artistNameKey(artist): lists[i],
    };
  }

  Future<ArtistRankedTracks> rankedArtist(
    String artist,
    List<Track> eligible,
    int limit, {
    bool offline = false,
    bool refresh = false,
  }) async {
    final stats = await store.listeningStats();
    final lists = await artistRankings(
      artist,
      offline: offline,
      refresh: refresh,
    );
    // With no ranking at all, actual local plays order the selection.
    final result = rankArtistTracks(
      artist: artist,
      eligible: eligible,
      stats: stats,
      ranking: mergeSources(lists, _trackKey),
      limit: limit,
    );
    // Name only the services that placed one of the matched tracks.
    final used = <DataSource>[];
    for (final track in result.tracks.take(result.remoteMatches)) {
      final title = matchKey(track.title);
      for (final list in lists) {
        if (list.values.any((r) => matchKey(r.title) == title)) {
          used.add(list.source);
          break;
        }
      }
    }
    return (
      tracks: result.tracks,
      remoteMatches: result.remoteMatches,
      source: sourceNames(used),
    );
  }

  Future<PlaylistImportReport> prepare({
    required String criterion,
    required String artist,
    required ListeningReport report,
    required List<Track> catalog,
    required int limit,
    bool offline = false,
    void Function(String source)? onSource,
  }) async {
    if (artist.trim().isEmpty ||
        limit < 1 ||
        limit > 100 ||
        !{'artist_period', 'artist_radio', 'artist_top'}.contains(criterion)) {
      throw ArgumentError('Invalid artist selection');
    }
    if (criterion == 'artist_period') {
      return compute(artistPeriodPlaylist, (report, catalog, artist, limit));
    }
    if (criterion == 'artist_radio') {
      final similar = (await similarity.nearest(artist, offline: offline)).names;
      if (similar.isEmpty) throw StateError('No known similar artists');
      final made = await compute(prepareRankedRadio, (
        work: (
          tracks: catalog,
          artist: artist,
          count: limit,
          radio: true,
          local: false,
          similar: similar,
        ),
        seeds: const <Track>[],
        known: (
          rankings: await topTitlesOf([
            artist,
            ...similar.take(radioArtists),
          ], offline: offline),
          stats: await store.listeningStats(),
          favorites: await store.favoriteIds(),
        ),
        seed: Random().nextInt(1 << 30),
      ));
      if (made.fallbackMix || made.tracks.isEmpty) {
        throw StateError('No known similar artists');
      }
      return _report(made.tracks);
    }
    final lists = await artistRankings(artist, offline: offline);
    final top = mergeSources(lists, _trackKey);
    final matched = await compute(matchLastFmProfile, (top, catalog));
    final found = matched.entries
        .where((e) => e.candidates.isNotEmpty)
        .take(limit)
        .toList();
    if (found.isNotEmpty) {
      onSource?.call(sourceNames(lists.map((l) => l.source)));
      return PlaylistImportReport(found);
    }
    // No usable ranking: this artist's tracks by local plays.
    onSource?.call('');
    final local = rankArtistTracks(
      artist: artist,
      eligible: catalog,
      stats: await store.listeningStats(),
      limit: limit,
    ).tracks;
    if (local.isEmpty) throw StateError('No tracks for this artist');
    return _report(local);
  }

  static PlaylistImportReport _report(List<Track> tracks) =>
      PlaylistImportReport([
        for (var i = 0; i < tracks.length; i++)
          PlaylistImportEntry(
            i + 1,
            tracks[i].id,
            [tracks[i].id],
            [],
            title: tracks[i].title,
            artist: tracks[i].artist,
          ),
      ]);

  /// What the services say of a mood, the most played first: by its words and
  /// by the kinds of music that have it. A service that fails is left out.
  Future<List<MoodTag>> moodTags(String name, {required bool offline}) async {
    final mood = moodNamed(name), key = moodOf(name);
    Future<List<MoodTag>> safe(Future<List<MoodTag>> Function() load) async {
      try {
        return await load();
      } catch (_) {
        return const [];
      }
    }

    final lists = await Future.wait([
      for (final word in mood.words.take(3))
        safe(
          () async => [
            for (final t in await _loadTopTracks(
              word,
              offline: offline,
              tag: true,
            ))
              (title: t.title, artist: t.artist, ofArtist: false),
          ],
        ),
      for (final s in community?.tags ?? const <TagTopSource>[])
        if (s.enabled) ...[
          safe(() => s.tagged(key, mood.words, offline: offline)),
          // By a kind of music, what is said is of the artist.
          if (mood.genres.isNotEmpty)
            safe(
              () async => [
                for (final t in await s.tagged(
                  '$key.genres',
                  mood.genres,
                  offline: offline,
                ))
                  (title: t.title, artist: t.artist, ofArtist: true),
              ],
            ),
        ],
    ]);
    return [for (final list in lists) ...list];
  }

  /// Finer genres already known of the artists; nothing is asked for.
  Future<Map<String, List<String>>> artistGenres() async {
    try {
      return {
        for (final row in await store.database.query(
          'musicbrainz_artist_cache',
          columns: ['artist', 'genres'],
        ))
          '${row['artist']}': (jsonDecode('${row['genres']}') as List)
              .map((g) => '$g')
              .toList(),
      };
    } catch (_) {
      // The table is only there after the first question to MusicBrainz.
      return const {};
    }
  }

  final _topJobs = <String, Future<List<LastFmTrack>>>{};
  Future<List<LastFmTrack>> topTracks(
    String artist, {
    bool offline = false,
    bool refresh = false,
  }) {
    final key = '${artistNameKey(artist)}|$offline|$refresh';
    return _topJobs.putIfAbsent(
      key,
      () => _loadTopTracks(artist, offline: offline, refresh: refresh)
          .whenComplete(() {
            _topJobs.remove(key);
          }),
    );
  }

  Future<List<LastFmTrack>> _loadTopTracks(
    String artist, {
    bool offline = false,
    bool tag = false,
    bool refresh = false,
  }) async {
    await store.database.execute(
      'CREATE TABLE IF NOT EXISTS lastfm_profile_cache(user TEXT NOT NULL,kind TEXT NOT NULL,payload TEXT NOT NULL,updated_at TEXT NOT NULL,PRIMARY KEY(user,kind))',
    );
    final kind = tag ? 'tag.top.v1' : 'artist.top.v1';
    final key = artistNameKey(artist);
    final rows = await store.database.query(
      'lastfm_profile_cache',
      where: 'user=? AND kind=?',
      whereArgs: [key, kind],
    );
    final old = rows.firstOrNull;
    final fresh =
        old != null &&
        DateTime.now().toUtc().difference(
              DateTime.parse(old['updated_at'] as String),
            ) <
            const Duration(days: 7);
    Map<String, dynamic>? body;
    if (offline || (fresh && !refresh)) {
      if (old != null) {
        body = jsonDecode(old['payload'] as String) as Map<String, dynamic>;
      }
    } else {
      try {
        body = await (await api())
            .readProfile(tag ? 'tag.getTopTracks' : 'artist.getTopTracks', {
              (tag ? 'tag' : 'artist'): artist,
              'limit': '200',
              if (!tag) 'autocorrect': '0',
            })
            .timeout(const Duration(seconds: 10));
        await store.database.insert('lastfm_profile_cache', {
          'user': key,
          'kind': kind,
          'payload': jsonEncode(body),
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }, conflictAlgorithm: ConflictAlgorithm.replace);
        await store.database.rawDelete(
          "DELETE FROM lastfm_profile_cache WHERE kind=? AND rowid NOT IN (SELECT rowid FROM lastfm_profile_cache WHERE kind=? ORDER BY updated_at DESC LIMIT 50)",
          [kind, kind],
        );
      } catch (_) {
        if (old == null) rethrow;
        body = jsonDecode(old['payload'] as String) as Map<String, dynamic>;
      }
    }
    if (body == null) throw StateError('No cached artist ranking');
    final raw = body[tag ? 'tracks' : 'toptracks']?['track'];
    return [
      for (final row
          in (raw is List
                  ? raw
                  : raw is Map
                  ? [raw]
                  : [])
              .whereType<Map>())
        if (row['name'] is String)
          LastFmTrack(
            row['name'] as String,
            row['artist'] is Map && row['artist']['name'] is String
                ? row['artist']['name'] as String
                : tag
                ? ''
                : artist,
            '',
            null,
          ),
    ];
  }
}

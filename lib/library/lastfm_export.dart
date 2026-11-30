import 'dart:convert';

import '../persistence/library_store.dart';
import 'listening_insights.dart';

/// Everything Last.fm sent that is still saved here, as CSV with a byte order
/// mark. A free account cannot download it again. No keys or sessions.
Future<({String csv, int rows})> lastfmSavedData(LibraryStore store) async {
  Future<bool> exists(String table) async => (await store.database.rawQuery(
    "SELECT 1 FROM sqlite_master WHERE type='table' AND name=?",
    [table],
  )).isNotEmpty;

  final lines = <List<String>>[];
  void add(
    String dataset,
    String subject,
    String updated, {
    String type = 'Track',
    String title = '',
    String artist = '',
    String album = '',
    String playedAt = '',
    String plays = '',
  }) => lines.add([
    dataset,
    subject,
    updated,
    type,
    title,
    artist,
    album,
    playedAt,
    plays,
  ]);

  if (await exists('lastfm_profile_cache')) {
    final keys = await store.database.query(
      'lastfm_profile_cache',
      columns: ['user', 'kind'],
      orderBy: 'kind, user',
    );
    for (final key in keys) {
      final subject = key['user'] as String, kind = key['kind'] as String;
      // Reports built from ListenBrainz or local plays are not Last.fm data.
      if (!const {'loved', 'recent', 'overall', '1month'}.contains(kind) &&
          !kind.startsWith('insights.v1:') &&
          kind != 'artist.top.v1' &&
          kind != 'tag.top.v1') {
        continue;
      }
      // One payload at a time; an unreadable one does not stop the others.
      try {
        final row = (await store.database.query(
          'lastfm_profile_cache',
          where: 'user=? AND kind=?',
          whereArgs: [subject, kind],
        )).single;
        final updated = row['updated_at'] as String;
        final payload = row['payload'] as String;
        if (kind.startsWith('insights.v1:')) {
          final report = decodeListening(payload);
          final range =
              '$kind ${report.from.toUtc().toIso8601String()} / ${report.until.toUtc().toIso8601String()}';
          for (final group in [
            ('Track', report.tracks),
            ('Artist', report.artists),
            ('Album', report.albums),
          ]) {
            for (final rank in group.$2) {
              add(
                range,
                subject,
                updated,
                type: group.$1,
                title: rank.title,
                artist: rank.artist,
                album: rank.album,
                plays: '${rank.count}',
              );
            }
          }
        } else if (kind == 'artist.top.v1' || kind == 'tag.top.v1') {
          final body = jsonDecode(payload) as Map;
          final tag = kind == 'tag.top.v1';
          final raw = body[tag ? 'tracks' : 'toptracks']?['track'];
          for (final track
              in (raw is List
                      ? raw
                      : raw is Map
                      ? [raw]
                      : const [])
                  .whereType<Map>()) {
            final artist = track['artist'];
            add(
              kind,
              subject,
              updated,
              title: '${track['name'] ?? ''}',
              artist: artist is Map ? '${artist['name'] ?? ''}' : '',
              plays: '${track['playcount'] ?? ''}',
            );
          }
        } else {
          for (final track in (jsonDecode(payload) as List).whereType<Map>()) {
            add(
              kind,
              subject,
              updated,
              title: '${track['title'] ?? ''}',
              artist: '${track['artist'] ?? ''}',
              album: '${track['album'] ?? ''}',
              playedAt: '${track['playedAt'] ?? ''}',
            );
          }
        }
      } catch (_) {
        continue;
      }
    }
  }
  if (await exists('artist_similarity_cache')) {
    for (final row in await store.database.query(
      'artist_similarity_cache',
      orderBy: 'artist',
    )) {
      try {
        for (final name in jsonDecode(row['names'] as String) as List) {
          add(
            'artist.similar',
            row['artist'] as String,
            row['updated_at'] as String,
            type: 'Artist',
            artist: '$name',
          );
        }
      } catch (_) {
        continue;
      }
    }
  }
  String cell(String text) {
    // Spreadsheets must not read a title as a formula.
    final safe = RegExp(r'^[\s]*[=+\-@]').hasMatch(text) ? "'$text" : text;
    return '"${safe.replaceAll('"', '""')}"';
  }

  const header = [
    'Dataset',
    'Profile or subject',
    'Updated (UTC)',
    'Type',
    'Title',
    'Artist',
    'Album',
    'Played at (UTC)',
    'Plays',
  ];
  return (
    csv:
        '﻿${[header, ...lines].map((row) => row.map(cell).join(',')).join('\r\n')}\r\n',
    rows: lines.length,
  );
}

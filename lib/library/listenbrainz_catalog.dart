import 'dart:convert';

import '../infrastructure/brainz.dart';
import '../infrastructure/lastfm.dart';
import '../persistence/library_store.dart';
import 'catalog.dart';
import 'community_data.dart';
import 'mood_playlist.dart' show MoodTag;

/// Community listening numbers of one album.
typedef AlbumPopularity = ({int plays, int listeners});

/// Read-only recommendations from ListenBrainz, saved locally for a week. Older
/// copies are used when offline or when the service fails.
class ListenBrainzCatalog
    implements ArtistTopSource, RelatedArtistsSource, TagTopSource {
  ListenBrainzCatalog(
    this.store,
    this.transport, {
    required this.account,
    required this.token,
    required this.artistId,
    required this.isEnabled,
    required this.online,
    this.timeout = const Duration(seconds: 40),
  });
  final LibraryStore store;
  final BrainzTransport transport;
  final String Function() account;
  final Future<String?> Function() token;
  final Future<String?> Function(String artist) artistId;
  final bool Function() isEnabled, online;
  final Duration timeout;
  static const keptPerKind = 500;
  final _jobs = <String, Future<List<Object?>>>{};

  @override
  DataSource get source => DataSource.listenbrainz;
  @override
  bool get enabled => isEnabled();

  @override
  Future<List<LastFmTrack>> artistTop(
    String artist, {
    bool offline = false,
    bool refresh = false,
  }) async => [
    for (final row in await _topRows(artist, offline, refresh))
      LastFmTrack('${row['title']}', artist, '', null),
  ];

  /// The artist ranking with global play counts.
  Future<List<({String title, int plays})>> artistTopCounts(
    String artist, {
    bool offline = false,
  }) async => [
    for (final row in await _topRows(artist, offline, false))
      (title: '${row['title']}', plays: _count(row['plays'])),
  ];

  Future<List<Map>> _topRows(String artist, bool offline, bool refresh) async =>
      (await _cached(
        'top',
        artistNameKey(artist),
        offline: offline,
        refresh: refresh,
        () async {
          final id = await artistId(artist);
          if (id == null) return [];
          final body = await _get(
            '/1/popularity/top-recordings-for-artist/$id',
          );
          if (body is! List) {
            throw const FormatException('Invalid artist ranking');
          }
          final seen = <String>{};
          return [
            for (final row in body.whereType<Map>())
              if (_credits(row['artist_mbids'], id) &&
                  _text(row['recording_name']) != null &&
                  seen.add(matchKey('${row['recording_name']}')))
                {
                  'title': row['recording_name'],
                  'plays': _count(row['total_listen_count']),
                },
          ].take(200).toList();
        },
      )).whereType<Map>().toList();

  @override
  Future<List<String>> relatedArtists(
    String artist, {
    bool offline = false,
    bool refresh = false,
  }) async => (await _cached(
    'related',
    artistNameKey(artist),
    offline: offline,
    refresh: refresh,
    () async {
      final id = await artistId(artist);
      if (id == null) return [];
      final body = await _get(
        '/1/lb-radio/artist/$id',
        query: {
          'mode': 'easy',
          'max_similar_artists': '50',
          'max_recordings_per_artist': '1',
          'pop_begin': '0',
          'pop_end': '100',
        },
      );
      if (body is! Map) throw const FormatException('Invalid artist radio');
      final names = <String, String>{};
      for (final entry in body.entries) {
        // The answer also contains the seed artist.
        if ('${entry.key}'.toLowerCase() == id.toLowerCase()) continue;
        final rows = entry.value;
        if (rows is! List) continue;
        final name = rows.whereType<Map>().firstOrNull?['similar_artist_name'];
        if (_text(name) == null) continue;
        final key = matchKey(name as String);
        if (key != matchKey(artist)) names.putIfAbsent(key, () => name);
      }
      return names.values.toList();
    },
  )).whereType<String>().toList();

  /// Songs asked for in each query. Names come fifty at a time, one request
  /// per second.
  static const taggedSongs = 300;

  @override
  Future<List<MoodTag>> tagged(
    String key,
    Set<String> tags, {
    bool offline = false,
  }) async {
    final rows = await _cached('tagged', key, offline: offline, () async {
      final body = await _get(
        Uri(
          path: '/1/lb-radio/tags',
          queryParameters: {
            'tag': tags.toList(),
            if (tags.length > 1) 'operator': 'OR',
            // The least known ones are seldom in a library.
            'pop_begin': '40',
            'pop_end': '100',
            'count': '$taggedSongs',
          },
        ).toString(),
      );
      if (body is! List) throw const FormatException('Invalid tag radio');
      final sources = <String, String>{
        for (final row in body.whereType<Map>())
          if (_text(row['recording_mbid']) case final id?)
            id: '${row['source']}',
      };
      final ids = sources.keys.take(taggedSongs).toList();
      // The tag answer has identifiers only; names need a second query.
      final result = <Map<String, Object>>[];
      for (var start = 0; start < ids.length; start += 50) {
        final batch = ids.skip(start).take(50).toList();
        final names = await _get(
          '/1/metadata/recording/',
          query: {'recording_mbids': batch.join(','), 'inc': 'artist'},
        );
        if (names is! Map) throw const FormatException('Invalid metadata');
        for (final id in batch) {
          final entry = names[id];
          if (entry is! Map) continue;
          final recording = entry['recording'], artist = entry['artist'];
          if (recording is! Map || artist is! Map) continue;
          final title = _text(recording['name']),
              credit = _text(artist['name']);
          if (title != null && credit != null) {
            result.add({
              'title': title,
              'artist': credit,
              if (sources[id] == 'artist') 'whole': true,
            });
          }
        }
      }
      return result;
    });
    return [
      for (final row in rows.whereType<Map>())
        (
          title: '${row['title']}',
          artist: '${row['artist']}',
          ofArtist: row['whole'] == true,
        ),
    ];
  }

  /// Global numbers of an artist, summed over its albums.
  Future<AlbumPopularity?> artistPopularity(
    String artist, {
    bool offline = false,
  }) async {
    final rows = (await _albumRows(artist, offline)).whereType<Map>().toList();
    if (rows.isEmpty) return null;
    var plays = 0, listeners = 0;
    for (final row in rows) {
      plays += _count(row['plays']);
      final l = _count(row['listeners']);
      if (l > listeners) listeners = l;
    }
    return (plays: plays, listeners: listeners);
  }

  /// Global numbers of an album, or null when the service does not know it.
  Future<AlbumPopularity?> albumPopularity(
    String artist,
    String album, {
    bool offline = false,
  }) async {
    final rows = await _albumRows(artist, offline);
    for (final row in rows.whereType<Map>()) {
      if (matchKey('${row['name']}') == matchKey(album)) {
        return (
          plays: _count(row['plays']),
          listeners: _count(row['listeners']),
        );
      }
    }
    return null;
  }

  Future<List<Object?>> _albumRows(String artist, bool offline) =>
      _cached(
      'albums',
      artistNameKey(artist),
      offline: offline,
      () async {
        final id = await artistId(artist);
        if (id == null) return [];
        final body = await _get(
          '/1/popularity/top-release-groups-for-artist/$id',
        );
        if (body is! List) throw const FormatException('Invalid albums');
        return [
          for (final row in body.whereType<Map>())
            if (row['release_group'] case {'name': final String name})
              {
                'name': name,
                'plays': _count(row['total_listen_count']),
                'listeners': _count(row['total_user_count']),
              },
        ];
      },
    );

  /// The connected account's own most played tracks. [range] is a ListenBrainz
  /// statistics range such as `month` or `all_time`.
  Future<List<LastFmTrack>> userTopTracks(
    String range, {
    bool offline = false,
  }) async {
    final user = account().trim();
    if (user.isEmpty) return [];
    final rows = await _cached(
      'stats',
      '${user.toLowerCase()}|$range',
      offline: offline,
      maxAge: const Duration(days: 1),
      () async {
        final body = await _get(
          '/1/stats/user/${Uri.encodeComponent(user)}/recordings',
          query: {'count': '1000', 'range': range},
        );
        // HTTP 204: the statistics were not calculated yet.
        if (body == null) return [];
        final payload = body is Map ? body['payload'] : null;
        if (payload is! Map || payload['recordings'] is! List) {
          throw const FormatException('Invalid statistics');
        }
        return [
          for (final row in (payload['recordings'] as List).whereType<Map>())
            if (_text(row['track_name']) != null &&
                _text(row['artist_name']) != null)
              {
                'title': row['track_name'],
                'artist': row['artist_name'],
                'album': row['release_name'] ?? '',
              },
        ];
      },
    );
    return [
      for (final row in rows.whereType<Map>())
        LastFmTrack(
          '${row['title']}',
          '${row['artist']}',
          '${row['album']}',
          null,
        ),
    ];
  }

  Future<Object?> _get(String path, {Map<String, String>? query}) async {
    final value = await token();
    if (value == null) throw const BrainzFailure(401);
    return transport.requestAny(
      path,
      token: value,
      query: query,
      guard: () => enabled && online(),
      timeout: const Duration(seconds: 30),
    );
  }

  static bool _credits(Object? mbids, String id) =>
      mbids is List &&
      mbids.any((v) => '$v'.toLowerCase() == id.toLowerCase());
  static String? _text(Object? value) =>
      value is String && value.trim().isNotEmpty ? value : null;
  static int _count(Object? value) => value is num ? value.toInt() : 0;

  Future<void> _schema() => store.database.execute(
    'CREATE TABLE IF NOT EXISTS listenbrainz_cache(kind TEXT NOT NULL,key TEXT NOT NULL,payload TEXT NOT NULL,updated_at INTEGER NOT NULL,PRIMARY KEY(kind,key))',
  );

  Future<List<Object?>> _cached(
    String kind,
    String key,
    Future<List<Object?>> Function() fetch, {
    bool offline = false,
    bool refresh = false,
    Duration maxAge = const Duration(days: 7),
  }) {
    if (!enabled) return Future.value(const []);
    final job = '$kind|$key|$offline|$refresh';
    return _jobs.putIfAbsent(
      job,
      () => _load(kind, key, fetch, offline, refresh, maxAge).whenComplete(() {
        _jobs.remove(job);
      }),
    );
  }

  Future<List<Object?>> _load(
    String kind,
    String key,
    Future<List<Object?>> Function() fetch,
    bool offline,
    bool refresh,
    Duration maxAge,
  ) async {
    await _schema();
    final rows = await store.database.query(
      'listenbrainz_cache',
      where: 'kind=? AND key=?',
      whereArgs: [kind, key],
    );
    List<Object?>? saved;
    var age = Duration.zero;
    if (rows.isNotEmpty) {
      try {
        saved = jsonDecode(rows.first['payload'] as String) as List<Object?>;
        age = Duration(
          milliseconds:
              DateTime.now().millisecondsSinceEpoch -
              (rows.first['updated_at'] as int),
        );
      } catch (_) {
        saved = null;
      }
    }
    if (offline || !online()) return saved ?? const [];
    if (saved != null &&
        !refresh &&
        !age.isNegative &&
        // An empty answer is checked again sooner.
        age < (saved.isEmpty ? const Duration(days: 1) : maxAge)) {
      return saved;
    }
    try {
      var values = await fetch().timeout(timeout);
      // An empty answer must not destroy an older useful one.
      if (values.isEmpty && saved != null && saved.isNotEmpty) values = saved;
      await store.database.rawInsert(
        'INSERT OR REPLACE INTO listenbrainz_cache VALUES(?,?,?,?)',
        [kind, key, jsonEncode(values), DateTime.now().millisecondsSinceEpoch],
      );
      await store.database.rawDelete(
        'DELETE FROM listenbrainz_cache WHERE kind=? AND rowid NOT IN (SELECT rowid FROM listenbrainz_cache WHERE kind=? ORDER BY updated_at DESC LIMIT $keptPerKind)',
        [kind, kind],
      );
      return values;
    } catch (_) {
      if (saved != null) return saved;
      rethrow;
    }
  }
}

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../domain/track.dart';
import '../infrastructure/brainz.dart';
import '../infrastructure/lastfm.dart';
import '../persistence/scrobble_archive.dart';
import 'listening_insights.dart';
import 'scrobble_match.dart';

class AlternativeInsights extends ListeningInsightsRepository {
  AlternativeInsights(
    super.store,
    super.api, {
    required super.source,
    this.transport,
    this.allowed,
    this.catalog,
    this.gathered,
    this.retryDelays = const [
      Duration(seconds: 2),
      Duration(seconds: 6),
      Duration(seconds: 15),
      Duration(seconds: 30),
    ],
  });

  /// Library used to recognize the plays, including the ones sent by other
  /// players with slightly different names.
  final List<Track> Function()? catalog;
  final List<Duration> retryDelays;

  /// Called after a report read plays that were not here.
  final void Function()? gathered;
  late final archive = ScrobbleArchive(store.database);

  /// Plays per request; the service accepts up to 1,000.
  static const pageSize = 1000;

  final BrainzTransport? transport;
  final bool Function()? allowed;

  /// The plays this source counts, with the names of their songs. `local` is
  /// what played in this app; `all` adds what other players registered, songs
  /// that are not in the library included.
  static String playsOf(String source, String where) =>
      'SELECT COALESCE(t.id,\'\') AS id,COALESCE(t.title,p.title) AS title,COALESCE(t.artist,p.artist) AS artist,COALESCE(t.album,p.album) AS album,p.started_at,p.listened_ms FROM ('
      "SELECT track_id,started_at,listened_ms,'' AS title,'' AS artist,'' AS album FROM history"
      '${source == 'all' ? ' UNION ALL SELECT track_id,started_at,listened_ms,title,artist,album FROM outside_plays' : ''}'
      ") p LEFT JOIN tracks t ON t.id=p.track_id WHERE (t.id IS NOT NULL OR p.title<>'') AND p.listened_ms>0 AND $where";

  /// The history each report was made with.
  final _versions = <String, int>{};

  /// What is on this computer is read again only when something played.
  @override
  bool beginAutomaticRefresh(String user, String period) {
    if (!onThisComputer) return super.beginAutomaticRefresh(user, period);
    final version = store.historyVersion;
    if (_versions['$user|$period'] == version) return false;
    _versions['$user|$period'] = version;
    return true;
  }

  @override
  void retryAutomaticRefresh(String user, String period) {
    _versions.remove('$user|$period');
    super.retryAutomaticRefresh(user, period);
  }

  final _underway = <String, Future<ListeningReport?>>{};
  @override
  Future<ListeningReport?>? underway(String user, String period) =>
      _underway['$user|$period'];

  /// Makes the report of the period shown first before anyone opens the page.
  /// Only of what is on this computer.
  Future<ListeningReport?> warm() async {
    final days = int.tryParse(selectedPeriod);
    if (!onThisComputer || days == null || selectedFrom != null) return null;
    const user = 'Music Time';
    final now = DateTime.now();
    final key = '$selectedPeriod:zone:${now.timeZoneOffset.inMinutes}';
    if (!beginAutomaticRefresh(user, key)) return null;
    final made = _warm(user, key, now, days);
    _underway['$user|$key'] = made;
    try {
      return await made;
    } finally {
      _underway.remove('$user|$key');
    }
  }

  Future<ListeningReport?> _warm(
    String user,
    String key,
    DateTime now,
    int days,
  ) async {
    try {
      return await load(
        user: user,
        period: key,
        from: DateTime(now.year, now.month, now.day - days + 1).toUtc(),
        until: now.toUtc(),
        request: ListeningRequest(),
      );
    } catch (_) {
      // The page makes it when it opens.
      retryAutomaticRefresh(user, key);
      return null;
    }
  }

  /// Brings the plays of a period to the archive.
  Future<void> readPeriod(
    String user,
    DateTime from,
    DateTime until,
    ListeningRequest request,
    void Function(int, int)? onProgress,
  ) => _readMissing(
    user,
    from.millisecondsSinceEpoch ~/ 1000,
    (until.millisecondsSinceEpoch + 999) ~/ 1000,
    request,
    onProgress,
  );

  /// When the first play of the account was; null when the service is silent.
  Future<DateTime?> firstPlay(String user, ListeningRequest request) async {
    final (payload, _) = await _page(
      user,
      DateTime.now().millisecondsSinceEpoch ~/ 1000,
      1,
      request,
    );
    final at = payload['oldest_listen_ts'];
    return at is int && at > 0
        ? DateTime.fromMillisecondsSinceEpoch(at * 1000, isUtc: true)
        : null;
  }

  /// How many plays the account has; null when the service does not say.
  Future<int?> countPlays(String user, ListeningRequest request) async {
    request.check();
    if (allowed != null && !allowed!()) return null;
    try {
      final body = await transport!.requestAny(
        '/1/user/${Uri.encodeComponent(user)}/listen-count',
        guard: () => !request.cancelled && (allowed?.call() ?? true),
        timeout: const Duration(seconds: 20),
      );
      final payload = body is Map ? body['payload'] : null;
      final count = payload is Map ? payload['count'] : null;
      return count is int ? count : null;
    } catch (_) {
      // Only an extra check: the plays were already read.
      return null;
    }
  }

  /// Reads what the archive does not have yet, from the newest play to the
  /// oldest. Every page is stored at once, so an interruption loses nothing.
  Future<int> _readMissing(
    String user,
    int from,
    int until,
    ListeningRequest request,
    void Function(int, int)? onProgress,
  ) async {
    final gaps = await archive.gaps(source, user, from, until);
    final total = gaps.fold<int>(0, (sum, gap) => sum + gap.until - gap.from);
    var done = 0, invalid = 0, count = pageSize;
    for (final gap in gaps) {
      var cursor = gap.until;
      while (cursor > gap.from) {
        final (payload, used) = await _page(user, cursor, count, request);
        // A page that was too heavy for the connection stays smaller.
        count = used;
        final rows = payload['listens'];
        if (rows is! List) {
          throw const FormatException('Invalid ListenBrainz history');
        }
        final plays = <Scrobble>[];
        var oldest = cursor;
        for (final row in rows) {
          final play = _parse(row);
          if (play == null) {
            invalid++;
            continue;
          }
          final at = play.playedAt!.millisecondsSinceEpoch ~/ 1000;
          if (at >= cursor) continue;
          if (at < oldest) oldest = at;
          plays.add(play);
        }
        if (rows.isNotEmpty && oldest >= cursor) {
          throw const FormatException(
            'ListenBrainz pagination did not advance',
          );
        }
        final first = payload['oldest_listen_ts'];
        final last =
            rows.isEmpty ||
            oldest <= gap.from ||
            rows.length < count && !(first is int && first < oldest);
        // The page may have cut the plays of its oldest second: read it again.
        final start = last
            ? gap.from
            : oldest + 1 < cursor
            ? oldest + 1
            : oldest;
        await archive.save(source, user, (from: start, until: cursor), plays);
        request.check();
        done += cursor - start;
        cursor = start;
        onProgress?.call(
          total == 0 ? 100 : (done * 100 ~/ total).clamp(0, 100),
          100,
        );
      }
    }
    return invalid;
  }

  Future<(Map, int)> _page(
    String user,
    int cursor,
    int count,
    ListeningRequest request,
  ) async {
    var size = count;
    for (var attempt = 0; ; attempt++) {
      request.check();
      if (allowed != null && !allowed!()) throw const BrainzFailure(0);
      try {
        final body = await transport!.requestAny(
          '/1/user/${Uri.encodeComponent(user)}/listens',
          query: {'max_ts': '$cursor', 'count': '$size'},
          guard: () => !request.cancelled && (allowed?.call() ?? true),
          timeout: const Duration(seconds: 30),
        );
        request.check();
        final payload = body is Map ? body['payload'] : null;
        if (payload is! Map) {
          throw const FormatException('Invalid ListenBrainz history');
        }
        return (payload, size);
      } catch (error) {
        request.check();
        final temporary =
            error is TimeoutException ||
            error is IOException ||
            error is http.ClientException ||
            error is BrainzFailure && (error.code == 429 || error.code >= 500);
        if (!temporary || attempt >= retryDelays.length) rethrow;
        if (error is TimeoutException) size = math.max(100, size ~/ 2);
        await Future<void>.delayed(retryDelays[attempt]);
      }
    }
  }

  static Scrobble? _parse(Object? row) {
    if (row is! Map ||
        row['listened_at'] is! int ||
        row['track_metadata'] is! Map) {
      return null;
    }
    final data = row['track_metadata'] as Map;
    final info = data['additional_info'], mapping = data['mbid_mapping'];
    var length = Duration.zero;
    if (info is Map) {
      if (info['duration_ms'] is num) {
        length = Duration(milliseconds: (info['duration_ms'] as num).round());
      } else if (info['duration'] is num) {
        length = Duration(seconds: (info['duration'] as num).round());
      }
    }
    final title = '${data['track_name'] ?? ''}';
    final artist = '${data['artist_name'] ?? ''}';
    var mappedTitle = '', mappedArtist = '';
    if (mapping is Map) {
      mappedTitle = '${mapping['recording_name'] ?? ''}';
      if (mapping['artists'] is List) {
        mappedArtist = [
          for (final value in mapping['artists'] as List)
            if (value is Map && value['artist_credit_name'] != null)
              '${value['artist_credit_name']}',
        ].join('; ');
      }
    }
    return Scrobble(
      title,
      artist,
      '${data['release_name'] ?? ''}',
      DateTime.fromMillisecondsSinceEpoch(
        (row['listened_at'] as int) * 1000,
        isUtc: true,
      ),
      duration: length,
      mappedTitle: mappedTitle == title ? '' : mappedTitle,
      mappedArtist: mappedArtist == artist ? '' : mappedArtist,
    );
  }

  @override
  Future<ListeningReport> load({
    required String user,
    required String period,
    required DateTime from,
    required DateTime until,
    required ListeningRequest request,
    ListeningReport? resume,
    int pageBudget = 250,
    void Function(int, int)? onProgress,
  }) async {
    request.check();
    if (!until.isAfter(from)) throw ArgumentError('Invalid period');
    final previous = from.millisecondsSinceEpoch == 0
        ? from
        : from.subtract(until.difference(from));
    final events = <LastFmTrack>[];
    var invalid = 0;
    final cursor = (until.millisecondsSinceEpoch + 999) ~/ 1000;
    if (onThisComputer) {
      final rows = await store.database.rawQuery(
        '${playsOf(source, 'p.started_at>=? AND p.started_at<?')} ORDER BY p.started_at',
        [previous.toUtc().toIso8601String(), until.toUtc().toIso8601String()],
      );
      for (final row in rows) {
        events.add(
          LastFmTrack(
            row['title'] as String,
            row['artist'] as String,
            row['album'] as String,
            DateTime.tryParse(row['started_at'] as String),
          ),
        );
      }
    } else {
      // Only bounded period reads; never scrape a user's complete ListenBrainz history.
      if (from.millisecondsSinceEpoch == 0 ||
          until.difference(from) > const Duration(days: 366)) {
        throw const ListenBrainzConnectionFailure(
          'ListenBrainz: selecione um período de até 365 dias. A leitura de todo o histórico exige a exportação do serviço.',
        );
      }
      if (resume != null &&
          (resume.user != user ||
              resume.from != from ||
              resume.until != until)) {
        throw ArgumentError('Invalid resume');
      }
      final first = previous.millisecondsSinceEpoch ~/ 1000;
      invalid = await _readMissing(user, first, cursor, request, onProgress);
      gathered?.call();
      events.addAll(await archive.plays(source, user, first, cursor));
    }
    final library = catalog?.call();
    final named = library == null || library.isEmpty || events.isEmpty
        ? events
        : await namedByLibrary(events, library);
    request.check();
    final report = await compute(aggregateListening, (
      // The archive always has the whole period, so nothing is added up.
      base: null,
      user: user,
      from: from,
      until: until,
      previousFrom: previous,
      events: named,
      nextPage: cursor,
      totalPages: 0,
      complete: true,
      invalid: invalid,
    ));
    request.check();
    request.onReport?.call(report);
    await saveReport(user, period, report);
    return report;
  }
}


import '../domain/track.dart';
import '../persistence/scrobble_archive.dart';
import 'alternative_insights.dart';
import 'catalog.dart' show CatalogIndex;
import 'library_desk.dart';
import 'listening_insights.dart';
import 'year_review.dart';

/// The plays of whole years, from the source chosen in the statistics. What an
/// online service answered stays on this computer and is read once.
class YearReviews {
  YearReviews(this.repository, {DateTime Function()? now})
    : now = now ?? DateTime.now;
  final ListeningInsightsRepository repository;
  final DateTime Function() now;

  bool get local => repository.onThisComputer;
  late final archive = ScrobbleArchive(repository.store.database, now: now);

  /// The latest years that were put together, for when they are seen again.
  static final _kept = <String, YearReview?>{};

  static int _seconds(DateTime at) => at.millisecondsSinceEpoch ~/ 1000;

  /// The last instant of [year] that already happened.
  DateTime _end(int year) {
    final end = DateTime(year + 1), today = now();
    return today.isBefore(end) ? today : end;
  }

  /// Years that can be opened, the newest first.
  Future<List<int>> years(String user) async {
    final current = now().toLocal().year;
    if (!local) {
      return {
        current,
        current - 1,
        ...await archive.years(repository.source, user),
      }.toList()..sort((a, b) => b - a);
    }
    return [
      for (final row in await repository.store.database.rawQuery(
        "SELECT DISTINCT CAST(strftime('%Y',started_at,'localtime') AS INTEGER) AS year FROM (${AlternativeInsights.playsOf(repository.source, '1')}) ORDER BY year DESC",
      ))
        if (row['year'] case final int year when year <= current) year,
    ];
  }

  /// The first year of an online account; null when it is not known.
  Future<int?> firstYear(String user, ListeningRequest request) async =>
      switch (repository) {
        final AlternativeInsights online when !local =>
          (await online.firstPlay(user, request))?.toLocal().year,
        _ => null,
      };

  /// Whether everything of the year is on this computer. The latest days can
  /// always change, so they do not count.
  Future<bool> complete(String user, int year) =>
      _complete(user, DateTime(year), _end(year));

  Future<bool> _complete(String user, DateTime from, DateTime until) async {
    if (local) return true;
    final edge = _seconds(
      now().subtract(ScrobbleArchive.unsettled + const Duration(days: 2)),
    );
    final gaps = await archive.gaps(
      repository.source,
      user,
      _seconds(from),
      _seconds(until),
    );
    return gaps.every((gap) => gap.from >= edge);
  }

  /// Reads from the service what is missing of the year and of the one before.
  Future<void> update(
    String user,
    int year,
    ListeningRequest request, {
    void Function(int percent)? onProgress,
  }) async {
    if (local) return;
    await fill(
      user,
      DateTime(year - 1),
      _end(year),
      request,
      onProgress: onProgress,
    );
  }

  /// Reads from the service what is missing of a period.
  Future<void> fill(
    String user,
    DateTime from,
    DateTime until,
    ListeningRequest request, {
    void Function(int percent)? onProgress,
  }) async {
    if (repository case final AlternativeInsights online) {
      await online.readPeriod(
        user,
        from,
        until,
        request,
        (done, total) => onProgress?.call(done * 100 ~/ total),
      );
      return;
    }
    final client = await repository.api();
    request.check();
    final gaps = await archive.gaps(
      repository.source,
      user,
      _seconds(from),
      _seconds(until),
    );
    for (final gap in gaps) {
      final read = await repository.readRecent(
        client: client,
        user: user,
        from: DateTime.fromMillisecondsSinceEpoch(gap.from * 1000),
        until: DateTime.fromMillisecondsSinceEpoch(gap.until * 1000),
        request: request,
        onProgress: (page, pages) =>
            onProgress?.call(pages == 0 ? 100 : page * 100 ~/ pages),
      );
      final plays = [
        for (final play in read.events)
          Scrobble(play.title, play.artist, play.album, play.playedAt),
      ];
      // The newest come first: a read cut short leaves the oldest for later.
      final start = read.page > read.pages || plays.isEmpty
          ? gap.from
          : plays
                    .map((play) => _seconds(play.playedAt!))
                    .reduce((a, b) => a < b ? a : b) +
                1;
      await archive.save(repository.source, user, (
        from: start,
        until: gap.until,
      ), plays);
      request.check();
    }
  }

  /// The year with what is on this computer; null when nothing was heard.
  /// [revision] changes with the library.
  Future<YearReview?> read(
    String user,
    int year,
    List<Track> library, {
    int revision = 0,
  }) async {
    final today = now(), store = repository.store;
    final key = [
      identityHashCode(store),
      repository.source,
      user,
      year,
      revision,
      library.length,
      '${today.year}-${today.month}-${today.day}',
      local ? store.historyVersion : await archive.size(repository.source),
    ].join('|');
    if (_kept.containsKey(key)) return _kept[key];
    final review = await _read(user, year, library);
    _kept[key] = review;
    while (_kept.length > 4) {
      _kept.remove(_kept.keys.first);
    }
    return review;
  }

  /// The months that were put together last.
  static final _months = <String, MonthReview?>{};

  DateTime _monthEnd(int year, int month) {
    final end = DateTime(year, month + 1), today = now();
    return today.isBefore(end) ? today : end;
  }

  /// Whether everything of the month is on this computer.
  Future<bool> monthComplete(String user, int year, int month) => _complete(
    user,
    DateTime(year, month),
    _monthEnd(year, month),
  );

  /// Reads from the service what is missing of the month.
  Future<void> updateMonth(
    String user,
    int year,
    int month,
    ListeningRequest request,
  ) async {
    if (local) return;
    await fill(user, DateTime(year, month), _monthEnd(year, month), request);
  }

  /// The month with what is on this computer; null when nothing was heard.
  Future<MonthReview?> readMonth(
    String user,
    int year,
    int month,
    List<Track> library, {
    int revision = 0,
    LibraryDesk? desk,
  }) async {
    final today = now(), store = repository.store;
    final key = [
      identityHashCode(store),
      repository.source,
      user,
      year,
      month,
      revision,
      library.length,
      '${today.year}-${today.month}-${today.day}',
      local ? store.historyVersion : await archive.size(repository.source),
    ].join('|');
    if (_months.containsKey(key)) return _months[key];
    final plays = await _plays(
      user,
      DateTime(year, month),
      _monthEnd(year, month),
    );
    final review = plays.isEmpty
        ? null
        : await (desk ?? LibraryDesk.shared).askTracks(library, reviewMonth, (
            year: year,
            month: month,
            now: today,
            plays: plays,
          ));
    _months[key] = review;
    while (_months.length > 14) {
      _months.remove(_months.keys.first);
    }
    return review;
  }

  Future<List<YearPlay>> _plays(
    String user,
    DateTime from,
    DateTime until,
  ) async {
    if (local) {
      final rows = await repository.store.database.rawQuery(
        '${AlternativeInsights.playsOf(repository.source, 'p.started_at>=? AND p.started_at<?')} ORDER BY p.started_at',
        [from.toUtc().toIso8601String(), until.toUtc().toIso8601String()],
      );
      return [
        for (final row in rows)
          if (DateTime.tryParse(row['started_at'] as String) case final at?)
            (
              title: row['title'] as String,
              artist: row['artist'] as String,
              album: row['album'] as String,
              at: at,
              listened: Duration(milliseconds: row['listened_ms'] as int),
              id: row['id'] as String,
            ),
      ];
    }
    return [
      for (final play in await archive.plays(
        repository.source,
        user,
        _seconds(from),
        _seconds(until),
      ))
        (
          title: play.title,
          artist: play.artist,
          album: play.album,
          at: play.playedAt!,
          listened: play.duration,
          id: '',
        ),
    ];
  }

  Future<YearReview?> _read(String user, int year, List<Track> library) async {
    final from = DateTime(year - 1), until = _end(year);
    final plays = await _plays(user, from, until);
    final Set<String> known;
    if (local) {
      final before = <String>{};
      final others = <String>{};
      for (final row in await repository.store.database.rawQuery(
        "SELECT DISTINCT id,CASE id WHEN '' THEN artist ELSE '' END AS artist FROM (${AlternativeInsights.playsOf(repository.source, 'p.started_at<?')})",
        [from.toUtc().toIso8601String()],
      )) {
        if (row['id'] == '') {
          others.add(row['artist'] as String);
        } else {
          before.add(row['id'] as String);
        }
      }
      known = {
        ...others,
        for (final track in library)
          if (before.contains(track.id)) track.mainArtist,
      };
    } else {
      known = await archive.artistsBefore(
        repository.source,
        user,
        _seconds(from),
      );
    }
    if (plays.isEmpty) return null;
    return LibraryDesk.shared.askTracks(library, _review, (
      year: year,
      now: now(),
      plays: plays,
      known: known,
      sinceEver: local,
      library: const <Track>[],
    ));
  }
}

YearReview? _review(CatalogIndex index, YearWork work) => reviewYear((
  year: work.year,
  now: work.now,
  plays: work.plays,
  known: work.known,
  sinceEver: work.sinceEver,
  library: index.tracks,
));

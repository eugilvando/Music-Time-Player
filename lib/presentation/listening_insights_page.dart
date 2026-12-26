import '../library/listening_playlist.dart';

import 'dart:convert';
import 'dart:math' as math;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../domain/track.dart';
import '../infrastructure/lastfm.dart';
import '../infrastructure/brainz.dart';
import '../library/catalog.dart';
import '../library/listening_insights.dart';
import '../library/m3u8.dart';
import '../persistence/library_store.dart';
import '../settings/app_settings.dart';
import 'design_icon.dart';
import 'design_tokens.dart';
import 'listening_reports.dart';
import 'rounded_select.dart';
import 'listening_playlist_dialog.dart';
import 'now_playing_artwork.dart';
import 'artist_portrait.dart';
import 'home_tiles.dart';
import 'ui_language.dart' show uiDecimal;
import 'vivid.dart';
import 'vivid_rows.dart';
import 'vivid_dialog.dart';
import 'year_image.dart';
import 'year_page.dart';
import '../library/year_review.dart';
import '../library/year_reviews.dart';
import '../library/insight_artist_templates.dart';
import 'page_wait.dart';

String listeningCsvCell(String text) {
  final safe = RegExp(r'^[\s]*[=+\-@]').hasMatch(text) ? "'$text" : text;
  return '"${safe.replaceAll('"', '""')}"';
}

String listeningReportCsv(
  ListeningReport report, {
  String source = 'Last.fm',
}) =>
    '\uFEFF${[
      ['$source profile', report.user],
      ['From (UTC)', report.from.toUtc().toIso8601String()],
      ['Until exclusive (UTC)', report.until.toUtc().toIso8601String()],
      ['Updated (UTC)', report.updatedAt.toIso8601String()],
      ['Coverage', report.complete && report.invalid == 0 ? 'complete' : 'partial'],
      ['Loaded scrobbles', '${report.scrobbles}'],
      ['Entity', 'Title', 'Artist', 'Scrobbles'],
      for (final r in report.tracks) ['Track', r.title, r.artist, '${r.count}'],
      for (final r in report.artists) ['Artist', r.title, r.artist, '${r.count}'],
      for (final r in report.albums) ['Album', r.title, r.artist, '${r.count}'],
      ['Activity day (local)', 'Scrobbles'],
      for (final day in report.days.keys.toList()..sort()) [day, '${report.days[day]}'],
    ].map((row) => row.map(listeningCsvCell).join(',')).join('\r\n')}\r\n';

String sourceReportCsv((ListeningReport, String) work) =>
    listeningReportCsv(work.$1, source: work.$2);

class ListeningInsightsPage extends StatefulWidget {
  const ListeningInsightsPage({
    super.key,
    required this.repository,
    this.profileUser,
    this.sourceLabel = 'Last.fm',
    this.sources = const {},
    this.source = '',
    this.onSource,
    required this.settings,
    required this.store,
    required this.catalog,
    required this.catalogRevision,
    required this.availableOffline,
    required this.onPlay,
    required this.onSaved,
    required this.onConfigure,
    required this.onOpen,
    this.artistTemplates,
    this.year,
    this.month,
    this.arrived = 0,
  });

  /// The month to start with, taken once.
  final ValueNotifier<String?>? month;

  /// Changes when plays of other players arrive.
  final int arrived;

  /// The year open in place of the statistics; without it there are no years.
  final ValueNotifier<int?>? year;

  /// Rankings used by playlists; they follow the enabled services, not the
  /// source of the report.
  final InsightArtistTemplates? artistTemplates;
  final ListeningInsightsRepository repository;
  final String? profileUser;
  final String sourceLabel;

  /// Where the plays may be read from, by id, and the one shown.
  final Map<String, String> sources;
  final String source;
  final ValueChanged<String>? onSource;
  final AppSettings settings;
  final LibraryStore store;
  final List<Track> catalog;
  final int catalogRevision;
  final Future<Set<String>> Function() availableOffline;
  final Future<void> Function(List<Track>, int, String) onPlay;
  final VoidCallback onSaved, onConfigure;
  final void Function(String, CatalogGroup) onOpen;
  /// Crosses [report] with the library before the page is opened.
  static Future<void> prepare(
    ListeningReport report, {
    required LibraryStore store,
    required String source,
    required List<Track> catalog,
    required int catalogRevision,
  }) async => _ListeningInsightsPageState._keep(
    _ListeningInsightsPageState._knownKey(
      store,
      source,
      report,
      catalogRevision,
      catalog.length,
    ),
    await crossListening(report, catalog),
  );

  @override
  State<ListeningInsightsPage> createState() => _ListeningInsightsPageState();
}

class _ListeningInsightsPageState extends State<ListeningInsightsPage> {
  ListeningReport? data;
  ListeningRequest? request;
  PlaylistImportReport? matches;
  ListeningCatalogMatches? libraryIndex;
  Map<String, PlaylistImportEntry> resolvedTracks = {};
  int matchGeneration = 0;

  /// The report crossed with the library, kept between visits: it only changes
  /// with a new report or with the library.
  static final _known = <String, ListeningCatalogMatches>{};
  String period = '30', tab = 'overview', reportGroup = 'month';
  String? dataKey;
  late String profile;
  late bool offline;
  bool loading = false, openingPlaylist = false, exporting = false;
  String? error;
  int generation = 0, currentPage = 0, totalPages = 0, offset = 0;
  int periodSelection = 0;
  DateTimeRange? custom;
  String t(String en, String pt) => insightText(context, en, pt);
  String get currentProfile =>
      (widget.profileUser ??
              widget.settings.preferences.getString('lastfm.profile_user') ??
              '')
          .trim();
  bool get currentOffline =>
      !widget.repository.onThisComputer &&
      (widget.settings.visualBool('offline_only', fallback: false) ||
          (widget.settings.preferences.getBool('integrations.local_only') ??
              false));
  String get cacheKey {
    final now = DateTime.now();
    return custom == null
        ? '$period:zone:${now.timeZoneOffset.inMinutes}'
        : 'custom:${custom!.start.toIso8601String()}:${custom!.end.toIso8601String()}:${now.timeZoneOffset.inMinutes}';
  }

  @override
  void initState() {
    super.initState();
    profile = currentProfile;
    offline = currentOffline;
    period = widget.repository.selectedPeriod;
    tab = widget.repository.selectedTab;
    if (widget.repository.selectedFrom != null &&
        widget.repository.selectedUntil != null) {
      custom = DateTimeRange(
        start: widget.repository.selectedFrom!,
        end: widget.repository.selectedUntil!,
      );
    }
    if (widget.month?.value case final month?) {
      widget.month!.value = null;
      openMonth = month;
      tab = 'reports';
      reportGroup = 'month';
      if (period != 'all' || custom != null) period = '365';
      custom = null;
    }
    data = widget.repository.peekCached(profile, cacheKey);
    if (data != null) dataKey = cacheKey;
    load();
  }

  @override
  void didUpdateWidget(covariant ListeningInsightsPage old) {
    super.didUpdateWidget(old);
    if (profile != currentProfile || offline != currentOffline) {
      request?.cancelled = true;
      generation++;
      if (profile != currentProfile) {
        data = null;
        dataKey = null;
        matches = null;
      }
      profile = currentProfile;
      offline = currentOffline;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) load();
      });
    } else if (old.arrived != widget.arrived) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) load();
      });
    } else if (old.catalogRevision != widget.catalogRevision && data != null) {
      final report = data!;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) resolve(report);
      });
    }
  }

  @override
  void dispose() {
    request?.cancelled = true;
    generation++;
    super.dispose();
  }

  static String _knownKey(
    LibraryStore store,
    String source,
    ListeningReport report,
    int revision,
    int songs,
  ) => [
    identityHashCode(store),
    source,
    report.user,
    report.from.toIso8601String(),
    report.until.toIso8601String(),
    report.updatedAt.toIso8601String(),
    report.scrobbles,
    revision,
    songs,
  ].join('|');

  static void _keep(String key, ListeningCatalogMatches crossed) {
    _known[key] = crossed;
    while (_known.length > 3) {
      _known.remove(_known.keys.first);
    }
  }

  Future<void> resolve(ListeningReport report) async {
    final ticket = ++matchGeneration;
    final available = offline ? await widget.availableOffline() : null;
    if (!mounted || !identical(data, report) || ticket != matchGeneration) {
      return;
    }
    final known = _knownKey(
      widget.store,
      widget.repository.source,
      report,
      widget.catalogRevision,
      widget.catalog.length,
    );
    final kept = available == null ? _known.remove(known) : null;
    final ListeningCatalogMatches crossed =
        kept ??
        await crossListening(report, widget.catalog, available: available);
    if (available == null) {
      _keep(known, crossed);
    }
    if (mounted && identical(data, report) && ticket == matchGeneration) {
      setState(() {
        libraryIndex = crossed;
        matches = crossed.matches;
        resolvedTracks = {
          for (var i = 0; i < report.tracks.length; i++)
            report.tracks[i].key: crossed.matches.entries[i],
        };
      });
    }
  }

  Future<void> load({bool refresh = false, bool more = false}) async {
    if (more && dataKey != cacheKey) return;
    request?.cancelled = true;
    final ticket = ++generation;
    final token = ListeningRequest(
      // The numbers show before the report is kept and crossed.
      onReport: (report) {
        if (!mounted || ticket != generation) return;
        setState(() {
          data = report;
          dataKey = cacheKey;
          matches = null;
          offset = 0;
        });
      },
    );
    request = token;
    final user = profile, key = cacheKey;
    if (user.isEmpty) {
      if (mounted) {
        setState(() {
          loading = false;
          error = null;
        });
      }
      return;
    }
    setState(() {
      loading = true;
      error = null;
      currentPage = 0;
      totalPages = 0;
    });
    try {
      var cached = more ? data : await widget.repository.cached(user, key);
      if (!mounted || ticket != generation) return;
      if (cached != null) {
        setState(() {
          data = cached;
          dataKey = key;
          matches = null;
        });
        await resolve(cached);
        if (!mounted || ticket != generation) return;
        if (offline) {
          setState(() => loading = false);
          return;
        }
      }
      if (offline) {
        setState(() {
          loading = false;
          error = t(
            'Offline: no saved report for this period.',
            'Offline: nenhum relatório salvo para este período.',
          );
        });
        return;
      }
      // Already being made since the app opened: the same one serves.
      final underway = more || refresh
          ? null
          : widget.repository.underway(user, key);
      if (underway != null) {
        final ready = await underway;
        if (!mounted || ticket != generation) return;
        if (ready != null) {
          setState(() {
            data = ready;
            dataKey = key;
            matches = null;
            loading = false;
          });
          await resolve(ready);
          return;
        }
      }
      if (!more &&
          !refresh &&
          !widget.repository.beginAutomaticRefresh(user, key) &&
          cached != null) {
        setState(() => loading = false);
        return;
      }
      final now = DateTime.now().toUtc();
      final until = more && cached != null
          ? cached.until
          : custom == null
          ? now
          : (DateTime(
                  custom!.end.year,
                  custom!.end.month,
                  custom!.end.day + 1,
                ).toUtc().isBefore(now)
                ? DateTime(
                    custom!.end.year,
                    custom!.end.month,
                    custom!.end.day + 1,
                  ).toUtc()
                : now);
      final local = now.toLocal();
      final from = more && cached != null
          ? cached.from
          : custom?.start.toUtc() ??
                (period == 'all'
                    ? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true)
                    : DateTime(
                        local.year,
                        local.month,
                        local.day - int.parse(period) + 1,
                      ).toUtc());
      var progressAt = DateTime.fromMillisecondsSinceEpoch(0);
      final result = await widget.repository.load(
        user: user,
        period: key,
        from: from,
        until: until,
        request: token,
        resume: more ? cached : null,
        onProgress: (page, total) {
          if (mounted &&
              ticket == generation &&
              (page == total ||
                  DateTime.now().difference(progressAt).inMilliseconds > 500)) {
            progressAt = DateTime.now();
            setState(() {
              currentPage = page;
              totalPages = total;
            });
          }
        },
      );
      if (!mounted || ticket != generation) return;
      setState(() {
        data = result;
        dataKey = key;
        matches = null;
        loading = false;
        offset = 0;
      });
      await resolve(result);
    } on ListeningCancelled {
      widget.repository.retryAutomaticRefresh(user, key);
      if (mounted && ticket == generation) setState(() => loading = false);
    } catch (exception) {
      widget.repository.retryAutomaticRefresh(user, key);
      if (!mounted || ticket != generation) return;
      setState(() {
        loading = false;
        error = exception is ListenBrainzConnectionFailure
            ? exception.message
            : exception is LastFmProRequired
            ? t(
                'Free Last.fm account: only saved reports are shown. Updating requires Pro.',
                'Conta Last.fm grátis: só relatórios salvos são exibidos. Atualizar exige Pro.',
              )
            : widget.repository.source != 'lastfm'
            ? t(
                'Could not load ${widget.sourceLabel}. Saved data was preserved.',
                'Não foi possível carregar ${widget.sourceLabel}. Os dados salvos foram preservados.',
              )
            : exception is LastFmException && exception.code == 6
            ? t(
                'Last.fm profile not found. Check your username.',
                'Perfil Last.fm não encontrado. Confira seu usuário.',
              )
            : exception is LastFmException &&
                  (exception.code == 10 || exception.code == 26)
            ? t(
                'Last.fm API key is invalid or suspended.',
                'A chave Last.fm é inválida ou está suspensa.',
              )
            : t(
                'Could not load Last.fm. Check your API key, username and connection. Previous data is preserved.',
                'Não foi possível carregar o Last.fm. Confira chave, usuário e conexão. Os dados anteriores foram preservados.',
              );
      });
    }
  }

  Future<void> playlist() async {
    if (openingPlaylist || data == null || matches == null) return;
    final report = data!, user = profile;
    setState(() => openingPlaylist = true);
    try {
      final offlineIds = await widget.availableOffline();
      if (!mounted || user != profile) return;
      await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => ListeningPlaylistDialog(
          report: report,
          sourceLabel: widget.sourceLabel,
          catalog: List.of(widget.catalog),
          store: widget.store,
          offlineIds: offlineIds,
          offlineOnly: offline,
          artistTemplates:
              widget.artistTemplates ??
              InsightArtistTemplates(widget.store, widget.repository.api),
          onPlay: widget.onPlay,
          onSaved: widget.onSaved,
        ),
      );
    } catch (_) {
      if (mounted) {
        setState(
          () => error = t(
            'Could not open the playlist builder.',
            'Não foi possível abrir o gerador de playlists.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => openingPlaylist = false);
    }
  }

  Future<void> export() async {
    if (data == null || exporting) return;
    final report = data!;
    setState(() => exporting = true);
    try {
      final location = await getSaveLocation(
        suggestedName:
            'MusicTime-${widget.sourceLabel}-${report.from.toIso8601String().substring(0, 10)}.csv',
        acceptedTypeGroups: [
          const XTypeGroup(label: 'CSV', extensions: ['csv']),
        ],
      );
      if (location != null) {
        final text = await compute(sourceReportCsv, (
          report,
          widget.sourceLabel,
        ));
        await XFile.fromData(
          utf8.encode(text),
          mimeType: 'text/csv',
        ).saveTo(location.path);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error = t(
            'Could not export the report.',
            'Não foi possível exportar o relatório.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => exporting = false);
    }
  }

  Future<void> choosePeriod(String value) async {
    if (value == 'custom') {
      final now = DateTime.now();
      final chosen = await showDateRangePicker(
        context: context,
        firstDate: DateTime(1970),
        lastDate: now,
        initialDateRange:
            custom ??
            DateTimeRange(
              start: DateTime(now.year, now.month, now.day - 29),
              end: now,
            ),
      );
      if (!mounted) return;
      if (chosen == null) {
        setState(() => periodSelection++);
        return;
      }
      custom = chosen;
    } else {
      custom = null;
    }
    setState(() {
      period = value;
      widget.repository.selectedPeriod = value;
      widget.repository.selectedFrom = custom?.start;
      widget.repository.selectedUntil = custom?.end;
      offset = 0;
    });
    await load();
  }

  Widget reportToolbar() => LayoutBuilder(
    builder: (context, size) {
      final colors = Theme.of(context).colorScheme;
      final filters = Wrap(
        spacing: 12,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          MtSegments<String>(
            keyPrefix: 'insights.tab',
            value: tab,
            items: {
              'overview': t('Overview', 'Visão geral'),
              'artists': t('Artists', 'Artistas'),
              'albums': t('Albums', 'Álbuns'),
              'tracks': t('Tracks', 'Faixas'),
              'reports': t('Reports', 'Relatórios'),
            },
            onChanged: (value) => setState(() {
              tab = value;
              widget.repository.selectedTab = value;
              offset = 0;
            }),
          ),
          if (widget.sources.length > 1)
            SizedBox(
              width: 170,
              child: RoundedSelect(
                child: DropdownButton<String>(
                  borderRadius: BorderRadius.circular(16),
                  isExpanded: true,
                  key: const ValueKey('insights.source'),
                  value: widget.source,
                  icon: const MtIcon(Icons.expand_more, size: 20),
                  items: [
                    for (final item in widget.sources.entries)
                      DropdownMenuItem(value: item.key, child: Text(item.value)),
                  ],
                  onChanged: (value) {
                    if (value != null) widget.onSource?.call(value);
                  },
                ),
              ),
            ),
          SizedBox(
            width: 190,
            child: RoundedSelect(
              child: DropdownButton<String>(
                borderRadius: BorderRadius.circular(16),
                isExpanded: true,
                key: ValueKey('insights.period.$period.$periodSelection'),
                value: period,
                icon: const MtIcon(Icons.expand_more, size: 20),
                items: [
                  for (final entry in {
                    '7': t('Last 7 days', 'Últimos 7 dias'),
                    '30': t('Last 30 days', 'Últimos 30 dias'),
                    '90': t('Last 90 days', 'Últimos 90 dias'),
                    '180': t('Last 180 days', 'Últimos 180 dias'),
                    '365': t('Last 365 days', 'Últimos 365 dias'),
                    if (widget.repository.source != 'listenbrainz')
                      'all': t('All time', 'Todo o período'),
                    'custom': t('Custom dates', 'Datas personalizadas'),
                  }.entries)
                    DropdownMenuItem(
                      value: entry.key,
                      child: Text(entry.value),
                    ),
                ],
                onChanged: profile.isEmpty
                    ? null
                    : (v) {
                        if (v != null) choosePeriod(v);
                      },
              ),
            ),
          ),
        ],
      );
      final muted = TextStyle(fontSize: 12, color: colors.onSurfaceVariant);
      final status = Wrap(
        key: const ValueKey('insights.account-status'),
        spacing: 10,
        runSpacing: 8,
        alignment: WrapAlignment.end,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          // The menu beside it already says that everything is from here.
          if (!widget.repository.onThisComputer || widget.sources.length < 2)
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 36),
                shape: const StadiumBorder(),
                side: BorderSide(color: colors.outlineVariant),
                foregroundColor: colors.onSurface,
              ),
              onPressed: widget.onConfigure,
              child: Text(
                profile.isEmpty
                    ? t('Configure Last.fm', 'Configurar Last.fm')
                    : widget.repository.onThisComputer
                    ? widget.sourceLabel
                    : '${widget.sourceLabel} · $profile',
              ),
            ),
          if (data != null)
            Text(
              '${t('Updated', 'Atualizado')}: ${updatedText(data!.updatedAt.toLocal())}${loading ? t(' · updating', ' · atualizando') : ''}',
              style: muted,
            ),
          if (offline)
            Text(t('Offline · saved data', 'Offline · dados salvos'), style: muted),
          IconButton(
            key: const ValueKey('insights.refresh'),
            tooltip: t('Refresh', 'Atualizar'),
            onPressed: offline || profile.isEmpty || loading
                ? null
                : () => load(refresh: true),
            icon: const MtIcon(Icons.refresh),
          ),
        ],
      );
      if (size.maxWidth < 900) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [filters, const SizedBox(height: 12), status],
        );
      }
      return Row(
        key: const ValueKey('insights.filters-row'),
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            flex: widget.repository.onThisComputer ? 8 : 3,
            child: filters,
          ),
          const SizedBox(width: 24),
          Expanded(flex: 2, child: status),
        ],
      );
    },
  );

  Widget card(Widget child) => PaperPanel(child: child);
  Widget title(String text) => Semantics(
    header: true,
    child: Text(
      text,
      style: displayStyle(
        26,
        color: Theme.of(context).colorScheme.onSurface,
        height: 1.1,
      ),
    ),
  );

  /// The plays of the period in up to 31 parts, and where they start.
  ({DateTime start, DateTime end, int span, List<int> counts}) spread(
    ListeningReport report,
  ) {
    final keys = report.days.keys.toList()..sort();
    final start = report.from.millisecondsSinceEpoch == 0 || !report.complete
        ? keys.isEmpty
              ? report.until.toLocal()
              : DateTime.parse(keys.first)
        : report.from.toLocal();
    final end = report.until.toLocal();
    final span = math.max(
      1,
      DateTime.utc(end.year, end.month, end.day)
              .difference(DateTime.utc(start.year, start.month, start.day))
              .inDays +
          1,
    );
    final counts = List.filled(math.min(span, 31), 0);
    for (final entry in report.days.entries) {
      final date = DateTime.parse(entry.key);
      final delta = DateTime.utc(
        date.year,
        date.month,
        date.day,
      ).difference(DateTime.utc(start.year, start.month, start.day)).inDays;
      counts[(delta * counts.length ~/ span).clamp(0, counts.length - 1)] +=
          entry.value;
    }
    return (start: start, end: end, span: span, counts: counts);
  }

  /// Share of the plays whose song was found in the library.
  String? inLibrary(ListeningReport report) {
    if (matches == null || report.scrobbles == 0) return null;
    var found = 0;
    for (final row in report.tracks) {
      final entry = resolvedTracks[row.key];
      if (entry != null && entry.candidates.isNotEmpty) found += row.count;
    }
    final share = (found * 100 / report.scrobbles).floor();
    return t('$share% of plays in your library', '$share% das reproduções na biblioteca');
  }

  /// The period in numbers, in cards of different sizes.
  Widget numbers(ListeningReport report, bool complete) {
    final previous =
        complete &&
            report.previousFrom != report.from &&
            report.previousScrobbles > 0
        ? (report.scrobbles - report.previousScrobbles) *
              100 /
              report.previousScrobbles
        : null;
    final top = report.artists.firstOrNull;
    final artistTracks = topTracks(report);
    final accent = accentTone(context), night = nightTone(context);
    final time = spread(report);
    final listened = report.days.values.where((n) => n > 0).length;
    final byDay = time.span <= 44;
    const caption = TextStyle(fontSize: 15, fontWeight: FontWeight.w600);
    Widget number(Tone tone, String name, String detail, int value) =>
        VividCard(
          tone: tone,
          radius: 32,
          children: [
            Positioned(
              left: 22,
              right: 14,
              top: 22,
              child: CardHeading(
                name,
                tone: tone,
                size: 22,
                detail: detail,
                detailSize: 13,
              ),
            ),
            Positioned(
              left: 20,
              right: 14,
              bottom: 14,
              child: BigNumber(thousands(context, value), 88, tone.ink),
            ),
          ],
        );
    final plays = VividCard(
      key: const ValueKey('insights.card.plays'),
      tone: accent,
      radius: 40,
      children: [
        Positioned(
          left: 32,
          right: 32,
          top: 30,
          bottom: 32,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t(
                  complete ? 'Scrobbles' : 'Loaded scrobbles',
                  complete ? 'Reproduções' : 'Reproduções carregadas',
                ),
                style: caption.copyWith(color: accent.ink),
              ),
              BigNumber(thousands(context, report.scrobbles), 112, accent.ink),
              const SizedBox(height: 10),
              Row(
                children: [
                  if (previous != null) ...[
                    TonePill(
                      '${previous >= 0 ? '+' : ''}${uiDecimal(context, previous)}%',
                      Tone(accent.ink, accent.paper, accent.ink),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: Text(
                      previous == null
                          ? t('in this period', 'neste período')
                          : t('vs previous period', 'vs período anterior'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 15, color: accent.ink),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Expanded(
                child: Align(
                  alignment: Alignment.bottomLeft,
                  child: SizedBox(
                    height: 170,
                    child: ExcludeSemantics(
                      child: SlotBars(time.counts, accent.ink),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
    final artist = VividCard(
      key: const ValueKey('insights.card.artist'),
      tone: violetTone,
      radius: 40,
      onTap: artistTracks.isEmpty || top == null
          ? null
          : () => widget.onOpen(
              'artists',
              CatalogGroup(
                'insights:artist:${top.title}',
                top.title,
                artistTracks,
              ),
            ),
      art: [
        if (top != null)
          Positioned.fill(
            child: LayoutBuilder(
              builder: (context, box) {
                final side = math.min(box.maxWidth * 1.12, 480.0);
                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: (box.maxWidth - side) / 2,
                      bottom: -side * .22,
                      child: RingPicture(
                        size: side,
                        tone: violetTone,
                        share: .5,
                        child: SizedBox(
                          key: const ValueKey('insights.top-artist-image'),
                          child: ArtistPortrait(
                            artist: top.title,
                            fallbackTrack: artistTracks.firstOrNull,
                            enabled: widget.settings.visualBool(
                              'artist_photos',
                            ),
                            cachedOnly: offline,
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
      ],
      action: artistTracks.isEmpty || top == null
          ? null
          : Positioned(
              right: 28,
              bottom: 28,
              child: PlayDot(
                tooltip: 'Reproduzir',
                size: 64,
                onPressed: () => widget.onPlay(artistTracks, 0, top.title),
              ),
            ),
      children: [
        Positioned(
          left: 32,
          right: 28,
          top: 30,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t('Your top artist', 'Seu artista mais ouvido'),
                style: caption.copyWith(color: violetTone.ink),
              ),
              const SizedBox(height: 8),
              CardHeading(
                top?.title ?? '—',
                tone: violetTone,
                size: 48,
                maxLines: 2,
                detailSize: 15,
                detail: top == null
                    ? null
                    : '${thousands(context, top.count)} ${t('plays', 'reproduções')}',
              ),
            ],
          ),
        ),
      ],
    );
    final days = VividCard(
      key: const ValueKey('insights.card.days'),
      tone: night,
      radius: 36,
      children: [
        Positioned(
          left: 28,
          right: 28,
          top: 26,
          bottom: 24,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CardHeading(
                t(
                  '$listened of ${time.span} days',
                  '$listened de ${time.span} dias',
                ),
                tone: night,
                size: 32,
                maxLines: 1,
                detail: inLibrary(report) == null
                    ? t('with listening', 'com escuta')
                    : '${t('with listening', 'com escuta')} · ${inLibrary(report)}',
              ),
              const SizedBox(height: 14),
              Expanded(
                child: ExcludeSemantics(
                  child: DayBlocks(
                    marks: byDay
                        ? [
                            for (var i = 0; i < time.span; i++)
                              (report.days[DateTime(
                                        time.start.year,
                                        time.start.month,
                                        time.start.day + i,
                                      ).toIso8601String().substring(0, 10)] ??
                                      0) >
                                  0,
                          ]
                        : [
                            for (var i = 0; i < 33; i++)
                              i < (listened * 33 / time.span).ceil(),
                          ],
                    on: limeTone.paper,
                    off: night.ghost,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, size) {
        final columns = size.maxWidth >= 1000
            ? 6
            : size.maxWidth >= 620
            ? 4
            : 2;
        final places = switch (columns) {
          6 => const <GridPlace>[
            (x: 0, y: 0, w: 2, h: 2),
            (x: 2, y: 0, w: 2, h: 2),
            (x: 4, y: 0, w: 1, h: 1),
            (x: 5, y: 0, w: 1, h: 1),
            (x: 4, y: 1, w: 2, h: 1),
          ],
          4 => const <GridPlace>[
            (x: 0, y: 0, w: 2, h: 2),
            (x: 2, y: 0, w: 2, h: 2),
            (x: 0, y: 2, w: 1, h: 1),
            (x: 1, y: 2, w: 1, h: 1),
            (x: 2, y: 2, w: 2, h: 1),
          ],
          _ => const <GridPlace>[
            (x: 0, y: 0, w: 2, h: 2),
            (x: 0, y: 2, w: 2, h: 2),
            (x: 0, y: 4, w: 1, h: 1),
            (x: 1, y: 4, w: 1, h: 1),
            (x: 0, y: 5, w: 2, h: 1),
          ],
        };
        return VividGrid(
          columns: columns,
          row: 240,
          places: places,
          children: [
            plays,
            artist,
            number(
              amberTone,
              t('Artists', 'Artistas'),
              '${thousands(context, report.albums.length)} ${t('albums', 'álbuns')}',
              report.artists.length,
            ),
            number(
              tealTone,
              t('Tracks', 'Faixas'),
              t('different', 'diferentes'),
              report.tracks.length,
            ),
            days,
          ],
        );
      },
    );
  }

  /// Songs of the library by the artist played the most.
  List<Track> topTracks(ListeningReport report) {
    final top = report.artists.firstOrNull, index = libraryIndex;
    return [
      if (index != null && top != null && matches != null)
        for (final id
            in (index.artists[searchKey(top.title)] ?? <String>[]).toSet())
          if (index.byId[id] != null) index.byId[id]!,
    ];
  }

  /// Songs of the library behind a line of a ranking.
  List<Track> localTracks(String kind, ListeningRank row) {
    final index = libraryIndex;
    if (index == null || matches == null) return [];
    if (kind == 'tracks') {
      final id = resolvedTracks[row.key]?.trackId;
      return id != null && index.byId[id] != null ? [index.byId[id]!] : [];
    }
    final ids = kind == 'artists'
        ? index.artists[searchKey(row.title)]
        : index.albums[listeningTrackKey(row.artist, row.title)];
    return [
      for (final id in (ids ?? <String>[]).toSet())
        if (index.byId[id] != null) index.byId[id]!,
    ];
  }

  Widget rankPicture(String kind, ListeningRank row, List<Track> found) =>
      kind == 'artists'
      ? ArtistPortrait(
          artist: row.title,
          fallbackTrack: found.firstOrNull,
          enabled: widget.settings.visualBool('artist_photos'),
          cachedOnly: offline,
        )
      : TrackCover(
          track: found.firstOrNull,
          album: kind == 'albums',
          rounded: false,
        );

  void openRank(String kind, ListeningRank row, List<Track> found) =>
      widget.onOpen(
        kind == 'tracks' ? 'songs' : kind,
        CatalogGroup('insights:${row.key}', row.title, found),
      );

  Widget rankMenu(ListeningRank row, List<Track> found) =>
      PopupMenuButton<String>(
        tooltip: t('Actions', 'Ações'),
        onSelected: (action) {
          if (action == 'playlist') {
            playlist();
          } else if (found.isNotEmpty) {
            widget.onPlay(found, 0, row.title);
          }
        },
        itemBuilder: (_) => [
          PopupMenuItem(
            value: 'play',
            enabled: found.isNotEmpty,
            child: Text(t('Play in library', 'Reproduzir na biblioteca')),
          ),
          PopupMenuItem(
            value: 'playlist',
            enabled: data != null,
            child: Text(
              t(
                'Create playlist from this period',
                'Criar playlist deste período',
              ),
            ),
          ),
        ],
      );

  List<HomeEntry> rankEntries(String kind, List<ListeningRank> rows) => [
    for (final row in rows)
      if (localTracks(kind, row) case final found)
        HomeEntry(
          title: row.title,
          subtitle: kind == 'artists' ? '' : row.artist,
          picture: rankPicture(kind, row, found),
          round: kind == 'artists',
          value: row.count,
          menu: rankMenu(row, found),
          onTap: found.isEmpty ? () {} : () => openRank(kind, row, found),
          onPlay: found.isEmpty
              ? () {}
              : () => widget.onPlay(found, 0, row.title),
        ),
  ];

  Widget ranking(String kind, List<ListeningRank> values) {
    final rows = values.skip(offset).take(50).toList();
    final ink = Theme.of(context).colorScheme.onSurface;
    final tied =
        values.isNotEmpty && values.first.count == values.last.count;
    Widget line(int i) {
      final row = rows[i], found = localTracks(kind, row);
      return Material(
              type: MaterialType.transparency,
              child: RankRow(
                position: offset + i + 1,
                picture: ClipRRect(
                  borderRadius: BorderRadius.circular(
                    kind == 'artists' ? 30 : 13,
                  ),
                  child: rankPicture(kind, row, found),
                ),
                title: row.title,
                detail: kind == 'artists' ? null : row.artist,
                value: row.count,
                most: values.first.count,
                compare: !tied,
                ink: ink,
                bar: Theme.of(context).colorScheme.primary,
                onTap: found.isEmpty
                    ? null
                    : () => openRank(kind, row, found),
                trailing: rankMenu(row, found),
              ),
            );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              t(
                'No listening data in this period.',
                'Nenhuma escuta neste período.',
              ),
            ),
          ),
        LayoutBuilder(
          builder: (context, box) {
            // Two columns where they fit, from top to bottom.
            final columns = box.maxWidth >= 900 && rows.length > 5 ? 2 : 1;
            final each = (rows.length / columns).ceil();
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 40,
              children: [
                for (var column = 0; column < columns; column++)
                  Expanded(
                    child: Column(
                      children: [
                        for (
                          var i = column * each;
                          i < math.min(rows.length, (column + 1) * each);
                          i++
                        )
                          line(i),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
        if (values.length > 50)
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Text(
                '${offset + 1}–${math.min(offset + 50, values.length)} / ${values.length}',
              ),
              IconButton(
                tooltip: t('Previous', 'Anterior'),
                onPressed: offset == 0
                    ? null
                    : () => setState(() => offset = math.max(0, offset - 50)),
                icon: const MtIcon(Icons.chevron_left),
              ),
              IconButton(
                tooltip: t('Next', 'Próxima'),
                onPressed: offset + 50 >= values.length
                    ? null
                    : () => setState(() => offset += 50),
                icon: const MtIcon(Icons.chevron_right),
              ),
            ],
          ),
      ],
    );
  }

  Widget activity(ListeningReport report) {
    final colors = Theme.of(context).colorScheme;
    if (report.days.isEmpty) {
      return Text(
        t('No listening activity yet.', 'Nenhuma atividade de escuta.'),
      );
    }
    final time = spread(report);
    final counts = time.counts;
    final peak = math.max(1, counts.reduce(math.max));
    DateTime dayAt(int i) => DateTime(
      time.start.year,
      time.start.month,
      time.start.day + (i * time.span ~/ counts.length),
    );
    String two(int n) => '$n'.padLeft(2, '0');
    String label(DateTime d) => time.span > 366
        ? '${two(d.month)}/${d.year}'
        : t('${two(d.month)}/${two(d.day)}', '${two(d.day)}/${two(d.month)}');
    final best = report.days.entries.reduce((a, b) => b.value > a.value ? b : a);
    final marks = {
      for (var i = 0; i < 5; i++) (counts.length - 1) * i ~/ 4,
    }.toList();
    final idle = Color.alphaBlend(
      colors.onSurface.withValues(alpha: .2),
      Theme.of(context).cardColor,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 16,
          runSpacing: 6,
          children: [
            title(t('Listening activity', 'Atividade de escuta')),
            Text(
              t(
                'Biggest day: ${label(DateTime.parse(best.key))}, ${best.value} plays',
                'Maior dia: ${label(DateTime.parse(best.key))}, ${best.value} reproduções',
              ),
              style: TextStyle(fontSize: 14, color: colors.onSurfaceVariant),
            ),
          ],
        ),
        const SizedBox(height: 22),
        SizedBox(
          height: 200,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final (i, count) in counts.indexed)
                Expanded(
                  child: Tooltip(
                    message:
                        '${label(dayAt(i))} · ${t('$count plays', '$count reproduções')}',
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: counts.length > 20 ? 4 : 7,
                      ),
                      child: Semantics(
                        label: t('$count plays', '$count reproduções'),
                        child: Container(
                          height: math.max(8, count / peak * 200),
                          decoration: BoxDecoration(
                            color: count == peak ? colors.primary : idle,
                            borderRadius: BorderRadius.circular(9),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final i in marks)
              Text(
                label(dayAt(i)),
                style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant),
              ),
          ],
        ),
      ],
    );
  }

  String dateText(DateTime day) =>
      MaterialLocalizations.of(context).formatShortDate(day);

  /// Only the time when it was today.
  String updatedText(DateTime at) {
    final time = TimeOfDay.fromDateTime(at).format(context);
    return DateUtils.isSameDay(at, DateTime.now())
        ? time
        : '${dateText(at)}, $time';
  }

  String? openMonth;
  late final monthReviews = YearReviews(widget.repository);
  final monthsRead = <String, MonthReview?>{};
  final monthsAsked = <String>{};

  (int, int) monthOf(String key) =>
      (int.parse(key.substring(0, 4)), int.parse(key.substring(5, 7)));

  String monthKey(String key) =>
      '$key|$profile|${widget.catalogRevision}|${widget.arrived}';

  /// What is on this computer about the month. The first time it is read
  /// after the page is there.
  MonthReview? knownMonth(String key) {
    final known = monthKey(key);
    if (monthsAsked.add(known)) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        try {
          final (year, month) = monthOf(key);
          if (!mounted ||
              !await monthReviews.monthComplete(profile, year, month) ||
              !mounted) {
            return;
          }
          final review = await monthReviews.readMonth(
            profile,
            year,
            month,
            widget.catalog,
            revision: widget.catalogRevision,
          );
          if (mounted) setState(() => monthsRead[known] = review);
        } catch (_) {
          // The report is complete without the hours.
        }
      });
    }
    return monthsRead[known];
  }

  bool readingMonth = false;

  /// The month asked for by a button, from the service when it is missing.
  Future<void> withMonth(
    String key,
    Future<void> Function(MonthReview review) use,
  ) async {
    if (readingMonth) return;
    readingMonth = true;
    try {
      final (year, month) = monthOf(key);
      final user = profile;
      if (!offline && !await monthReviews.monthComplete(user, year, month)) {
        await monthReviews.updateMonth(user, year, month, ListeningRequest());
      }
      final review = await monthReviews.readMonth(
        user,
        year,
        month,
        widget.catalog,
        revision: widget.catalogRevision,
      );
      if (!mounted) return;
      if (review == null) throw StateError('empty');
      await use(review);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        Notice.error(
          content: Text(
            t('Could not read this month.', 'Não foi possível ler este mês.'),
          ),
        ),
      );
    } finally {
      readingMonth = false;
    }
  }

  Widget reports(ListeningReport report) => ListeningReports(
    open: openMonth,
    onOpenMonth: (key) => setState(() => openMonth = key),
    monthOf: knownMonth,
    faceOf: (review) => faceOfPeriod(review, widget.catalog),
    onImage: (key, tone) => withMonth(
      key,
      (review) =>
          savePeriodImage(context, review, widget.catalog, tone: tone),
    ),
    onPlayMonth: (key) => withMonth(key, (review) async {
      final songs = songsOfPeriod(review, widget.catalog);
      if (songs.isEmpty) throw StateError('empty');
      await widget.onPlay(
        songs,
        0,
        MaterialLocalizations.of(
          context,
        ).formatMonthYear(DateTime(review.year, review.month)),
      );
    }),
    report: report,
    group: reportGroup,
    onGroup: (value) => setState(() => reportGroup = value),
    picture: (kind, row) => rankPicture(kind, row, localTracks(kind, row)),
    onOpen: (kind, row) {
      final found = localTracks(kind, row);
      return found.isEmpty ? null : () => openRank(kind, row, found);
    },
    onPlay: (kind, row) {
      final found = localTracks(kind, row);
      return found.isEmpty ? null : () => widget.onPlay(found, 0, row.title);
    },
    onWiden: offline || period == 'all' || period == '365'
        ? null
        : () => choosePeriod('365'),
  );

  void openTab(String value) => setState(() {
    tab = value;
    widget.repository.selectedTab = value;
    offset = 0;
  });

  Widget overview(ListeningReport report) {
    final seeAll = t('See all', 'Ver tudo');
    final tracks = RankCard(
      key: const ValueKey('insights.top-tracks'),
      title: t('Top tracks', 'Faixas mais ouvidas'),
      tone: amberTone,
      columns: 1,
      entries: rankEntries('tracks', report.tracks.take(5).toList()),
      end: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          IconButton(
            tooltip: t('Create playlist', 'Criar playlist'),
            onPressed: matches == null ? null : playlist,
            icon: const MtIcon(Icons.playlist_add, size: 20),
          ),
          OutlinedButton(
            onPressed: () => openTab('tracks'),
            child: Text(seeAll),
          ),
        ],
      ),
    );
    final artists = RankCard(
      key: const ValueKey('insights.top-artists'),
      title: t('Top artists', 'Artistas mais ouvidos'),
      tone: tealTone,
      columns: 1,
      entries: rankEntries('artists', report.artists.take(5).toList()),
      end: OutlinedButton(
        onPressed: () => openTab('artists'),
        child: Text(seeAll),
      ),
    );
    final albums = report.albums.take(5).toList();
    const tones = [plumTone, limeTone, blueTone, roseTone, clayTone];
    return LayoutBuilder(
      builder: (context, size) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          card(activity(report)),
          const SizedBox(height: 20),
          if (size.maxWidth < 900) ...[
            tracks,
            const SizedBox(height: 20),
            artists,
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: tracks),
                const SizedBox(width: 20),
                Expanded(child: artists),
              ],
            ),
          if (albums.isNotEmpty) ...[
            SectionTitle(
              t('Top albums', 'Álbuns mais ouvidos'),
              trailing: TextButton(
                onPressed: () => openTab('albums'),
                child: Text(seeAll),
              ),
            ),
            EvenGrid(
              least: 210,
              most: 5,
              row: 310,
              children: [
                for (final (i, row) in albums.indexed)
                  if (localTracks('albums', row) case final found)
                    AlbumRankCard(
                      key: ValueKey('insights.album.$i'),
                      place: i + 1,
                      tone: tones[i],
                      title: row.title,
                      detail:
                          '${thousands(context, row.count)} ${t('plays', 'reproduções')}',
                      picture: rankPicture('albums', row, found),
                      onTap: found.isEmpty
                          ? null
                          : () => openRank('albums', row, found),
                    ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final open = widget.year;
    if (open == null) return statistics(context);
    return ValueListenableBuilder(
      valueListenable: open,
      builder: (context, year, _) => year == null || profile.isEmpty
          ? statistics(context)
          : YearPage(
              repository: widget.repository,
              user: profile,
              sourceLabel: widget.sourceLabel,
              settings: widget.settings,
              catalog: widget.catalog,
              revision: widget.catalogRevision,
              offline: offline,
              year: year,
              onYear: (value) => open.value = value,
              onBack: () => open.value = null,
              onPlay: widget.onPlay,
              onOpen: widget.onOpen,
              onSaved: widget.onSaved,
            ),
    );
  }

  Widget statistics(BuildContext context) {
    final report = data;
    final complete = report != null && report.complete && report.invalid == 0;
    final colors = Theme.of(context).colorScheme;
    final muted = TextStyle(fontSize: 13, color: colors.onSurfaceVariant);
    return SingleChildScrollView(
      key: const PageStorageKey('listening.insights.scroll'),
      padding: dockPadding(context, const EdgeInsets.fromLTRB(24, 12, 24, 24)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeading(
            t('Statistics', 'Estatísticas'),
            about: t(
              'Your listening story · ${widget.sourceLabel}',
              'Sua história de escuta · ${widget.sourceLabel}',
            ),
            controls: Wrap(
              alignment: WrapAlignment.end,
spacing: 10,
              runSpacing: 10,
              children: [
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 22),
                    shape: const StadiumBorder(),
                    foregroundColor: colors.onSurface,
                    side: BorderSide(
                      color: colors.onSurface.withValues(alpha: .22),
                    ),
                  ),
                  onPressed: report == null || exporting ? null : export,
                  icon: const MtIcon(Icons.file_download, size: 18),
                  label: Text(t('Export CSV', 'Exportar CSV')),
                ),
                PlayPill(
                  label: t('Create playlist', 'Criar playlist'),
                  icon: Icons.playlist_add,
                  onPressed:
                      report == null || openingPlaylist || matches == null
                      ? null
                      : playlist,
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          reportToolbar(),
          if (loading) ...[
            const SizedBox(height: 12),
            const PageBusy(),
            Row(
              children: [
                Expanded(
                  child: Text(
                    totalPages == 0
                        ? t(
                            'Reading ${widget.sourceLabel}…',
                            'Consultando ${widget.sourceLabel}…',
                          )
                        : widget.repository.percentProgress
                        ? '${t('Reading new listens', 'Lendo reproduções novas')}… $currentPage%'
                        : '${t('Page', 'Página')} $currentPage / $totalPages',
                    style: muted,
                  ),
                ),
                TextButton(
                  onPressed: () {
                    request?.cancelled = true;
                    generation++;
                    setState(() => loading = false);
                  },
                  child: Text(t('Cancel', 'Cancelar')),
                ),
              ],
            ),
          ],
          if (error != null)
            Container(
              margin: const EdgeInsets.only(top: 16),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: colors.errorContainer,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  MtIcon(
                    Icons.error_outline,
                    size: 20,
                    color: colors.onErrorContainer,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      error!,
                      style: TextStyle(color: colors.onErrorContainer),
                    ),
                  ),
                ],
              ),
            ),
          if (profile.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 32),
              child: Text(
                t(
                  'Set your Last.fm username and API key in Integrations. Reading public listening data does not require a scrobbling session.',
                  'Informe usuário e chave Last.fm em Integrações. A leitura pública não exige uma sessão de scrobbling.',
                ),
              ),
            ),
          if (report == null && loading && error == null && profile.isNotEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 24),
              child: PageWait.blocks(height: 580),
            ),
          if (report != null) ...[
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '${report.from.millisecondsSinceEpoch == 0 ? t('All time', 'Todo o período') : dateText(report.from.toLocal())} – ${dateText(report.until.toLocal())} · ${t('Source: ${widget.sourceLabel}', 'Fonte: ${widget.sourceLabel}')}',
                  style: muted,
                ),
                if (dataKey != cacheKey)
                  Text(
                    t(
                      'Showing the previously loaded period',
                      'Exibindo o período carregado anteriormente',
                    ),
                    style: muted,
                  ),
                if (!complete)
                  Text(
                    '${t('Partial coverage · loaded data only', 'Cobertura parcial · somente dados carregados')}${report.invalid > 0 ? ' (${report.invalid} ${t('invalid records', 'registros inválidos')})' : ''}',
                    style: muted,
                  ),
                if (!report.complete)
                  TextButton(
                    onPressed: loading || offline || dataKey != cacheKey
                        ? null
                        : () => load(more: true),
                    child: Text(
                      t('Load more history', 'Carregar mais histórico'),
                    ),
                  ),
                if (widget.repository.source == 'listenbrainz')
                  Tooltip(
                    message: t(
                      'ListenBrainz: periods of up to 365 days. Listens already read stay on this computer and only new ones are requested. Only tracks in your library can be played.',
                      'ListenBrainz: períodos de até 365 dias. As reproduções já lidas ficam neste computador e só as novas são consultadas. Apenas faixas presentes na biblioteca podem ser reproduzidas.',
                    ),
                    child: MtIcon(
                      Icons.info_outline,
                      size: 18,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            // The numbers of the period open the page; the other tabs go
            // straight to their list.
            if (tab == 'overview') ...[
              if (widget.year case final open? when profile.isNotEmpty)
                YearEntry(
                  repository: widget.repository,
                  user: profile,
                  catalog: widget.catalog,
                  revision: widget.catalogRevision,
                  onOpen: (year) => open.value = year,
                ),
              numbers(report, complete),
              const SizedBox(height: 20),
              overview(report),
            ]
            else if (tab == 'reports')
              reports(report)
            else
              card(
                ranking(tab, switch (tab) {
                  'artists' => report.artists,
                  'albums' => report.albums,
                  _ => report.tracks,
                }),
              ),
          ],
        ],
      ),
    );
  }
}

/// Bars of the same width from side to side.
class SlotBars extends StatelessWidget {
  const SlotBars(this.values, this.color, {super.key});
  final List<int> values;
  final Color color;
  @override
  Widget build(BuildContext context) {
    final most = values.fold(0, math.max);
    if (most == 0) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, box) => Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        spacing: values.length > 16 ? 4 : 8,
        children: [
          for (final value in values)
            Expanded(
              child: Container(
                height: math.max(5, box.maxHeight * value / most),
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// One rounded mark for each day.
class DayBlocks extends StatelessWidget {
  const DayBlocks({
    super.key,
    required this.marks,
    required this.on,
    required this.off,
  });
  final List<bool> marks;
  final Color on, off;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      const gap = 6.0;
      // As big as they fit in the card.
      var side = 28.0;
      while (side > 8) {
        final columns = ((box.maxWidth + gap) / (side + gap)).floor();
        final rows = (marks.length / math.max(1, columns)).ceil();
        if (rows * (side + gap) - gap <= box.maxHeight) break;
        side--;
      }
      return Align(
        alignment: Alignment.bottomLeft,
        child: Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final mark in marks)
              Container(
                width: side,
                height: side,
                decoration: BoxDecoration(
                  color: mark ? on : off,
                  borderRadius: BorderRadius.circular(side * .3),
                ),
              ),
          ],
        ),
      );
    },
  );
}

/// An album of the ranking: its place behind the cover.
class AlbumRankCard extends StatelessWidget {
  const AlbumRankCard({
    super.key,
    required this.place,
    required this.tone,
    required this.title,
    required this.detail,
    required this.picture,
    this.onTap,
  });
  final int place;
  final Tone tone;
  final String title, detail;
  final Widget picture;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final side = math.min(168.0, box.maxWidth * .66);
      return VividCard(
        tone: tone,
        radius: 32,
        onTap: onTap,
        art: [
          Positioned(
            left: 4,
            top: -8,
            child: GhostText('$place', 210, tone.ghost),
          ),
          Positioned(
            right: 18,
            top: 56,
            width: side,
            height: side,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: picture,
            ),
          ),
        ],
        children: [
          Positioned(
            left: 22,
            right: 18,
            bottom: 18,
            child: CardHeading(
              title,
              tone: tone,
              size: 20,
              maxLines: 1,
              detail: detail,
            ),
          ),
        ],
      );
    },
  );
}

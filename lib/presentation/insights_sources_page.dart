import 'dart:async';
import 'package:flutter/material.dart';

import '../sources/provider_connections.dart';
import '../domain/track.dart';
import '../infrastructure/brainz.dart';
import '../infrastructure/lastfm.dart';
import '../library/alternative_insights.dart';
import '../library/listening_insights.dart';
import '../library/catalog.dart';
import '../persistence/library_store.dart';
import '../settings/app_settings.dart';
import 'listening_insights_page.dart';
import 'ui_language.dart';

Map<String, String> availableInsightSources({
  required bool lastfm,
  required bool listenbrainz,
  bool together = false,
}) => {
  if (together) 'all': 'Tudo',
  if (lastfm) 'lastfm': 'Last.fm',
  if (listenbrainz) 'listenbrainz': 'ListenBrainz',
  'local': 'Local',
};

/// Where the statistics start: the source and its user.
({String source, String user, Map<String, String> available}) insightsChoice(
  ProviderConnections p, [
  String? selected,
]) {
  final available = availableInsightSources(
    lastfm:
        p.lastfmConnected &&
        (p.preferences.getBool('lastfm.recommendations') ?? true),
    listenbrainz: p.listenBrainz.user.isNotEmpty,
    together: p.unifiedHistory && (p.playHistory?.plays ?? 0) > 0,
  );
  final preferred = p.dataPriority.name;
  final source = available.containsKey(selected)
      ? selected!
      : available.containsKey('all')
      ? 'all'
      : available.containsKey(preferred)
      ? preferred
      : available.keys.first;
  return (
    source: source,
    user: source == 'local' || source == 'all'
        ? 'Music Time'
        : source == 'lastfm'
        ? (p.preferences.getString('lastfm.profile_user') ?? '').trim()
        : p.listenBrainz.user,
    available: available,
  );
}

class InsightsSourceRepositories {
  InsightsSourceRepositories(this.store, this.providers, {this.catalog});
  final List<Track> Function()? catalog;
  final LibraryStore store;
  final ProviderConnections providers;

  /// The year open over the statistics, when there is one.
  final year = ValueNotifier<int?>(null);

  /// The month the reports open with ("2026-11"), asked from Home.
  final month = ValueNotifier<String?>(null);

  ListeningInsightsRepository of(
    String source,
    ListeningInsightsRepository lastfm,
  ) => switch (source) {
    'local' => local,
    'all' => all,
    'lastfm' => lastfm,
    _ => brainz,
  };
  Future<LastFmClient> localApi() async => LastFmClient(
    providers.client,
    apiKey: '',
    apiSecret: '',
    allowReads: () => false,
  );
  late final local = AlternativeInsights(
    store,
    localApi,
    source: 'local',
  );

  /// This app and what other players registered, each play once.
  late final all = AlternativeInsights(store, localApi, source: 'all');
  late final brainz = AlternativeInsights(
    store,
    localApi,
    source: 'listenbrainz',
    catalog: catalog,
    gathered: () => unawaited(providers.playHistory?.gathered()),
    transport: BrainzTransport(
      providers.client,
      'api.listenbrainz.org',
      allowed: () =>
          providers.integrationReadsAllowed &&
          providers.listenBrainz.user.isNotEmpty,
    ),
    allowed: () =>
        providers.integrationReadsAllowed &&
        providers.listenBrainz.user.isNotEmpty,
  );
}

class InsightsSourcesPage extends StatefulWidget {
  const InsightsSourcesPage({
    super.key,
    required this.providers,
    required this.repository,
    required this.sources,
    required this.settings,
    required this.store,
    required this.catalog,
    required this.catalogRevision,
    required this.availableOffline,
    required this.onPlay,
    required this.onSaved,
    required this.onConfigure,
    required this.onOpen,
  });
  final ProviderConnections providers;
  final ListeningInsightsRepository repository;
  final InsightsSourceRepositories sources;
  final AppSettings settings;
  final LibraryStore store;
  final List<Track> catalog;
  final int catalogRevision;
  final Future<Set<String>> Function() availableOffline;
  final Future<void> Function(List<Track>, int, String) onPlay;
  final VoidCallback onSaved, onConfigure;
  final void Function(String, CatalogGroup) onOpen;
  @override
  State<InsightsSourcesPage> createState() => _InsightsSourcesPageState();
}

class _InsightsSourcesPageState extends State<InsightsSourcesPage> {
  /// A choice in the menu lasts for this view; the priority setting decides
  /// where the page starts.
  String? selected;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.providers,
    builder: (context, _) {
      final p = widget.providers;
      final (:source, :user, :available) = insightsChoice(p, selected);
      final repository = widget.sources.of(source, widget.repository);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ListeningInsightsPage(
              key: ValueKey('$source:$user'),
              year: widget.sources.year,
              month: widget.sources.month,
              repository: repository,
              profileUser: user,
              sourceLabel: ui(context, available[source]!),
              sources: {
                for (final entry in available.entries)
                  entry.key: ui(context, entry.value),
              },
              source: source,
              onSource: (value) => setState(() => selected = value),
              settings: widget.settings,
              store: widget.store,
              catalog: widget.catalog,
              catalogRevision: widget.catalogRevision,
              arrived: p.playHistory?.arrived ?? 0,
              onRefresh: source == 'all' ? p.playHistory?.gathered : null,
              onRefreshed: source == 'all' ? p.playHistory?.update : null,
              brainzUser: p.listenBrainz.user,
              availableOffline: widget.availableOffline,
              onPlay: widget.onPlay,
              onSaved: widget.onSaved,
              onConfigure: widget.onConfigure,
              onOpen: widget.onOpen,
            ),
          ),
        ],
      );
    },
  );
}

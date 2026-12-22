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
import '../library/insight_artist_templates.dart';
import 'listening_insights_page.dart';
import 'ui_language.dart';

Map<String, String> availableInsightSources({
  required bool lastfm,
  required bool listenbrainz,
}) => {
  if (lastfm) 'lastfm': 'Last.fm',
  if (listenbrainz) 'listenbrainz': 'ListenBrainz',
  'local': 'Local',
};

class InsightsSourceRepositories {
  InsightsSourceRepositories(this.store, this.providers, {this.catalog});
  final List<Track> Function()? catalog;
  final LibraryStore store;
  final ProviderConnections providers;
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
  late final brainz = AlternativeInsights(
    store,
    localApi,
    source: 'listenbrainz',
    catalog: catalog,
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
      final lastUser = (p.preferences.getString('lastfm.profile_user') ?? '')
          .trim();
      final available = availableInsightSources(
        lastfm:
            p.lastfmConnected &&
            (p.preferences.getBool('lastfm.recommendations') ?? true),
        listenbrainz: p.listenBrainz.user.isNotEmpty,
      );
      final preferred = p.dataPriority.name;
      final source = available.containsKey(selected)
          ? selected!
          : available.containsKey(preferred)
          ? preferred
          : available.keys.first;
      final user = source == 'local'
          ? 'Music Time'
          : source == 'lastfm'
          ? lastUser
          : p.listenBrainz.user;
      final repository = source == 'local'
          ? widget.sources.local
          : source == 'lastfm'
          ? widget.repository
          : widget.sources.brainz;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
            child: Row(
              children: [
                if (available.length > 1)
                  DropdownButton<String>(
                    borderRadius: BorderRadius.circular(16),
                    key: const ValueKey('insights.source'),
                    value: source,
                    items: [
                      for (final item in available.entries)
                        DropdownMenuItem(
                          value: item.key,
                          child: Text(item.value),
                        ),
                    ],
                    onChanged: (value) => setState(() => selected = value),
                  )
                else
                  UiText(
                    'Insights locais',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                const Spacer(),
                TextButton(
                  onPressed: widget.onConfigure,
                  child: const UiText('Integrações'),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListeningInsightsPage(
              key: ValueKey('$source:$user'),
              repository: repository,
              artistTemplates: InsightArtistTemplates(
                widget.store,
                p.lastfm,
                community: p.community,
              ),
              profileUser: user,
              sourceLabel: available[source]!,
              settings: widget.settings,
              store: widget.store,
              catalog: widget.catalog,
              catalogRevision: widget.catalogRevision,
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

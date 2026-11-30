import 'design_icon.dart';

import 'package:flutter/material.dart';

import '../sources/provider_connections.dart';
import '../domain/track.dart';
import '../library/catalog.dart';
import '../library/artist_similarity.dart';
import '../library/community_data.dart';
import 'artist_portrait.dart';
import 'ui_language.dart';

class LastFmInsights extends StatefulWidget {
  const LastFmInsights({
    super.key,
    required this.providers,
    required this.artist,
    required this.catalog,
    this.album,
    this.onArtist,
  });
  final ProviderConnections providers;
  final String artist;
  final String? album;
  final List<Track> catalog;
  final void Function(String)? onArtist;
  @override
  State<LastFmInsights> createState() => _LastFmInsightsState();
}

class _LastFmInsightsState extends State<LastFmInsights> {
  Future<Map<String, dynamic>>? data;
  /// Loaded in advance so that an unknown album shows no card.
  bool get listenBrainzAlbum =>
      widget.album != null && widget.providers.listenBrainzCatalog.enabled;

  @override
  void initState() {
    super.initState();
    if (widget.album == null || listenBrainzAlbum) data = load();
  }

  Future<Map<String, dynamic>> load() async {
    if (widget.album == null) {
      final result =
          await ArtistSimilarity(
            widget.providers.store,
            widget.providers.lastfm,
            community: widget.providers.community,
          ).lookup(
            widget.artist,
            offline: !widget.providers.integrationReadsAllowed,
          );
      final display = <String, String>{
        for (final track in widget.catalog)
          for (final name in [...track.artistNames, ...track.albumArtistNames])
            artistNameKey(name): name,
      };
      return {
        'similarartists': {
          'artist': [
            for (final name in result.names)
              {'name': display[artistNameKey(name)] ?? name},
          ],
        },
      };
    }
    return albumData();
  }

  /// Album numbers from the prioritised service, or from the other one.
  Future<Map<String, dynamic>> albumData() async {
    final first = widget.providers.dataPriority;
    Object? failure;
    for (final source in [
      first,
      ...DataSource.values.where((s) => s != first),
    ]) {
      try {
        final found = source == DataSource.lastfm
            ? await lastfmAlbum()
            : await listenBrainzData();
        if (found != null) return {...found, 'source': source.label};
      } catch (error) {
        failure ??= error;
      }
    }
    if (failure != null) throw failure;
    return {};
  }

  Future<Map<String, dynamic>?> lastfmAlbum() async {
    // Album popularity needs a Pro key.
    if (!widget.providers.lastfmPro) return null;
    final api = await widget.providers.lastfm();
    final album = await api.readProfile('album.getInfo', {
      'artist': widget.artist,
      'album': widget.album!,
      'autocorrect': '0',
    });
    final top = await api.readProfile('artist.getTopTracks', {
      'artist': widget.artist,
      'limit': '200',
      'autocorrect': '0',
    });
    return {...album, ...top};
  }

  Future<Map<String, dynamic>?> listenBrainzData() async {
    final catalog = widget.providers.listenBrainzCatalog;
    if (!catalog.enabled) return null;
    final offline = !widget.providers.integrationReadsAllowed;
    final numbers = await catalog.albumPopularity(
      widget.artist,
      widget.album!,
      offline: offline,
    );
    if (numbers == null) return null;
    var tracks = <({String title, int plays})>[];
    try {
      tracks = await catalog.artistTopCounts(widget.artist, offline: offline);
    } catch (_) {
      // The album numbers are still useful without the track list.
    }
    return {
      'album': {'playcount': numbers.plays, 'listeners': numbers.listeners},
      'toptracks': {
        'track': [
          for (final t in tracks) {'name': t.title, 'playcount': t.plays},
        ],
      },
    };
  }

  @override
  Widget build(BuildContext context) {
    if (widget.album == null) return card(context);
    final pro = widget.providers.lastfmPro;
    if (!listenBrainzAlbum) {
      return pro ? card(context) : const SizedBox.shrink();
    }
    return FutureBuilder<Map<String, dynamic>>(
      future: data,
      builder: (context, snapshot) {
        // With Pro, a failure keeps the card so it can be retried.
        if (snapshot.hasError && pro) return card(context);
        final found = snapshot.data;
        if (found == null || found.isEmpty) return const SizedBox.shrink();
        return card(context, source: found['source'] as String?);
      },
    );
  }

  Widget card(BuildContext context, {String? source}) => Card(
    margin: EdgeInsets.zero,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    child: ExpansionTile(
      tilePadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      childrenPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      initiallyExpanded: widget.album == null,
      title: Text(
        widget.album == null
            ? ui(context, 'Artistas relacionados')
            : [
                ui(context, 'Popularidade do álbum'),
                if (source != null) source,
              ].join(' · '),
        style: Theme.of(context).textTheme.headlineSmall
            ?.copyWith(fontSize: 22, fontWeight: FontWeight.bold),
      ),
      onExpansionChanged: (open) {
        if (open && data == null) setState(() => data = load());
      },
      children: [
        if (data != null)
          FutureBuilder<Map<String, dynamic>>(
            future: data,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return ListTile(
                  title: const UiText(
                    'Não foi possível carregar os dados. Tente novamente.',
                  ),
                  trailing: IconButton(
                    tooltip: ui(context, 'Tentar novamente'),
                    icon: const MtIcon(Icons.refresh),
                    onPressed: () => setState(() => data = load()),
                  ),
                );
              }
              if (!snapshot.hasData) return const LinearProgressIndicator();
              final body = snapshot.data!;
              if (widget.album == null) {
                final raw = body['similarartists']?['artist'];
                final rows = raw is List ? raw : [];
                final names = widget.catalog
                    .expand((t) => [...t.artistNames, ...t.albumArtistNames])
                    .map(matchKey)
                    .toSet();
                final known = rows
                    .where(
                      (row) =>
                          row is Map &&
                          row['name'] is String &&
                          names.contains(matchKey(row['name'] as String)),
                    )
                    .take(12)
                    .toList();
                if (known.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.zero,
                    child: UiText('No similar artists found in your library.'),
                  );
                }
                return Padding(
                  padding: EdgeInsets.zero,
                  child: Wrap(
                    spacing: 24,
                    runSpacing: 24,
                    children: [
                      for (final row in known)
                        SizedBox(
                          width: 144,
                          child: InkWell(
                            onTap: () =>
                                widget.onArtist?.call(row['name'] as String),
                            child: Column(
                              children: [
                                SizedBox.square(
                                  dimension: 144,
                                  child: ArtistPortrait(
                                    artist: row['name'] as String,
                                    enabled:
                                        widget.providers.preferences.getBool(
                                          'visual.artist_photos',
                                        ) ??
                                        true,
                                    cachedOnly: !widget
                                        .providers
                                        .integrationReadsAllowed,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  row['name'] as String,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              }
              final album = body['album'] is Map ? body['album'] as Map : {};
              final plays = int.tryParse('${album['playcount']}'),
                  listeners = int.tryParse('${album['listeners']}');
              final raw = body['toptracks']?['track'];
              final rows = raw is List ? raw : [];
              final titles = widget.catalog
                  .map((t) => matchKey(t.title))
                  .toSet();
              final known = rows
                  .where(
                    (r) =>
                        r is Map && titles.contains(matchKey('${r['name']}')),
                  )
                  .take(5)
                  .toList();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (plays != null)
                    Text('${ui(context, 'Community album plays')}: $plays'),
                  if (listeners != null)
                    Text('${ui(context, 'Community listeners')}: $listeners'),
                  const SizedBox(height: 16),
                  const UiText(
                    'Faixas presentes neste álbum entre as mais ouvidas do artista',
                  ),
                  const UiText(
                    'Contagens globais por faixa; não representam suas reproduções locais ou uma edição específica.',
                  ),
                  for (final row in known)
                    ListTile(
                      title: Text('${row['name']}'),
                      subtitle: UiText(
                        int.tryParse('${row['playcount']}') == null
                            ? 'Contagem não informada'
                            : '${row['playcount']} ${ui(context, 'Global plays')}',
                      ),
                    ),
                  if (known.isEmpty)
                    const UiText(
                      'Nenhuma faixa correspondente no ranking retornado.',
                    ),
                ],
              );
            },
          ),
      ],
    ),
  );
}

import 'design_icon.dart';
import 'vivid.dart';

import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../sources/provider_connections.dart';
import '../domain/track.dart';
import '../library/catalog.dart';
import '../library/artist_similarity.dart';
import '../library/community_data.dart';
import 'artist_portrait.dart';
import 'ui_language.dart';
import 'design_tokens.dart';

/// [matchKey] of the names already seen: a library repeats each one many
/// times, and the page of an artist looks through all of it.
final _nameKeys = <String, String>{};
String _nameKey(String name) {
  if (_nameKeys.length > 60000) _nameKeys.clear();
  return _nameKeys[name] ??= matchKey(name);
}

/// The artists of a library, kept while it is the same.
(String, int, Set<String>)? _artistsHere;
Set<String> _artistsOf(List<Track> catalog, String version) {
  if (_artistsHere case (final String of, final int size, final names)
      when of == version && size == catalog.length) {
    return names;
  }
  final names = <String>{
    for (final t in catalog) ...t.artistNames,
    for (final t in catalog) ...t.albumArtistNames,
  }.map(_nameKey).toSet();
  _artistsHere = (version, catalog.length, names);
  return names;
}

class LastFmInsights extends StatefulWidget {
  const LastFmInsights({
    super.key,
    required this.providers,
    required this.artist,
    required this.catalog,
    this.album,
    this.onArtist,
    this.version,
  });

  /// Changes with [catalog]; without it the catalog is read in every build.
  final String? version;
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

  Future<ArtistNumbers>? numbers;

  /// The artists of the library, when there is something to compare.
  Set<String> namesFor(List<Object?> rows) => rows.isEmpty
      ? const {}
      : _artistsOf(
          widget.catalog,
          widget.version ?? '${identityHashCode(widget.catalog)}',
        );

  @override
  void initState() {
    super.initState();
    if (widget.album == null || listenBrainzAlbum) data = load();
    if (widget.album == null) numbers = loadNumbers();
  }

  /// Your plays plus the community numbers of the prioritised service.
  Future<ArtistNumbers> loadNumbers() async {
    final key = matchKey(widget.artist);
    final ids = [
      for (final t in widget.catalog)
        if (t.artistNames.any((n) => _nameKey(n) == key) ||
            t.albumArtistNames.any((n) => _nameKey(n) == key))
          t.id,
    ];
    var mine = 0;
    if (ids.isNotEmpty) {
      try {
        final rows = await widget.providers.store.database.rawQuery(
          'SELECT count(*) AS n FROM all_plays WHERE track_id IN (SELECT value FROM json_each(?))',
          [jsonEncode(ids.toSet().toList())],
        );
        mine = (rows.first['n'] as int?) ?? 0;
      } catch (_) {
        // History is optional here.
      }
    }
    final offline = !widget.providers.integrationReadsAllowed;
    final first = widget.providers.dataPriority;
    for (final source in [
      first,
      ...DataSource.values.where((s) => s != first),
    ]) {
      try {
        if (source == DataSource.lastfm && widget.providers.lastfmPro &&
            !offline) {
          final api = await widget.providers.lastfm();
          final user = widget.providers.profileIndex.user.trim();
          final body = await api.readProfile('artist.getInfo', {
            'artist': widget.artist,
            'autocorrect': '0',
            if (user.isNotEmpty) 'username': user,
          });
          final artist = body['artist'];
          if (artist is! Map) continue;
          final stats = artist['stats'] is Map ? artist['stats'] as Map : {};
          final rawTags = artist['tags'] is Map
              ? (artist['tags'] as Map)['tag']
              : null;
          final bio = artist['bio'] is Map
              ? '${(artist['bio'] as Map)['summary'] ?? ''}'
              : '';
          final own = int.tryParse('${stats['userplaycount']}');
          return ArtistNumbers(
            source: source.label,
            mine: own ?? mine,
            fromProfile: own != null,
            listeners: int.tryParse('${stats['listeners']}'),
            plays: int.tryParse('${stats['playcount']}'),
            tags: [
              for (final tag in (rawTags is List
                  ? rawTags
                  : rawTags is Map
                  ? [rawTags]
                  : const []))
                if (tag is Map && tag['name'] is String) tag['name'] as String,
            ].take(5).toList(),
            summary: bio
                .replaceAll(RegExp(r'<a [^>]*>.*?</a>', dotAll: true), '')
                .replaceAll(RegExp(r'<[^>]+>'), '')
                .trim(),
          );
        }
        if (source == DataSource.listenbrainz &&
            widget.providers.listenBrainzCatalog.enabled) {
          final found = await widget.providers.listenBrainzCatalog
              .artistPopularity(widget.artist, offline: offline);
          if (found == null) continue;
          return ArtistNumbers(
            source: source.label,
            mine: mine,
            listeners: found.listeners,
            plays: found.plays,
          );
        }
      } catch (_) {
        // Try the other service.
      }
    }
    return ArtistNumbers(mine: mine);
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
    if (widget.album == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [similarSection(context), numbersCard(context)],
      );
    }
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
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(32),
      side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
    ),
    clipBehavior: Clip.antiAlias,
    child: ExpansionTile(
      shape: const Border(),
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
                final names = namesFor(rows);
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
                            // Cards react to hover on the artwork (CoverStack), not with a box.
                            hoverColor: Colors.transparent,
                            highlightColor: Colors.transparent,
                            splashFactory: NoSplash.splashFactory,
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
                    'Reproduções de todos os ouvintes do serviço, não as suas.',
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

  /// 4.0 design: a row of round portraits under "Similar artists".
  Widget similarSection(BuildContext context) =>
      FutureBuilder<Map<String, dynamic>>(
        future: data,
        builder: (context, snapshot) {
          final raw = snapshot.data?['similarartists']?['artist'];
          final rows = raw is List ? raw : const [];
          final names = namesFor(rows);
          final known = [
            for (final row in rows)
              if (row is Map &&
                  row['name'] is String &&
                  names.contains(matchKey(row['name'] as String)))
                row['name'] as String,
          ].take(12).toList();
          if (known.isEmpty) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.only(bottom: 40),
            child: LayoutBuilder(
              key: const ValueKey('artist.similar'),
              builder: (context, box) {
                const gap = 20.0;
                final columns = math.max(
                  2,
                  ((box.maxWidth + gap) / (156 + gap)).floor(),
                );
                final each = ((box.maxWidth - gap * (columns - 1)) / columns)
                    .floorToDouble();
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SectionTitle(ui(context, 'Artistas relacionados'), top: 0),
                    Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      children: [
                        for (final name in known.take(columns * 2))
                          SizedBox(
                            width: each,
                            child: InkWell(
                              hoverColor: Colors.transparent,
                              highlightColor: Colors.transparent,
                              splashFactory: NoSplash.splashFactory,
                              borderRadius: BorderRadius.circular(16),
                              onTap: () => widget.onArtist?.call(name),
                              child: Column(
                                children: [
                                  AspectRatio(
                                    aspectRatio: 1,
                                    child: ClipOval(
                                      child: ArtistPortrait(
                                        artist: name,
                                        enabled:
                                            widget.providers.preferences
                                                .getBool(
                                                  'visual.artist_photos',
                                                ) ??
                                            true,
                                        cachedOnly: !widget
                                            .providers
                                            .integrationReadsAllowed,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                );
              },
            ),
          );
        },
      );

  static String compact(int value) {
    String trim(double v) =>
        v >= 100 ? v.round().toString() : v.toStringAsFixed(1).replaceAll('.0', '');
    if (value >= 1000000000) return '${trim(value / 1e9)}B';
    if (value >= 1000000) return '${trim(value / 1e6)}M';
    if (value >= 10000) return '${trim(value / 1e3)}K';
    final digits = value.toString();
    return digits.length > 3
        ? '${digits.substring(0, digits.length - 3)},${digits.substring(digits.length - 3)}'
        : digits;
  }

  /// Listening numbers for the artist, from your history and the community.
  Widget numbersCard(BuildContext context) => FutureBuilder<ArtistNumbers>(
    future: numbers,
    builder: (context, snapshot) {
      final n = snapshot.data;
      if (n == null || (n.mine == 0 && n.source == null)) {
        return const SizedBox.shrink();
      }
      final colors = Theme.of(context).colorScheme;
      final muted = TextStyle(fontSize: 12, color: colors.onSurfaceVariant);
      Widget stat(String value, String label) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: displayStyle(40, color: colors.onSurface),
          ),
          const SizedBox(height: 4),
          UiText(label, style: muted.copyWith(fontSize: 14)),
        ],
      );
      return Container(
        key: const ValueKey('artist.numbers'),
        padding: const EdgeInsets.all(28),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(36),
          border: Border.all(color: colors.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: UiText(
                    n.source ?? 'Sua escuta',
                    style: TextStyle(
                      fontFamily: MtDesign.headingFont,
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      color: colors.onSurface,
                    ),
                  ),
                ),
                UiText(
                  n.fromProfile
                      ? 'Do seu perfil'
                      : n.source == null
                      ? 'Do seu histórico'
                      : 'Dados da comunidade',
                  style: muted,
                ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 40,
              runSpacing: 12,
              children: [
                stat(compact(n.mine), 'Suas reproduções'),
                if (n.listeners != null) stat(compact(n.listeners!), 'Ouvintes'),
                if (n.plays != null)
                  stat(
                    compact(n.plays!),
                    n.source == DataSource.lastfm.label
                        ? 'Scrobbles'
                        : 'Reproduções',
                  ),
              ],
            ),
            if (n.tags.isNotEmpty) ...[
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final tag in n.tags)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: colors.secondaryContainer,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        tag,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: colors.onSecondaryContainer,
                        ),
                      ),
                    ),
                ],
              ),
            ],
            if (n.summary.isNotEmpty) ...[
              const SizedBox(height: 14),
              Text(
                n.summary,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant),
              ),
            ],
          ],
        ),
      );
    },
  );
}

class ArtistNumbers {
  const ArtistNumbers({
    required this.mine,
    this.source,
    this.fromProfile = false,
    this.listeners,
    this.plays,
    this.tags = const [],
    this.summary = '',
  });
  final String? source;
  final int mine;
  final bool fromProfile;
  final int? listeners, plays;
  final List<String> tags;
  final String summary;
}

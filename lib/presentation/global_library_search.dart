import 'design_icon.dart';

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../domain/track.dart';
import '../library/catalog.dart';
import '../persistence/library_store.dart';
import 'now_playing_artwork.dart';
import 'artist_portrait.dart';
import 'design_tokens.dart';
import 'ui_language.dart';

typedef SearchWork = ({List<Track> tracks, String query});

class GlobalSearchData {
  const GlobalSearchData(this.tracks, this.albums, this.artists);
  final List<Track> tracks;
  final List<CatalogGroup> albums, artists;
}

GlobalSearchData searchLibrary(SearchWork work) {
  final query = searchKey(work.query.trim());
  final index = CatalogIndex(
    tracks: work.tracks,
    favorites: {},
    offline: {},
    stats: {},
    sources: {},
  );
  bool matches(String value) => searchKey(value).contains(query);
  final artists = <String, CatalogGroup>{};
  for (final group in [
    ...index.groups('artists', work.tracks),
    ...index.groups('albumArtists', work.tracks),
  ]) {
    if (!matches(group.name)) continue;
    final key = artistNameKey(group.name);
    final previous = artists[key];
    artists[key] = CatalogGroup(
      group.id,
      group.name,
      {
        for (final track in [...?previous?.tracks, ...group.tracks])
          track.id: track,
      }.values.toList(),
    );
  }
  return GlobalSearchData(
    work.tracks
        .where(
          (t) => matches(
            '${t.title} ${t.artistNames.join(' ')} ${t.albumArtistNames.join(' ')} ${t.album} ${t.genreNames.join(' ')} ${t.year ?? ''}',
          ),
        )
        .take(30)
        .toList(),
    index
        .groups('albums', work.tracks)
        .where(
          (g) =>
              matches('${g.name} ${g.tracks.first.albumArtistNames.join(' ')}'),
        )
        .take(20)
        .toList(),
    artists.values.take(20).toList(),
  );
}

class GlobalLibrarySearch extends StatefulWidget {
  const GlobalLibrarySearch({
    super.key,
    required this.tracks,
    required this.query,
    required this.store,
    required this.onOpen,
    required this.onPlaylist,
    this.revision = 0,
  });
  final List<Track> tracks;
  final String query;
  final LibraryStore store;
  final int revision;
  final void Function(String, CatalogGroup) onOpen;
  final void Function(int) onPlaylist;
  @override
  State<GlobalLibrarySearch> createState() => _GlobalLibrarySearchState();
}

class _GlobalLibrarySearchState extends State<GlobalLibrarySearch> {
  Timer? timer;
  int generation = 0;
  GlobalSearchData? result;
  bool failed = false;
  String tab = 'all';
  List<Map<String, Object?>> playlists = [];
  @override
  void initState() {
    super.initState();
    search();
  }

  @override
  void didUpdateWidget(covariant GlobalLibrarySearch old) {
    super.didUpdateWidget(old);
    if (old.query != widget.query ||
        old.revision != widget.revision ||
        !listEquals(old.tracks, widget.tracks)) {
      search();
    }
  }

  void search() {
    timer?.cancel();
    final request = ++generation;
    failed = false;
    timer = Timer(const Duration(milliseconds: 220), () async {
      try {
        final work = (
          tracks: List<Track>.of(widget.tracks),
          query: widget.query,
        );
        final data = widget.tracks.length >= 1000
            ? await compute(searchLibrary, work)
            : searchLibrary(work);
        if (!mounted || request != generation) return;
        final rows = await widget.store.playlists();
        if (mounted && request == generation) {
          setState(() {
            result = data;
            playlists = rows
                .where(
                  (r) =>
                      searchKey(r['name'] as String)
                          .contains(searchKey(widget.query)),
                )
                .take(20)
                .toList();
          });
        }
      } catch (_) {
        if (mounted && request == generation) setState(() => failed = true);
      }
    });
  }

  @override
  void dispose() {
    generation++;
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (failed) {
      return Center(
        child: TextButton(
          onPressed: search,
          child: const UiText('Não foi possível pesquisar. Tente novamente.'),
        ),
      );
    }
    final data = result;
    if (data == null) return const Center(child: CircularProgressIndicator());
    final colors = Theme.of(context).colorScheme;
    final needle = widget.query.trim().toLowerCase();
    Widget highlighted(String text, TextStyle style) {
      final at = needle.isEmpty ? -1 : text.toLowerCase().indexOf(needle);
      if (at < 0) {
        return Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: style,
        );
      }
      return Text.rich(
        TextSpan(
          style: style,
          children: [
            TextSpan(text: text.substring(0, at)),
            TextSpan(
              text: text.substring(at, at + needle.length),
              style: TextStyle(
                color: mtAccentText(context),
                fontWeight: FontWeight.w700,
              ),
            ),
            TextSpan(text: text.substring(at + needle.length)),
          ],
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
    }

    Widget heading(String title) => Padding(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 6),
      child: Text(
        ui(context, title).toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: .8,
          color: colors.onSurfaceVariant,
        ),
      ),
    );
    Widget link(
      String title,
      String subtitle,
      Widget cover,
      VoidCallback open, {
      bool round = false,
    }) => InkWell(
      onTap: open,
      borderRadius: BorderRadius.circular(14),
      hoverColor: colors.secondaryContainer,
      child: SizedBox(
        height: 56,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(round ? 19 : 10),
                child: SizedBox.square(dimension: 38, child: cover),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    highlighted(
                      title,
                      const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              MtIcon(
                Icons.arrow_forward,
                size: 18,
                color: colors.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
    final counts = {
      'all':
          data.artists.length +
          data.albums.length +
          data.tracks.length +
          playlists.length,
      'artists': data.artists.length,
      'albums': data.albums.length,
      'songs': data.tracks.length,
      'playlists': playlists.length,
    };
    const labels = {
      'all': 'Todos',
      'artists': 'Artistas',
      'albums': 'Álbuns',
      'songs': 'Músicas',
      'playlists': 'Playlists',
    };
    bool shows(String kind) => tab == 'all' || tab == kind;
    final tabs = Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          spacing: 8,
          children: [
            for (final entry in labels.entries)
              if (entry.key == 'all' || counts[entry.key]! > 0)
                ChoiceChip(
                  key: ValueKey('search.global.tab.${entry.key}'),
                  label: Text('${ui(context, entry.value)} ${counts[entry.key]}'),
                  selected: tab == entry.key,
                  showCheckmark: false,
                  visualDensity: VisualDensity.compact,
                  shape: const StadiumBorder(),
                  selectedColor: colors.primary,
                  labelStyle: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: tab == entry.key ? colors.onPrimary : colors.onSurface,
                  ),
                  onSelected: (_) => setState(() => tab = entry.key),
                ),
          ],
        ),
      ),
    );
    final empty = counts['all'] == 0;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Column(
                children: [
                  tabs,
                  Expanded(
                    child: ListView(
                      key: const ValueKey('search.global.results'),
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                      children: [
                        heading('Resultados na biblioteca'),
                        if (empty)
                          const Padding(
                            padding: EdgeInsets.all(12),
                            child: UiText('Nenhum resultado.'),
                          ),
                        if (shows('artists') && data.artists.isNotEmpty)
                          heading('Artistas'),
                        if (shows('artists'))
                          for (final artist in data.artists)
                            link(
                              artist.name,
                              ui(context, 'Abrir na biblioteca'),
                              ArtistPortrait(artist: artist.name, enabled: false),
                              () => widget.onOpen('artists', artist),
                              round: true,
                            ),
                        if (shows('albums') && data.albums.isNotEmpty)
                          heading('Álbuns'),
                        if (shows('albums'))
                          for (final album in data.albums)
                            link(
                              album.name,
                              album.tracks.first.albumArtistNames.join('; '),
                              TrackCover(track: album.tracks.first, album: true),
                              () => widget.onOpen('albums', album),
                            ),
                        if (shows('songs') && data.tracks.isNotEmpty)
                          heading('Músicas'),
                        if (shows('songs'))
                          for (final track in data.tracks)
                            link(
                              track.title,
                              track.artistNames.join('; '),
                              TrackCover(track: track),
                              () => widget.onOpen(
                                'songs',
                                CatalogGroup(
                                  'track:${track.id}',
                                  track.title,
                                  [track],
                                ),
                              ),
                            ),
                        if (shows('playlists') && playlists.isNotEmpty)
                          heading('Playlists'),
                        if (shows('playlists'))
                          for (final playlist in playlists)
                            link(
                              playlist['name'] as String,
                              ui(context, 'Abrir na biblioteca'),
                              const MtIcon(Icons.queue_music),
                              () => widget.onPlaylist(playlist['id'] as int),
                            ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

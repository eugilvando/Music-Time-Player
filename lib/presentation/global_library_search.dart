import 'design_icon.dart';

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../domain/track.dart';
import '../library/artist_selection.dart';
import '../library/catalog.dart';
import '../library/library_desk.dart';
import '../library/local_metadata.dart';
import '../persistence/library_store.dart';
import 'now_playing_artwork.dart';
import 'artist_portrait.dart';
import 'design_tokens.dart';
import 'home_tiles.dart';
import 'item_action_region.dart';
import 'ui_language.dart';
import 'vivid.dart';
import 'vivid_rows.dart';
import 'page_wait.dart';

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
        .take(200)
        .toList(),
    index
        .groups('albums', work.tracks)
        .where(
          (g) =>
              matches('${g.name} ${g.tracks.first.albumArtistNames.join(' ')}'),
        )
        .take(100)
        .toList(),
    artists.values.take(100).toList(),
  );
}

/// [searchLibrary] where the library already is, without copying it again.
GlobalSearchData _searchAtDesk(CatalogIndex index, String query) =>
    searchLibrary((tracks: index.tracks, query: query));

class GlobalLibrarySearch extends StatefulWidget {
  const GlobalLibrarySearch({
    super.key,
    required this.tracks,
    required this.query,
    required this.store,
    required this.onOpen,
    required this.onPlaylist,
    this.revision = 0,
    this.onPlay,
    this.trackActions,
    this.photos = false,
    this.playing,
    this.onAddToPlaylist,
  });

  /// The song in the player.
  final String? playing;
  final void Function(List<Track> tracks)? onAddToPlaylist;

  /// The portraits chosen in Settings.
  final bool photos;
  final List<Track> tracks;
  final String query;
  final LibraryStore store;
  final int revision;
  final void Function(String, CatalogGroup) onOpen;
  final void Function(int) onPlaylist;
  final void Function(List<Track> tracks, int index)? onPlay;
  final Widget Function(Track track)? trackActions;
  @override
  State<GlobalLibrarySearch> createState() => _GlobalLibrarySearchState();
}

class _GlobalLibrarySearchState extends State<GlobalLibrarySearch> {
  Timer? timer;
  int generation = 0;
  GlobalSearchData? result;
  bool failed = false, searching = false;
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
    searching = true;
    timer = Timer(const Duration(milliseconds: 220), () async {
      try {
        final work = (
          tracks: List<Track>.of(widget.tracks),
          query: widget.query,
        );
        final data = widget.tracks.length >= 1000
            ? await LibraryDesk.shared.askTracks(
                work.tracks,
                _searchAtDesk,
                work.query,
              )
            : searchLibrary(work);
        if (!mounted || request != generation) return;
        final rows = await widget.store.playlists();
        if (mounted && request == generation) {
          setState(() {
            searching = false;
            result = data;
            playlists = rows
                .where(
                  (r) =>
                      searchKey(r['name'] as String)
                          .contains(searchKey(widget.query)),
                )
                .take(50)
                .toList();
          });
        }
      } catch (_) {
        if (mounted && request == generation) {
          setState(() {
            failed = true;
            searching = false;
          });
        }
      }
    });
  }

  @override
  void dispose() {
    generation++;
    timer?.cancel();
    super.dispose();
  }

  /// How well a name answers the search: the same, starts with it, has a word
  /// that starts with it, has it somewhere, or not at all.
  int rate(String name) {
    final text = searchKey(name), wanted = searchKey(widget.query.trim());
    if (wanted.isEmpty || !text.contains(wanted)) return 0;
    if (text == wanted) return 4;
    if (text.startsWith(wanted)) return 3;
    return text.contains(' $wanted') ? 2 : 1;
  }

  /// The best answer and what kind it is.
  (String, CatalogGroup)? best(GlobalSearchData data) {
    (String, CatalogGroup)? found;
    var most = 0;
    void look(String type, CatalogGroup group) {
      final value = rate(group.name);
      if (value > most) {
        most = value;
        found = (type, group);
      }
    }

    for (final artist in data.artists) {
      look('artists', artist);
    }
    for (final album in data.albums) {
      look('albums', album);
    }
    for (final track in data.tracks) {
      look('songs', CatalogGroup('track:${track.id}', track.title, [track]));
    }
    return found;
  }

  /// What was found before stays until the new answer.
  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(child: found(context)),
      Positioned(
        left: 0,
        right: 0,
        top: 0,
        height: 4,
        child: WaitLine(active: searching && result != null),
      ),
    ],
  );

  Widget found(BuildContext context) {
    if (failed) {
      return Center(
        child: TextButton(
          onPressed: search,
          child: const UiText('Não foi possível pesquisar. Tente novamente.'),
        ),
      );
    }
    final data = result;
    if (data == null) return const PageWait.rows();
    final colors = Theme.of(context).colorScheme;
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
    // What was chosen for another search may have nothing in this one.
    final tab = counts[this.tab]! > 0 ? this.tab : 'all';
    final play = widget.onPlay;

    Widget seeAll(String kind, String pt, String en) => TextButton(
      onPressed: () => setState(() => this.tab = kind),
      child: UiText(uiFormat(context, pt, en)),
    );

    HomeEntry artistEntry(CatalogGroup artist) => HomeEntry(
      title: artist.name,
      subtitle: uiCount(context, artist.tracks.length, 'faixa', 'faixas'),
      picture: ArtistPortrait(
        artist: artist.name,
        fallbackTrack: artist.tracks.firstOrNull,
        enabled: widget.photos,
      ),
      menu: null,
      round: true,
      onTap: () => widget.onOpen('artists', artist),
      onPlay: play == null ? null : () => play(artist.tracks, 0),
    );
    HomeEntry albumEntry(CatalogGroup album) => HomeEntry(
      title: album.name,
      subtitle: [
        album.tracks.first.albumArtistNames.join('; '),
        ?album.tracks.map((t) => t.year).nonNulls.firstOrNull?.toString(),
      ].join(' · '),
      picture: TrackCover(
        track: album.tracks.first,
        album: true,
        rounded: false,
      ),
      menu: null,
      onTap: () => widget.onOpen('albums', album),
      onPlay: play == null ? null : () => play(album.tracks, 0),
    );
    HomeEntry playlistEntry(Map<String, Object?> playlist) => HomeEntry(
      title: playlist['name'] as String,
      subtitle: 'Playlist',
      picture: ColoredBox(
        color: mtInk,
        child: Center(
          child: MtIcon(Icons.queue_music, size: 44, color: mtPaper),
        ),
      ),
      menu: null,
      onTap: () => widget.onPlaylist(playlist['id'] as int),
      onPlay: null,
    );

    Widget song(int index) {
      final track = data.tracks[index];
      return _FoundSong(
        track: track,
        query: widget.query,
        onOpen: () => widget.onOpen(
          'songs',
          CatalogGroup('track:${track.id}', track.title, [track]),
        ),
        onPlay: play == null ? null : () => play(data.tracks, index),
        actions: widget.trackActions?.call(track),
      );
    }

    Widget cards(List<HomeEntry> entries, double width) => VividGrid(
      columns: ((width + 20) / 300).floor().clamp(1, 4),
      row: 232,
      places: flowPlaces(
        ((width + 20) / 300).floor().clamp(1, 4),
        List.filled(entries.length, 1),
      ),
      children: [
        for (final (i, entry) in entries.indexed)
          PictureCard(entry, tone: toneAt(context, i + 1)),
      ],
    );

    Widget tiles(List<HomeEntry> entries, double width, {int? rows}) {
      final columns = ((width + 20) / 200).floor().clamp(2, 7);
      final each = (width - 20 * (columns - 1)) / columns;
      return SizedBox(
        width: width,
        child: Wrap(
          spacing: 20,
          runSpacing: 28,
          children: [
            for (final entry in entries.take(
              rows == null ? entries.length : rows * columns,
            ))
              SizedBox(
                width: each - .01,
                height: each + homeTileText(context),
                child: HomeTile(entry),
              ),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth - 48;
        final columns = SongColumns(width);
        final songActions = tab != 'songs' || play == null
            ? null
            : Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    key: const ValueKey('search.songs.play'),
                    onPressed: () => play(data.tracks, 0),
                    icon: const MtIcon(Icons.play_arrow),
                    label: UiText(
                      uiFormat(
                        context,
                        'Tocar as ${data.tracks.length}',
                        'Play all ${data.tracks.length}',
                      ),
                    ),
                  ),
                  if (widget.onAddToPlaylist case final save?)
                    OutlinedButton.icon(
                      key: const ValueKey('search.songs.save'),
                      onPressed: () => save(data.tracks),
                      icon: const MtIcon(Icons.playlist_add),
                      label: const UiText('Adicionar à playlist'),
                    ),
                ],
              );
        Widget foundLine(int index) {
          final track = data.tracks[index];
          return SongLine(
            key: ValueKey('search.song.${track.id}'),
            track: track,
            columns: columns,
            playing: track.id == widget.playing,
            last: index == data.tracks.length - 1,
            onArtist: () => widget.onOpen(
              'albumArtists',
              CatalogGroup(track.mainArtists.first, track.mainArtists.first, [
                for (final t in widget.tracks)
                  if (trackByArtist(t, track.mainArtists.first)) t,
              ]),
            ),
            onAlbum: track.album.isEmpty
                ? null
                : () => widget.onOpen(
                    'albums',
                    CatalogGroup(albumKey(track), track.album, [
                      for (final t in widget.tracks)
                        if (t.album == track.album &&
                            albumKey(t) == albumKey(track))
                          t,
                    ]..sort(compareAlbumTracks)),
                  ),
            actions: widget.trackActions?.call(track),
            onTap: play == null
                ? () => widget.onOpen(
                    'songs',
                    CatalogGroup('track:${track.id}', track.title, [track]),
                  )
                : () => play(data.tracks, index),
          );
        }

        Widget add(Widget child) => SliverToBoxAdapter(child: child);
        List<Widget> everything() {
          final top = best(data);
          final wide = width >= 900;
          final shown = data.tracks.length.clamp(0, 6);
          final songs = data.tracks.isEmpty
              ? null
              : PaperPanel(
                  padding: const EdgeInsets.fromLTRB(28, 24, 20, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              ui(context, 'Músicas'),
                              style: displayStyle(26, height: 1.2),
                            ),
                          ),
                          if (data.tracks.length > shown)
                            seeAll(
                              'songs',
                              'Ver as ${data.tracks.length}',
                              'See all ${data.tracks.length}',
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      for (var i = 0; i < shown; i++) song(i),
                    ],
                  ),
                );
          final card = top == null
              ? null
              : _BestResult(
                  type: top.$1,
                  photos: widget.photos,
                  group: top.$2,
                  onOpen: () => widget.onOpen(top.$1, top.$2),
                  onPlay: play == null
                      ? null
                      : () => play(top.$2.tracks, 0),
                );
          final height = 480.0 * letterGrowth(context);
          final people = [
            ...data.artists.take(4).map(artistEntry),
            ...playlists.take(4).map(playlistEntry),
          ];
          return [
            if (card != null || songs != null)
              add(
                wide && card != null && songs != null
                    ? SizedBox(
                        height: height,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(child: card),
                            const SizedBox(width: 20),
                            Expanded(child: songs),
                          ],
                        ),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 20,
                        children: [
                          if (card != null) SizedBox(height: 360, child: card),
                          ?songs,
                        ],
                      ),
              ),
            if (data.albums.isNotEmpty) ...[
              add(
                SectionTitle(
                  ui(context, 'Álbuns'),
                  trailing: data.albums.length > 6
                      ? seeAll(
                          'albums',
                          'Ver os ${data.albums.length}',
                          'See all ${data.albums.length}',
                        )
                      : null,
                ),
              ),
              add(tiles(data.albums.map(albumEntry).toList(), width, rows: 1)),
            ],
            if (people.isNotEmpty) ...[
              add(
                SectionTitle(
                  playlists.isEmpty
                      ? ui(context, 'Artistas')
                      : data.artists.isEmpty
                      ? 'Playlists'
                      : uiFormat(
                          context,
                          'Artistas e playlists',
                          'Artists and playlists',
                        ),
                ),
              ),
              add(cards(people, width)),
            ],
          ];
        }

        return CustomScrollView(
          key: const ValueKey('search.global.results'),
          slivers: [
            SliverPadding(
              padding: dockPadding(
                context,
                const EdgeInsets.fromLTRB(24, 4, 24, 24),
              ),
              sliver: SliverMainAxisGroup(
                slivers: [
                  add(
                    Padding(
                      padding: const EdgeInsets.only(bottom: 24),
                      child: Row(
                        children: [
                          Expanded(
                            child: Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                          for (final entry in labels.entries)
                            if (entry.key == 'all' || counts[entry.key]! > 0)
                              ChoiceChip(
                                key: ValueKey('search.global.tab.${entry.key}'),
                                label: Text(
                                  '${ui(context, entry.value)} ${counts[entry.key]}',
                                ),
                                selected: tab == entry.key,
                                showCheckmark: false,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                shape: const StadiumBorder(),
                                side: BorderSide(
                                  color: tab == entry.key
                                      ? colors.onSurface
                                      : colors.outlineVariant,
                                ),
                                backgroundColor: Theme.of(context).cardColor,
                                selectedColor: colors.onSurface,
                                labelStyle: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: tab == entry.key
                                      ? colors.surface
                                      : colors.onSurface,
                                ),
                                onSelected: (_) =>
                                    setState(() => this.tab = entry.key),
                              ),
                              ],
                            ),
                          ),
                          if (songActions != null && columns.year) songActions,
                        ],
                      ),
                    ),
                  ),
                  if (counts['all'] == 0)
                    add(
                      const EmptyState(
                        icon: Icons.search,
                        tone: violetTone,
                        text: 'Nenhum resultado.',
                      ),
                    )
                  else ...switch (tab) {
                    'artists' => [
                      add(cards(data.artists.map(artistEntry).toList(), width)),
                    ],
                    'albums' => [
                      add(tiles(data.albums.map(albumEntry).toList(), width)),
                    ],
                    'songs' => [
                      if (songActions != null && !columns.year)
                        add(
                          Padding(
                            padding: const EdgeInsets.only(bottom: 20),
                            child: songActions,
                          ),
                        ),
                      // The table of the Songs page: two songs with the same
                      // name are told apart by the album.
                      PanelSliver(
                        sliver: SliverMainAxisGroup(
                          slivers: [
                            if (columns.wide) add(SongHeader(columns)),
                            SliverList.builder(
                              itemCount: data.tracks.length,
                              itemBuilder: (_, index) => foundLine(index),
                            ),
                          ],
                        ),
                      ),
                    ],
                    'playlists' => [
                      add(cards(playlists.map(playlistEntry).toList(), width)),
                    ],
                    _ => everything(),
                  },
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// The answer closest to what was typed, as a big card.
class _BestResult extends StatelessWidget {
  const _BestResult({
    required this.type,
    required this.group,
    required this.onOpen,
    required this.onPlay,
    required this.photos,
  });
  final bool photos;
  final String type;
  final CatalogGroup group;
  final VoidCallback onOpen;
  final VoidCallback? onPlay;

  @override
  Widget build(BuildContext context) {
    final tone = toneFor(context, group.name);
    final first = group.tracks.firstOrNull;
    final tracks = uiCount(context, group.tracks.length, 'faixa', 'faixas');
    final about = switch (type) {
      'artists' => [
        ui(context, 'Artista'),
        uiCount(
          context,
          group.tracks.map((t) => t.album).where((a) => a.isNotEmpty).toSet().length,
          'álbum',
          'álbuns',
        ),
        tracks,
      ],
      'albums' => [
        ui(context, 'Álbum'),
        ?first?.albumArtistNames.join('; '),
        tracks,
      ],
      _ => [
        ui(context, 'Música'),
        ?first?.mainArtist,
        if (first?.album case final album? when album.isNotEmpty) album,
      ],
    };
    return LayoutBuilder(
      builder: (context, box) {
        final picture = (box.maxHeight * .56).clamp(120.0, box.maxWidth * .44);
        return VividCard(
          key: const ValueKey('search.best'),
          tone: tone,
          radius: 40,
          onTap: onOpen,
          art: [
            if (type == 'artists')
              Positioned(
                right: -picture * .42,
                bottom: -picture * .45,
                child: RingPicture(
                  size: picture * 1.95,
                  tone: tone,
                  share: .5,
                  child: ArtistPortrait(
                    artist: group.name,
                    fallbackTrack: first,
                    enabled: photos,
                  ),
                ),
              )
            else
              Positioned(
                right: 30,
                bottom: 30,
                child: Transform.rotate(
                  angle: .1,
                  child: ToneCover(first, picture),
                ),
              ),
          ],
          action: onPlay == null
              ? null
              : Positioned(
                  left: 34,
                  bottom: 32,
                  child: Theme(
                    data: inkTheme(context, tone),
                    child: FilledButton.icon(
                      key: const ValueKey('search.best.play'),
                      onPressed: onPlay,
                      icon: MtIcon(
                        Icons.play_arrow,
                        size: 18,
                        color: tone.paper,
                      ),
                      label: const UiText('Reproduzir'),
                    ),
                  ),
                ),
          children: [
            Positioned(
              left: 34,
              top: 32,
              right: 34,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    uiFormat(context, 'Melhor resultado', 'Best result'),
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: tone.ink,
                    ),
                  ),
                  const SizedBox(height: 8),
                  FittedTitle(
                    group.name,
                    maxLines: 2,
                    minSize: 20,
                    style: displayStyle(
                      group.name.length > 26
                          ? 40
                          : group.name.length > 14
                          ? 54
                          : 72,
                      color: tone.ink,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    about.where((a) => a.isNotEmpty).join(' · '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 15, color: tone.ink),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// A song found, with what was typed in the accent.
class _FoundSong extends StatelessWidget {
  const _FoundSong({
    required this.track,
    required this.query,
    required this.onOpen,
    required this.onPlay,
    required this.actions,
  });
  final Track track;
  final String query;
  final VoidCallback onOpen;
  final VoidCallback? onPlay;
  final Widget? actions;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final needle = query.trim().toLowerCase();
    final at = needle.isEmpty ? -1 : track.title.toLowerCase().indexOf(needle);
    // The length of some letters changes in lower case.
    final end = at < 0 ? 0 : math.min(at + needle.length, track.title.length);
    return ItemActionRegion(
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox.square(
                  dimension: 50,
                  child: TrackCover(
                    track: track,
                    rounded: false,
                    indicators: false,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      at < 0
                          ? TextSpan(text: track.title)
                          : TextSpan(
                              children: [
                                TextSpan(text: track.title.substring(0, at)),
                                TextSpan(
                                  text: track.title.substring(at, end),
                                  style: TextStyle(
                                    color: mtAccentText(context),
                                  ),
                                ),
                                TextSpan(text: track.title.substring(end)),
                              ],
                            ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      [
                        track.mainArtist,
                        if (guestLine(context, track) case final guests
                            when guests.isNotEmpty)
                          guests,
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (onPlay != null)
                HoverReveal(
                  child: IconButton(
                    tooltip: ui(context, 'Reproduzir'),
                    onPressed: onPlay,
                    icon: const MtIcon(Icons.play_arrow, size: 20),
                  ),
                ),
              const SizedBox(width: 8),
              Text(
                clock(track.duration),
                style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant),
              ),
              if (actions != null) HoverReveal(child: actions!),
            ],
          ),
        ),
      ),
    );
  }
}

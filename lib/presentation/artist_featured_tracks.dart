import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../domain/track.dart';
import '../library/artist_ranking.dart';
import 'design_icon.dart';
import 'ui_language.dart';
import 'vivid.dart';
import 'vivid_rows.dart';

/// Names the services behind a ranking.
String rankingNote(BuildContext context, String source) => source.isEmpty
    ? ui(context, 'Ranking online, completado com as suas reproduções.')
    : uiFormat(
        context,
        'Ranking do $source, complementado pelas reproduções locais.',
        '$source ranking, completed with local play counts.',
      );

class ArtistFeaturedTracks extends StatefulWidget {
  const ArtistFeaturedTracks({
    super.key,
    required this.artist,
    required this.tracks,
    required this.stats,
    required this.load,
    required this.offline,
    required this.actions,
    required this.onPlay,
    required this.onShuffle,
    this.compact = false,
    this.favorite,
    this.current,
  });
  final bool Function(Track)? favorite;

  /// The song in the player.
  final String? current;

  /// Shows six songs until the user asks for all of them.
  final bool compact;
  final String artist;
  final List<Track> tracks;
  final Map<String, Map<String, Object?>> stats;
  final ArtistRankingLoader load;
  final bool offline;
  final Widget Function(Track) actions;
  final Future<void> Function(List<Track>, int) onPlay;
  final Future<void> Function(List<Track>) onShuffle;
  @override
  State<ArtistFeaturedTracks> createState() => _ArtistFeaturedTracksState();
}

class _ArtistFeaturedTracksState extends State<ArtistFeaturedTracks> {
  List<Track> tracks = [];
  int generation = 0, remoteMatches = 0;
  bool loading = true, expanded = false;
  String source = '';
  @override
  void initState() {
    super.initState();
    reload();
  }

  @override
  void didUpdateWidget(ArtistFeaturedTracks old) {
    super.didUpdateWidget(old);
    if (old.artist != widget.artist) expanded = false;
    if (old.artist != widget.artist ||
        old.offline != widget.offline ||
        old.stats != widget.stats ||
        !listEquals(old.tracks, widget.tracks)) {
      reload();
    }
  }

  Future<void> reload() async {
    final request = ++generation;
    tracks = rankArtistTracks(
      artist: widget.artist,
      eligible: widget.tracks,
      stats: widget.stats,
    ).tracks;
    remoteMatches = 0;
    source = '';
    loading = true;
    try {
      final result = await widget.load(widget.artist, widget.tracks, 20, false);
      if (!mounted || generation != request) return;
      setState(() {
        tracks = result.tracks.take(20).toList();
        remoteMatches = result.remoteMatches;
        source = result.source;
        loading = false;
      });
    } catch (_) {
      if (mounted && generation == request) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (tracks.isEmpty) return const SizedBox.shrink();
    const limit = 6;
    final hidden = widget.compact && tracks.length > limit;
    final shown = hidden && !expanded ? tracks.take(limit).toList() : tracks;
    int plays(Track track) =>
        widget.stats[track.id]?['play_count'] as int? ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          ui(context, 'Faixas em destaque'),
          bottom: 8,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 8,
            children: [
              IconButton.outlined(
                key: const ValueKey('artist.featured.shuffle'),
                tooltip: ui(context, 'Aleatório'),
                style: IconButton.styleFrom(
                  minimumSize: const Size.square(48),
                ),
                onPressed: () => widget.onShuffle(List.of(tracks)),
                icon: const MtIcon(Icons.shuffle, size: 20),
              ),
              PlayPill(
                key: const ValueKey('artist.featured.play'),
                onPressed: () => widget.onPlay(List.of(tracks), 0),
              ),
            ],
          ),
        ),
        if (!loading && remoteMatches > 0)
          Text(rankingNote(context, source))
        else
          UiText(
            loading
                ? 'Buscando o ranking…'
                : 'Ordenadas pelas reproduções na sua biblioteca.',
          ),
        const SizedBox(height: 18),
        SongPanel(
          keyPrefix: 'artist.featured',
          tracks: shown,
          artist: false,
          plays: widget.stats.isEmpty ? null : plays,
          favorite: widget.favorite,
          current: widget.current,
          actions: widget.actions,
          onPlay: (i) => widget.onPlay(List.of(tracks), i),
        ),
        if (hidden)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              key: const ValueKey('artist.featured.toggle'),
              onPressed: () => setState(() => expanded = !expanded),
              child: UiText(expanded ? 'Ver menos' : 'Ver todos'),
            ),
          ),
      ],
    );
  }
}

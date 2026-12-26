import 'vivid_dialog.dart';
import '../library/artist_ranking.dart';
import 'design_icon.dart';

import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../domain/track.dart';
import '../library/artist_selection.dart';
import '../library/catalog.dart' show artistNameKey;
import '../library/artist_similarity.dart';
import '../library/ranked_radio.dart';
import '../settings/app_settings.dart';
import 'ui_language.dart';
import 'artist_featured_tracks.dart' show rankingNote;

Future<void> showArtistSelection(
  BuildContext context, {
  required String artist,
  required bool radio,
  String action = 'preview',
  List<Track> seeds = const [],
  String? seedLabel,
  required List<Track> eligible,
  required AppSettings settings,
  required ArtistSimilarity similarity,
  required ArtistRankingLoader ranking,
  RadioLoader? known,
  required Future<void> Function(List<Track>, int, String) onPlay,
  required Future<void> Function(List<Track>) onSave,
}) => showDialog<void>(
  context: context,
  builder: (_) => _ArtistSelectionDialog(
    artist: artist,
    seeds: seeds,
    seedLabel: seedLabel,
    radio: radio,
    action: action,
    eligible: eligible,
    settings: settings,
    similarity: similarity,
    ranking: ranking,
    known: known,
    onPlay: onPlay,
    onSave: onSave,
  ),
);

class _ArtistSelectionDialog extends StatefulWidget {
  const _ArtistSelectionDialog({
    required this.artist,
    required this.seeds,
    required this.seedLabel,
    required this.radio,
    required this.action,
    required this.eligible,
    required this.settings,
    required this.similarity,
    required this.ranking,
    required this.known,
    required this.onPlay,
    required this.onSave,
  });
  final String artist;
  final List<Track> seeds;
  final String? seedLabel;
  final bool radio;
  final String action;
  final List<Track> eligible;
  final AppSettings settings;
  final ArtistSimilarity similarity;
  final ArtistRankingLoader ranking;
  final RadioLoader? known;
  final Future<void> Function(List<Track>, int, String) onPlay;
  final Future<void> Function(List<Track>) onSave;
  @override
  State<_ArtistSelectionDialog> createState() => _ArtistSelectionDialogState();
}

class _ArtistSelectionDialogState extends State<_ArtistSelectionDialog> {
  late bool radio = widget.radio;
  bool loading = true, saving = false;
  List<Track> selection = [];
  String? failure;
  bool firstGeneration = true;
  bool localRadio = false;
  bool fallbackMix = false;
  SimilarityResult? similarityResult;
  int similarCount = 0, matchedCount = 0, generation = 0;
  String rankingSource = '';
  String get selectionType => !radio
      ? (localRadio ? 'Local artist mix' : 'Artist mix')
      : widget.seeds.isNotEmpty
      ? !radio || fallbackMix
            ? localRadio
                  ? 'Local item mix'
                  : 'Item mix'
            : localRadio
            ? 'Local item radio'
            : 'Item radio'
      : !radio || fallbackMix
      ? localRadio
            ? 'Local artist mix'
            : 'Artist mix'
      : localRadio
      ? 'Local artist radio'
      : 'Artist radio';
  @override
  void dispose() {
    generation++;
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    generate();
  }

  /// The similar artists and what orders their songs.
  Future<(SimilarityResult, RadioKnown?)> learn({
    required bool offline,
    bool refresh = false,
  }) async {
    final similar = await widget.similarity.nearest(
      widget.artist,
      offline: offline,
      refresh: refresh,
    );
    return (
      similar,
      await widget.known?.call([
        widget.artist,
        ...similar.names.take(radioArtists),
      ], offline),
    );
  }

  /// To play at once: with what is already on this computer, when there is a
  /// ranking of the artist in it, while the rest arrives for the next time.
  /// Otherwise the services have a moment to answer.
  static const patience = Duration(seconds: 2);
  Future<(SimilarityResult, RadioKnown?)> learnSoon() async {
    final all = learn(offline: false);
    // Used below or not at all.
    unawaited(all.then((_) {}, onError: (_) {}));
    final here = await learn(offline: true);
    if (here.$2?.rankings.containsKey(artistNameKey(widget.artist)) ?? false) {
      return here;
    }
    return all.timeout(patience, onTimeout: () => here);
  }

  Future<void> generate({bool refresh = false}) async {
    final request = ++generation;
    setState(() {
      loading = true;
      failure = null;
    });
    try {
      final hasArtist = widget.eligible.any(
        (t) => trackByArtist(t, widget.artist),
      );
      final offline = widget.settings.visualBool(
        'offline_only',
        fallback: false,
      );
      final learned = !radio || !hasArtist
          ? null
          : !offline && firstGeneration && widget.action == 'play'
          ? await learnSoon()
          : await learn(offline: offline, refresh: refresh);
      final response = learned?.$1, known = learned?.$2;
      if (!mounted || request != generation) return;
      final count = widget.settings.artistSelectionSize(radio: radio);
      final work = (
        tracks: widget.eligible,
        artist: widget.artist,
        count: count,
        radio: radio,
        similar: response?.names ?? <String>[],
        local: false,
      );
      final ArtistPreview result;
      if (!radio) {
        final ranked = await widget.ranking(
          widget.artist,
          widget.eligible,
          count,
          refresh,
        );
        rankingSource = ranked.source;
        result = (
          tracks: ranked.tracks,
          similar: 0,
          matched: ranked.remoteMatches,
          local: ranked.remoteMatches == 0,
          fallbackMix: false,
        );
      } else if (known != null) {
        result = await compute(prepareRankedRadio, (
          work: work,
          seeds: widget.seeds,
          known: known,
          seed: Random().nextInt(1 << 30),
        ));
      } else {
        result = widget.seeds.isEmpty
            ? await compute(prepareArtistPreview, work)
            : await compute(prepareItemPreview, (
                work: work,
                seeds: widget.seeds,
              ));
      }
      if (!mounted || request != generation) return;
      if (mounted) {
        setState(() {
          selection = result.tracks;
          similarityResult = response;
          similarCount = result.similar;
          matchedCount = result.matched;
          localRadio = result.local;
          fallbackMix = result.fallbackMix;
        });
      }
      if (mounted && firstGeneration && result.tracks.isNotEmpty) {
        firstGeneration = false;
        if (widget.action == 'play') {
          final title =
              '${ui(context, selectionType)} · ${radio ? (widget.seedLabel ?? widget.artist) : widget.artist}';
          Navigator.pop(context);
          await widget.onPlay(List<Track>.of(result.tracks), 0, title);
        } else if (widget.action == 'save') {
          await widget.onSave(List<Track>.of(result.tracks));
        }
      }
      firstGeneration = false;
    } catch (_) {
      if (mounted && request == generation) {
        firstGeneration = false;
        setState(() => failure = 'Could not create the selection. Try again.');
      }
    } finally {
      if (mounted && request == generation) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => MtDialog(
    scrollable: true,
    title: Text(
      '${ui(context, selectionType)} · ${radio ? (widget.seedLabel ?? widget.artist) : widget.artist}',
    ),
    content: SizedBox(
      width: 640,
      height: 430,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (loading) const LinearProgressIndicator(),
          if (widget.seeds.isNotEmpty)
            Text('${ui(context, 'Seed artist')}: ${widget.artist}'),
          Text(
            '${selection.length} ${ui(context, 'tracks')} / ${widget.settings.artistSelectionSize(radio: radio)} ${ui(context, 'requested')}',
          ),
          Expanded(
            child: ListView.builder(
              itemCount: selection.length + 1,
              itemBuilder: (_, i) {
                if (i == 0) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const UiText(
                        'Only available library tracks, including guest appearances and album credits.',
                      ),
                      const UiText(
                        'Uses every visible source. The search and filters of the page do not count here; offline mode does.',
                      ),
                      if (!loading && !radio)
                        if (localRadio)
                          const UiText(
                            'Ordenadas pelas reproduções na sua biblioteca.',
                          )
                        else
                          Text(rankingNote(context, rankingSource)),
                      if (!loading && radio) ...[
                        Text(
                          '$similarCount ${ui(context, localRadio ? 'related artists' : 'similar artists')} · $matchedCount ${ui(context, 'in your library')}',
                        ),
                        if (widget.known != null && selection.isNotEmpty)
                          const UiText(
                            'As mais populares de cada artista. Sem ranking, as que você mais ouve.',
                          ),
                        if (localRadio)
                          const UiText(
                            'Picked from your library by genres and guest appearances.',
                          ),
                        if (fallbackMix && selection.isNotEmpty)
                          const UiText(
                            'No similar tracks available. Continuing with the same artist or item.',
                          ),
                        if (similarityResult?.cached == true)
                          const UiText('Using saved similar artists.'),
                        if (similarityResult != null &&
                            similarityResult!.issue != SimilarityIssue.none)
                          UiText(switch (similarityResult!.issue) {
                            SimilarityIssue.missingKey => 'A valid Last.fm key is missing. Using data from your library.',
                            SimilarityIssue.network => 'The recommendation service did not respond. Using saved data or your library.',
                            SimilarityIssue.offline => 'Offline mode: only saved similar artists and suggestions from your library.',
                            SimilarityIssue.noResults => 'The service returned no recommendations. Using your library.',
                            SimilarityIssue.requiresPro => 'New Last.fm recommendations require a Pro account. Using your library.',
                            SimilarityIssue.none => '',
                          }),
                      ],
                      if (failure != null) UiText(failure!),
                      if (!loading && selection.isEmpty) ...[
                        UiText(
                          !widget.eligible.any(
                                (t) => trackByArtist(t, widget.artist),
                              )
                              ? 'No available tracks by this artist.'
                              : radio && localRadio
                              ? 'No similar artist with tracks in your library. Use Artist mix.'
                              : radio
                              ? 'No similar artist with tracks in your library. Check Integrations or use Artist mix.'
                              : 'No available tracks by this artist.',
                        ),
                      ],
                    ],
                  );
                }
                final track = selection[i - 1];
                return ListTile(
                  dense: true,
                  leading: Text('$i'),
                  title: Text(track.title),
                  subtitle: Text(track.mainArtist),
                );
              },
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: loading || saving ? null : () => generate(),
        child: const UiText('Regenerate'),
      ),
      TextButton(
        onPressed:
            loading ||
                saving ||
                widget.settings.visualBool('offline_only', fallback: false)
            ? null
            : () => generate(refresh: true),
        child: const UiText('Refresh recommendations'),
      ),
      if (!radio || selection.isNotEmpty)
        TextButton(
          onPressed: loading || saving || selection.isEmpty
              ? null
              : () async {
                  setState(() => saving = true);
                  try {
                    await widget.onSave(List.of(selection));
                  } finally {
                    if (mounted) setState(() => saving = false);
                  }
                },
          child: const UiText('Save as playlist'),
        ),
      TextButton(
        onPressed: saving ? null : () => Navigator.pop(context),
        child: const UiText('Close'),
      ),
      if (!radio || selection.isNotEmpty)
        FilledButton.icon(
          onPressed: loading || saving || selection.isEmpty
              ? null
              : () async {
                  final snapshot = List<Track>.of(selection);
                  final title =
                      '${ui(context, selectionType)} · ${radio ? (widget.seedLabel ?? widget.artist) : widget.artist}';
                  Navigator.pop(context);
                  await widget.onPlay(snapshot, 0, title);
                },
          icon: const MtIcon(Icons.play_arrow),
          label: const UiText('Play'),
        ),
    ],
  );
}

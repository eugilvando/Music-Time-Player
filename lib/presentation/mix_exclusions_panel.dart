import 'dart:async';

import 'package:flutter/material.dart';

import '../domain/track.dart';
import '../library/mix_exclusions.dart';
import 'artist_portrait.dart';
import 'design_icon.dart';
import 'now_playing_artwork.dart';
import 'ui_language.dart';

/// The words of the menus for [items], by what is true now.
String mixExclusionLabel(List<MixException> items) =>
    items.isNotEmpty && items.every((i) => MixExclusions.shared?.has(i) ?? false)
    ? 'Voltar a usar em mixes e rádios'
    : 'Não usar em mixes e rádios';

/// For the menu of an album or an artist.
PopupMenuItem<String> mixExclusionItem(List<MixException> items) =>
    PopupMenuItem(
      value: 'mix_exclusion',
      child: UiText(mixExclusionLabel(items)),
    );

/// What is out of mixes and radios, with the way back.
class MixExclusionsPanel extends StatelessWidget {
  const MixExclusionsPanel({
    super.key,
    required this.exclusions,
    this.artistPhotos = true,
  });
  final MixExclusions exclusions;
  final bool artistPhotos;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: exclusions,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          UiText(
            exclusions.items.isEmpty
                ? 'Nada está fora dos mixes e rádios.'
                : 'Continuam na biblioteca, nas playlists e nas buscas.',
            style: TextStyle(color: colors.onSurfaceVariant),
          ),
          for (final item in exclusions.items) ...[
            const SizedBox(height: 10),
            Divider(height: 1, color: colors.outlineVariant),
            const SizedBox(height: 10),
            _row(context, item, exclusions.samples[(item.kind, item.key)]),
          ],
        ],
      ),
    );
  }

  Widget _row(BuildContext context, MixException item, Track? sample) => Row(
    key: ValueKey('mix_exclusion.${item.kind}.${item.name}'),
    children: [
      SizedBox.square(
        dimension: 44,
        child: item.kind == 'artist'
            ? ClipOval(
                child: ArtistPortrait(
                  artist: item.name,
                  enabled: artistPhotos,
                  fallbackTrack: sample,
                ),
              )
            : ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: TrackCover(
                  track: sample,
                  album: item.kind == 'album',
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
            Text(
              item.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            Text(
              [
                ui(context, switch (item.kind) {
                  'artist' => 'Artista',
                  'album' => 'Álbum',
                  _ => 'Música',
                }),
                if (item.detail.isNotEmpty) item.detail,
              ].join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
      const SizedBox(width: 12),
      OutlinedButton.icon(
        onPressed: () => unawaited(exclusions.remove([item])),
        icon: const MtIcon(Icons.undo, size: 18),
        label: const UiText('Voltar a usar'),
      ),
    ],
  );
}

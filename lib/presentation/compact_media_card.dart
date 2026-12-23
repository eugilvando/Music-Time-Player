import 'package:flutter/material.dart';

import '../domain/track.dart';
import 'album_queue_drag.dart';
import 'design_tokens.dart';
import 'item_action_region.dart';
import 'media_card_size.dart';
import 'vivid.dart';

/// Shared horizontal card for tracks and collections: the cover to the edge
/// and the name over a color of its own.
class CompactMediaCard extends StatelessWidget {
  const CompactMediaCard({
    super.key,
    required this.artwork,
    required this.title,
    required this.subtitle,
    required this.actions,
    required this.onTap,
    this.dragTracks,
    this.tone,
    this.onPlay,
    this.lead,
    this.titleLines = 1,
    this.round = false,
  });

  /// Artists: the ends follow the circle of the portrait.
  final bool round;
  final List<Track>? dragTracks;
  Widget withDrag(Widget child) =>
      AlbumQueueDrag(tracks: dragTracks, title: title, child: child);
  final Widget artwork, actions;
  final String title, subtitle;
  final VoidCallback onTap;

  /// The color; without it, the one the name always gets.
  final Tone? tone;

  /// Adds the round button.
  final VoidCallback? onPlay;

  /// Before the names, such as a check box or a track number.
  final Widget? lead;

  /// Two only where the place gives the height for it.
  final int titleLines;

  @override
  Widget build(BuildContext context) {
    final tone = this.tone ?? toneFor(context, title);
    final side = MediaCardSizeScope.horizontalArtwork(context);
    final small = side <= 48;
    return withDrag(
      ItemActionRegion(
        child: Material(
          color: tone.paper,
          shape: round
              ? const StadiumBorder()
              : RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(small ? 20 : 24),
                ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            hoverColor: tone.ink.withValues(alpha: .07),
            child: Row(
              children: [
                // Square whatever the height the list gives.
                LayoutBuilder(
                  builder: (context, box) => SizedBox.square(
                    dimension: box.maxHeight.isFinite
                        ? box.maxHeight
                        : side + 16,
                    child: round
                        ? ClipOval(child: artwork)
                        : ClipRect(child: artwork),
                  ),
                ),
                SizedBox(width: small ? 12 : 16),
                ?lead,
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FittedTitle(
                        title,
                        maxLines: titleLines,
                        minSize: 14,
                        style: displayStyle(
                          small ? 15 : 18,
                          color: tone.ink,
                          height: 1.15,
                        ).copyWith(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.35,
                          color: tone.ink,
                        ),
                      ),
                    ],
                  ),
                ),
                IconTheme.merge(
                  data: IconThemeData(color: tone.ink),
                  child: IconButtonTheme(
                    data: IconButtonThemeData(
                      style: IconButton.styleFrom(foregroundColor: tone.ink),
                    ),
                    child: actions,
                  ),
                ),
                if (onPlay != null)
                  Padding(
                    padding: EdgeInsets.only(
                      left: 8,
                      right: round ? 20 : 12,
                    ),
                    child: PlayDot(
                      tooltip: 'Reproduzir',
                      size: small ? 34 : 42,
                      onPressed: onPlay!,
                    ),
                  )
                else
                  SizedBox(width: round ? 16 : 4),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

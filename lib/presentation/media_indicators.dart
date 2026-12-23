import 'design_icon.dart';
import 'design_tokens.dart' show readableAccent;
import '../library/local_metadata.dart' show albumFavoriteAliases;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../domain/track.dart';
import '../library/catalog.dart';
import 'ui_language.dart';

class MediaIndicatorScope extends InheritedWidget {
  const MediaIndicatorScope({
    super.key,
    required super.child,
    required this.favorites,
    required this.collections,
    this.currentId,
    this.currentTrack,
    this.playing = false,
  });
  final Set<String> favorites, collections;
  final String? currentId;
  final Track? currentTrack;
  final bool playing;
  static MediaIndicatorScope? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MediaIndicatorScope>();
  bool albumFavorite(Track t) =>
      albumFavoriteAliases(t).any(collections.contains);
  bool artistFavorite(String name) =>
      collections.contains('artist:$name') ||
      collections.contains('artist:${artistNameKey(name)}');
  @override
  bool updateShouldNotify(MediaIndicatorScope old) =>
      old.currentId != currentId ||
      old.playing != playing ||
      !setEquals(old.favorites, favorites) ||
      !setEquals(old.collections, collections);
}

/// Size and place of the badges over a cover. They share the grid of the
/// buttons that show on hover ([CoverStack]): on a card, the center of a badge
/// is on the line of the center of the buttons.
///
/// Corners of a card: play on the top left, favorite on the top right, the
/// menu on the bottom right and what is playing or offline on the bottom left.
({double badge, double icon, double inset}) badgeMetrics(double side) =>
    side < 60
    ? (badge: 16, icon: 10, inset: 2)
    : side < 130
    ? (badge: 22, icon: 13, inset: 5)
    : side < 300
    ? (badge: 28, icon: 16, inset: 10)
    : (badge: 34, icon: 20, inset: 16);

/// A round mark over a cover, readable over any picture and in any accent.
class CoverBadge extends StatelessWidget {
  const CoverBadge({
    super.key,
    required this.icon,
    required this.label,
    required this.side,
    this.color,
  });
  final IconData icon;
  final String label;

  /// Of the cover: the badge follows it.
  final double side;

  /// Kept readable over the badge; without it, the color of the text.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final size = badgeMetrics(side);
    return Tooltip(
      message: ui(context, label),
      child: Semantics(
        label: ui(context, label),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.surface.withValues(alpha: .92),
            shape: BoxShape.circle,
            boxShadow: const [
              BoxShadow(
                color: Color(0x33000000),
                blurRadius: 6,
                offset: Offset(0, 1),
              ),
            ],
          ),
          child: SizedBox.square(
            dimension: size.badge,
            child: Center(
              child: MtIcon(
                icon,
                size: size.icon,
                color: color == null
                    ? colors.onSurface
                    : readableAccent(color!, colors.surface, minimum: 3),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Something to write on the cover inside it, after the marks at the bottom
/// left: they never cover each other.
class CoverNote extends InheritedWidget {
  const CoverNote({super.key, required this.note, required super.child});
  final Widget? note;
  static Widget? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CoverNote>()?.note;
  @override
  bool updateShouldNotify(CoverNote old) => note != old.note;
}

class MediaBadges extends StatelessWidget {
  const MediaBadges({
    super.key,
    required this.child,
    this.favorite = false,
    this.playing = false,
    this.offline = false,
    this.circular = false,
  });
  final Widget child;
  final bool favorite, playing, offline;

  /// Round artwork (artists): badges sit on the circle's edge, at the bottom
  /// and the top, clear of the corner buttons of the card.
  final bool circular;
  @override
  Widget build(BuildContext context) {
    final note = CoverNote.of(context);
    return Stack(
    fit: StackFit.passthrough,
    children: [
      child,
      if (favorite || playing || offline || note != null)
        Positioned.fill(
          child: IgnorePointer(
            child: LayoutBuilder(
              builder: (context, box) {
                final side = box.biggest.shortestSide;
                final inset = circular ? 0.0 : badgeMetrics(side).inset;
                return Padding(
                  padding: EdgeInsets.all(inset),
                  child: Stack(
                    children: [
                      if (favorite)
                        Align(
                          alignment: circular
                              ? Alignment.bottomCenter
                              : Alignment.topRight,
                          child: CoverBadge(
                            icon: Icons.favorite,
                            label: 'Favorito',
                            side: side,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                      if (playing || offline || note != null)
                        Align(
                          alignment: circular
                              ? Alignment.topCenter
                              : Alignment.bottomLeft,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            spacing: 4,
                            children: [
                              if (playing)
                                CoverBadge(
                                  icon: Icons.graphic_eq,
                                  label: 'Em reprodução',
                                  side: side,
                                ),
                              if (offline)
                                CoverBadge(
                                  icon: Icons.offline_pin,
                                  label: 'Disponível offline',
                                  side: side,
                                  color: const Color(0xff54cf9b),
                                ),
                              if (note != null)
                                Flexible(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: note,
                                  ),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
    ],
    );
  }
}

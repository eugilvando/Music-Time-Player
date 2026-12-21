import 'design_icon.dart';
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

class MediaBadges extends StatelessWidget {
  const MediaBadges({
    super.key,
    required this.child,
    this.favorite = false,
    this.playing = false,
    this.circular = false,
  });
  final Widget child;
  final bool favorite, playing;

  /// Round artwork (artists): badges sit on the circle's edge, at the bottom
  /// and the top, clear of the corner buttons of the card.
  final bool circular;
  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.passthrough,
    children: [
      child,
      if (favorite || playing)
        Positioned.fill(
          child: IgnorePointer(
            child: LayoutBuilder(
              builder: (context, size) {
                final small = size.maxWidth < 60 || size.maxHeight < 60;
                Widget badge(IconData icon, String label) => Tooltip(
                  message: ui(context, label),
                  child: Semantics(
                    label: ui(context, label),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: circular
                            ? Theme.of(context).colorScheme.surface
                            : Colors.black.withValues(alpha: .76),
                        shape: BoxShape.circle,
                        boxShadow: circular
                            ? const [
                                BoxShadow(
                                  color: Color(0x33000000),
                                  blurRadius: 6,
                                  offset: Offset(0, 1),
                                ),
                              ]
                            : null,
                      ),
                      child: Padding(
                        padding: EdgeInsets.all(circular && !small ? 5 : 2),
                        child: MtIcon(
                          icon,
                          size: small ? 12 : 16,
                          color: icon == Icons.favorite
                              ? Theme.of(context).colorScheme.primary
                              : circular
                              ? Theme.of(context).colorScheme.onSurface
                              : Colors.white,
                        ),
                      ),
                    ),
                  ),
                );
                if (circular) {
                  return Stack(
                    children: [
                      if (favorite)
                        Align(
                          alignment: Alignment.bottomCenter,
                          child: badge(Icons.favorite, 'Favorito'),
                        ),
                      if (playing)
                        Align(
                          alignment: Alignment.topCenter,
                          child: badge(Icons.graphic_eq, 'Em reprodução'),
                        ),
                    ],
                  );
                }
                return Stack(
                  children: [
                    if (favorite)
                      Positioned(
                        top: 2,
                        right: 4,
                        child: badge(Icons.favorite, 'Favorito'),
                      ),
                    if (playing)
                      Positioned(
                        bottom: 2,
                        left: 2,
                        child: badge(Icons.graphic_eq, 'Em reprodução'),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
    ],
  );
}

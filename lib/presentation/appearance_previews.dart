import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../application/player_controller.dart';
import '../domain/track.dart';
import '../settings/app_settings.dart';
import 'media_indicators.dart';
import 'now_playing_artwork.dart';
import 'now_playing_page.dart' show coverFraction;
import 'page_background.dart';
import 'player_bar.dart';

/// Small page used by the pictures of Settings.
class _Page extends StatelessWidget {
  const _Page({required this.child, this.radius = 10});
  final Widget child;
  final double radius;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(radius),
    child: ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: child,
    ),
  );
}

class _Line extends StatelessWidget {
  const _Line(this.width, {this.height = 4, this.color, this.strength = .3});
  final double width, height, strength;
  final Color? color;
  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: (color ?? Theme.of(context).colorScheme.onSurface).withValues(
        alpha: strength,
      ),
      borderRadius: BorderRadius.circular(height / 2),
    ),
  );
}

/// Page with one of the backgrounds of "Capas e fundo".
class BackgroundPreview extends StatelessWidget {
  const BackgroundPreview({
    super.key,
    required this.mode,
    required this.settings,
    this.track,
  });
  final String mode;
  final AppSettings settings;
  final Track? track;

  @override
  Widget build(BuildContext context) {
    // Small pictures need more color than the page to show the difference.
    final strength =
        (settings.visualNumber('background_intensity', .20) * 1.5)
            .clamp(.15, .6)
            .toDouble();
    final cover = track?.cover;
    return _Page(
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (mode == 'cover')
            ToneBackground(
              color: Color(settings.coverAccent ?? settings.effectiveAccent),
              strength: strength,
            )
          else if (mode == 'blur')
            cover == null
                ? DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          for (final tone in backgroundTones(
                            Color(settings.effectiveAccent),
                          ))
                            tone.withValues(alpha: strength),
                        ],
                      ),
                    ),
                  )
                : BlurredCover(bytes: cover, opacity: strength),
          const Padding(
            padding: EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                _Line(52, height: 6, strength: .75),
                SizedBox(height: 6),
                _Line(34),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One of the looks of the player bar in small: the bar itself, with the
/// blocks of the person and the song that plays.
class BarStylePreview extends StatelessWidget {
  const BarStylePreview({
    super.key,
    required this.style,
    required this.settings,
    this.controller,
  });
  final String style;
  final AppSettings settings;
  final PlayerController? controller;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.fitWidth,
    alignment: Alignment.bottomCenter,
    child: SizedBox(
      width: 1200,
      child: MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.noScaling),
        child: ExcludeFocus(
          child: RepaintBoundary(
            child: PlayerBar.picture(
              settings: settings,
              style: style,
              controller: controller,
            ),
          ),
        ),
      ),
    ),
  );
}

/// The Now playing page in small, with the style, shape, place and size
/// chosen for the cover.
class NowPlayingPreview extends StatelessWidget {
  const NowPlayingPreview({
    super.key,
    required this.settings,
    required this.scale,
    this.track,
  });
  final AppSettings settings;
  final double scale;
  final Track? track;

  @override
  Widget build(BuildContext context) {
    final style = settings.nowPlayingStyle;
    final position = style == 'minimal'
        ? 'above'
        : settings.visualChoice('cover_position', 'left');
    final colors = Theme.of(context).colorScheme;
    return MediaIndicatorScope(
      favorites: const {},
      collections: const {},
      child: _Page(
        radius: 14,
        child: SizedBox(
          height: 210,
          child: Stack(
            fit: StackFit.expand,
            children: [
              PageBackground(settings: settings, cover: track?.cover),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 28,
                  vertical: 18,
                ),
                child: LayoutBuilder(
                  builder: (context, box) {
                    if (style == 'lyrics_only') {
                      return Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final width in const [130.0, 190.0, 150.0])
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                ),
                                child: _Line(
                                  width,
                                  height: 9,
                                  strength: width == 190 ? .85 : .25,
                                ),
                              ),
                          ],
                        ),
                      );
                    }
                    final above = position == 'above' || style == 'cover_only';
                    final room = style == 'cover_only'
                        ? box.maxHeight
                        : above
                        ? box.maxHeight - 40
                        : math.min(box.maxHeight, box.maxWidth * .6);
                    final side = math.max(24.0, room * coverFraction(scale));
                    // The record needs more width than the cover.
                    final cover = SizedBox(
                      width: style == 'vinyl' ? side * 1.4 : side,
                      height: side,
                      child: NowPlayingArtwork(
                        style: style,
                        track: track,
                        open: true,
                        toward: above
                            ? Alignment.center
                            : position == 'right'
                            ? Alignment.centerLeft
                            : Alignment.centerRight,
                        coverShape: settings.visualChoice(
                          'cover_shape',
                          'rounded',
                        ),
                        reduceMotion: true,
                      ),
                    );
                    if (style == 'cover_only') return Center(child: cover);
                    final text = Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: above
                          ? CrossAxisAlignment.center
                          : CrossAxisAlignment.start,
                      children: [
                        const _Line(110, height: 11, strength: .85),
                        const SizedBox(height: 8),
                        const _Line(70, height: 6, strength: .35),
                        if (!above) ...[
                          const SizedBox(height: 14),
                          _Line(
                            40,
                            height: 14,
                            color: colors.primary,
                            strength: 1,
                          ),
                        ],
                      ],
                    );
                    if (above) {
                      return Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          cover,
                          const SizedBox(height: 14),
                          text,
                        ],
                      );
                    }
                    const gap = SizedBox(width: 28);
                    return Row(
                      mainAxisAlignment: position == 'center'
                          ? MainAxisAlignment.center
                          : position == 'right'
                          ? MainAxisAlignment.end
                          : MainAxisAlignment.start,
                      children: position == 'right'
                          ? [text, gap, cover]
                          : [cover, gap, text],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

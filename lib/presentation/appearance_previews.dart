import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../domain/track.dart';
import '../settings/app_settings.dart';
import 'media_indicators.dart';
import 'now_playing_artwork.dart';
import 'now_playing_page.dart' show coverFraction;
import 'page_background.dart';
import 'player_bar.dart';
import 'vivid.dart' show tealTone, violetTone;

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

/// Page with one of the looks of the player bar.
class BarStylePreview extends StatelessWidget {
  const BarStylePreview({
    super.key,
    required this.style,
    required this.settings,
  });
  final String style;
  final AppSettings settings;

  @override
  Widget build(BuildContext context) {
    final page = Theme.of(context);
    final look = BarLook.resolve(settings, style, page);
    final ink = look.ink ?? page.colorScheme.onSurface;
    final accent = style == 'accent' ? ink : page.colorScheme.primary;
    final edge = look.margin.left == 0;
    final cover = Container(
      width: 14,
      height: 14,
      decoration: BoxDecoration(
        color: ink.withValues(alpha: .35),
        borderRadius: BorderRadius.circular(
          look.coverRadius > 20 ? 7 : look.coverRadius / 4,
        ),
      ),
    );
    final row = Row(
      children: [
        cover,
        const SizedBox(width: 6),
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Line(22, height: 3, color: ink, strength: .85),
            const SizedBox(height: 3),
            _Line(14, height: 3, color: ink, strength: .4),
          ],
        ),
        if (look.edgeProgress) const Spacer() else const SizedBox(width: 8),
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: look.edgeProgress
              ? const SizedBox()
              : ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: .45,
                    minHeight: 3,
                    color: accent,
                    backgroundColor: ink.withValues(alpha: .22),
                  ),
                ),
        ),
        const SizedBox(width: 6),
        _Line(10, height: 3, color: ink, strength: .5),
      ],
    );
    Widget line(double height) => LinearProgressIndicator(
      value: .45,
      minHeight: height,
      color: accent,
      backgroundColor: ink.withValues(alpha: .2),
    );
    Widget piece(Widget child, {double? width}) => Container(
      height: style == 'compact' ? 22 : 28,
      width: width,
      clipBehavior: Clip.antiAlias,
      padding: EdgeInsets.symmetric(horizontal: width == null ? 7 : 5),
      decoration: BoxDecoration(
        color: look.color,
        // A cover out of focus.
        gradient: look.backdrop
            ? LinearGradient(
                colors: [
                  Color.lerp(accent, look.color, .35)!,
                  Color.lerp(violetTone.paper, look.color, .35)!,
                  Color.lerp(tealTone.paper, look.color, .35)!,
                ],
              )
            : null,
        border: look.border,
        borderRadius: edge
            ? null
            : BorderRadius.circular(look.radius > 30 ? 14 : look.radius / 2.6),
      ),
      child: child,
    );
    final dot = Container(
      width: 12,
      height: 12,
      decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
    );
    final bar = look.islands
        ? Row(
            spacing: 4,
            children: [
              piece(Row(children: [cover]), width: 34),
              Expanded(
                child: piece(
                  Row(
                    spacing: 6,
                    children: [
                      dot,
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: line(3),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              piece(
                Center(child: _Line(12, height: 3, color: ink, strength: .5)),
                width: 26,
              ),
            ],
          )
        : look.stacked
        ? piece(
            Row(
              children: [
                cover,
                const SizedBox(width: 6),
                _Line(18, height: 3, color: ink, strength: .85),
                const Spacer(),
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: 3,
                  children: [
                    SizedBox.square(dimension: 10, child: dot),
                    SizedBox(width: 44, child: line(2)),
                  ],
                ),
                const Spacer(),
                _Line(16, height: 3, color: ink, strength: .5),
              ],
            ),
          )
        : look.edgeProgress && !edge
        ? piece(
            Column(
              children: [
                const SizedBox(height: 4),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  child: line(2),
                ),
                Expanded(child: row),
              ],
            ),
          )
        : piece(row);
    return _Page(
      child: Stack(
        fit: StackFit.expand,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Line(46, height: 6, strength: .5),
                SizedBox(height: 6),
                _Line(88, strength: .18),
                SizedBox(height: 5),
                _Line(70, strength: .18),
              ],
            ),
          ),
          Positioned(
            left: edge
                ? 0
                : style == 'compact'
                ? 14
                : 8,
            right: edge
                ? 0
                : style == 'compact'
                ? 14
                : 8,
            bottom: edge ? 0 : 7,
            child: look.edgeProgress && edge
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LinearProgressIndicator(
                        value: .45,
                        minHeight: 2,
                        color: accent,
                        backgroundColor: ink.withValues(alpha: .16),
                      ),
                      bar,
                    ],
                  )
                : bar,
          ),
        ],
      ),
    );
  }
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

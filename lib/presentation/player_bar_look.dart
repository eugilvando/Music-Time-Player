import 'dart:math';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../domain/track.dart';
import '../main.dart' show musicTimeTheme;
import '../settings/app_settings.dart';
import '../settings/player_bar_layout.dart';
import 'design_tokens.dart';
import 'now_playing_artwork.dart';

/// Ready-made looks of the player bar (Settings → Interface).
const barStyles = {
  'floating': 'Flutuante',
  'line': 'Flutuante com linha',
  'islands': 'Ilhas',
  'backdrop': 'Capa ao fundo',
  'full': 'Largura total',
  'stacked': 'Duas linhas',
  'compact': 'Compacta',
  'card': 'Cartão',
  'accent': 'Em destaque',
  'minimal': 'Minimalista',
};

/// The styles that hold to the sides of the window always take its whole
/// width, and the queue and the lyrics end above them. The others float and
/// share the width with those panels, which go down to the bottom.
bool barAttached(AppSettings settings) =>
    const {'full', 'stacked', 'minimal'}.contains(barStyle(settings));

/// Look in use.
String barStyle(AppSettings settings) {
  final value = settings.visualChoice('bar_style', 'floating');
  return barStyles.containsKey(value) ? value : 'floating';
}

/// Where a look draws the progress. Only [inline] follows the order of the
/// blocks; in the others the place is part of the look.
enum BarProgress {
  inline,

  /// One edge of the bar, from side to side: see [BarLook.edge].
  edge,

  /// Under the controls.
  under,

  /// Around the play button.
  ring,

  /// The bar itself fills up.
  fill,
}

/// How the cover stands at the start of the bar.
enum BarCover {
  /// With the song, as big as the others in the row.
  row,

  /// As high as the bar, on its edge.
  edge,

  /// Bigger than the bar, coming out over it.
  out,
  none,
}

/// Shape, colors and theme of a player bar look.
class BarLook {
  const BarLook({
    required this.style,
    required this.color,
    required this.height,
    this.cover = 52,
    this.coverRadius = 999,
    this.coverPlace = BarCover.row,
    this.titleSize = 16,
    this.playSize = 46,
    this.playFilled = true,
    this.progress = BarProgress.inline,
    this.gutter = const EdgeInsets.fromLTRB(10, 0, 14, 0),
    this.margin = EdgeInsets.zero,
    this.radius = 0,
    this.maxWidth = double.infinity,
    this.blur = false,
    this.shadow = false,
    this.islands = false,
    this.backdrop = false,
    this.brief = false,
    this.border,
    this.theme,
    this.ink,
  });

  final String style;
  final Color color;

  /// Of the bar and of the cover, in the medium size.
  final double height, cover;
  final double coverRadius, titleSize, playSize;
  final BarCover coverPlace;

  /// Without it the play button is only its drawing.
  final bool playFilled;
  final BarProgress progress;

  /// Room between the ends of the bar and what is in it.
  final EdgeInsets gutter;
  final EdgeInsets margin;
  final double radius, maxWidth;
  final bool blur, shadow;

  /// Each block in a bar of its own.
  final bool islands;

  /// The cover of the song, out of focus, behind everything.
  final bool backdrop;

  /// Only the essential, whatever the person has in the other looks.
  final bool brief;
  final BoxBorder? border;

  /// Theme and text color when the bar does not follow the page.
  final ThemeData? theme;
  final Color? ink;

  static const _paperInk = Color(0xfff4f0e8);

  /// The two times and the line are in the row only here.
  bool get inline => progress == BarProgress.inline;

  /// The edge of the bar where the progress goes, when it is one.
  Alignment get edge =>
      style == 'line' ? Alignment.bottomCenter : Alignment.topCenter;

  static BarLook of(BuildContext context, AppSettings settings) =>
      BarLook.resolve(settings, barStyle(settings), Theme.of(context));

  static BarLook resolve(AppSettings settings, String style, ThemeData page) {
    final blur = settings.visualBool('dock_blur');
    final dark = page.brightness == Brightness.dark;
    final accent = Color(settings.effectiveAccent);
    // Transparent, the page and its covers pass under the bar and it keeps
    // only the body that the accent and the icons need to stay readable.
    // Without it the bar is solid, so the choice can be seen.
    final alpha = !blur
        ? 1.0
        : dark
        ? .72
        : .76;
    // Dark over a dark page, paper over a light one.
    final paper = (dark ? const Color(0xff1a1f20) : const Color(0xfffffdf8))
        .withValues(alpha: alpha);
    final ink = dark ? _paperInk : mtInk;
    // The bar is as wide as what the page shows.
    final beside = settings.visualBool('classic_navigation', fallback: false);
    final side = beside ? 24.0 : 48.0;
    final margin = EdgeInsets.fromLTRB(side, 0, side, 12);
    ThemeData own() => musicTimeTheme(page.brightness, accent, settings);
    final edge = Border(
      top: BorderSide(color: page.colorScheme.outlineVariant),
    );
    switch (style) {
      case 'line':
        return BarLook(
          style: style,
          color: paper,
          height: 76,
          cover: 54,
          coverRadius: 16,
          progress: BarProgress.edge,
          gutter: const EdgeInsets.symmetric(horizontal: 18),
          margin: margin,
          radius: 30,
          blur: blur,
          shadow: true,
          theme: own(),
          ink: ink,
        );
      case 'islands':
        return BarLook(
          style: style,
          color: paper,
          height: 68,
          playSize: 48,
          margin: margin,
          radius: 60,
          blur: blur,
          shadow: true,
          islands: true,
          theme: own(),
          ink: ink,
        );
      case 'backdrop':
        return BarLook(
          style: style,
          color: const Color(0xff16140f),
          height: 96,
          cover: 72,
          coverRadius: 18,
          coverPlace: BarCover.edge,
          titleSize: 22,
          playSize: 50,
          gutter: const EdgeInsets.fromLTRB(22, 0, 18, 0),
          margin: margin,
          radius: 30,
          shadow: true,
          backdrop: true,
          // White takes the place of the accent, which may be any color
          // over a cover that may be any color too.
          theme: musicTimeTheme(Brightness.dark, Colors.white, settings),
          ink: Colors.white,
        );
      case 'full':
        return BarLook(
          style: style,
          color: paper,
          height: 84,
          cover: 56,
          coverRadius: 14,
          gutter: EdgeInsets.symmetric(horizontal: side),
          blur: blur,
          border: edge,
          theme: own(),
          ink: ink,
        );
      case 'stacked':
        return BarLook(
          style: style,
          color: paper,
          height: 112,
          cover: 64,
          coverRadius: 16,
          titleSize: 17,
          playSize: 44,
          progress: BarProgress.under,
          gutter: EdgeInsets.symmetric(horizontal: side),
          blur: blur,
          border: edge,
          theme: own(),
          ink: ink,
        );
      case 'compact':
        return BarLook(
          style: style,
          color: paper,
          height: 64,
          cover: 48,
          playSize: 52,
          playFilled: false,
          progress: BarProgress.ring,
          gutter: const EdgeInsets.fromLTRB(8, 0, 10, 0),
          margin: margin,
          radius: 60,
          maxWidth: 680,
          blur: blur,
          shadow: true,
          brief: true,
          theme: own(),
          ink: ink,
        );
      case 'card':
        return BarLook(
          style: style,
          color: page.cardColor.withValues(alpha: blur ? .78 : 1),
          height: 84,
          cover: 104,
          coverRadius: 20,
          coverPlace: BarCover.out,
          titleSize: 19,
          gutter: const EdgeInsets.fromLTRB(20, 0, 16, 0),
          margin: margin.copyWith(bottom: 14),
          radius: 26,
          blur: blur,
          shadow: true,
          border: Border.all(color: page.colorScheme.outlineVariant),
        );
      case 'accent':
        final ink = onAccentColor(accent);
        final light = ink.computeLuminance() > .5;
        return BarLook(
          style: style,
          color: accent,
          height: 76,
          cover: 56,
          coverRadius: 16,
          progress: BarProgress.fill,
          margin: margin,
          radius: 26,
          shadow: true,
          // The ink takes the place of the accent: buttons and volume are
          // drawn with it over the accent.
          theme: musicTimeTheme(
            light ? Brightness.dark : Brightness.light,
            ink,
            settings,
          ),
          ink: ink,
        );
      case 'minimal':
        return BarLook(
          style: style,
          color: paper,
          height: 76,
          cover: 52,
          coverRadius: 14,
          titleSize: 20,
          playFilled: false,
          progress: BarProgress.edge,
          gutter: EdgeInsets.symmetric(horizontal: side),
          blur: blur,
          theme: own(),
          ink: ink,
        );
      default:
        return BarLook(
          style: style,
          color: paper,
          height: 72,
          margin: margin,
          radius: 60,
          blur: blur,
          shadow: true,
          theme: own(),
          ink: ink,
        );
    }
  }

  /// The part of the bar that already played, in the look that fills up.
  Color get played {
    final ink = this.ink ?? mtInk;
    // Away from the ink, so what is written stays as readable as before.
    return ink.computeLuminance() > .5
        ? Color.lerp(color, Colors.black, .28)!
        : Color.lerp(color, Colors.white, .26)!;
  }
}

/// Small, medium or large.
double barSizeStep(AppSettings settings) =>
    switch (settings.visualChoice('bar_size', 'medium')) {
      'small' => -8.0,
      'large' => 14.0,
      _ => 0.0,
    };

/// How far the cover of the look that comes out goes over the bar.
const barCoverOut = 26.0;

/// The cover at the start of the bar and not with the song: only while the
/// song is the first block.
bool barLeadingCover(BarLook look, AppSettings settings, Set<String> shown) =>
    (look.coverPlace == BarCover.edge || look.coverPlace == BarCover.out) &&
    shown.contains('cover') &&
    barBlocks(settings).first == BarBlock.music;

/// Height of the bar itself, without its margins.
double barBodyHeight(
  BuildContext context,
  AppSettings settings, [
  BarLook? own,
]) {
  final look = own ?? BarLook.of(context, settings);
  final letters = MediaQuery.textScalerOf(context);
  final growth = min(
    44.0,
    max(0.0, letters.scale(look.titleSize) + letters.scale(12.5) -
            look.titleSize - 12.5) *
        1.3,
  );
  final shown = barShown(settings);
  final line = shown.contains('line') || shown.contains('times');
  final less = !line && look.progress == BarProgress.under ? 26.0 : 0.0;
  return look.height + barSizeStep(settings) + growth - less;
}

/// Everything the bar takes at the bottom of the window.
double playerBarHeight(BuildContext context, AppSettings settings) {
  final look = BarLook.of(context, settings);
  return barBodyHeight(context, settings, look) +
      look.margin.vertical +
      (look.coverPlace == BarCover.out &&
              barLeadingCover(look, settings, barShown(settings))
          ? barCoverOut
          : 0);
}

/// Out of focus and with stronger colors: glass over a pale page would only
/// look like another shade of the bar.
final barGlass = ImageFilter.compose(
  outer: const ColorFilter.matrix([
    1.394, -.358, -.036, 0, 0, //
    -.106, 1.142, -.036, 0, 0, //
    -.106, -.358, 1.464, 0, 0, //
    0, 0, 0, 1, 0, //
  ]),
  inner: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
);

/// Whether something is right beside the bar, which then ends where the page
/// does: closer to it than to the edge of the window.
class BarRoom extends InheritedWidget {
  const BarRoom({super.key, required this.beside, required super.child});
  final bool beside;
  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<BarRoom>()?.beside ?? false;
  @override
  bool updateShouldNotify(BarRoom old) => beside != old.beside;
}

/// Body of the bar, or of one of its islands. With the blur on what scrolls
/// under it shows out of focus.
class BarSurface extends StatelessWidget {
  const BarSurface({
    super.key,
    required this.look,
    required this.child,
    this.behind,
    this.glass = true,
  });

  /// Between the color of the bar and what is in it.
  final Widget? behind;
  final BarLook look;

  /// A picture of the bar has nothing under it.
  final bool glass;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(look.radius);
    Widget body = DecoratedBox(
      decoration: BoxDecoration(
        color: look.color,
        border: look.border,
        borderRadius: look.radius == 0 ? null : radius,
      ),
      child: behind == null
          ? child
          : Stack(
              children: [
                Positioned.fill(child: behind!),
                child,
              ],
            ),
    );
    final blur = look.blur && glass;
    if (blur) {
      body = BackdropFilter.grouped(filter: barGlass, child: body);
    }
    if (blur || look.radius > 0) {
      body = ClipRRect(borderRadius: radius, child: body);
    }
    if (look.shadow) {
      body = DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: const [
            BoxShadow(
              color: Color(0x2616140f),
              blurRadius: 36,
              offset: Offset(0, 10),
            ),
          ],
        ),
        child: body,
      );
    }
    return body;
  }
}

/// Controls in the middle of the bar, whatever the size of the two sides.
/// They only leave it when a side would be covered.
class CenteredBar extends MultiChildLayoutDelegate {
  static const gap = 14.0;

  @override
  void performLayout(Size size) {
    final loose = BoxConstraints.loose(size);
    double top(Size child) => (size.height - child.height) / 2;
    final start = layoutChild('start', loose);
    final end = layoutChild('end', loose);
    final middle = layoutChild('middle', loose);
    positionChild('start', Offset(0, top(start)));
    positionChild('end', Offset(size.width - end.width, top(end)));
    final last = size.width - end.width - gap - middle.width;
    final x = min((size.width - middle.width) / 2, last);
    positionChild('middle', Offset(max(x, start.width + gap), top(middle)));
  }

  @override
  bool shouldRelayout(CenteredBar oldDelegate) => false;
}

/// The cover of the song out of focus and darkened: what is written over it
/// stays readable with any cover.
class BarBackdrop extends StatelessWidget {
  const BarBackdrop(this.track, {super.key});
  final Track track;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: IgnorePointer(
      // It only changes with the song.
      child: RepaintBoundary(
        child: Stack(
          fit: StackFit.expand,
          children: [
            ImageFiltered(
              imageFilter: ImageFilter.blur(
                sigmaX: 26,
                sigmaY: 26,
                tileMode: TileMode.clamp,
              ),
              child: FittedBox(
                fit: BoxFit.cover,
                child: SizedBox.square(
                  dimension: 160,
                  child: TrackCover(
                    track: track,
                    indicators: false,
                    rounded: false,
                  ),
                ),
              ),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0x8c16140f), Color(0xc816140f)],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The progress around the play button.
class BarRingPainter extends CustomPainter {
  BarRingPainter({required this.share, required this.on, required this.off});
  final double share;
  final Color on, off;

  @override
  void paint(Canvas canvas, Size size) {
    final area = (Offset.zero & size).deflate(2);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 4;
    canvas.drawArc(area, 0, 2 * pi, false, line..color = off);
    if (share > 0) {
      canvas.drawArc(area, -pi / 2, 2 * pi * share, false, line..color = on);
    }
  }

  @override
  bool shouldRepaint(BarRingPainter old) =>
      old.share != share || old.on != on || old.off != off;
}

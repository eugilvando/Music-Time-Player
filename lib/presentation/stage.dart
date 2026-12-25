import 'package:flutter/material.dart';

import '../settings/app_settings.dart';
import 'design_tokens.dart';
import 'vivid.dart';

/// Colors of *Now playing*: the window takes the color of the cover, with one
/// lighter circle, and what is written reads over both.
class StageColors {
  const StageColors({
    required this.fill,
    required this.circle,
    required this.ink,
    required this.dim,
  });

  factory StageColors.of(Color accent, Brightness brightness) {
    if (brightness == Brightness.dark) {
      final fill = Color.lerp(accent, Colors.black, .82)!;
      final circle = Color.lerp(accent, Colors.black, .70)!;
      final ink = Color.lerp(Colors.white, accent, .06)!;
      return StageColors(
        fill: fill,
        circle: circle,
        ink: ink,
        dim: _between(ink, circle, [fill, circle]),
      );
    }
    final ink = onAccentColor(accent);
    // Away from the ink, so the text over the circle never reads worse.
    final circle = Color.lerp(
      accent,
      ink == Colors.white ? Colors.black : Colors.white,
      .2,
    )!;
    return StageColors(
      fill: accent,
      circle: circle,
      ink: ink,
      dim: _between(ink, accent, [accent, circle]),
    );
  }

  /// Deeper, for the full screen in both themes.
  factory StageColors.deep(Color accent) {
    final fill = Color.lerp(accent, Colors.black, .62)!;
    final circle = Color.lerp(accent, Colors.black, .52)!;
    final ink = Color.lerp(Colors.white, accent, .05)!;
    return StageColors(
      fill: fill,
      circle: circle,
      ink: ink,
      dim: _between(ink, circle, [fill, circle]),
    );
  }

  final Color fill, circle, ink;

  /// Lines of the lyrics that are not being sung.
  final Color dim;

  /// The softest mix of [ink] with [paper] that still has 3:1 over [papers].
  static Color _between(Color ink, Color paper, List<Color> papers) {
    for (var mix = .6; mix > 0; mix -= .05) {
      final color = Color.lerp(ink, paper, mix)!;
      if (papers.every((p) => contrastRatio(color, p) >= 3)) return color;
    }
    return ink;
  }

  Tone get tone => FixedTone(fill, ink, circle);
}

/// The colors of the stage for [settings], or null when it is switched off.
StageColors? stageColors(BuildContext context, AppSettings settings) =>
    settings.visualBool('now_playing_fill')
    ? StageColors.of(
        Color(settings.coverAccent ?? settings.effectiveAccent),
        Theme.of(context).brightness,
      )
    : null;

/// Theme of what is written on the stage.
ThemeData stageTheme(BuildContext context, StageColors stage) {
  final theme = Theme.of(context);
  final soft = Color.lerp(stage.ink, stage.fill, .12)!;
  return theme.copyWith(
    scaffoldBackgroundColor: stage.fill,
    cardColor: Colors.transparent,
    dividerColor: stage.ink.withValues(alpha: .3),
    colorScheme: theme.colorScheme.copyWith(
      primary: stage.ink,
      onPrimary: stage.fill,
      surface: stage.fill,
      onSurface: stage.ink,
      onSurfaceVariant: soft,
      outline: stage.ink,
      outlineVariant: stage.ink.withValues(alpha: .45),
      secondaryContainer: stage.ink.withValues(alpha: .14),
      onSecondaryContainer: stage.ink,
    ),
    iconTheme: theme.iconTheme.copyWith(color: stage.ink),
    textTheme: theme.textTheme.apply(
      bodyColor: stage.ink,
      displayColor: stage.ink,
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: stage.ink),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: stage.ink,
        side: BorderSide(color: stage.ink, width: 1.5),
        shape: const StadiumBorder(),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(foregroundColor: stage.ink),
    ),
  );
}

/// [child] with the colors of the stage; as it is without one.
class OnStage extends StatelessWidget {
  const OnStage({super.key, required this.stage, required this.child});
  final StageColors? stage;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final stage = this.stage;
    if (stage == null) return child;
    return Theme(
      data: stageTheme(context, stage),
      child: IconTheme.merge(
        data: IconThemeData(color: stage.ink),
        child: DefaultTextStyle.merge(
          style: TextStyle(color: stage.ink),
          child: child,
        ),
      ),
    );
  }
}

/// The whole window in the color of the cover. Flat colors only: a gradient
/// this size would hold video memory on every frame.
class StageBackground extends StatelessWidget {
  const StageBackground({super.key, required this.stage});
  final StageColors stage;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 500),
    key: const ValueKey('nowPlaying.stage'),
    color: stage.fill,
    child: LayoutBuilder(
      builder: (context, box) {
        final size = box.maxWidth * .68;
        return Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            Positioned(
              right: -size * .28,
              top: -size * .26,
              child: SizedBox.square(
                dimension: size,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: stage.circle,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}

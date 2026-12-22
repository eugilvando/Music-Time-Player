import 'package:flutter/material.dart';

import 'design_icon.dart';

import 'ui_language.dart';

/// Shared geometry from MT Design. Text scaling remains controlled by Flutter.
abstract final class MtDesign {
  static const sidebar = 210.0;
  static const sidebarCollapsed = 60.0;
  static const topbar = 64.0;
  static const pageInset = 24.0;
  static const queue = 300.0;
  static const lyrics = 480.0;
  static const cardRadius = 16.0;
  static const coverRadius = 12.0;
  /// Title family: the primary font chosen in Settings, kept up to date by
  /// the app theme ([musicTimeTheme]).
  static String headingFont = brandFont;

  /// Family of the "Music Time" wordmark, which keeps the brand font.
  static const brandFont = 'Bricolage Grotesque';
  static const bodyFont = 'Inter';
}

/// A compact segmented filter that scrolls instead of overflowing at large text.
class MtSegments<T> extends StatelessWidget {
  const MtSegments({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    this.keyPrefix,
    this.icons = const {},
  });
  final T value;
  final Map<T, String> items;

  /// Drawn before the texts.
  final Map<T, IconData> icons;
  final ValueChanged<T> onChanged;
  final String? keyPrefix;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final entries = items.entries.toList();
    // Outlined segmented control of the 4.0 design: 40 px, 1 px outline,
    // the selected segment in the tonal accent.
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DecoratedBox(
        // Over the selected segment, which would hide its part of the line.
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: colors.outline),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(19),
          child: IntrinsicHeight(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < entries.length; i++) ...[
                  if (i > 0) VerticalDivider(width: 1, color: colors.outline),
                  Semantics(
                    selected: entries[i].key == value,
                    child: TextButton(
                      key: keyPrefix == null
                          ? null
                          : ValueKey('$keyPrefix.${entries[i].key}'),
                      onPressed: () => onChanged(entries[i].key),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, 38),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        backgroundColor: entries[i].key == value
                            ? colors.secondaryContainer
                            : Colors.transparent,
                        foregroundColor: colors.onSurface,
                        shape: const RoundedRectangleBorder(),
                        textStyle: TextStyle(
                              fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily,
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          letterSpacing: .1,
                        ),
                      ),
                      child: icons[entries[i].key] == null
                          ? UiText(entries[i].value)
                          : Row(
                              mainAxisSize: MainAxisSize.min,
                              spacing: 8,
                              children: [
                                MtIcon(
                                  icons[entries[i].key],
                                  size: 17,
                                  color: entries[i].key == value
                                      ? mtAccentText(context)
                                      : colors.onSurfaceVariant,
                                ),
                                UiText(entries[i].value),
                              ],
                            ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Text accent of the 4.0 design (greetings, links, small highlights),
/// derived from the chosen accent as in the prototype.
Color mtAccentText(BuildContext context) {
  final scheme = Theme.of(context).colorScheme;
  return readableAccent(
    Theme.of(context).brightness == Brightness.dark
        ? Color.lerp(Colors.white, scheme.primary, .80)!
        : Color.lerp(Colors.black, scheme.primary, .74)!,
    scheme.surface,
  );
}

/// WCAG contrast ratio between two opaque colors (1 to 21).
double contrastRatio(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return x > y ? (x + .05) / (y + .05) : (y + .05) / (x + .05);
}

const mtInk = Color(0xff16140f);

/// Text and icons over the accent: dark ink or white, whichever reads better.
Color onAccentColor(Color accent) =>
    contrastRatio(mtInk, accent) >= contrastRatio(Colors.white, accent)
    ? mtInk
    : Colors.white;

/// [accent] moved toward black or white only as much as needed to reach
/// [minimum] contrast over [background] (4.5 for text, 3 for icons).
Color readableAccent(Color accent, Color background, {double minimum = 4.5}) {
  final target = background.computeLuminance() > .18
      ? Colors.black
      : Colors.white;
  var color = accent;
  for (var i = 1; i <= 20 && contrastRatio(color, background) < minimum; i++) {
    color = Color.lerp(accent, target, i / 20)!;
  }
  return color;
}


/// Height kept free under pages for the floating player.
const dockClearance = 112.0;

/// Free space between the top bar and what a page starts with, besides the
/// page's own margin.
const pageTopSpace = 24.0;

/// Room the floating player takes at the bottom of the page. Only the
/// page content reads it, so the page itself still runs under the player.
class DockInset extends InheritedWidget {
  const DockInset({super.key, required this.value, required super.child});
  final double value;
  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DockInset>()?.value ?? 0;
  @override
  bool updateShouldNotify(DockInset oldWidget) => value != oldWidget.value;
}

/// Room the top bar takes over the page. Pages that scroll under the bar
/// leave it as padding at their start; the others are placed below it.
class TopInset extends InheritedWidget {
  const TopInset({super.key, required this.value, required super.child});
  final double value;
  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TopInset>()?.value ?? 0;
  @override
  bool updateShouldNotify(TopInset oldWidget) => value != oldWidget.value;
}

/// [base] plus the room of the top bar.
EdgeInsets topPadding(BuildContext context, EdgeInsets base) =>
    base.copyWith(top: base.top + TopInset.of(context));

/// Places [child] below the top bar.
class BelowTopBar extends StatelessWidget {
  const BelowTopBar({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: TopInset.of(context)),
    child: TopInset(value: 0, child: child),
  );
}

/// [base] plus the room the floating player needs, so the end of a
/// scrolling page is never hidden behind it.
EdgeInsets dockPadding(
  BuildContext context, [
  EdgeInsets base = EdgeInsets.zero,
]) => base.copyWith(bottom: base.bottom + DockInset.of(context));


/// Big title that follows the "Titles" size of Settings → Typography and
/// never breaks inside a word: when the longest word does not fit the
/// width, the size goes down until it does (never below [minSize]).
class FittedTitle extends StatelessWidget {
  const FittedTitle(
    this.text, {
    super.key,
    required this.style,
    this.maxLines = 3,
    this.minSize = 22,
    this.textAlign,
  });
  final String text;
  final TextStyle style;
  final int maxLines;
  final double minSize;
  final TextAlign? textAlign;

  static double fit(
    BuildContext context,
    String text,
    TextStyle style,
    double width, {
    double minSize = 22,
  }) {
    final size = style.fontSize ?? 32;
    if (!width.isFinite || width <= 0) return size;
    final words = text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    var widest = 0.0;
    for (final word in words) {
      final painter = TextPainter(
        text: TextSpan(text: word, style: style),
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      if (painter.width > widest) widest = painter.width;
      painter.dispose();
    }
    if (widest <= width) return size;
    return (size * width / widest * .98).clamp(minSize, size);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => Text(
      text,
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
      textAlign: textAlign,
      style: style.copyWith(
        fontSize: fit(context, text, style, box.maxWidth, minSize: minSize),
      ),
    ),
  );
}

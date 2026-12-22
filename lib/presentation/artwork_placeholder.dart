import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'design_tokens.dart';

/// Pastel pairs of the 4.0 design, also used by genres and years.
const _tones = [
  (Color(0xffFFE1E1), Color(0xffF5D5EF)),
  (Color(0xffFCE7A9), Color(0xffF7D8C6)),
  (Color(0xffD3EBD4), Color(0xffF6DFC0)),
  (Color(0xffF1D5EE), Color(0xffE3DFCD)),
  (Color(0xffF5D6CA), Color(0xffFFD8CF)),
  (Color(0xffFFDBC0), Color(0xffFFE3DA)),
  (Color(0xffE5E0C8), Color(0xffFBE5A5)),
  (Color(0xffD5E3F5), Color(0xffE0D9F5)),
];

/// Drawing for an album or artist without a picture, in the colors of the
/// 4.0 design. The name chooses the tone, so each one keeps its own look:
/// albums show a record leaving its sleeve, artists show their initials.
class ArtworkPlaceholder extends StatelessWidget {
  const ArtworkPlaceholder({super.key, this.artist = false, this.name = ''});
  final bool artist;
  final String name;

  static int toneOf(String name) =>
      name.trim().toLowerCase().runes.fold<int>(
        7,
        (hash, rune) => (hash * 31 + rune) & 0x3fffffff,
      ) %
      _tones.length;

  /// First letters of the first and last words ("Marisa Monte" → "MM").
  static String initials(String name) {
    final words = name
        .trim()
        .split(RegExp(r'\s+'))
        .map((word) => word.replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), ''))
        .where((word) => word.isNotEmpty)
        .toList();
    if (words.isEmpty) return '';
    final letters = words.length == 1
        ? words.first.characters.take(1)
        : [words.first.characters.first, words.last.characters.first];
    return letters.join().toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final pair = _tones[toneOf(name)];
    Color tone(Color color) => dark
        ? Color.alphaBlend(color.withValues(alpha: .26), colors.surface)
        : color;
    final letters = artist ? initials(name) : '';
    return ExcludeSemantics(
      child: CustomPaint(
        painter: _PlaceholderPainter(
          first: tone(pair.$1),
          second: tone(pair.$2),
          ink: colors.onSurface,
          accent: colors.primary,
          artist: artist,
          letters: letters.isNotEmpty,
        ),
        child: SizedBox.expand(
          child: letters.isEmpty
              ? null
              : FractionallySizedBox(
                  widthFactor: .52,
                  heightFactor: .52,
                  child: FittedBox(
                    child: Text(
                      letters,
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(
                        fontFamily: MtDesign.headingFont,
                        fontWeight: FontWeight.w700,
                        fontSize: 40,
                        height: 1,
                        letterSpacing: -1,
                        color: colors.onSurface.withValues(alpha: .82),
                      ),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

class _PlaceholderPainter extends CustomPainter {
  const _PlaceholderPainter({
    required this.first,
    required this.second,
    required this.ink,
    required this.accent,
    required this.artist,
    required this.letters,
  });
  final Color first, second, ink, accent;
  final bool artist, letters;

  @override
  void paint(Canvas canvas, Size size) {
    final area = Offset.zero & size;
    final side = size.shortestSide;
    canvas
      ..save()
      ..clipRect(area)
      ..drawRect(
        area,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [first, second],
          ).createShader(area),
      );
    if (artist) {
      // The soft circle of the 4.0 cards, behind the initials.
      canvas.drawCircle(
        Offset(size.width * .84, size.height * .16),
        side * .34,
        Paint()..color = Colors.white.withValues(alpha: .22),
      );
      if (!letters) {
        final person = Paint()..color = ink.withValues(alpha: .7);
        final center = size.center(Offset.zero);
        canvas
          ..drawCircle(center.translate(0, -side * .12), side * .15, person)
          ..drawOval(
            Rect.fromCenter(
              center: center.translate(0, side * .36),
              width: side * .62,
              height: side * .5,
            ),
            person,
          );
      }
    } else {
      final center = Offset(size.width * .62, size.height * .58);
      final radius = side * .40;
      canvas.drawCircle(center, radius, Paint()..color = ink.withValues(alpha: .84));
      final groove = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(.6, side * .008)
        ..color = first.withValues(alpha: .28);
      for (final step in const [.62, .76, .90]) {
        canvas.drawCircle(center, radius * step, groove);
      }
      canvas
        ..drawCircle(center, radius * .40, Paint()..color = accent)
        ..drawCircle(center, radius * .09, Paint()..color = first);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PlaceholderPainter old) =>
      old.first != first ||
      old.second != second ||
      old.ink != ink ||
      old.accent != accent ||
      old.artist != artist ||
      old.letters != letters;
}

/// A plain tile while a picture is read. Most reads end before anything else
/// would be noticed; [fallback] only appears when one takes longer.
class PendingArtwork extends StatefulWidget {
  const PendingArtwork({super.key, this.fallback});
  final Widget? fallback;
  @override
  State<PendingArtwork> createState() => _PendingArtworkState();
}

class _PendingArtworkState extends State<PendingArtwork> {
  Timer? timer;
  bool late = false;
  @override
  void initState() {
    super.initState();
    if (widget.fallback == null) return;
    timer = Timer(const Duration(milliseconds: 400), () {
      if (mounted) setState(() => late = true);
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => late
      ? widget.fallback!
      : ColoredBox(
          color: Theme.of(context).colorScheme.surfaceContainerHigh,
          child: const SizedBox.expand(),
        );
}

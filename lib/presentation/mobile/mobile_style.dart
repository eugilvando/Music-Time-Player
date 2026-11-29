import 'package:flutter/material.dart';

import '../../domain/track.dart';
import '../bounded_artwork.dart';
import '../cover_scope.dart';
import '../design_icon.dart';
import '../ui_language.dart';

const mixColors = [
  Color(0xff1d4150),
  Color(0xff3c2d68),
  Color(0xff244a3f),
  Color(0xff604510),
];

const categoryColors = [
  Color(0xff1d4150),
  Color(0xff3c2d68),
  Color(0xff5a2c3e),
  Color(0xff36501a),
  Color(0xff2f3f5c),
  Color(0xff6a2e2a),
  Color(0xff1c4d39),
  Color(0xff604510),
];

const _coverColors = [
  Color(0xff8f3a3a),
  Color(0xff3b66a8),
  Color(0xff648a34),
  Color(0xff98399a),
  Color(0xff8c732f),
];

TextStyle mobileTitle(BuildContext context, double size) =>
    Theme.of(context).textTheme.titleLarge!.copyWith(
      fontSize: size,
      fontWeight: FontWeight.w700,
      color: Theme.of(context).colorScheme.onSurface,
    );

TextStyle mobileMuted(BuildContext context, [double size = 12]) => TextStyle(
  fontSize: size,
  color: Theme.of(context).colorScheme.onSurfaceVariant,
);

/// The lighter accent used for text and selected items on dark surfaces.
Color mobileHighlight(BuildContext context) {
  final theme = Theme.of(context);
  return theme.brightness == Brightness.dark
      ? Color.lerp(theme.colorScheme.primary, Colors.white, .22)!
      : theme.colorScheme.primary;
}

/// Touch sizes and the bottom bar of the phone design.
ThemeData mobileTheme(BuildContext context) {
  final base = Theme.of(context);
  final highlight = mobileHighlight(context);
  final muted = base.colorScheme.onSurfaceVariant;
  return base.copyWith(
    visualDensity: VisualDensity.standard,
    navigationBarTheme: NavigationBarThemeData(
      height: 64 * mobileScale(context),
      backgroundColor: base.colorScheme.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: base.colorScheme.primary.withValues(alpha: .18),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected) ? highlight : muted,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontFamily: base.textTheme.bodyMedium?.fontFamily,
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: states.contains(WidgetState.selected) ? highlight : muted,
        ),
      ),
    ),
  );
}

/// A setting with an explicit "on/off" button, as in the phone design.
class MobileSwitch extends StatelessWidget {
  const MobileSwitch({
    super.key,
    required this.label,
    this.help,
    required this.value,
    required this.onChanged,
  });
  final String label;
  final String? help;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final tap = onChanged == null ? null : () => onChanged!(!value);
    final text = Text(
      ui(context, value ? 'Ligado' : 'Desligado'),
      maxLines: 1,
    );
    const size = Size(88, 44);
    const padding = EdgeInsets.symmetric(horizontal: 12);
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  UiText(
                    label,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  if (help != null) UiText(help!, style: mobileMuted(context)),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Semantics(
              toggled: value,
              child: value
                  ? FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: size,
                        padding: padding,
                      ),
                      onPressed: tap,
                      child: text,
                    )
                  : OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: size,
                        padding: padding,
                      ),
                      onPressed: tap,
                      child: text,
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A surface lightly tinted with the accent colour.
Color mobileTint(BuildContext context, double amount) {
  final scheme = Theme.of(context).colorScheme;
  return Color.alphaBlend(
    scheme.primary.withValues(alpha: amount),
    scheme.surfaceContainer,
  );
}

/// Heights of fixed rows grow with the text size chosen in Android.
double mobileScale(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0).toDouble();

class MobileCover extends StatelessWidget {
  const MobileCover({
    super.key,
    required this.track,
    required this.covers,
    required this.revision,
    this.size,
    this.radius = 12,
    this.rings = false,
  });
  final Track? track;
  final CatalogCoverCache covers;
  final int revision;
  final double? size;
  final double radius;
  final bool rings;

  @override
  Widget build(BuildContext context) {
    final value = track;
    final key = value == null
        ? ''
        : value.album.isEmpty
        ? value.id
        : value.album;
    final color =
        _coverColors[key.codeUnits.fold<int>(0, (a, b) => a + b) %
            _coverColors.length];
    final Widget fallback = ColoredBox(
      color: color,
      child: rings
          ? const CustomPaint(painter: _Rings(), child: SizedBox.expand())
          : const Center(
              child: MtIcon(Icons.music_note, color: Colors.white70),
            ),
    );
    final bytes = value?.cover;
    final Widget picture = bytes != null
        ? BoundedArtwork(
            bytes,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => fallback,
          )
        : value != null && value.hasArtwork
        ? LazyCatalogCover(
            id: value.id,
            cache: covers,
            revision: revision,
            fallback: fallback,
          )
        : fallback;
    final clipped = ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: picture,
    );
    return ExcludeSemantics(
      child: size == null
          ? AspectRatio(aspectRatio: 1, child: clipped)
          : SizedBox.square(dimension: size, child: clipped),
    );
  }
}

class _Rings extends CustomPainter {
  const _Rings();
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * .02
      ..color = Colors.white.withValues(alpha: .28);
    for (var i = 0; i < 5; i++) {
      canvas.drawCircle(
        Offset(size.width * (.24 + i * .14), size.height * (.70 - i * .08)),
        size.width * .2,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_Rings old) => false;
}

class MobileButton extends StatelessWidget {
  const MobileButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.filled = false,
  });
  final String label;
  final VoidCallback? onPressed;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final text = FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(ui(context, label), maxLines: 1),
    );
    const size = Size(48, 48);
    const padding = EdgeInsets.symmetric(horizontal: 14, vertical: 8);
    return filled
        ? FilledButton(
            style: FilledButton.styleFrom(minimumSize: size, padding: padding),
            onPressed: onPressed,
            child: text,
          )
        : OutlinedButton(
            style: OutlinedButton.styleFrom(
              minimumSize: size,
              padding: padding,
            ),
            onPressed: onPressed,
            child: text,
          );
  }
}

/// An icon with the 48 px touch target used on phones.
class MobileIcon extends StatelessWidget {
  const MobileIcon({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.selected = false,
    this.size = 24,
  });
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool selected;
  final double size;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: ui(context, label),
    isSelected: selected,
    iconSize: size,
    style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
    onPressed: onPressed,
    icon: MtIcon(icon, size: size),
  );
}

class MobileHeading extends StatelessWidget {
  const MobileHeading(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: UiText(text, style: mobileTitle(context, 19)),
  );
}

/// Title and secondary line of a track or album, always on one line each.
class MobileLabel extends StatelessWidget {
  const MobileLabel(
    this.title,
    this.subtitle, {
    super.key,
    this.highlight = false,
  });
  final String title, subtitle;
  final bool highlight;
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontWeight: FontWeight.w600,
          color: highlight ? mobileHighlight(context) : null,
        ),
      ),
      const SizedBox(height: 2),
      Text(
        subtitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: mobileMuted(context),
      ),
    ],
  );
}

String mobileTime(Duration value) =>
    '${value.inMinutes}:${(value.inSeconds % 60).toString().padLeft(2, '0')}';

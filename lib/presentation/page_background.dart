import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../settings/app_settings.dart';
import 'artwork_image.dart';

/// Colors of the "Cores da capa" background: the main color and two close
/// hues, so the page gets depth without a second color fighting the accent.
List<Color> backgroundTones(Color color) {
  final hsl = HSLColor.fromColor(color);
  Color turn(double degrees) => hsl
      .withHue((hsl.hue + degrees + 360) % 360)
      .toColor();
  return [color, turn(32), turn(-38)];
}

/// Background behind the whole window (Settings → Appearance → Covers and
/// background):
/// - `cover`: soft gradients with the main color of the cover playing, or the
///   accent while nothing plays or the cover has no color;
/// - `blur`: the cover itself, out of focus.
class PageBackground extends StatelessWidget {
  const PageBackground({super.key, required this.settings, this.cover});
  final AppSettings settings;
  final Uint8List? cover;

  @override
  Widget build(BuildContext context) {
    final mode = settings.visualChoice('background', 'solid');
    final strength = settings
        .visualNumber('background_intensity', .20)
        .clamp(.05, .45)
        .toDouble();
    return switch (mode) {
      'cover' => ToneBackground(
        color: Color(settings.coverAccent ?? settings.effectiveAccent),
        strength: strength,
        still: MediaQuery.disableAnimationsOf(context),
      ),
      'blur' when cover != null => BlurredCover(
        bytes: cover!,
        opacity: strength,
        still: MediaQuery.disableAnimationsOf(context),
      ),
      _ => const SizedBox.shrink(),
    };
  }
}

/// Three wide, soft spots of color over the page.
class ToneBackground extends StatelessWidget {
  const ToneBackground({
    super.key,
    required this.color,
    required this.strength,
    this.still = false,
  });
  final Color color;
  final double strength;
  final bool still;

  @override
  Widget build(BuildContext context) {
    final page = Theme.of(context).scaffoldBackgroundColor;
    return DrawnOnce(
      content: (color, strength, page),
      paint: (canvas, size) => paintTones(canvas, size, color, strength, page),
      duration: still ? Duration.zero : const Duration(milliseconds: 700),
    );
  }
}

/// The spots over the color of the page.
void paintTones(
  Canvas canvas,
  Size size,
  Color color,
  double strength,
  Color page,
) {
  final tones = backgroundTones(color);
  final reach = math.max(size.width, size.height);
  canvas.drawRect(Offset.zero & size, Paint()..color = page);
  void spot(Color tone, Alignment at, double radius, double weight) {
    final alpha = (strength * weight).clamp(0.0, .6);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.radial(
          at.alongSize(size),
          reach * radius,
          [
            tone.withValues(alpha: alpha),
            tone.withValues(alpha: alpha * .45),
            tone.withValues(alpha: 0),
          ],
          const [0, .45, 1],
        ),
    );
  }

  spot(tones[0], const Alignment(-.95, -1.1), .62, 1.3);
  spot(tones[1], const Alignment(1.1, -.5), .50, .9);
  spot(tones[2], const Alignment(.35, 1.25), .58, 1.0);
}

/// A soft background drawn once, small, and enlarged. Gradients of the size
/// of the window, worked out again on every frame, took more than 150 MB
/// each in a large window.
class DrawnOnce extends StatefulWidget {
  const DrawnOnce({
    super.key,
    required this.content,
    required this.paint,
    this.duration = Duration.zero,
  });

  /// Everything that [paint] depends on, besides the size.
  final Object content;
  final void Function(Canvas canvas, Size size) paint;
  final Duration duration;

  @override
  State<DrawnOnce> createState() => _DrawnOnceState();
}

class _DrawnOnceState extends State<DrawnOnce> {
  Object? wanted;
  (Object, ui.Image)? picture;

  /// The shape of the window, in steps: resizing it does not draw again for
  /// each pixel.
  static double shape(Size size) =>
      (size.width / size.height * 8).round().clamp(2, 40) / 8;

  Future<void> draw(Size size) async {
    final ratio = shape(size);
    final key = (widget.content, ratio);
    if (key == wanted) return;
    wanted = key;
    ui.Image? next;
    try {
      next = await smallPicture(widget.paint, ratio);
    } catch (_) {
      // The page keeps its own color.
    }
    if (!mounted || wanted != key) {
      next?.dispose();
      return;
    }
    setState(() => picture = next == null ? null : (key, next));
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final size = box.biggest;
      if (!size.isEmpty && size.isFinite) unawaited(draw(size));
      return SoftPicture(picture: picture, duration: widget.duration);
    },
  );
}

/// A picture of about 480 by 300, [ratio] times wider than tall.
Future<ui.Image> smallPicture(
  void Function(Canvas canvas, Size size) paint,
  double ratio,
) async {
  const area = 480.0 * 300;
  final height = math.sqrt(area / ratio).roundToDouble();
  final size = Size((height * ratio).roundToDouble(), height);
  final recorder = ui.PictureRecorder();
  paint(Canvas(recorder), size);
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(size.width.toInt(), size.height.toInt());
  } finally {
    picture.dispose();
  }
}

/// A small picture over the whole area. A new one appears over the previous
/// one without a layer of the size of the window. Owns the pictures it gets.
class SoftPicture extends StatefulWidget {
  const SoftPicture({
    super.key,
    required this.picture,
    required this.duration,
    this.opacity = 1,
  });

  /// What it shows, and the picture of it.
  final (Object, ui.Image)? picture;
  final Duration duration;
  final double opacity;

  @override
  State<SoftPicture> createState() => _SoftPictureState();
}

class _SoftPictureState extends State<SoftPicture>
    with SingleTickerProviderStateMixin {
  late final fade = AnimationController(vsync: this, value: 1)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed) _dropPrevious();
    });
  late (Object, ui.Image)? current = widget.picture;
  ui.Image? previous;

  void _dropPrevious() {
    if (previous == null) return;
    final old = previous;
    setState(() => previous = null);
    // The frame on screen may still be drawing it.
    WidgetsBinding.instance.addPostFrameCallback((_) => old?.dispose());
  }

  @override
  void didUpdateWidget(SoftPicture old) {
    super.didUpdateWidget(old);
    if (widget.picture?.$1 == current?.$1) return;
    previous?.dispose();
    previous = current?.$2;
    current = widget.picture;
    if (widget.duration == Duration.zero || previous == null) {
      fade.value = 1;
      previous?.dispose();
      previous = null;
    } else {
      fade
        ..duration = widget.duration
        ..forward(from: 0);
    }
  }

  @override
  void dispose() {
    fade.dispose();
    previous?.dispose();
    current?.$2.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.infinite,
    painter: _SoftPainter(current?.$2, previous, fade, widget.opacity),
  );
}

class _SoftPainter extends CustomPainter {
  _SoftPainter(this.current, this.previous, this.fade, this.opacity)
    : super(repaint: fade);
  final ui.Image? current, previous;
  final Animation<double> fade;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    void draw(ui.Image? image, double alpha) {
      if (image == null || alpha <= 0) return;
      final source = Size(image.width.toDouble(), image.height.toDouble());
      final fitted = applyBoxFit(BoxFit.cover, source, size);
      canvas.drawImageRect(
        image,
        Alignment.center.inscribe(fitted.source, Offset.zero & source),
        Offset.zero & size,
        Paint()
          ..filterQuality = FilterQuality.medium
          ..color = Color.fromRGBO(0, 0, 0, alpha),
      );
    }

    final shown = Curves.easeOut.transform(fade.value);
    // An opaque picture simply gets covered; a translucent one has to leave.
    draw(previous, opacity >= 1 && current != null ? 1 : opacity * (1 - shown));
    draw(current, opacity * shown);
  }

  @override
  bool shouldRepaint(_SoftPainter old) =>
      old.current != current ||
      old.previous != previous ||
      old.opacity != opacity;
}

/// The cover out of focus. The blur is worked out once per cover, on a small
/// picture, instead of on every frame the window draws.
class BlurredCover extends StatefulWidget {
  const BlurredCover({
    super.key,
    required this.bytes,
    required this.opacity,
    this.still = false,
  });
  final Uint8List bytes;
  final double opacity;
  final bool still;

  @override
  State<BlurredCover> createState() => _BlurredCoverState();
}

class _BlurredCoverState extends State<BlurredCover> {
  Object? wanted;
  (Object, ui.Image)? picture;

  @override
  void initState() {
    super.initState();
    unawaited(load());
  }

  @override
  void didUpdateWidget(BlurredCover old) {
    super.didUpdateWidget(old);
    unawaited(load());
  }

  Future<void> load() async {
    final key = artworkPrint(widget.bytes);
    if (key == wanted) return;
    wanted = key;
    ui.Image? next;
    try {
      next = await blurCover(widget.bytes);
    } catch (_) {
      // Not an image: the page keeps its own color.
    }
    if (!mounted || wanted != key) {
      next?.dispose();
      return;
    }
    setState(() => picture = next == null ? null : (key, next));
  }

  @override
  Widget build(BuildContext context) => SoftPicture(
    picture: picture,
    opacity: widget.opacity,
    duration: widget.still ? Duration.zero : const Duration(milliseconds: 500),
  );
}

/// Small, already blurred version of an encoded cover.
Future<ui.Image> blurCover(Uint8List bytes) async {
  const side = 240.0;
  final codec = await ui.instantiateImageCodec(bytes, targetWidth: 96);
  final frame = await codec.getNextFrame();
  codec.dispose();
  final source = frame.image;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawImageRect(
    source,
    Offset.zero & Size(source.width.toDouble(), source.height.toDouble()),
    const Rect.fromLTWH(0, 0, side, side),
    Paint()
      ..filterQuality = FilterQuality.medium
      ..imageFilter = ui.ImageFilter.blur(
        sigmaX: 7,
        sigmaY: 7,
        tileMode: TileMode.clamp,
      ),
  );
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(side.toInt(), side.toInt());
  } finally {
    picture.dispose();
    source.dispose();
  }
}

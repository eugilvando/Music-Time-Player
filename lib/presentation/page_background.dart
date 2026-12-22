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
  Widget build(BuildContext context) => TweenAnimationBuilder<Color?>(
    tween: ColorTween(end: color),
    duration: still ? Duration.zero : const Duration(milliseconds: 700),
    curve: Curves.easeOut,
    builder: (context, value, _) => CustomPaint(
      size: Size.infinite,
      painter: _TonePainter(value ?? color, strength),
    ),
  );
}

class _TonePainter extends CustomPainter {
  const _TonePainter(this.color, this.strength);
  final Color color;
  final double strength;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final tones = backgroundTones(color);
    final reach = math.max(size.width, size.height);
    void spot(Color tone, Alignment at, double radius, double weight) {
      final center = at.alongSize(size);
      final alpha = (strength * weight).clamp(0.0, .6);
      canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = ui.Gradient.radial(
            center,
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

  @override
  bool shouldRepaint(_TonePainter old) =>
      old.color != color || old.strength != strength;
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
  Object? shown;
  ui.Image? image;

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
    setState(() {
      shown = key;
      image = next;
    });
  }

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: widget.still ? Duration.zero : const Duration(milliseconds: 500),
    layoutBuilder: (current, previous) => Stack(
      fit: StackFit.expand,
      children: [...previous, ?current],
    ),
    child: image == null
        ? const SizedBox.expand()
        : _OwnedImage(
            key: ValueKey(shown),
            image: image!,
            opacity: widget.opacity,
          ),
  );
}

/// Releases its picture when it leaves the screen, after the crossfade.
class _OwnedImage extends StatefulWidget {
  const _OwnedImage({super.key, required this.image, required this.opacity});
  final ui.Image image;
  final double opacity;
  @override
  State<_OwnedImage> createState() => _OwnedImageState();
}

class _OwnedImageState extends State<_OwnedImage> {
  late final ui.Image image = widget.image;

  @override
  void dispose() {
    image.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RawImage(
    image: image,
    fit: BoxFit.cover,
    filterQuality: FilterQuality.medium,
    opacity: AlwaysStoppedAnimation(widget.opacity),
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

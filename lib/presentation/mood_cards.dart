import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'playlist_generate.dart' show moodName;
import 'ui_language.dart';

/// The name of the queue of a mood, and of its card.
String moodQueue(BuildContext context, String mood) {
  final name = moodName(context, mood);
  return uiFormat(context, 'Mix $name', '$name mix');
}

const _about = <String, (String, String)>{
  'calm': ('Para relaxar ou dormir', 'To relax or to sleep'),
  'happy': ('Leves e animadas', 'Light and cheerful'),
  'energetic': (
    'Para treinar ou ganhar ânimo',
    'To work out or to get going',
  ),
  'aggressive': ('Pesadas e rápidas', 'Heavy and fast'),
  'focus': (
    'Discretas, para trabalhar ou estudar',
    'Discreet, to work or to study',
  ),
  'party': ('Dançantes, para juntar gente', 'To dance, with people around'),
  'romantic': ('Músicas de amor', 'Songs of love'),
  'melancholic': ('Tristes ou sombrias', 'Sad or dark'),
};

/// What a mood is good for.
String? moodAbout(BuildContext context, String mood) =>
    switch (_about[mood]) {
      (final pt, final en) => uiFormat(context, pt, en),
      null => null,
    };

/// How each mood moves, drawn from side to side of the card.
class MoodWave extends CustomPainter {
  const MoodWave(this.mood, this.color);
  final String mood;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    // Measures of a place 320 wide and 120 high, with the middle at 60.
    Offset at(double x, double y) =>
        Offset(x * size.width / 320, y * size.height / 120);
    final path = Path();
    void curve(double Function(double x) height, [double from = 0, double to = 320]) {
      for (var i = 0; i <= 160; i++) {
        final k = i / 160, x = from + (to - from) * k;
        final p = at(x, 60 + height(k));
        i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      }
    }

    void dot(double x, double y) {
      final p = at(x, y);
      path.addOval(Rect.fromCircle(center: p, radius: 7));
    }

    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = mood == 'aggressive' ? 7 : 8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    const turn = 2 * math.pi;
    switch (mood) {
      case 'calm':
        curve((x) => 20 * math.sin(x * turn * 1.25));
      case 'happy':
        curve((x) => 18 - 34 * math.sin(x * math.pi * 4).abs());
      case 'energetic':
        const heights = [
          60, 60, 28, 92, 20, 100, 44, 72, 14, 108, 30, 88, 50, 70, 24, 96, 60,
        ];
        for (final (i, y) in heights.indexed) {
          final p = at(i * 20, y.toDouble());
          i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
        }
      case 'aggressive':
        const heights = [
          18, 34, 50, 28, 54, 40, 56, 22, 48, 56, 36, 54, 30, //
          56, 44, 52, 26, 56, 38, 50, 56, 32, 46, 54, 24, 40,
        ];
        for (final (i, h) in heights.indexed) {
          final top = at(8 + i * 12, 60.0 - h), foot = at(8 + i * 12, 60.0 + h);
          path
            ..moveTo(top.dx, top.dy)
            ..lineTo(foot.dx, foot.dy);
        }
      case 'focus':
        curve(
          (x) => x < .37 || x > .63
              ? 0
              : -44 *
                    math.sin(math.pi * (x - .37) / .26) *
                    math.cos(6 * math.pi * (x - .37) / .26),
        );
      case 'party':
        pen.style = PaintingStyle.fill;
        for (var i = 0; i < 14; i++) {
          dot(14 + 22.0 * i, 60 + 38 * math.sin(i * 1.9));
          if (i < 13) dot(25 + 22.0 * i, 60 - 34 * math.sin(i * 1.3 + 1));
        }
      case 'romantic':
        curve((x) => 30 * math.sin(x * turn * 1.5));
        curve((x) => -30 * math.sin(x * turn * 1.5));
      default:
        curve(
          (x) => -40 * math.exp(-3.2 * x) * math.cos(x * turn * 3.2) + 26 * x,
        );
    }
    canvas.drawPath(path, pen);
  }

  @override
  bool shouldRepaint(MoodWave old) => old.mood != mood || old.color != color;
}

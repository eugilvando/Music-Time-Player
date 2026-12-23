import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../domain/track.dart';
import 'design_tokens.dart';
import 'now_playing_artwork.dart';
import 'ui_language.dart';
import 'vivid.dart';

/// Names and dates of the year pages, in the language of the app.
const _portuguese = [
  'janeiro',
  'fevereiro',
  'março',
  'abril',
  'maio',
  'junho',
  'julho',
  'agosto',
  'setembro',
  'outubro',
  'novembro',
  'dezembro',
];
const _english = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

String yearDay(BuildContext context, DateTime at) => uiFormat(
  context,
  '${at.day} de ${_portuguese[at.month - 1]}',
  '${_english[at.month - 1]} ${at.day}',
);

String yearMonth(BuildContext context, int month) => uiFormat(
  context,
  '${_portuguese[month][0].toUpperCase()}${_portuguese[month].substring(1, 3)}',
  _english[month].substring(0, 3),
);

/// "de 2 a 24 de agosto", "March 28 to April 3".
String yearSpan(BuildContext context, DateTime from, DateTime until) {
  final same = from.month == until.month && from.year == until.year;
  return uiFormat(
    context,
    'de ${same ? from.day : yearDay(context, from)} a ${yearDay(context, until)}',
    '${yearDay(context, from)} to ${same ? until.day : yearDay(context, until)}',
  );
}

/// "7 h 20 min"
String yearTime(Duration time) {
  final hours = time.inHours, minutes = time.inMinutes % 60;
  return hours == 0
      ? '$minutes min'
      : minutes == 0
      ? '$hours h'
      : '$hours h $minutes min';
}

/// The record of the year: a ray for each month, as long as what was heard in
/// it, around a cover.
class YearRing extends StatelessWidget {
  const YearRing({
    super.key,
    required this.size,
    required this.months,
    required this.tone,
    required this.face,
    this.letters = true,
  });
  final double size;
  final List<Duration> months;
  final Tone tone;
  final Track? face;
  final bool letters;

  @override
  Widget build(BuildContext context) {
    var top = 0;
    for (var i = 1; i < months.length; i++) {
      if (months[i] > months[top]) top = i;
    }
    return Semantics(
      image: true,
      label: uiFormat(
        context,
        'Horas ouvidas em cada mês, a maior em ${_portuguese[top]}',
        'Hours heard in each month, the most in ${_english[top]}',
      ),
      child: ExcludeSemantics(
        child: SizedBox.square(
          dimension: size,
          child: CustomPaint(
            painter: YearRingPainter(
              months: [for (final month in months) month.inSeconds],
              paper: tone.ghost,
              ink: tone.ink,
              font: letters ? MtDesign.bodyFont : null,
            ),
            child: Center(
              child: ClipOval(
                child: SizedBox.square(
                  dimension: size * .4,
                  child: TrackCover(
                    track: face,
                    rounded: false,
                    indicators: false,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class YearRingPainter extends CustomPainter {
  const YearRingPainter({
    required this.months,
    required this.paper,
    required this.ink,
    this.font,
  });
  final List<int> months;
  final Color paper, ink;

  /// Without it the months have no letters.
  final String? font;

  static const letters = 'JFMAMJJASOND';

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.width, center = size.center(Offset.zero);
    final most = months.fold(0, math.max);
    final from = side * .265, reach = side * .175, width = side * .052;
    canvas.drawCircle(center, side * .49, Paint()..color = paper);
    for (var i = 0; i < months.length; i++) {
      final angle = (i * 30 - 90) * math.pi / 180;
      final way = Offset(math.cos(angle), math.sin(angle));
      final share = most == 0 ? 0.0 : months[i] / most;
      final end = from + reach * share;
      canvas.drawLine(
        center + way * from,
        center + way * end,
        Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = width
          ..color = ink.withValues(
            alpha: share == 0
                ? .2
                : share == 1
                ? 1
                : .8,
          ),
      );
      if (font == null) continue;
      final letter = TextPainter(
        textDirection: TextDirection.ltr,
        text: TextSpan(
          text: letters[i],
          style: TextStyle(
            fontFamily: font,
            fontSize: side * .034,
            fontWeight: FontWeight.w700,
            height: 1,
            color: ink,
          ),
        ),
      )..layout();
      letter.paint(
        canvas,
        center + way * (end + width) - Offset(letter.width, letter.height) / 2,
      );
      letter.dispose();
    }
  }

  @override
  bool shouldRepaint(YearRingPainter old) =>
      old.paper != paper ||
      old.ink != ink ||
      old.font != font ||
      !_same(old.months, months);

  static bool _same(List<int> a, List<int> b) {
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

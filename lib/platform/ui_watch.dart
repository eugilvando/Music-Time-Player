import 'dart:ui' show FrameTiming;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'background_mode.dart';

/// Remembers when the screen stopped answering, to help with a report. Only
/// times and names of pages of the app, and only while it is open.
class UiWatch {
  UiWatch({DateTime Function()? now}) : now = now ?? DateTime.now;
  static final instance = UiWatch();
  final DateTime Function() now;

  /// Shorter than this nobody notices as a stop.
  static const long = Duration(milliseconds: 700);
  static const _most = 30;

  /// The page of now and the one before it.
  String page = '', before = '';
  void visit(String name) {
    if (name == page) return;
    before = page;
    page = name;
  }

  final stops = <UiStop>[];
  void note(
    Duration time, {
    bool touch = false,
    Duration built = Duration.zero,
    Duration drawn = Duration.zero,
  }) {
    stops.add((
      at: now(),
      time: time,
      from: before,
      page: page,
      touch: touch,
      built: built,
      drawn: drawn,
    ));
    if (stops.length > _most) stops.removeAt(0);
  }

  bool _watching = false;

  /// Costs nothing while nothing moves: it only reads the times of the frames
  /// that were drawn anyway.
  void start() {
    if (_watching) return;
    _watching = true;
    WidgetsBinding.instance.addTimingsCallback(_frames);
  }

  void _frames(List<FrameTiming> frames) {
    if (BackgroundMode.instance.active) return;
    for (final frame in frames) {
      // A computer that slept is not a screen that stopped.
      if (frame.totalSpan >= long &&
          frame.totalSpan < const Duration(minutes: 1)) {
        note(
          frame.totalSpan,
          built: frame.buildDuration,
          drawn: frame.rasterDuration,
        );
      }
    }
  }

  /// One line for the report; empty when nothing stopped.
  String summary({required bool english}) {
    if (stops.isEmpty) return '';
    String time(Duration d) {
      final text = (d.inMilliseconds / 1000).toStringAsFixed(1);
      return '${english ? text : text.replaceAll('.', ',')} s';
    }

    String two(int n) => '$n'.padLeft(2, '0');
    return [
      for (final stop in stops.reversed.take(6))
        '${two(stop.at.hour)}:${two(stop.at.minute)} '
            '${stop.from.isEmpty ? '' : '${stop.from} > '}${stop.page} '
            '${stop.touch ? (english ? 'clicks lost' : 'cliques perdidos') : time(stop.time)}'
            '${stop.built + stop.drawn == Duration.zero ? '' : english ? ' (${time(stop.built)} building, ${time(stop.drawn)} drawing)' : ' (${time(stop.built)} montando, ${time(stop.drawn)} desenhando)'}',
    ].join('; ');
  }
}

typedef UiStop = ({
  DateTime at,
  Duration time,
  String from,
  String page,
  bool touch,

  /// How much of it was putting the page together, and drawing it.
  Duration built,
  Duration drawn,
});

/// Keeps the mouse working when something over the page was never measured,
/// such as a tip whose button is not on the screen any more. Asking where the
/// pointer is then fails for the whole window: no click and no scroll until
/// it goes away. Here it is measured, and the next movement finds its way.
class TouchGuard extends SingleChildRenderObjectWidget {
  const TouchGuard({super.key, super.child});
  @override
  RenderObject createRenderObject(BuildContext context) => RenderTouchGuard();
}

class RenderTouchGuard extends RenderProxyBox {
  DateTime? _told;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    try {
      return super.hitTest(result, position: position);
    } catch (_) {
      _measure();
      final at = DateTime.now();
      if (_told == null || at.difference(_told!) > const Duration(seconds: 5)) {
        _told = at;
        UiWatch.instance.note(Duration.zero, touch: true);
      }
      return false;
    }
  }

  void _measure() {
    void visit(RenderObject node) {
      if (node is RenderBox && !node.hasSize) {
        // It already waits to be measured: who has to be told is its parent.
        node.parent?.markNeedsLayout();
        return;
      }
      node.visitChildren(visit);
    }

    visitChildren(visit);
  }
}

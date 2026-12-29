import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/platform/ui_watch.dart';

/// Forgets to measure its second child until it is reminded.
class _Forgetful extends MultiChildRenderObjectWidget {
  const _Forgetful({required super.children});
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderForgetful();
}

class _Data extends ContainerBoxParentData<RenderBox> {}

class _RenderForgetful extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _Data>,
        RenderBoxContainerDefaultsMixin<RenderBox, _Data> {
  static bool reminded = false;
  @override
  void setupParentData(RenderBox child) => child.parentData = _Data();
  @override
  void performLayout() {
    size = constraints.biggest;
    firstChild!.layout(constraints);
    if (reminded) lastChild!.layout(constraints);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    if (lastChild!.hitTest(result, position: position)) return true;
    return firstChild!.hitTest(result, position: position);
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      context.paintChild(firstChild!, offset);
}

void main() {
  testWidgets('something never measured does not take the clicks', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => TouchGuard(child: child),
        home: _Forgetful(
          children: [
            Material(child: InkWell(onTap: () => taps++, child: const SizedBox.expand())),
            const SizedBox.expand(),
          ],
        ),
      ),
    );
    final stops = UiWatch.instance.stops.length;
    await tester.tapAt(const Offset(200, 200), kind: PointerDeviceKind.mouse);
    expect(taps, 0);
    expect(UiWatch.instance.stops, hasLength(stops + 1));
    _RenderForgetful.reminded = true;
    await tester.pump();
    await tester.tapAt(const Offset(200, 200), kind: PointerDeviceKind.mouse);
    expect(taps, 1);
    expect(tester.takeException(), isNull);
  }, semanticsEnabled: false);

  test('says when, where and for how long', () {
    final watch = UiWatch(now: () => DateTime(2026, 12, 26, 15, 7));
    expect(watch.summary(english: false), '');
    watch
      ..visit('artists')
      ..visit('albums')
      ..visit('albums')
      ..note(const Duration(milliseconds: 2140))
      ..visit('home')
      ..note(Duration.zero, touch: true);
    expect(
      watch.summary(english: false),
      '15:07 albums > home cliques perdidos; 15:07 artists > albums 2,1 s',
    );
    for (var i = 0; i < 50; i++) {
      watch.note(UiWatch.long);
    }
    expect(watch.stops, hasLength(30));
  });

  test('says what held it and what the app was doing', () async {
    var at = DateTime(2026, 12, 29, 9, 30);
    final watch = UiWatch(now: () => at)..visit('home');
    await watch.during('sync', () async {});
    await watch.during('backup', () async {
      at = at.add(const Duration(seconds: 3));
      watch.note(
        const Duration(milliseconds: 2700),
        held: const Duration(milliseconds: 2100),
        built: const Duration(milliseconds: 300),
        queued: const Duration(milliseconds: 100),
        drawn: const Duration(milliseconds: 200),
      );
    });
    expect(
      watch.summary(english: false),
      '09:30 home 2,7 s (2,1 s ocupado, 0,3 s montando, 0,1 s na fila, 0,2 s desenhando) [backup]',
    );
    at = at.add(const Duration(minutes: 1));
    watch.note(UiWatch.long);
    expect(watch.stops.last.jobs, isEmpty);
    for (var i = 0; i < 40; i++) {
      watch.note(UiWatch.long);
    }
    expect(watch.summary(english: true), endsWith('42 in all'));
  });
}

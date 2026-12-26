import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Temporary: what leaves a tip without a size.
void main() {
  for (final wait in [Duration.zero, const Duration(milliseconds: 400)]) {
    for (final then in ['scroll', 'offstage', 'replace', 'scroll before']) {
      testWidgets('tip, $then, $wait', (tester) async {
        final list = ScrollController(), hidden = ValueNotifier(false), page = ValueNotifier(0);
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: ValueListenableBuilder(valueListenable: page, builder: (_, p, _) => ValueListenableBuilder(
              valueListenable: hidden,
              builder: (_, off, _) => Offstage(
                offstage: off,
                child: TickerMode(enabled: !off, child: ListView.builder(
                  key: ValueKey(p),
                  controller: p == 0 ? list : null,
                  itemExtent: 100,
                  itemCount: 200,
                  itemBuilder: (_, i) => InkWell(
                    onTap: () {},
                    child: Tooltip(message: 'tip $i', waitDuration: wait, child: Text('item $i')),
                  ),
                )),
              ),
            )),
          ),
        ));
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: Offset.zero);
        await mouse.moveTo(tester.getCenter(find.text('item 2')));
        if (then != 'scroll before') await tester.pump(const Duration(milliseconds: 500));
        await tester.pump();
        switch (then) {
          case 'offstage': hidden.value = true;
          case 'replace': page.value = 1;
          default: list.jumpTo(5000);
        }
        for (var i = 0; i < 12; i++) {
          await tester.pump(const Duration(milliseconds: 60));
          Object? wrong;
          try { tester.hitTestOnBinding(const Offset(300, 300)); } catch (e) { wrong = e; }
          // ignore: avoid_print
          print('PROBE $then $wait step $i tip=${find.textContaining('tip ').evaluate().length} ${wrong == null ? 'ok' : 'DEAD ${'$wrong'.split('\n').first}'} ${tester.takeException() ?? ''}');
        }
        await mouse.removePointer();
      });
    }
  }
}

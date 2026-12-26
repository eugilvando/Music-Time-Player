import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/presentation/design_tokens.dart';
import 'package:music_time/presentation/home_page.dart';
import 'package:music_time/presentation/vivid.dart';

void main() {
  testWidgets('rows of cards begin at their start and the page keeps its place', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(900, 600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final shown = ValueNotifier(true);
    List<Widget> cards(String name) => [
      for (var i = 0; i < 30; i++)
        SizedBox(width: 200, height: 100, child: Text('$name $i')),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ValueListenableBuilder(
            valueListenable: shown,
            builder: (context, here, _) => !here
                ? const SizedBox()
                : ListView(
                    key: const PageStorageKey('page'),
                    children: [
                      const SizedBox(height: 900),
                      HomeCarousel(children: cards('home')),
                      const SizedBox(height: 900),
                      CardCarousel(
                        width: 900,
                        least: 200,
                        most: 300,
                        height: 120,
                        heading: (arrows) => arrows ?? const SizedBox(),
                        cards: cards('card'),
                      ),
                      const SizedBox(height: 900),
                      MtSegments<int>(
                        value: 0,
                        items: {for (var i = 0; i < 30; i++) i: 'Choice $i'},
                        onChanged: (_) {},
                      ),
                      const SizedBox(height: 900),
                    ],
                  ),
          ),
        ),
      ),
    );
    ScrollPosition page() =>
        tester.state<ScrollableState>(find.byType(Scrollable).first).position;
    Iterable<ScrollPosition> rows() => tester
        .stateList<ScrollableState>(find.byType(Scrollable))
        .map((s) => s.position)
        .where((p) => p.axis == Axis.horizontal);
    var seen = 0;
    for (var y = 0; y < 3600; y += 150) {
      page().jumpTo(y.toDouble());
      await tester.pumpAndSettle();
      for (final row in rows()) {
        seen++;
        expect(row.pixels, 0, reason: 'at $y');
      }
    }
    expect(seen, greaterThan(5));
    // A row that moves does not take the page with it.
    page().jumpTo(700);
    await tester.pumpAndSettle();
    rows().first.jumpTo(300);
    await tester.pumpAndSettle();
    shown.value = false;
    await tester.pump();
    shown.value = true;
    await tester.pumpAndSettle();
    expect(page().pixels, 700);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/presentation/design_tokens.dart';
import 'package:music_time/presentation/item_action_region.dart';
import 'package:music_time/presentation/keyboard_navigation.dart';
import 'package:music_time/presentation/navigation.dart';

void main() {
  final went = <AppSection>[], opened = <String>[];
  setUp(() {
    went.clear();
    opened.clear();
  });

  Widget card(String name) => ItemActionRegion(
    child: SizedBox(
      width: 180,
      height: 120,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Material(
            borderRadius: BorderRadius.circular(20),
            child: InkWell(
              key: ValueKey(name),
              onTap: () => opened.add(name),
              child: Text(name),
            ),
          ),
          Align(
            alignment: Alignment.bottomRight,
            child: PopupMenuButton<int>(
              itemBuilder: (_) => [
                PopupMenuItem(value: 1, child: Text('Menu $name')),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Future<void> show(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(800, 600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => KeyboardRing(child: child!),
        home: NavigationKeys(
          onNavigate: went.add,
          child: Scaffold(
            body: TopInset(
              value: 60,
              child: DockInset(
                value: 80,
                child: Stack(
                  children: [
                    KeyRegion(
                      area: KeyArea.page,
                      child: ListView(
                        padding: const EdgeInsets.only(top: 60, bottom: 80),
                        children: [
                          const TextField(key: ValueKey('field')),
                          for (var row = 0; row < 12; row++)
                            Row(
                              children: [
                                for (var i = 0; i < 3; i++) card('$row.$i'),
                              ],
                            ),
                        ],
                      ),
                    ),
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      height: 60,
                      child: KeyRegion(
                        area: KeyArea.menu,
                        child: TextButton(
                          onPressed: () => opened.add('menu'),
                          child: const Text('Top'),
                        ),
                      ),
                    ),
                    Positioned(
                      bottom: 0,
                      left: 0,
                      right: 0,
                      height: 80,
                      child: KeyRegion(
                        area: KeyArea.player,
                        child: TextButton(
                          onPressed: () => opened.add('player'),
                          child: const Text('Player'),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  final ring = find.byKey(const ValueKey('keyboard.ring'));
  Future<void> press(
    WidgetTester tester,
    LogicalKeyboardKey key, {
    LogicalKeyboardKey? holding,
  }) async {
    if (holding != null) await tester.sendKeyDownEvent(holding);
    await tester.sendKeyEvent(key);
    if (holding != null) await tester.sendKeyUpEvent(holding);
    await tester.pumpAndSettle();
  }

  void focus(WidgetTester tester, String name) =>
      Focus.of(tester.element(find.text(name))).requestFocus();

  testWidgets('arrows go around the cards, Enter opens and F10 has the menu', (
    tester,
  ) async {
    await show(tester);
    expect(ring, findsNothing);
    focus(tester, '0.0');
    await tester.pumpAndSettle();
    // With the mouse alone there is no ring.
    expect(ring, findsNothing);
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(ring, findsOneWidget);
    await press(tester, LogicalKeyboardKey.enter);
    expect(opened, ['1.0']);
    await press(
      tester,
      LogicalKeyboardKey.f10,
      holding: LogicalKeyboardKey.shiftLeft,
    );
    expect(find.text('Menu 1.0'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.escape);
    await tester.tapAt(const Offset(700, 300));
    await tester.pumpAndSettle();
    expect(ring, findsNothing);
  });

  testWidgets('what is chosen never stays under the player', (tester) async {
    await show(tester);
    focus(tester, '0.0');
    await tester.pumpAndSettle();
    for (var i = 0; i < 6; i++) {
      await press(tester, LogicalKeyboardKey.arrowDown);
      final rect = FocusManager.instance.primaryFocus!.rect;
      expect(rect.bottom, lessThanOrEqualTo(520), reason: 'down $i');
    }
    for (var i = 0; i < 5; i++) {
      await press(tester, LogicalKeyboardKey.arrowUp);
      final rect = FocusManager.instance.primaryFocus!.rect;
      expect(rect.top, greaterThanOrEqualTo(60), reason: 'up $i');
    }
  });

  testWidgets('pages scroll, except while writing', (tester) async {
    await show(tester);
    final list = tester
        .state<ScrollableState>(
          find.descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          ).first,
        )
        .position;
    await press(tester, LogicalKeyboardKey.pageDown);
    expect(list.pixels, greaterThan(300));
    await press(tester, LogicalKeyboardKey.end);
    expect(list.pixels, list.maxScrollExtent);
    await press(tester, LogicalKeyboardKey.home);
    expect(list.pixels, 0);
    await tester.tap(find.byKey(const ValueKey('field')));
    await tester.pumpAndSettle();
    await press(tester, LogicalKeyboardKey.end);
    expect(list.pixels, 0);
  });

  testWidgets('F6 goes around the window and Alt opens the pages', (
    tester,
  ) async {
    await show(tester);
    await press(tester, LogicalKeyboardKey.f6);
    await press(tester, LogicalKeyboardKey.f6);
    await press(tester, LogicalKeyboardKey.enter);
    expect(opened, ['player']);
    await press(tester, LogicalKeyboardKey.f6);
    await press(tester, LogicalKeyboardKey.enter);
    expect(opened, ['player', 'menu']);
    await press(
      tester,
      LogicalKeyboardKey.digit3,
      holding: LogicalKeyboardKey.altLeft,
    );
    expect(went, [AppSection.discover]);
    // Ctrl with a number is the volume.
    await press(
      tester,
      LogicalKeyboardKey.digit3,
      holding: LogicalKeyboardKey.controlLeft,
    );
    expect(went, hasLength(1));
  });
}

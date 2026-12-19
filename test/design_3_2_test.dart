import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/persistence/app_data.dart';
import 'package:music_time/presentation/alphabet_scrollbar.dart';
import 'package:music_time/presentation/home_page.dart';
import 'package:music_time/presentation/cover_stack.dart';
import 'package:music_time/settings/app_settings.dart';
import 'package:music_time/settings/player_bar_layout.dart';
import 'package:music_time/sources/sync_estimate.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('synchronization estimates wait for enough files', () {
    expect(
      syncEstimate(
        processed: 5,
        processedAtStart: 0,
        elapsed: const Duration(minutes: 1),
      ),
      isNull,
    );
    final estimate = syncEstimate(
      processed: 400,
      processedAtStart: 100,
      elapsed: const Duration(minutes: 2),
      expected: 700,
    )!;
    expect(estimate.perMinute, 150);
    expect(estimate.remaining, const Duration(minutes: 2));
  });

  test('player bar presets keep the personal set available', () async {
    SharedPreferences.setMockInitialValues({
      'visual.bar_items': <String>['play', 'queue'],
      'visual.bar_items_40': true,
    });
    final settings = AppSettings(await SharedPreferences.getInstance());
    expect(matchingPlayerBarPreset(playerBarVisible(settings)), isNull);
    await applyPlayerBarPreset(settings, 'Essencial');
    expect(
      matchingPlayerBarPreset(playerBarVisible(settings)),
      'Essencial',
    );
    expect(playerBarVisible(settings), containsAll(['lyrics', 'queue']));
    await applyPlayerBarPreset(settings, 'Completa');
    expect(matchingPlayerBarPreset(playerBarVisible(settings)), 'Completa');
    await applyPlayerBarPreset(settings, 'Minha');
    expect(playerBarVisible(settings), {'play', 'queue'});
    settings.dispose();
  });

  test('the saved player bar can be restored by earlier versions', () {
    expect(AppData.preferenceAllowed('visual.bar_saved'), isTrue);
    expect(
      AppData.validPreferenceType('visual.bar_saved', 'play,queue'),
      isTrue,
    );
  });

  testWidgets('short lists have no letter index', (tester) async {
    for (final count in [alphabetMinimumItems - 1, alphabetMinimumItems]) {
      final scroll = ScrollController();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AlphabetScrollbar(
              controller: scroll,
              positions: const {'A': 0},
              itemCount: count,
              child: ListView(controller: scroll),
            ),
          ),
        ),
      );
      expect(
        find.byKey(const ValueKey('alphabet.rail')),
        count < alphabetMinimumItems ? findsNothing : findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
      scroll.dispose();
    }
  });

  testWidgets('mixes show one row until all are requested', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final settings = AppSettings(await SharedPreferences.getInstance());
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: MixCards(
              settings: settings,
              mode: 'grid',
              collapsible: true,
              children: [for (var i = 0; i < 9; i++) Text('mix $i')],
            ),
          ),
        ),
      ),
    );
    expect(find.text('mix 0'), findsOneWidget);
    expect(find.text('mix 8'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('home.mixes.toggle')));
    await tester.pumpAndSettle();
    expect(find.text('mix 8'), findsOneWidget);
    expect(
      AppData.validPreferenceType('visual.home_mixes_view', 'all'),
      isTrue,
    );
    await tester.pumpWidget(const SizedBox());
    settings.dispose();
  });

  testWidgets('cover actions appear under the mouse', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox.square(
              dimension: 200,
              child: CoverStack(
                cover: const ColoredBox(color: Colors.black),
                actions: [
                  (
                    Alignment.topLeft,
                    IconButton(
                      onPressed: () {},
                      icon: const Icon(Icons.play_arrow),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    double opacity() => tester
        .widget<AnimatedOpacity>(find.byType(AnimatedOpacity))
        .opacity;
    expect(opacity(), 1);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(500, 500));
    addTearDown(mouse.removePointer);
    await tester.pumpAndSettle();
    expect(opacity(), 0);
    await mouse.moveTo(const Offset(100, 100));
    await tester.pumpAndSettle();
    expect(opacity(), 1);
  });
}

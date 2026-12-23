import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:music_time/persistence/app_data.dart';
import 'package:music_time/presentation/player_bar_organizer.dart';
import 'package:music_time/settings/app_settings.dart';
import 'package:music_time/settings/player_bar_layout.dart';

void main() {
  Future<AppSettings> open(Map<String, Object> saved) async {
    SharedPreferences.setMockInitialValues(saved);
    final settings = AppSettings(await SharedPreferences.getInstance());
    addTearDown(settings.dispose);
    return settings;
  }

  test('the blocks start in order, with the essential', () async {
    final settings = await open({});
    expect(barBlocks(settings), BarBlock.values);
    expect(barShown(settings), defaultBarItems);
    expect(barShown(settings), isNot(contains('mini')));
    // Everything belongs to a block, and nothing is there twice.
    expect(
      [for (final block in BarBlock.values) ...block.items],
      barItems.keys,
    );
  });

  test('a bar organized button by button becomes blocks', () async {
    final settings = await open({
      'visual.bar_item_order': [
        'queue',
        'previous',
        'play',
        'next',
        'cover',
        'info',
        'volume',
        'progress',
      ],
      'visual.bar_items': ['play', 'next', 'info', 'progress', 'queue', 'mini'],
      'visual.bar_items_40': true,
    });
    expect(barBlocks(settings), [
      BarBlock.panels,
      BarBlock.controls,
      BarBlock.music,
      BarBlock.sound,
      BarBlock.progress,
    ]);
    final shown = barShown(settings);
    // What was hidden stays out; one of the two arrows keeps the pair.
    expect(shown, {'title', 'artist', 'play', 'skip', 'line', 'queue'});
    // The earlier choices are still there for the earlier version.
    expect(settings.preferences.getStringList('visual.bar_items'), isNotNull);
    await showBarItem(settings, 'mini', true);
    expect(barShown(settings), {...shown, 'mini'});
  });

  test('older switches still count', () async {
    final settings = await open({
      'visual.secondary_controls': false,
      'visual.show_volume': false,
      'visual.show_times': false,
      'visual.bar_fields': ['year'],
    });
    expect(
      defaultBarItems.difference(barShown(settings)),
      {'shuffle', 'repeat', 'volume', 'times', 'artist'},
    );
  });

  test('blocks move and things leave, but not the play button', () async {
    final settings = await open({});
    await moveBarBlock(settings, BarBlock.sound, 0);
    expect(barBlocks(settings).first, BarBlock.sound);
    await showBarItem(settings, 'play', false);
    await showBarItem(settings, 'cover', false);
    final again = AppSettings(settings.preferences);
    expect(barBlocks(again).first, BarBlock.sound);
    expect(barShown(again), contains('play'));
    expect(barShown(again), isNot(contains('cover')));
    for (final key in ['visual.bar_blocks', 'visual.bar_shown']) {
      expect(AppData.preferenceAllowed(key), isTrue);
      expect(
        AppData.validPreferenceType(key, settings.preferences.get(key)),
        isTrue,
      );
    }
    await settings.updateVisual('bar_shown', '');
    expect(barShown(settings), {'play'});
    await restoreBar(settings);
    expect(barBlocks(settings), BarBlock.values);
    expect(barShown(settings), defaultBarItems);
    again.dispose();
  });

  test('lists of earlier versions are still checked in a backup', () {
    bool valid(Object? value) =>
        AppData.validPreferenceType('visual.bar_items', value);
    expect(valid(['play', 'lyrics', 'separator1']), isTrue);
    expect(valid(['play', 'play']), isFalse);
    expect(valid(['unknown']), isFalse);
  });

  testWidgets('the organizer moves blocks, takes things out and restores', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final settings = await open({'visual.language': 'pt'});
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showBarOrganizer(context, settings),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    // The song goes after the controls.
    final handle = find.descendant(
      of: find.byKey(const ValueKey('bar.block.music')),
      matching: find.text('Música'),
    );
    final gesture = await tester.startGesture(tester.getCenter(handle));
    await tester.pump(const Duration(milliseconds: 100));
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(50, 0));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await gesture.up();
    await tester.pumpAndSettle();
    expect(barBlocks(settings).first, BarBlock.controls);
    expect(barItemsOf(BarBlock.sound, barShown(settings)), ['volume']);
    await tester.tap(find.byKey(const ValueKey('bar.item.shuffle')));
    await tester.pumpAndSettle();
    expect(barShown(settings), isNot(contains('shuffle')));
    // It is under the blocks now, and one click brings it back.
    await tester.tap(find.byKey(const ValueKey('bar.chip.shuffle')));
    await tester.pumpAndSettle();
    expect(barShown(settings), contains('shuffle'));
    expect(find.byKey(const ValueKey('bar.item.play')), findsNothing);
    await tester.ensureVisible(find.byKey(const ValueKey('bar.item.volume')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('bar.item.volume')));
    await tester.pumpAndSettle();
    // An empty block is not there.
    expect(find.byKey(const ValueKey('bar.block.sound')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('bar.restore')));
    await tester.pumpAndSettle();
    expect(barBlocks(settings), BarBlock.values);
    expect(find.byKey(const ValueKey('bar.block.sound')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('bar.done')));
    await tester.pumpAndSettle();
    expect(find.byType(BarOrganizer), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('settings have the same choices in a list', (tester) async {
    final settings = await open({'visual.language': 'pt'});
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: PlayerBarOrganizer(settings: settings),
          ),
        ),
      ),
    );
    tester
        .widget<ReorderableListView>(
          find.byKey(const ValueKey('player.organizer')),
        )
        .onReorderItem!(2, 0);
    await tester.pumpAndSettle();
    expect(barBlocks(settings).first, BarBlock.progress);
    await tester.tap(find.byKey(const ValueKey('bar.chip.cover')));
    await tester.pumpAndSettle();
    expect(barShown(settings), isNot(contains('cover')));
    await tester.tap(find.byKey(const ValueKey('bar.chip.play')));
    expect(barShown(settings), contains('play'));
    await tester.ensureVisible(
      find.byKey(const ValueKey('player.barSize.large')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('player.barSize.large')));
    await tester.pumpAndSettle();
    expect(settings.visualChoice('bar_size', ''), 'large');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}

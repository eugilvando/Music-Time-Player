import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/presentation/design_tokens.dart';
import 'package:music_time/presentation/playlist_pending_items.dart';

void main() {
  testWidgets('the last song of a playlist stays above the player', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1200, 700);
    addTearDown(tester.view.reset);
    final store = (await tester.runAsync(() => LibraryStore.open(':memory:')))!;
    final queue = [
      for (var i = 0; i < 40; i++)
        Track(id: '$i', title: 'Song $i', artist: 'Artist'),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DockInset(
            value: dockClearance,
            child: PlaylistPendingItems(
              store: store,
              id: 1,
              rows: [
                for (final (i, track) in queue.indexed)
                  {'id': i + 1, 'track_id': track.id},
              ],
              queue: queue,
              busy: false,
              onChanged: (action) => action(),
              onPlay: (_, _) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable).first);
    scroll.position.jumpTo(scroll.position.maxScrollExtent);
    await tester.pumpAndSettle();
    scroll.position.jumpTo(scroll.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(
      tester.getBottomLeft(find.text('Song 39')).dy,
      lessThan(700 - dockClearance),
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(store.close);
  });
}

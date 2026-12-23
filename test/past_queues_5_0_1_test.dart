import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart' hide Track;
import 'package:music_time/application/past_queues.dart';
import 'package:music_time/application/player_controller.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/presentation/queue_panel.dart';
import 'package:music_time/presentation/undo.dart';

List<Track> songs(String list, int count) => [
  for (var i = 0; i < count; i++)
    Track(
      id: '$list$i',
      title: '$list $i',
      artist: 'Artist $list',
      album: 'Album $list${i ~/ 3}',
      localPath: '/nowhere/$list$i.mp3',
      duration: const Duration(minutes: 3),
      coverAvailable: true,
    ),
];

void main() {
  setUpAll(
    () => MediaKit.ensureInitialized(
      libmpv: Platform.environment['MUSIC_TIME_LIBMPV'],
    ),
  );

  LeftQueue left(
    List<Track> tracks,
    int index,
    String? title, {
    bool finished = false,
  }) => LeftQueue(
    tracks: tracks,
    index: index,
    position: const Duration(seconds: 40),
    finished: finished,
    title: title,
  );

  test('a queue left halfway comes back where it stopped', () async {
    final store = await LibraryStore.open(':memory:');
    final player = PlayerController();
    final a = songs('a', 6), b = songs('b', 4), c = songs('c', 3);
    final library = [...a, ...b, ...c];
    final past = PastQueues(store.database, player, () => library);
    final kept = <String>[];
    past.onKept = (queue) => kept.add('${queue.name} ${queue.index}');
    Future<void> settled() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await past.load();
    }

    await player.playQueue(a, 2, title: 'List A');
    // Another song of the same list, even in another order.
    await player.playQueue(a.reversed.toList(), 3, title: 'List A');
    await player.playQueue(a, 3, title: 'List A');
    await settled();
    expect(past.items, isEmpty);

    player.position = const Duration(seconds: 40);
    await player.playQueue(b, 0, title: 'List B');
    await settled();
    expect(kept, ['List A 3']);
    final item = past.items.single;
    expect(
      (item.name, item.song, item.index, item.length, item.position),
      ('List A', 'a 3', 3, 6, const Duration(seconds: 40)),
    );
    expect(item.covers, ['a3', 'a0']);

    // Going back leaves the other one in its place, without a notice.
    player.position = const Duration(seconds: 5);
    expect(await past.resume(item), isTrue);
    await settled();
    expect(player.queue, a);
    expect(player.queueIndex, 3);
    expect(player.queueTitle, 'List A');
    expect(past.items.map((q) => q.name), ['List B']);
    expect(kept, ['List A 3']);

    // The same list is there once, with the last point.
    player.position = const Duration(seconds: 5);
    await player.playQueue(b, 2, title: 'List B');
    await settled();
    player.position = const Duration(seconds: 5);
    await player.playQueue(c, 0);
    await settled();
    expect(past.items.map((q) => '${q.name} ${q.index}'), [
      'List B 2',
      'List A 3',
    ]);

    // The rest of a queue after the current one, without what is there.
    expect(await past.merge(past.items.last), 3);
    expect(player.queue, [...c, ...a.skip(3)]);
    expect(player.queueIndex, 0);
    expect(past.items.map((q) => q.name), ['List B']);
    past.dispose();
    player.dispose();
    await store.close();
  });

  test('they stay after closing, up to twenty, without the ended ones',
      () async {
    final store = await LibraryStore.open(':memory:');
    final player = PlayerController();
    final library = [for (var i = 0; i < 23; i++) ...songs('l$i-', 4)];
    List<Track> list(int i) => library.sublist(i * 4, i * 4 + 4);
    var past = PastQueues(store.database, player, () => library);
    for (var i = 0; i < 23; i++) {
      player.onLeft!(left(list(i), 1, 'List $i'));
    }
    // One song of it is new since: it is still the same list.
    player.onLeft!(left([...list(20).skip(1), list(0).first], 2, 'List 20'));
    player.onLeft!(left(list(21), 3, 'List 21', finished: true));
    await past.load();
    expect(past.items, hasLength(19));
    expect((past.items.first.name, past.items.first.index), ('List 20', 2));
    expect(past.items.any((q) => q.name == 'List 21'), isFalse);
    past.dispose();

    // Another start of the app, with a song gone from the library.
    library.removeWhere((t) => t.id == 'l22-0');
    past = PastQueues(store.database, player, () => library);
    await past.load();
    final item = past.items.firstWhere((q) => q.name == 'List 22');
    expect(await past.resume(item), isTrue);
    expect(player.queue.map((t) => t.id), ['l22-1', 'l22-2', 'l22-3']);
    expect(player.queueIndex, 0);

    library.removeWhere((t) => t.id.startsWith('l19-'));
    final gone = past.items.firstWhere((q) => q.name == 'List 19');
    expect(await past.resume(gone), isFalse);
    expect(past.items.any((q) => q.name == 'List 19'), isFalse);
    past.dispose();
    player.dispose();
    await store.close();
  });

  testWidgets('the options of the queue open them, to resume or remove', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(340, 760));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    late LibraryStore store;
    late PlayerController player;
    late PastQueues past;
    final library = [...songs('a', 6), ...songs('b', 4), ...songs('c', 5)];
    await tester.runAsync(() async {
      store = await LibraryStore.open(':memory:');
      player = PlayerController();
      past = PastQueues(store.database, player, () => library);
      player.onLeft!(left(library.sublist(0, 6), 2, 'List A'));
      player.onLeft!(left(library.sublist(6, 10), 1, 'List B'));
      await past.load();
      await player.restore(
        library.sublist(10),
        0,
        Duration.zero,
        title: 'List C',
      );
    });
    Future<void> tap(Finder finder) async {
      await tester.runAsync(() async {
        await tester.tap(finder);
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('pt'),
        home: Scaffold(
          body: PastQueuesScope(
            queues: past,
            child: QueuePanel(
              controller: player,
              onClose: () {},
              onSave: () async {},
              onSavePlaylist: () async {},
              onPlay: (_) async {},
              trackActions: (_, _) => const SizedBox(width: 24),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tap(find.byKey(const ValueKey('queue.actions')));
    expect(find.text('2'), findsOneWidget);
    await tap(find.byKey(const ValueKey('queue.past')));
    expect(find.byKey(const ValueKey('queue.past.list')), findsOneWidget);
    expect(find.text('List B'), findsOneWidget);
    expect(find.text('List A'), findsOneWidget);

    final b = past.items.first;
    await tap(find.byKey(ValueKey('queue.past.remove.${b.id}')));
    expect(past.items.map((q) => q.name), ['List A']);
    await tester.runAsync(() async {
      expect(await Undo.run(), isTrue);
    });
    await tester.pumpAndSettle();
    expect(past.items.map((q) => q.name), ['List B', 'List A']);

    await tap(find.byKey(const ValueKey('queue.past.clear')));
    expect(find.byKey(const ValueKey('queue.past.empty')), findsOneWidget);
    await tap(find.byKey(const ValueKey('queue.past.back')));
    expect(find.byKey(const ValueKey('queue.list')), findsOneWidget);
    expect(tester.takeException(), isNull);
    Undo.forget();
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() async {
      past.dispose();
      player.dispose();
      await store.close();
    });
  });
}

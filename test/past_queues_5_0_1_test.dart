import 'dart:io';
import 'dart:math';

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

  test('a shuffled queue comes back in the same order and can go back', () async {
    final store = await LibraryStore.open(':memory:');
    final player = PlayerController();
    final a = songs('a', 30), b = songs('b', 5);
    final past = PastQueues(store.database, player, () => [...a, ...b]);
    final kept = <PastQueue>[];
    past.onKept = kept.add;
    await player.playQueue(a, 4, title: 'List A');
    player.toggleShuffle();
    final order = List.of(player.queue);
    expect(order, isNot(a));
    player
      ..queueIndex = 7
      ..position = const Duration(seconds: 9);
    await player.playQueue(b, 1, title: 'List B');
    await past.load();
    expect(kept.single.song, order[7].title);
    // Asked while the other one still opens, as after a wrong click.
    final opening = player.playQueue(songs('c', 2), 1, title: 'List C');
    expect(player.opening, isTrue);
    expect(await past.resume(kept.single), isTrue);
    await opening;
    expect(player.queue, order);
    expect(player.queueIndex, 7);
    player.toggleShuffle();
    expect(player.queue, a);
    expect(player.current?.id, order[7].id);

    // Without a notice of its own, but in the list.
    kept.clear();
    // While a song opens, another queue is not taken.
    await player.opened();
    await past.quietly(() => player.playQueue(b, 1, title: 'List B'));
    await past.load();
    expect(kept, isEmpty);
    expect(past.items.first.name, 'List A');
    past.dispose();
    player.dispose();
    await store.close();
  });

  test('six hundred random changes keep the queues whole', () async {
    final store = await LibraryStore.open(':memory:');
    final player = PlayerController();
    final random = Random(501);
    final lists = {
      for (var i = 0; i < 28; i++) 'List $i': songs('q$i-', 2 + i % 9),
    };
    final library = [for (final list in lists.values) ...list];
    final past = PastQueues(store.database, player, () => library);
    Future<void> Function()? back;
    final done = <int, int>{};
    for (var step = 0; step < 600; step++) {
      final action = random.nextInt(12);
      final items = past.items;
      final item = items.isEmpty ? null : items[random.nextInt(items.length)];
      done.update(action, (n) => n + 1, ifAbsent: () => 1);
      if (action < 5 || item == null) {
        final name = 'List ${random.nextInt(28)}';
        player.position = Duration(seconds: random.nextInt(100));
        final list = lists[name]!;
        await player.playQueue(list, random.nextInt(list.length), title: name);
      } else if (action < 7) {
        final wanted = lists[item.name];
        expect(await past.resume(item), isTrue);
        expect(player.queueTitle, item.name);
        expect(player.current!.title, item.song);
        if (wanted != null && player.queue.length == wanted.length) {
          expect(player.queue.toSet(), wanted.toSet());
        }
      } else if (action == 7) {
        final before = player.queue.length, current = player.current?.id;
        final added = await past.merge(item);
        expect(player.queue.length, before + added!);
        expect(player.current?.id, current);
      } else if (action == 8) {
        back = await past.remove([item]);
        expect(past.items.any((q) => q.id == item.id), isFalse);
        await back();
        expect(past.items.any((q) => q.id == item.id), isTrue);
      } else if (action == 9) {
        await past.remove([item]);
      } else if (action == 10) {
        player.toggleShuffle();
      } else {
        // Two in a row, without waiting for the first to be kept.
        final one = lists['List ${random.nextInt(28)}']!;
        final two = lists['List ${random.nextInt(28)}']!;
        await player.playQueue(one, one.length - 1, title: 'One');
        player.position = const Duration(seconds: 3);
        await player.playQueue(two, two.length - 1, title: 'Two');
      }
      await past.load();
      expect(player.queue.length, player.queueKeys.length);
      expect(player.queueKeys.toSet().length, player.queueKeys.length);
      expect(player.queueIndex, inInclusiveRange(0, player.queue.length - 1));
      expect(player.current?.id, player.queue[player.queueIndex].id);
      expect(past.items.length, lessThanOrEqualTo(PastQueues.most));
      expect(
        past.items.map((q) => q.mark).toSet().length,
        past.items.length,
        reason: 'step $step',
      );
      for (final q in past.items) {
        expect(q.index, inInclusiveRange(0, q.length - 1));
      }
    }
    expect(done.length, 12);
    past.dispose();
    player.dispose();
    await store.close();
  }, timeout: const Timeout(Duration(minutes: 4)));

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

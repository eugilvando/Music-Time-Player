import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/library/discover.dart';
import 'package:music_time/library/offline_shelf.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/persistence/playlist_songs.dart';
import 'package:music_time/presentation/playlists_dialog.dart';

final library = [
  for (var i = 0; i < 6; i++)
    Track(
      id: 't$i',
      localPath: i < 2 ? '$i.mp3' : null,
      title: 'Song $i',
      artist: 'Artist $i',
      album: 'Album $i',
    ),
];

void main() {
  test('offline, only what plays is left; and it all comes back', () async {
    var files = {'t0', 't3'}, reads = 0, told = 0;
    final shelf = OfflineShelf(() async {
      reads++;
      return files;
    })..addListener(() => told++);
    expect(identical(shelf.over(library), library), isTrue);
    await shelf.refresh();
    expect(reads, 0);

    shelf.turn(true);
    // Until the files are checked, the ones of this computer.
    expect(shelf.over(library).map((t) => t.id), ['t0', 't1']);
    await pumpEventQueue();
    final shown = shelf.over(library);
    expect(shown.map((t) => t.id), ['t0', 't3']);
    expect(identical(shelf.over(library), shown), isTrue);

    // A download that ended.
    files = {'t0', 't3', 't4'};
    await shelf.refresh();
    expect(shelf.over(library), hasLength(3));
    await shelf.refresh();
    expect(told, 2);

    shelf.turn(false);
    await pumpEventQueue();
    expect(shelf.here, isNull);
    expect(identical(shelf.over(library), library), isTrue);
    expect(told, 3);
    shelf.dispose();
  });

  testWidgets('Discover of the offline mode does not replace the day', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final store = await LibraryStore.open(':memory:');
      await store.addTracks(library);
      final day = DateTime(2026, 12, 24);
      final all = await loadDiscover(store, library, seed: 1, now: day);
      await DiscoverMemory(store).save(day, all);
      final offline = DiscoverMemory(store, offline: true);
      expect(await offline.load(day, 2), isNull);
      await offline.save(
        day,
        await loadDiscover(store, library.take(2).toList(), seed: 1, now: day),
      );
      expect((await offline.load(day, 2))!.total, 2);
      expect((await DiscoverMemory(store).load(day, 6))!.total, 6);
      await store.close();
    });
  });

  testWidgets('playlists show what plays offline, and lose nothing', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1400, 1200)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late LibraryStore store;
    late int mixed;
    await tester.runAsync(() async {
      store = await LibraryStore.open(':memory:');
      await store.addTracks(library);
      mixed = await store.makePlaylistOf('Mixed', ['t0', 't2', 't3', 't4']);
      await store.makePlaylistOf('Far', ['t4', 't5']);
    });
    Future<void> show(Set<String>? here, int? open) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PlaylistsPage(
              store: store,
              tracks: library,
              offlineIds: here,
              initialPlaylist: open,
              onPlay: (_, _) async {},
            ),
          ),
        ),
      );
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(tester.takeException(), isNull);
    }

    await show(null, null);
    expect(find.text('Far'), findsWidgets);
    await show({'t0', 't3'}, null);
    expect(find.text('Far'), findsNothing);
    expect(find.text('Mixed'), findsWidgets);
    await show({'t0', 't3'}, mixed);
    expect(find.text('Song 0'), findsWidgets);
    expect(find.text('Song 2'), findsNothing);
    await show(null, mixed);
    expect(find.text('Song 2'), findsWidgets);
    expect(await tester.runAsync(() => store.playlistTrackIds(mixed)), [
      't0', 't2', 't3', 't4', //
    ]);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(store.close);
  });
}

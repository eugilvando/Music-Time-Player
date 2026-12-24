import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/application/playlist_workshop.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/infrastructure/lastfm.dart';
import 'package:music_time/library/artist_similarity.dart';
import 'package:music_time/library/insight_artist_templates.dart';
import 'package:music_time/library/library_desk.dart';
import 'package:music_time/library/playlist_maker.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/presentation/playlist_editor.dart';

Future<LastFmClient> noApi() async => throw StateError('offline');

void main() {
  late LibraryStore store;
  late LibraryDesk desk;
  final library = [
    for (final artist in ['Ana', 'Bia', 'Caio'])
      for (var i = 0; i < 30; i++)
        Track(
          id: '$artist$i',
          localPath: '$artist$i.mp3',
          title: i == 7 ? 'Song 6 (Ao vivo)' : 'Song $i',
          artist: artist,
          album: 'Album $artist',
          genres: const ['Rock'],
          duration: const Duration(minutes: 3),
        ),
  ];

  Future<void> until(WidgetTester tester, bool Function() ready) async {
    for (var i = 0; i < 120 && !ready(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(ready(), isTrue);
  }

  Future<void> open(WidgetTester tester) async {
    await tester.runAsync(() async {
      store = await LibraryStore.open(':memory:');
      await store.addTracks(library);
    });
    desk = LibraryDesk();
    PlaylistEditor.drafts.clear();
    PlaylistWorkshop.shared = PlaylistWorkshop(
      store: store,
      library: () => library,
      favorites: () => const {},
      templates: InsightArtistTemplates(store, noApi),
      similarity: ArtistSimilarity(store, noApi),
      offline: () => true,
      unusable: () async => {},
      desk: desk,
    );
    addTearDown(() async {
      PlaylistWorkshop.shared = null;
      desk.close();
      await store.close();
    });
  }

  Future<PlaylistEditorState> edit(
    WidgetTester tester,
    int id,
    void Function(bool) done, [
    Size size = const Size(1280, 860),
  ]) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final rows = (await tester.runAsync(() => store.playlistOccurrences(id)))!;
    // Another visit, and not the same page.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PlaylistEditor(
            store: store,
            id: id,
            name: 'Fim de noite',
            rows: rows,
            tracks: library,
            stats: const {
              'Ana7': {'play_count': 9},
              'Bia3': {'play_count': 4},
            },
            picture: const SizedBox.expand(),
            onDone: done,
          ),
        ),
      ),
    );
    await tester.pump();
    return tester.state(find.byType(PlaylistEditor));
  }

  Future<List<String>> saved(WidgetTester tester, int id) async =>
      (await tester.runAsync(() => store.playlistTrackIds(id)))!;

  for (final size in const [Size(1280, 860), Size(480, 720)]) {
    testWidgets('nothing changes until it is saved, ${size.width}', (tester) async {
      await open(tester);
      final songs = ['Bia3', 'Ana1', 'Ana6', 'Ana1', 'Ana7', 'Caio2'];
      final id = (await tester.runAsync(
        () => store.importPlaylist('Fim de noite', songs),
      ))!;
      bool? done;
      final editor = await edit(tester, id, (value) => done = value, size);
      expect(tester.takeException(), isNull);
      // The same song and the live one.
      expect(editor.repeated, hasLength(2));
      editor.sort(PlaylistOrder.title);
      await tester.pump();
      expect(await saved(tester, id), songs);
      editor.discard();
      expect(done, isFalse);
      expect(await saved(tester, id), songs);

      final again = await edit(tester, id, (value) => done = value, size);
      again.pick(again.songs[5]);
      await tester.pump();
      expect(find.byKey(const ValueKey('selection.top')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('selection.top')));
      await tester.pump();
      expect(again.songs.first.track!.id, 'Caio2');
      done = null;
      await tester.tap(find.byKey(const ValueKey('playlist.edit.save')));
      await until(tester, () => done != null);
      expect(done, isTrue);
      expect(await saved(tester, id), ['Caio2', ...songs.take(5)]);
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 10));
    });
  }

  testWidgets('repeated ones are cleaned', (tester) async {
    await open(tester);
    final id = (await tester.runAsync(
      () => store.importPlaylist('P', ['Ana1', 'Ana6', 'Ana1', 'Ana7']),
    ))!;
    final editor = await edit(tester, id, (_) {});
    await tester.tap(find.byKey(const ValueKey('playlist.edit.clean')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const ValueKey('playlist.clean.remove')));
    await tester.pumpAndSettle();
    // The live one was heard more: it is the one that stays.
    expect(editor.songs.map((s) => s.track!.id), ['Ana1', 'Ana7']);
    editor.discard();
  });

  testWidgets('a draft goes on after leaving the page', (tester) async {
    await open(tester);
    final id = (await tester.runAsync(
      () => store.importPlaylist('P', ['Ana1', 'Ana2', 'Ana3']),
    ))!;
    final editor = await edit(tester, id, (_) {});
    editor.edit(editor.songs.reversed.toList());
    await tester.pumpWidget(const SizedBox());
    expect(await saved(tester, id), ['Ana1', 'Ana2', 'Ana3']);
    final again = await edit(tester, id, (_) {});
    expect(again.songs.map((s) => s.track!.id), ['Ana3', 'Ana2', 'Ana1']);
    expect(again.changed, isTrue);
    again.discard();
    expect(PlaylistEditor.drafts, isEmpty);
  });

  testWidgets('several songs are added at once', (tester) async {
    await open(tester);
    final id = (await tester.runAsync(() => store.importPlaylist('P', ['Ana1'])))!;
    final editor = await edit(tester, id, (_) {});
    await tester.tap(find.byKey(const ValueKey('playlist.edit.add')));
    await tester.pump();
    await until(
      tester,
      () => find.byKey(const ValueKey('playlist.add.all')).evaluate().isNotEmpty,
    );
    expect(tester.takeException(), isNull);
    // Everything of an album, without what is already there.
    await tester.tap(find.text('Álbuns'));
    await tester.pump();
    await until(tester, () => find.text('Album Ana').evaluate().isNotEmpty);
    await tester.tap(find.text('Album Ana'));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('playlist.add.confirm')));
    await tester.pumpAndSettle();
    expect(editor.songs, hasLength(30));
    expect({for (final s in editor.songs) s.track!.id}, hasLength(30));
    editor.discard();
  });

  testWidgets('playlists are joined in a new one', (tester) async {
    await open(tester);
    tester.view
      ..physicalSize = const Size(1280, 860)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ids = (await tester.runAsync(() async => [
      await store.importPlaylist('A', ['Ana1', 'Ana2', 'Ana3']),
      await store.importPlaylist('B', ['Bia1', 'Ana2']),
    ]))!;
    final lists = (await tester.runAsync(store.playlists))!;
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (c) {
              context = c;
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    int? made;
    showJoinPlaylists(
      context,
      store: store,
      lists: lists,
      first: ids.toSet(),
      picture: (_) => const SizedBox.expand(),
    ).then((value) => made = value);
    await tester.pump();
    await until(tester, () => find.textContaining('4 ').evaluate().isNotEmpty);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Alternadas'));
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('join.name')), 'C');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('join.confirm')));
    await until(tester, () => made != null);
    expect(await saved(tester, made!), ['Ana1', 'Bia1', 'Ana2', 'Ana3']);
    expect(await saved(tester, ids[0]), hasLength(3));
  });
}

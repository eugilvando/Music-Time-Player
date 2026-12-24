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
import 'package:music_time/persistence/playlist_songs.dart';
import 'package:music_time/presentation/playlist_generate.dart';

Future<LastFmClient> noApi() async => throw StateError('offline');

void main() {
  late LibraryStore store;
  late LibraryDesk desk;
  late PlaylistWorkshop workshop;
  final library = [
    for (final artist in ['Ana', 'Bia', 'Caio'])
      for (var i = 0; i < 40; i++)
        Track(
          id: '$artist$i',
          localPath: '$artist$i.mp3',
          title: 'Song $artist $i',
          artist: artist,
          album: '$artist ${i ~/ 10}',
          genres: const ['Rock'],
          year: 1990 + i % 20,
          duration: const Duration(minutes: 3),
        ),
  ];

  Future<void> open(WidgetTester tester) async {
    await tester.runAsync(() async {
      store = await LibraryStore.open(':memory:');
      await store.addTracks(library);
    });
    desk = LibraryDesk();
    workshop = PlaylistWorkshop(
      store: store,
      library: () => library,
      favorites: () => {'Ana1', 'Ana2'},
      templates: InsightArtistTemplates(store, noApi),
      similarity: ArtistSimilarity(store, noApi),
      offline: () => true,
      unusable: () async => {},
      desk: desk,
    );
    addTearDown(() async {
      desk.close();
      await store.close();
    });
  }

  Future<void> until(WidgetTester tester, bool Function() ready) async {
    for (var i = 0; i < 120 && !ready(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(ready(), isTrue);
  }

  Future<BuildContext> page(WidgetTester tester, [Size size = const Size(1440, 900)]) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (c) {
              context = c;
              return const SizedBox.expand();
            },
          ),
        ),
      ),
    );
    return context;
  }

  for (final size in const [Size(1440, 900), Size(900, 640), Size(420, 720)]) {
    testWidgets('the ways to begin fit in ${size.width}', (tester) async {
      final context = await page(tester, size);
      PlaylistStart? chosen;
      askPlaylistStart(context).then((value) => chosen = value);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.byKey(const ValueKey('playlist.start.made')));
      await tester.tap(find.byKey(const ValueKey('playlist.start.made')));
      await tester.pumpAndSettle();
      expect(chosen, PlaylistStart.made);
    });

    testWidgets('a playlist is made and saved in ${size.width}', (tester) async {
      await open(tester);
      final context = await page(tester, size);
      int? saved;
      showGeneratePlaylist(context, workshop: workshop).then((id) => saved = id);
      await tester.pump();
      final state = find.byType(GeneratePlaylistDialog);
      GeneratePlaylistDialogState dialog() =>
          tester.state<GeneratePlaylistDialogState>(state);
      await until(tester, () => !dialog().loading && dialog().tracks.isNotEmpty);
      expect(tester.takeException(), isNull);
      // The one heard and loved the most is offered first.
      expect(dialog().recipe.values, ['Ana']);
      expect(dialog().name.text, 'Mix Ana');
      // The ones that stay are there after making it again.
      final kept = dialog().tracks[5];
      dialog().pins.add(kept.id);
      dialog().generate();
      await tester.pump();
      await until(tester, () => !dialog().loading);
      expect(dialog().tracks[5].id, kept.id);
      // One song for another.
      final out = dialog().tracks[0], length = dialog().tracks.length;
      dialog().swap(out);
      await until(tester, () => !dialog().tracks.contains(out));
      expect(dialog().tracks.length, lessThanOrEqualTo(length));
      dialog().change(
        dialog().recipe.copyWith(from: MadeFrom.genre, values: ['Rock'], count: 12),
      );
      await tester.pump();
      await until(tester, () => !dialog().loading && dialog().tracks.length == 12);
      expect(dialog().name.text, 'Mix Rock');
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const ValueKey('generate.save')));
      await until(tester, () => saved != null);
      final recipes = await tester.runAsync(store.playlistRecipes);
      expect(recipes![saved]!.values, ['Rock']);
      final ids = await tester.runAsync(() => store.playlistTrackIds(saved!));
      expect(ids, hasLength(12));
    });
  }

  testWidgets('a name that exists: replace, join or keep both', (tester) async {
    await open(tester);
    final context = await page(tester);
    final id = (await tester.runAsync(
      () => store.importPlaylist('Rádio de Ana', ['Ana1', 'Ana2', 'Bia1']),
    ))!;
    Future<void> choose(String option) async {
      await until(
        tester,
        () => find.byKey(ValueKey('playlist.same.$option')).evaluate().isNotEmpty,
      );
      expect(find.text('Rádio Ana'), findsNothing);
      await tester.tap(find.byKey(ValueKey('playlist.same.$option')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('playlist.same.save')));
      await tester.pumpAndSettle();
    }

    int? result;
    Future<void> save() async {
      result = null;
      savePlaylist(context, store, 'Rádio Ana', ['Ana2', 'Caio5']).then(
        (value) => result = value,
      );
      await tester.pump();
    }

    await save();
    await choose('join');
    await until(tester, () => result != null);
    expect(result, id);
    expect(
      await tester.runAsync(() => store.playlistTrackIds(id)),
      ['Ana1', 'Ana2', 'Bia1', 'Caio5'],
    );
    await save();
    await choose('replace');
    await until(tester, () => result != null);
    expect(await tester.runAsync(() => store.playlistTrackIds(id)), ['Ana2', 'Caio5']);
    await save();
    await choose('another');
    await until(tester, () => result != null);
    expect(result, isNot(id));
    // Given up: nothing changes.
    await save();
    await until(tester, () => find.text('Você já tem essa playlist').evaluate().isNotEmpty);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect((await tester.runAsync(store.playlists))!, hasLength(2));
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('made again, one and several, only after a yes', (tester) async {
    await open(tester);
    final context = await page(tester);
    final before = [for (var i = 0; i < 20; i++) 'Bia$i'];
    final ids = (await tester.runAsync(() async => [
      await store.importPlaylist('Mix Ana', ['Ana1', ...before]),
      await store.importPlaylist('Mix Caio', before),
    ]))!;
    const recipe = PlaylistRecipe(from: MadeFrom.artist, values: ['Ana'], count: 20);
    bool? changed;
    showRedoPlaylist(
      context,
      workshop: workshop,
      id: ids[0],
      name: 'Mix Ana',
      recipe: recipe,
    ).then((value) => changed = value);
    final replace = find.byKey(const ValueKey('playlist.redo.replace'));
    await until(
      tester,
      () =>
          replace.evaluate().isNotEmpty &&
          tester.widget<FilledButton>(replace).onPressed != null,
    );
    expect(tester.takeException(), isNull);
    await tester.tap(replace);
    await tester.pumpAndSettle();
    expect(await tester.runAsync(() => store.playlistTrackIds(ids[0])), ['Ana1', ...before]);
    await tester.tap(find.byKey(const ValueKey('playlist.replace.confirm')));
    await until(tester, () => changed != null);
    final now = (await tester.runAsync(() => store.playlistTrackIds(ids[0])))!;
    // The favorite stays in its place.
    expect(now.first, 'Ana1');
    expect(now.every((id) => id.startsWith('Ana')), isTrue);
    expect(now, hasLength(20));

    changed = null;
    showRedoSeveral(
      context,
      workshop: workshop,
      picture: (_) => const SizedBox.expand(),
      items: [
        (id: ids[0], name: 'Mix Ana', recipe: recipe),
        (id: ids[1], name: 'Mix Caio', recipe: recipe.copyWith(values: ['Caio'])),
      ],
    ).then((value) => changed = value);
    final several = find.byKey(const ValueKey('playlists.redo.replace'));
    await until(
      tester,
      () =>
          several.evaluate().isNotEmpty &&
          tester.widget<FilledButton>(several).onPressed != null,
    );
    expect(tester.takeException(), isNull);
    await tester.tap(several);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('playlists.redo.confirm')));
    await until(tester, () => changed != null);
    final caio = (await tester.runAsync(() => store.playlistTrackIds(ids[1])))!;
    expect(caio.every((id) => id.startsWith('Caio')), isTrue);
    await tester.pump(const Duration(seconds: 10));
  });
}

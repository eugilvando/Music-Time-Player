import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/library/playlist_cover.dart';
import 'package:music_time/library/playlist_folder.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/persistence/playlist_songs.dart';
import 'package:music_time/presentation/design_tokens.dart';
import 'package:music_time/presentation/playlist_cover_art.dart';
import 'package:music_time/presentation/playlist_cover_dialog.dart';
import 'package:music_time/presentation/playlist_covers.dart';
import 'package:music_time/presentation/playlist_folder_panel.dart';
import 'package:path/path.dart' as p;

Future<Uint8List> picture(Color color) async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawRect(
    const Rect.fromLTWH(0, 0, 64, 64),
    Paint()..color = color,
  );
  final image = await recorder.endRecording().toImage(64, 64);
  return (await image.toByteData(
    format: ui.ImageByteFormat.png,
  ))!.buffer.asUint8List();
}

final library = [
  for (var i = 0; i < 40; i++)
    Track(
      id: 't$i',
      localPath: 't$i.mp3',
      title: 'Song $i',
      artist: 'Artist ${i % 4}',
      album: 'Album ${i % 5}',
      coverAvailable: true,
      duration: Duration(seconds: 60 + i * 9),
    ),
];

void main() {
  late LibraryStore store;
  late Uint8List red, blue;

  Future<PlaylistCovers> begin({
    PlaylistFolder? folder,
    Duration wait = const Duration(milliseconds: 5),
  }) async {
    red = await picture(Colors.red);
    blue = await picture(Colors.blue);
    store = await LibraryStore.open(':memory:');
    await store.addTracks(library);
    for (final track in library) {
      await store.database.update(
        'tracks',
        {'cover': red},
        where: 'id=?',
        whereArgs: [track.id],
      );
    }
    return PlaylistCovers(
      store: store,
      library: () => library,
      face: (_) async => blue,
      songs: (n) => '$n músicas',
      folder: () => folder,
      wait: wait,
      random: Random(4),
    )..start();
  }

  Future<void> until(Future<bool> Function() ready) async {
    for (var i = 0; i < 200; i++) {
      if (await ready()) return;
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    fail('never happened');
  }

  testWidgets('the name fits in every model, color and size', (tester) async {
    await tester.runAsync(() async {
      final red = await picture(Colors.red);
      final stuff = await CoverStuff.of(
        [for (final track in library) track],
        cover: (_) async => red,
        face: (_) async => red,
      );
      final nothing = CoverStuff();
      for (final name in [
        '',
        'X',
        'Fim de noite',
        'Clássicos do rock',
        'Pneumoultramicroscopicossilicovulcanoconiótico',
        'As músicas que eu ouvia na estrada quando era criança com a família '
            'inteira cantando dentro do carro',
        '🎧 Café da manhã ☕',
      ]) {
        for (final model in CoverModel.values) {
          for (final with_ in [stuff, nothing]) {
            final bytes = await PlaylistCoverPainter(
              style: CoverStyle(
                model: model,
                color: (name.length + model.index) % CoverStyle.colors,
                count: true,
              ),
              name: name,
              stuff: with_,
              songs: '40 músicas',
            ).png(104);
            expect(bytes.length, greaterThan(200));
          }
        }
      }
      stuff.dispose();
    });
  });

  test('the colors of 5.1.0 keep their place and all can be read', () {
    expect(coverTones, hasLength(CoverStyle.colors));
    expect(coverTones[2].paper, const Color(0xfff2c14e));
    expect(coverTones[7].paper, mtInk);
    for (final (i, tone) in coverTones.indexed) {
      expect(
        contrastRatio(tone.paper, tone.ink),
        greaterThanOrEqualTo(4.5),
        reason: '$i',
      );
    }
  });

  testWidgets('the poster names who has more songs, and nothing is offered '
      'without what it needs', (tester) async {
    await tester.runAsync(() async {
      final stuff = await CoverStuff.of(
        [
          for (final (i, artist) in ['B', 'A', 'A', 'C', 'A', 'C'].indexed)
            Track(id: '$i', title: 'S$i', artist: artist),
        ],
        cover: (_) async => null,
        face: (_) async => null,
      );
      expect(stuff.artists, ['A', 'C', 'B']);
      final bare = CoverStuff();
      final random = Random(1);
      var style = const CoverStyle(model: CoverModel.name);
      for (var i = 0; i < 200; i++) {
        style = bare.another(style, random);
        expect(bare.has(style.model!), isTrue);
      }
      // A hundred of them, as when all the covers are generated.
      for (var i = 0; i < 100; i++) {
        style = stuff.another(style, random);
        await PlaylistCoverPainter(
          style: style,
          name: 'Lista $i',
          stuff: stuff,
        ).png(96);
      }
      stuff.dispose();
    });
  });

  testWidgets('a playlist gets a cover, which follows its name and songs', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final covers = await begin();
      final id = await store.createPlaylist('Domingo');
      await until(() async => await store.playlistCover(id) != null);
      final empty = await store.playlistCover(id);
      expect((await covers.styleOf(id))!.model, isNull);
      await store.appendTracksToPlaylist(id, ['t1', 't2', 't3']);
      store.playlistsVersion.value++;
      await until(() async => (await covers.styleOf(id))!.model != null);
      final style = (await covers.styleOf(id))!;
      final full = await store.playlistCover(id);
      expect(full, isNot(empty));

      await store.renamePlaylist(id, 'Segunda');
      store.playlistsVersion.value++;
      await until(
        () async => (await covers.styleOf(id))!.drawn != style.drawn,
      );
      final after = (await covers.styleOf(id))!;
      expect((after.model, after.color), (style.model, style.color));

      // The picture of the person is never changed.
      await store.setPlaylistCover(id, blue);
      expect(await covers.styleOf(id), isNull);
      final drawn = covers.drawn;
      await store.renamePlaylist(id, 'Terça');
      await covers.sync();
      expect(await store.playlistCover(id), blue);
      expect(covers.drawn, drawn);

      // Used by hand, and taken back.
      final undo = await covers.use(
        id,
        'Terça',
        const CoverStyle(model: CoverModel.name, color: 3),
      );
      expect((await covers.styleOf(id))!.color, 3);
      await undo();
      expect(await store.playlistCover(id), blue);
      expect(await covers.styleOf(id), isNull);
      covers.close();
      await store.close();
    });
  });

  testWidgets('many covers are drawn once each', (tester) async {
    await tester.runAsync(() async {
      final covers = await begin(wait: const Duration(milliseconds: 200));
      for (var i = 0; i < 30; i++) {
        await store.makePlaylistOf('List $i', ['t$i', 't${i + 1}']);
      }
      final watch = Stopwatch()..start();
      await covers.sync();
      await until(() async => covers.drawn >= 30);
      debugPrint('30 covers: ${watch.elapsedMilliseconds} ms');
      await covers.sync();
      expect(covers.drawn, 30);
      covers.close();
      await store.close();
    });
  });

  testWidgets('a picture of the folder is asked for before it is replaced', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('mt-covers-');
      late PlaylistFolder folder;
      final covers = await begin(wait: const Duration(seconds: 30));
      folder = PlaylistFolder(
        store: store,
        folder: () => dir.path,
        sendNew: () => true,
        shrinkCover: playlistCoverFrom,
      );
      final id = await store.makePlaylistOf('Praia', ['t1', 't2']);
      await covers.sync();
      await folder.sync();
      final file = File(p.join(dir.path, 'Praia.png'));
      expect(await file.readAsBytes(), await store.playlistCover(id));
      expect(await folder.ownPicture(id), isNull);

      // The person puts another one there.
      await file.writeAsBytes(blue, flush: true);
      await file.setLastModified(DateTime(2030));
      await folder.sync();
      expect(await store.playlistCover(id), blue);
      expect(await covers.styleOf(id), isNull);
      expect(await folder.ownPicture(id), blue);

      const style = CoverStyle(model: CoverModel.name, color: 1);
      // Without the answer the folder keeps its own.
      await covers.use(id, 'Praia', style);
      await folder.sync();
      expect(await file.readAsBytes(), blue);
      await folder.takePicture(id);
      await covers.use(id, 'Praia', style.copy(color: 2));
      await folder.sync();
      expect(await file.readAsBytes(), await store.playlistCover(id));
      expect(await store.playlistCover(id), isNot(blue));
      folder.dispose();
      covers.close();
      await store.close();
      await dir.delete(recursive: true);
    });
  });

  Future<void> turn(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 60));
    }
  }

  testWidgets('a new playlist shows its cover while the name is written', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late PlaylistCovers covers;
    await tester.runAsync(
      () async => covers = await begin(wait: const Duration(days: 1)),
    );
    for (final size in const [Size(1280, 860), Size(560, 760)]) {
      tester.view.physicalSize = size;
      late BuildContext context;
      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey(size),
          home: Scaffold(
            body: Builder(
              builder: (value) {
                context = value;
                return const SizedBox();
              },
            ),
          ),
        ),
      );
      int? made;
      showNewPlaylist(
        context,
        covers: covers,
        store: store,
        tracks: library.take(9).toList(),
      ).then((id) => made = id);
      await turn(tester);
      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey('new.playlist.name')),
          matching: find.byType(EditableText),
        ),
        'Dias de chuva',
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('new.playlist.another')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('new.playlist.edit')));
      await turn(tester);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.byKey(const ValueKey('cover.color.5')));
      await tester.tap(find.byKey(const ValueKey('cover.color.5')));
      await tester.ensureVisible(
        find.byKey(const ValueKey('cover.model.mosaic')),
      );
      await tester.tap(find.byKey(const ValueKey('cover.model.mosaic')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('cover.use')));
      await turn(tester);
      await tester.tap(find.byKey(const ValueKey('new.playlist.create')));
      await turn(tester);
      expect(made, isNotNull);
      final style = (await tester.runAsync(() => covers.styleOf(made!)))!;
      expect((style.model, style.color), (CoverModel.mosaic, 5));
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 2));
    }
    await tester.pumpWidget(const SizedBox());
    covers.close();
    await tester.runAsync(store.close);
  });
}

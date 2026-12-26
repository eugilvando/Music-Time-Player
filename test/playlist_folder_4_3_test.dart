import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/library/playlist_folder.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/presentation/playlist_folder_panel.dart';
import 'package:music_time/presentation/playlists_dialog.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

/// A 1x1 PNG: enough for the validation of covers.
final picture = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

Track song(int i) => Track(
  id: 'onedrive:d:$i',
  title: 'Música $i',
  artist: 'Banda',
  driveId: 'd',
  itemId: '$i',
  sourceProvider: 'onedrive',
  sourcePath: '/drive/root:/Música/My Music/Banda',
  fileName: '0$i - Música $i.opus',
  duration: const Duration(minutes: 3),
);

String line(int i) => '/Música/My Music/Banda/0$i - Música $i.opus';

void main() {
  late Directory root;
  late String folder;
  late LibraryStore store;
  late PlaylistFolder sync;
  var sendNew = true;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('mt-playlists-');
    folder = p.join(root.path, 'OneDrive', 'Música', 'Playlists');
    await Directory(folder).create(recursive: true);
    store = await LibraryStore.open(':memory:');
    await store.addTracks([for (var i = 1; i <= 6; i++) song(i)]);
    sendNew = true;
    sync = PlaylistFolder(
      store: store,
      folder: () => folder,
      sendNew: () => sendNew,
      shrinkCover: (bytes) async => bytes,
    );
  });
  tearDown(() async {
    sync.dispose();
    await store.close();
    await root.delete(recursive: true);
  });

  File file(String name) => File(p.join(folder, name));
  Future<void> put(String name, List<int> songs) => file(name).writeAsString(
    '#EXTM3U\n${songs.map(line).join('\n')}\n',
  );
  Future<Map<String, int>> names() async => {
    for (final row in await store.playlists())
      row['name'] as String: row['id'] as int,
  };
  Future<List<String>> songs(int id) async => [
    for (final track in await store.playlistTrackIds(id)) track.split(':').last,
  ];

  test('files of the folder become playlists, with the cover beside', () async {
    await put('Viagem.m3u8', [1, 2]);
    await file('Viagem.png').writeAsBytes(picture);
    await file('Sem relação.jpg').writeAsBytes(picture);
    final report = (await sync.sync())!;
    expect((report.imported, report.covers, report.sent), (1, 1, 0));
    final id = (await names())['Viagem']!;
    expect(await songs(id), ['1', '2']);
    expect(await store.playlistCover(id), picture);
    expect((await sync.sync())!.empty, isTrue);
  });

  test('a deleted playlist takes its file and its cover, and they come back', () async {
    await put('Mix X.m3u8', [1, 2]);
    await file('Mix X.jpg').writeAsBytes(picture);
    await put('Mix X (2).m3u8', [3]);
    await file('Mix X (2).jpg').writeAsBytes(picture);
    await sync.sync();
    final id = (await names())['Mix X']!;
    final when = await file('Mix X.jpg').lastModified();
    final gone = (await sync.removeFile(id))!;
    final copy = await store.copyPlaylists([id]);
    await store.deletePlaylist(id);
    expect(gone.pictureLeft, isFalse);
    expect(await file('Mix X.m3u8').exists(), isFalse);
    expect(await file('Mix X.jpg').exists(), isFalse);
    // Only the same name, to the letter.
    expect(await file('Mix X (2).m3u8').exists(), isTrue);
    expect(await file('Mix X (2).jpg').exists(), isTrue);
    expect((await sync.sync())!.empty, isTrue);
    expect((await names()).keys, ['Mix X (2)']);
    // Taken back.
    await store.restorePlaylists(copy);
    await sync.putBack([gone]);
    expect(await file('Mix X.jpg').readAsBytes(), picture);
    expect(
      (await file('Mix X.jpg').lastModified()).difference(when).inSeconds,
      0,
    );
    expect(await songs(id), ['1', '2']);
    expect((await sync.sync())!.empty, isTrue);
    expect((await names()).keys, unorderedEquals(['Mix X (2)', 'Mix X']));
  });

  test('a cover that another playlist file uses stays', () async {
    await put('Mix X.m3u8', [1]);
    await sync.sync();
    await put('Mix X.m3u', [2]);
    await file('Mix X.jpg').writeAsBytes(picture);
    await sync.removeFile((await names())['Mix X']!);
    expect(await file('Mix X.m3u8').exists(), isFalse);
    expect(await file('Mix X.jpg').exists(), isTrue);
  });

  test('a playlist created in the app goes to the folder and back', () async {
    final id = await store.createPlaylist('Treino: 100%?');
    await store.appendToPlaylist(id, song(3).id);
    await store.setPlaylistCover(id, picture);
    expect((await sync.sync())!.sent, 1);
    final target = file('Treino_ 100%_.m3u8');
    final text = await target.readAsString();
    // The path that Symfonium uses, and the real name inside.
    expect(text, contains('\n${line(3)}\n'));
    expect(text, contains('#PLAYLIST:Treino: 100%?'));
    expect(await file('Treino_ 100%_.png').readAsBytes(), picture);
    expect((await sync.sync())!.empty, isTrue);

    // Edited on the phone: the same playlist, not a second one.
    await put('Treino_ 100%_.m3u8', [3, 4, 5]);
    final report = (await sync.sync())!;
    expect((report.updated, report.imported, report.kept), (1, 0, 0));
    expect(await songs(id), ['3', '4', '5']);
    // Edited in the app: the file follows.
    await store.appendToPlaylist(id, song(6).id);
    expect((await sync.sync())!.sent, 1);
    expect(await target.readAsString(), contains(line(6)));
    expect((await sync.sync())!.empty, isTrue);
  });

  test('changed on both sides, the version of the app is kept as a copy', () async {
    await put('Rock.m3u8', [1]);
    await sync.sync();
    final id = (await names())['Rock']!;
    await store.appendToPlaylist(id, song(2).id);
    await put('Rock.m3u8', [1, 5]);
    final report = (await sync.sync())!;
    expect((report.updated, report.kept), (1, 1));
    expect(await songs(id), ['1', '5']);
    expect(await songs((await names())['Rock (app)']!), ['1', '2']);
    // The copy stays only in the app.
    expect((await sync.sync())!.empty, isTrue);
    expect(await file('Rock (app).m3u8').exists(), isFalse);
  });

  test('a playlist already imported before is linked, not duplicated', () async {
    final same = await store.createPlaylist('Igual');
    await store.appendToPlaylist(same, song(1).id);
    final other = await store.createPlaylist('Outra');
    await store.appendToPlaylist(other, song(2).id);
    await put('Igual.m3u8', [1]);
    await put('Outra.m3u8', [4]);
    final preview = await sync.preview(folder);
    expect((preview.files, preview.alreadyHere, preview.onlyInApp), (2, 2, 0));
    final report = (await sync.sync())!;
    expect((report.imported, report.updated, report.kept), (0, 1, 1));
    expect((await names()).keys.toSet(), {'Igual', 'Outra', 'Outra (app)'});
    expect(await songs(other), ['4']);
  });

  test('renaming works in both directions', () async {
    await put('Um.m3u8', [1, 2]);
    await file('Um.png').writeAsBytes(picture);
    await sync.sync();
    final id = (await names())['Um']!;
    await file('Um.m3u8').rename(file('Dois.m3u8').path);
    await sync.sync();
    expect(await names(), {'Dois': id});
    await file('Um.png').rename(file('Dois.png').path);
    await sync.sync();
    await store.renamePlaylist(id, 'Três');
    await sync.sync();
    expect(await names(), {'Três': id});
    final left = [
      for (final entity in Directory(folder).listSync())
        p.basename(entity.path),
    ]..sort();
    expect(left, ['Três.m3u8', 'Três.png']);
    expect((await sync.sync())!.empty, isTrue);
  });

  test('nothing is deleted by itself', () async {
    await put('A.m3u8', [1]);
    await put('B.m3u8', [2]);
    await put('C.m3u8', [3]);
    await sync.sync();
    final before = await names();
    // Removed from the folder: stays in the app, and is not sent again.
    await file('A.m3u8').delete();
    expect((await sync.sync())!.detached, 1);
    expect(await names(), before);
    expect((await sync.sync())!.empty, isTrue);
    expect(await file('A.m3u8').exists(), isFalse);
    await sync.send(before['A']!);
    expect(await file('A.m3u8').exists(), isTrue);
    // Removed from the app: the file stays, and does not come back.
    await store.deletePlaylist(before['B']!);
    await sync.sync();
    expect((await sync.sync())!.empty, isTrue);
    expect((await names()).containsKey('B'), isFalse);
    expect(await file('B.m3u8').exists(), isTrue);
    // Until it changes there.
    await put('B.m3u8', [2, 6]);
    expect((await sync.sync())!.imported, 1);
    // An empty folder is a drive that is not ready.
    for (final entity in Directory(folder).listSync()) {
      entity.deleteSync();
    }
    expect(await sync.sync(), isNull);
    expect(sync.error, contains('vazia'));
    expect((await names()).length, 3);
  });

  test('playlists restored from a backup find their files again', () async {
    await put('Festa.m3u8', [1, 2]);
    await sync.sync();
    final id = (await names())['Festa']!;
    await store.copyPlaylist(id, 'x');
    await store.deletePlaylist(id);
    final restored = (await names())['x']!;
    await store.renamePlaylist(restored, 'Festa');
    final report = (await sync.sync())!;
    expect((report.imported, report.kept, report.sent), (0, 0, 0));
    expect(await names(), {'Festa': restored});
    expect((await sync.linked()).keys, [restored]);
  });

  test('the check after a change does not erase what it did', () async {
    await file('Rock.m3u8').writeAsString('#EXTM3U\n${line(1)}\n');
    await sync.sync();
    expect(sync.shown!.imported, 1);
    await sync.sync(quiet: true);
    expect(sync.last!.empty, isTrue);
    expect(sync.shown!.imported, 1);
    // Asked by the person, the answer is the one of now.
    await sync.sync();
    expect(sync.shown!.empty, isTrue);
  });

  test('files from before the conversion to Opus are found and renewed', () async {
    final id = await store.createPlaylist('Antiga');
    await store.appendToPlaylist(id, song(1).id);
    await store.appendToPlaylist(id, song(2).id);
    for (final name in ['Antiga', 'Outra antiga']) {
      await file('$name.m3u8').writeAsString(
        '#EXTM3U\n${line(1)}\n${line(2)}\n'.replaceAll('.opus', '.mp3'),
      );
    }
    final report = (await sync.sync())!;
    // Already equal in the app: linked, without a copy.
    expect((report.imported, report.updated, report.kept), (1, 0, 0));
    expect(await songs((await names())['Outra antiga']!), ['1', '2']);
    for (final name in ['Antiga', 'Outra antiga']) {
      final text = await file('$name.m3u8').readAsString();
      expect(text, contains(line(1)));
      expect(text, isNot(contains('.mp3')));
    }
    expect((await sync.sync())!.empty, isTrue);
  });

  test('songs not found stay in the file when the app writes it', () async {
    await file('Faltando.m3u8').writeAsString(
      '#EXTM3U\n#EXTINF:10,Alguém - Sumida\n/Música/Fora/99 - Sumida.opus\n${line(1)}\n',
    );
    await sync.sync();
    final id = (await names())['Faltando']!;
    await store.appendToPlaylist(id, song(2).id);
    await sync.sync();
    final text = await file('Faltando.m3u8').readAsString();
    expect(text, contains('/Música/Fora/99 - Sumida.opus'));
    expect(text, contains(line(2)));
  });

  test('without sending by itself, only the chosen playlist goes', () async {
    sendNew = false;
    final a = await store.createPlaylist('Aqui');
    await store.createPlaylist('Também aqui');
    expect((await sync.sync())!.empty, isTrue);
    await sync.send(a);
    expect(
      [for (final f in Directory(folder).listSync()) p.basename(f.path)],
      ['Aqui.m3u8'],
    );
    // An empty playlist is still the same after being read.
    expect((await sync.sync())!.empty, isTrue);
  });

  testWidgets('choosing the folder shows what will happen first', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await put('Viagem.m3u8', [1, 2]);
      await store.createPlaylist('Só no app');
    });
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final chosen = PlaylistFolderChoice(preferences);
    final live = PlaylistFolder(
      store: store,
      folder: () => chosen.folder,
      sendNew: () => chosen.sendNew,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: PlaylistFolderPanel(
              folder: live,
              preferences: preferences,
              pickFolder: () async => folder,
            ),
          ),
        ),
      ),
    );
    Future<void> work() async {
      for (var i = 0; i < 8; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)),
        );
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    await tester.tap(find.byKey(const ValueKey('playlist_folder.choose')));
    await work();
    expect(
      find.text('1 playlist na pasta. Nada mudou ainda.'),
      findsOneWidget,
    );
    expect(find.text('vão entrar no app'), findsOneWidget);
    expect(chosen.folder, isNull);
    await tester.tap(
      find.byKey(const ValueKey('playlist_folder.send_existing')),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('playlist_folder.confirm')));
    // Each step of the database takes a round of the test.
    for (var i = 0; i < 10 && live.last == null && live.error == null; i++) {
      await work();
    }
    await tester.pump();
    expect(chosen.folder, folder);
    expect(live.error, isNull);
    expect(live.last?.failed, isEmpty);
    expect(live.shown?.imported, 1);
    expect(find.textContaining('1 nova no app'), findsOneWidget);
    expect(live.totals, (both: 1, onlyInApp: 1));
    expect(find.text('iguais nos dois lados'), findsOneWidget);
    expect(await tester.runAsync(() => file('Só no app.m3u8').exists()), false);
    await tester.tap(find.byKey(const ValueKey('playlist_folder.stop')));
    await work();
    expect(chosen.folder, isNull);
    expect((await tester.runAsync(names))!.length, 2);
    await tester.pumpWidget(const SizedBox());
    live.dispose();
  });

  test('deleting all and choosing the folder brings the new files', () async {
    final old = [
      for (final name in ['Rádio de Editors', 'Rádio de Editors (2)'])
        await store.createPlaylist(name),
    ];
    await store.appendToPlaylist(old.first, song(1).id);
    await store.deletePlaylists(old);
    expect(await names(), isEmpty);
    await put('Rádio Editors.m3u8', [1, 2]);
    await file('Rádio Editors.jpg').writeAsBytes(picture);
    await sync.reset();
    expect((await sync.sync())!.imported, 1);
    expect((await names()).keys, ['Rádio Editors']);
    expect((await store.playlists()).single['has_cover'], 1);
  });

  testWidgets('several playlists are deleted at once', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      for (final name in ['Rock', 'Rock (2)', 'Samba']) {
        await store.createPlaylist(name);
      }
    });
    Future<void> work(bool Function() done) async {
      for (var i = 0; i < 80 && !done(); i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PlaylistsPage(
            store: store,
            tracks: const [],
            onPlay: (_, _) {},
          ),
        ),
      ),
    );
    final button = find.byKey(const ValueKey('playlists.delete_several'));
    await work(() => button.evaluate().isNotEmpty);
    await tester.tap(button);
    await tester.pumpAndSettle();
    final confirm = find.byKey(const ValueKey('playlists.delete.confirm'));
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
    // Only what the search shows is selected.
    await tester.enterText(
      find.byKey(const ValueKey('playlists.delete.search')),
      'rock',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('playlists.delete.all')));
    await tester.pumpAndSettle();
    expect(find.text('Excluir 2 playlists'), findsOneWidget);
    // Not in a folder: there is no file to offer to delete.
    expect(find.byKey(const ValueKey('playlists.delete.files')), findsNothing);
    await tester.tap(confirm);
    await work(() => button.evaluate().isEmpty);
    expect((await tester.runAsync(names))!.keys, ['Samba']);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a picture of any size becomes a small cover', (tester) async {
    final cover = await tester.runAsync(
      () => playlistCoverFrom(Uint8List.fromList(picture)),
    );
    expect(cover, isNotNull);
    expect(
      await tester.runAsync(
        () => playlistCoverFrom(Uint8List.fromList([1, 2, 3])),
      ),
      isNull,
    );
  });
}

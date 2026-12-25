import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/library/catalog.dart';
import 'package:music_time/library/folder_tree.dart';
import 'package:music_time/library/library_desk.dart';
import 'package:music_time/library/local_metadata.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/platform/incoming_files.dart';
import 'package:music_time/presentation/folders_page.dart';
import 'package:music_time/presentation/library_hub.dart';
import 'package:music_time/presentation/navigation.dart';
import 'package:music_time/settings/app_settings.dart';
import 'package:music_time/settings/sidebar_layout.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

/// [frames] of AAC in 44.1 kHz, with nothing inside.
Uint8List adts(int frames) {
  final out = BytesBuilder();
  for (var i = 0; i < frames; i++) {
    const size = 7 + 9;
    out
      ..add([
        0xff,
        0xf1,
        0x50,
        0x80 | size >> 11,
        size >> 3 & 0xff,
        (size & 7) << 5 | 0x1f,
        0xfc,
      ])
      ..add(Uint8List(9));
  }
  return out.toBytes();
}

CatalogIndex indexOf(List<Track> tracks) => CatalogIndex(
  tracks: tracks,
  favorites: const {},
  offline: const {},
  stats: const {},
  sources: const {},
);

Track local(String path, {int? number, bool hidden = false}) => Track(
  id: path,
  title: p.basenameWithoutExtension(path.replaceAll(r'\', '/')),
  artist: 'Ana',
  localPath: path,
  trackNumber: number,
  libraryHidden: hidden,
);
Track cloud(String folder, String name, {String account = 'd1'}) => Track(
  id: '$account$folder/$name',
  title: name,
  artist: 'Ana',
  driveId: account,
  itemId: name,
  sourceProvider: 'onedrive',
  sourceAccount: account,
  sourcePath: folder,
  fileName: name,
);

void main() {
  group('AAC', () {
    test('says how long it is by its frames', () {
      final time = aacDuration(adts(431))!;
      expect(time.inMilliseconds, closeTo(10007, 3));
      expect(aacDuration(Uint8List.fromList([1, 2, 3])), isNull);
      // Tags in front of the music.
      final tagged = Uint8List.fromList([
        ...'ID3'.codeUnits, 4, 0, 0, 0, 0, 0, 20, //
        ...List.filled(20, 0), ...adts(431),
      ]);
      expect(aacDuration(tagged), time);
    });

    test('takes its name from the file and from the folder', () async {
      final home = await Directory.systemTemp.createTemp('music-time-aac-');
      addTearDown(() => home.delete(recursive: true));
      final folder = await Directory(p.join(home.path, 'Tidelines')).create();
      final file = File(p.join(folder.path, '03 - Lina Vale - Dawn.aac'));
      await file.writeAsBytes(adts(431));
      final track = readLocalTracks([file.path]).single;
      expect(track.title, 'Dawn');
      expect(track.artist, 'Lina Vale');
      expect(track.album, 'Tidelines');
      expect(track.trackNumber, 3);
      expect(track.format, 'AAC');
      expect(track.duration.inSeconds, 10);
      expect(audioFile.hasMatch('A.AAC'), isTrue);
      expect(audioFile.hasMatch('a.wma'), isFalse);
      final plain = File(p.join(folder.path, 'Dawn.aac'));
      await plain.writeAsBytes([0]);
      final other = readLocalTracks([plain.path]).single;
      expect((other.title, other.duration), ('Dawn', Duration.zero));
    });

    test('the player teaches the duration once', () async {
      final store = await LibraryStore.open(':memory:');
      addTearDown(store.close);
      await store.addTracks([local('/m/a.aac')]);
      const time = Duration(minutes: 3);
      expect(await store.learnDuration('/m/a.aac', time), isTrue);
      expect(await store.learnDuration('/m/a.aac', time * 2), isFalse);
      expect((await store.loadTracks()).single.duration, time);
    });
  });

  group('Folders', () {
    test('one source: its folders, with numbers in their order', () {
      final tracks = [
        local('/music/Rock/Vol. 10/b.mp3', number: 2),
        local('/music/Rock/Vol. 10/a.mp3', number: 3),
        local('/music/Rock/Vol. 10/c.mp3', number: 1),
        local('/music/Rock/Vol. 9/x.mp3'),
        local('/music/Rock/loose.mp3'),
        local('/music/Rock/hidden.mp3', hidden: true),
        local('/other/one.mp3'),
      ];
      final sources = foldersOf(indexOf(tracks), ['/music']);
      expect(sources.map((s) => s.provider), ['local', FolderSource.files]);
      final here = sources.first;
      expect(here.lead, ['music', 'Rock']);
      expect(here.top.folders.map((f) => f.name), ['Vol. 9', 'Vol. 10']);
      expect(here.top.total, 5);
      expect(here.top.inside, 2);
      expect(
        [for (final i in here.top.all) tracks[i].title],
        ['x', 'c', 'b', 'a', 'loose'],
      );
      expect(sources.last.top.total, 1);
    });

    test('Windows, two sources with the same name and the cloud', () {
      final tracks = [
        local(r'D:\Musicas\A\1.mp3'),
        local(r'E:\Musicas\B\2.mp3'),
        local(r'D:\Musicas2\C\3.mp3'),
        cloud('/drive/root:/Música/Ana', '1.opus'),
        cloud('/drive/root:/Música/Bia/Ao vivo', '2.opus'),
        cloud('/drive/root:/Música/Ana', '3.opus', account: 'd2'),
      ];
      final sources = foldersOf(indexOf(tracks), [
        r'D:\Musicas',
        r'E:\Musicas',
        r'D:\Musicas2',
      ]);
      final here = sources.firstWhere((s) => s.provider == 'local');
      expect(here.top.folders.map((f) => f.name).toSet(), {
        r'D:\Musicas',
        r'E:\Musicas',
        'Musicas2',
      });
      final one = sources.firstWhere((s) => s.account == 'd1');
      expect(one.lead, ['Música']);
      expect(one.top.folders.map((f) => f.name), ['Ana', 'Bia']);
      expect(one.top.folders.last.folders.single.name, 'Ao vivo');
      expect(sources.where((s) => s.provider == 'onedrive'), hasLength(2));
      final found = findFolders(sources, 'vivo');
      expect(found.single.$2.map((f) => f.name), ['Bia', 'Ao vivo']);
      expect(findFolders(sources, '  '), isEmpty);
    });

    test('28 thousand songs in 3 thousand folders', () {
      final tracks = [
        for (var i = 0; i < 28000; i++)
          cloud('/drive/root:/M/Artist ${i % 1000}/Album ${i % 3000}', '$i.mp3'),
      ];
      final watch = Stopwatch()..start();
      final source = foldersOf(indexOf(tracks), const []).single;
      watch.stop();
      expect(source.top.total, 28000);
      expect(source.top.inside, 4000);
      expect(watch.elapsedMilliseconds, lessThan(2500));
    });

    test('hidden folders stay in the tree, apart', () {
      final tracks = [
        cloud('/drive/root:/M/Forró/A', '1.opus'),
        cloud('/drive/root:/M/Forró', '2.opus'),
        cloud('/drive/root:/M/Rock', '3.opus'),
      ];
      List<Track> hide(Set<int> which) => [
        for (final (i, t) in tracks.indexed)
          Track(
            id: t.id,
            title: t.title,
            artist: t.artist,
            driveId: t.driveId,
            itemId: t.itemId,
            sourceProvider: t.sourceProvider,
            sourceAccount: t.sourceAccount,
            sourcePath: t.sourcePath,
            fileName: t.fileName,
            addedAt: DateTime.utc(2026, 1, i + 1),
            libraryHidden: which.contains(i),
          ),
      ];
      final source = foldersOf(indexOf(hide({0, 1})), const []).single;
      final [forro, rock] = source.top.folders;
      expect((forro.isHidden, forro.hidden, forro.total), (true, 2, 0));
      expect(rock.isHidden, isFalse);
      expect((source.top.total, source.top.inside), (1, 1));
      expect(forro.allHidden, hasLength(2));
      final found = hiddenFolders([source]).single;
      expect(found.$2.single.name, 'Forró');
      final id = folderId(source, forro);
      expect(id, 'onedrive|d1|M/Forró');

      // What arrives later is hidden too, and only there.
      var rules = withFolder(
        const {},
        id,
        hide: true,
        now: DateTime.utc(2025),
      );
      rules = readHiddenFolders(writeHiddenFolders(rules));
      expect(arrivedHidden(hide({}), rules), hasLength(2));
      expect(
        arrivedHidden(
          hide({}),
          withFolder(const {}, id, hide: true, now: DateTime.utc(2027)),
        ),
        isEmpty,
      );
      // One folder inside shows again: it stays so.
      final inner = withFolder(
        rules,
        '$id/A',
        hide: false,
        now: DateTime.utc(2025),
      );
      expect(arrivedHidden(hide({}), inner), [tracks[1].id]);
      expect(
        withFolder(inner, id, hide: false, now: DateTime.utc(2025)),
        isEmpty,
      );
      expect(readHiddenFolders('nothing'), isEmpty);
    });

    testWidgets('a hidden folder says so and shows again', (tester) async {
      addTearDown(LibraryDesk.shared.close);
      final memory = FolderMemory();
      final tracks = [
        cloud('/drive/root:/M/Ana', '1.opus'),
        Track(
          id: 'h',
          title: 'h',
          artist: 'Ana',
          driveId: 'd1',
          itemId: 'h',
          sourceProvider: 'onedrive',
          sourceAccount: 'd1',
          sourcePath: '/drive/root:/M/Forró',
          fileName: 'h.opus',
          libraryHidden: true,
        ),
      ];
      memory
        ..sources = foldersOf(indexOf(tracks), const [])
        ..tracks = tracks;
      final asked = <String>[];
      await tester.binding.setSurfaceSize(const Size(1200, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('pt'),
          home: Scaffold(
            body: FoldersPage(
              memory: memory,
              tracks: tracks,
              roots: () async => const [],
              onPlay: (_, _) {},
              onAction: (_, _) async {},
              onCreatePlaylist: (_, _) {},
              trackActions: (_) => const SizedBox(),
              onHide: (source, folder, list, hide) async =>
                  asked.add('$hide ${folder.name} ${list.length}'),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('folders.shown.true')));
      await tester.pump();
      expect(find.byKey(const ValueKey('folders.folder.Forró')), findsOneWidget);
      expect(find.byKey(const ValueKey('folders.folder.Ana')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('folders.menu.Forró')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byWidgetPredicate(
          (w) => w is PopupMenuItem<String> && w.value == 'show',
        ),
      );
      await tester.pumpAndSettle();
      expect(asked, ['false Forró 1']);
      memory.open(['onedrive|d1', 'Forró']);
      await tester.pump();
      expect(find.byKey(const ValueKey('folders.show')), findsOneWidget);
      expect(find.text('h.opus'), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('opens, goes back and plays with the folders inside', (
      tester,
    ) async {
      addTearDown(LibraryDesk.shared.close);
      final memory = FolderMemory();
      final tracks = [
        cloud('/drive/root:/M/Ana/Dawn', '1.opus'),
        cloud('/drive/root:/M/Ana', 'loose.opus'),
        cloud('/drive/root:/M/Bia', '2.opus'),
      ];
      memory
        ..sources = foldersOf(indexOf(tracks), const [])
        ..tracks = tracks;
      final asked = <(String, int)>[];
      for (final size in const [Size(420, 900), Size(1440, 900)]) {
        await tester.binding.setSurfaceSize(size);
        addTearDown(() => tester.binding.setSurfaceSize(null));
        memory.path = const [];
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: FoldersPage(
                key: ValueKey(size),
                memory: memory,
                tracks: tracks,
                roots: () async => const [],
                onPlay: (list, i) => asked.add(('one', list.length)),
                onAction: (action, list) async =>
                    asked.add((action, list.length)),
                onCreatePlaylist: (name, list) =>
                    asked.add((name, list.length)),
                trackActions: (_) => const SizedBox(),
                onHide: (source, folder, list, hide) async => asked.add((
                  '${hide ? 'hide' : 'show'} ${folderId(source, folder)}',
                  list.length,
                )),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.tap(
          find.byKey(const ValueKey('folders.source.onedrive|d1')),
        );
        await tester.pump();
        await tester.tap(find.text('Ana'));
        await tester.pump();
        expect(memory.path, ['onedrive|d1', 'Ana']);
        expect(find.text('loose.opus'), findsWidgets);
        for (final id in ['play', 'playlist']) {
          await tester.tap(find.byKey(ValueKey('folders.$id')));
        }
        expect(tester.takeException(), isNull, reason: '$size');
        expect(memory.up(), isTrue);
        await tester.pump();
        expect(find.text('Bia'), findsOneWidget);
        expect(memory.up(), isTrue);
        expect(memory.up(), isFalse);
      }
      expect(asked.take(2), [('ranked_play', 2), ('Ana', 2)]);
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('Menu', () {
    test('the tabs of the library do not depend on the menu', () {
      final all = MenuLayout.read();
      List<String> shown(String saved, MenuLayout menu) => [
        for (final (id, on) in readLibraryTabs(saved, menu))
          if (on) id,
      ];
      expect(shown('', all), [
        for (final id in libraryTabs)
          if (id != 'playlists') id,
      ]);
      final few = MenuLayout.read(items: ['home', 'library', 'albums']);
      expect(shown('', few).toSet(), shown('', all).toSet());
      // Together with the library in the menu, Playlists has a tab as well.
      final together = MenuLayout.read(groups: ['B|library,playlists']);
      expect(shown('', together), contains('playlists'));
      final saved = writeLibraryTabs([('years', true), ('songs', false)]);
      expect(shown(saved, few).first, 'years');
      expect(shown(saved, few), isNot(contains('songs')));
      expect(
        readLibraryTabs(saved, few).map((t) => t.$1).toSet(),
        libraryTabs.toSet(),
      );
    });

    test('whoever organized it before finds the new pages in their place', () {
      final menu = MenuLayout.read(
        order: ['library', 'genres', 'songs'],
        items: ['library', 'songs'],
        groups: ['Meu|library,songs'],
      );
      expect(menu.order.toSet(), menuPages.toSet());
      expect(
        menu.order[menu.order.indexOf('genres') + 1],
        'folders',
      );
      expect(menu.visible, containsAll(['folders', 'downloads']));
      expect(
        menu.groups!.single.items,
        containsAll(['library', 'songs', 'folders', 'downloads']),
      );
      expect(MenuLayout.read(items: ['home']).visible, {'home'});
      expect(MenuLayout.read().usualOrder, isTrue);
    });

    test('what is written comes back, and 5.1.0 still understands it', () {
      final start = MenuLayout.read();
      final order = List.of(start.order)
        ..remove('downloads')
        ..insert(0, 'downloads')
        ..remove('folders')
        ..insert(1, 'folders');
      final menu = start.copy(
        order: order,
        visible: {...start.visible}..remove('folders'),
        groups: const [
          NavGroup('A', ['library', 'songs']),
          NavGroup('B', ['downloads']),
        ],
      );
      final saved = menu.saved;
      expect(validSidebarItems(saved.order), isTrue);
      expect(validSidebarItems(saved.items), isTrue);
      expect(validNavGroups(saved.groups), isTrue);
      final back = MenuLayout.read(
        order: saved.order,
        items: saved.items,
        groups: saved.groups,
        extra: saved.extra,
      );
      expect(back.order, order);
      expect(back.visible, menu.visible);
      expect(back.groups!.map((g) => g.encode()).toSet(), {
        'A|library,songs',
        'B|downloads',
      });
    });
  });

  testWidgets('the library hides and orders what is below the cards', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'visual.library_hub_items': ['songs', 'albums'],
    });
    final settings = AppSettings(await SharedPreferences.getInstance());
    await tester.binding.setSurfaceSize(const Size(1200, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LibraryHub(
            tracks: [local('/m/a.mp3')],
            favorites: const {},
            settings: settings,
            onNavigate: (_) {},
            recent: () async => [local('/m/a.mp3')],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final card = find.byKey(const ValueKey('library.card.folders'));
    final recent = find.byKey(const ValueKey('library.recent'));
    expect(card, findsOneWidget);
    expect(recent, findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('library.organize')));
    await tester.pumpAndSettle();
    for (final id in ['folders', 'recent']) {
      final row = find.byKey(ValueKey('library.visibility.$id'));
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byKey(const ValueKey('library.organize.close')));
    await tester.pumpAndSettle();
    expect(card, findsNothing);
    expect(recent, findsNothing);
    final hub = tester.widget<LibraryHub>(find.byType(LibraryHub));
    expect(hub.visibleItems, ['songs', 'albums']);
    await hub.backToUsual();
    await tester.pumpAndSettle();
    expect(card, findsOneWidget);
    expect(hub.visibleItems.toSet(), {
      for (final AppSection s in LibraryHub.sections) s.name,
    });
    await tester.pumpWidget(const SizedBox());
    settings.dispose();
  });
}

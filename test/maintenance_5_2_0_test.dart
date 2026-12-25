import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/library/library_checkup.dart';
import 'package:music_time/library/repair_apply.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/presentation/library_maintenance.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' show ConflictAlgorithm;

Track song(
  String id,
  String file, {
  String title = 'Song',
  String album = 'Album',
  bool available = true,
  String folder = '/drive/root:/Music/Band',
  Duration duration = const Duration(minutes: 3),
  DateTime? added,
  bool cover = true,
}) => Track(
  id: id,
  title: title,
  artist: 'Band',
  album: album,
  trackNumber: 1,
  driveId: 'drive',
  itemId: id,
  sourceProvider: 'onedrive',
  sourceAccount: 'drive',
  sourcePath: folder,
  fileName: file,
  available: available,
  duration: duration,
  coverAvailable: cover,
  cloudTagsVersion: 9,
  addedAt: added,
);

LibraryCheckup review(
  List<Track> catalog, {
  Set<String> excluded = const {},
  Set<String> linked = const {},
  Set<String> archived = const {},
  Set<String> together = const {},
}) => reviewLibrary((
  catalog: catalog,
  excluded: excluded,
  linked: linked,
  archived: archived,
  together: together,
));

void main() {
  test('repeated songs that the person keeps are not offered again', () {
    final both = [
      song('r1', '1.mp3', added: DateTime.utc(2025)),
      song('r2', '1 (1).mp3', added: DateTime.utc(2026)),
    ];
    expect(review(both).repeated.pairs, hasLength(1));
    final kept = review(both, together: {pairKey('r2', 'r1')});
    expect(kept.repeated.pairs, isEmpty);
    expect(kept.similar, isEmpty);
    expect(kept.kept, 1);
    expect(kept.clean, isTrue);
  });

  test('reading the files again: what they say wins', () async {
    final store = await LibraryStore.open(':memory:');
    addTearDown(store.close);
    const before = Track(
      id: 'a',
      title: 'Old',
      artist: 'Ana',
      album: 'Album',
      localPath: '/m/a.mp3',
      revision: '1',
      cloudTagsVersion: 3,
    );
    await store.addTracks([before]);
    await store.setUserMetadata(['a'], {
      'title': 'Mine',
      'album': 'My album',
      'year': 1999,
    });
    // A sync that did not read the file keeps what the person wrote.
    await store.addTracks([before]);
    expect((await store.loadTracks()).single.title, 'Mine');
    expect(await store.readFilesAgain(['a']), 1);
    expect((await store.loadTracks()).single.revision, '');
    await store.addTracks([
      const Track(
        id: 'a',
        title: 'From the file',
        artist: 'Ana',
        album: 'Album',
        localPath: '/m/a.mp3',
        revision: '2',
      ),
    ], fromFile: {'a'});
    final now = (await store.loadTracks()).single;
    expect((now.title, now.album), ('From the file', 'Album'));
    // The file says no year: the one of the person stays.
    expect(now.year, 1999);
  });

  test('songs that are gone leave the database with their data', () async {
    final home = await Directory.systemTemp.createTemp('music-time-forget-');
    addTearDown(() => home.delete(recursive: true));
    final store = await LibraryStore.open('${home.path}/a.db');
    addTearDown(store.close);
    Track song(String id, {bool here = true}) => Track(
      id: id,
      title: id,
      artist: 'Ana',
      localPath: '/m/$id.mp3',
      available: here,
    );
    await store.addTracks([
      song('a'),
      song('gone', here: false),
      song('b'),
      song('c', here: false),
    ]);
    await store.setFavorites(['a', 'gone'], true);
    await store.recordHistory('gone', DateTime(2026), const Duration(minutes: 3));
    await store.recordHistory('a', DateTime(2026), const Duration(minutes: 3));
    final list = await store.createPlaylist('Mix');
    await store.appendTracksToPlaylist(list, ['gone', 'a']);
    for (final (i, id) in ['gone', 'a', 'b'].indexed) {
      await store.database.insert('queue', {'ordinal': i, 'track_id': id});
    }
    await store.database.insert('playback', {
      'id': 1,
      'current_index': 1,
      'position_ms': 0,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    expect(await store.usesOf(['gone', 'c']), (
      plays: 1,
      favorites: 1,
      playlists: 1,
    ));
    // One that is still here is not touched, even when asked for.
    final result = await forgetMissing(store, ['gone', 'a']);
    expect(result.removed, 1);
    expect(File(result.backup).existsSync(), isTrue);
    final left = await store.loadTracks(includeCovers: false);
    expect(left.map((t) => t.id).toSet(), containsAll(['a', 'b']));
    expect(await store.favoriteIds(), {'a'});
    expect(await store.database.query('history'), hasLength(1));
    expect(await store.playlistOccurrences(list), hasLength(1));
    final queue = await store.database.query('queue', orderBy: 'ordinal');
    expect(queue.map((r) => r['track_id']), ['a', 'b']);
    expect(
      (await store.database.query('playback')).single['current_index'],
      0,
    );
    expect(
      await store.database.query('tracks', where: "id='gone'"),
      isEmpty,
    );
  });

  TestWidgetsFlutterBinding.ensureInitialized();

  test('each problem is found once and in its own place', () {
    final found = review([
      song('mp3', '1.mp3', title: 'One', available: false),
      song('opus', '1.opus', title: 'One'),
      song('old', 'a.mp3', title: 'Two', available: false),
      song('new', 'b.mp3', title: 'Two', folder: '/drive/root:/Other'),
      song('r1', 'r.mp3', title: 'Three', added: DateTime.utc(2025)),
      song('r2', 'r (1).mp3', title: 'Three', added: DateTime.utc(2026)),
      song('gone', 'g.mp3', title: 'Four', available: false),
      song('bare', 'h.mp3', title: 'Five', cover: false),
      song('s1', 's.mp3', title: 'Six', album: 'First'),
      song('s2', 't.mp3', title: 'Six', album: 'Best of'),
    ]);
    expect(found.converted.pairs.single.previous.id, 'mp3');
    expect(found.moved.pairs.single.previous.id, 'old');
    expect(found.repeated.pairs.single.previous.id, 'r1');
    expect(found.missing.map((t) => t.id), ['gone']);
    expect(found.incomplete, 1);
    expect(found.similar.single.map((t) => t.id).toSet(), {'s1', 's2'});
    expect(found.clean, isFalse);
  });

  test('what was already dealt with is not a problem', () {
    final found = review(
      [
        song('mp3', '1.mp3', title: 'One', available: false),
        song('opus', '1.opus', title: 'One'),
        song('kept', '2.mp3', title: 'Two', available: false),
        song('left', '3.mp3', title: 'One'),
      ],
      linked: {'mp3'},
      archived: {'kept'},
      excluded: {'kept', 'left'},
    );
    expect(found.clean, isTrue);
    expect(found.total, 1);
  });

  test('28 thousand songs and more than 500 missing are all counted', () {
    final found = review([
      for (var i = 0; i < 28000; i++)
        song('$i', '$i.flac', title: 'Song $i', available: i >= 900),
    ]);
    expect(found.missing, hasLength(900));
    expect(found.total, 27100);
  });

  group('with a library', () {
    late Directory folder;
    late LibraryStore store;
    late SharedPreferences preferences;
    Future<void> open() async {
      SharedPreferences.setMockInitialValues({});
      preferences = await SharedPreferences.getInstance();
      folder = await Directory.systemTemp.createTemp('music-time-maintenance');
      store = await LibraryStore.open('${folder.path}/library.db');
      await store.saveCloudSource(
        'root',
        'drive',
        '/drive/root:',
        'OneDrive',
        true,
      );
    }

    Future<void> close() async {
      await store.close();
      await folder.delete(recursive: true);
    }

    test('songs of an archived source are not missing', () async {
      await open();
      addTearDown(close);
      await store.addTracks([song('a', 'a.mp3'), song('b', 'b.mp3', title: 'B')]);
      await store.database.rawUpdate(
        r"UPDATE tracks SET metadata=json_set(metadata,'$.available',json('false'),'$.catalogExcluded',json('true')) WHERE id='a'",
      );
      expect((await checkLibrary(store)).missing.single.id, 'a');
      final source = (await store.repairSources()).singleWhere(
        (source) => source.id == 'root',
      );
      await store.archiveSource(source);
      expect((await checkLibrary(store)).missing, isEmpty);
    });

    test('hiding a repeated song and moving its data is one change', () async {
      await open();
      addTearDown(close);
      await store.addTracks([
        song('old', 'a.mp3'),
        song('new', 'b.mp3'),
      ]);
      await store.setFavorites(['old'], true);
      await store.relinkTracks({'old': 'new'}, hidePrevious: true);
      final tracks = {
        for (final t in await store.loadTracks(includeHidden: true)) t.id: t,
      };
      expect(tracks['old']!.libraryHidden, isTrue);
      expect(tracks['new']!.libraryHidden, isFalse);
      expect(await store.favoriteIds(), {'new'});
      // A failure in the middle leaves both as they were.
      await store.database.execute(
        "CREATE TRIGGER stop BEFORE UPDATE ON tracks WHEN new.id='new' BEGIN SELECT RAISE(ABORT,'full'); END",
      );
      await expectLater(
        store.relinkTracks({'old': 'new'}, hidePrevious: true),
        throwsA(anything),
      );
    });

    for (final width in [420.0, 1100.0]) {
      testWidgets('the page looks, fixes and looks again at $width', (
        tester,
      ) async {
        await tester.binding.setSurfaceSize(Size(width, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.runAsync(open);
        await tester.runAsync(
          () => store.addTracks([
            for (var i = 0; i < 6; i++) ...[
              song(
                'old$i',
                '$i.mp3',
                title: 'Song $i',
                added: DateTime.utc(2025),
              ),
              song(
                'new$i',
                '$i (1).mp3',
                title: 'Song $i',
                added: DateTime.utc(2026),
              ),
            ],
          ]),
        );
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: LibraryMaintenance(
                  store: store,
                  preferences: preferences,
                ),
              ),
            ),
          ),
        );
        Future<void> settle(bool Function() ready) async {
          for (var i = 0; i < 100 && !ready(); i++) {
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 40)),
            );
            await tester.pump(const Duration(milliseconds: 40));
          }
          expect(ready(), isTrue);
        }

        LibraryMaintenanceState page() =>
            tester.state(find.byType(LibraryMaintenance));
        expect(find.byKey(const ValueKey('maintenance.repeated')), findsNothing);
        await tester.tap(find.byKey(const ValueKey('maintenance.check')));
        await settle(() => !page().busy && page().checkup != null);
        await tester.pump();
        expect(find.text('6 músicas estão repetidas'), findsOneWidget);
        final button = find.byKey(const ValueKey('maintenance.repeated'));
        await tester.ensureVisible(button);
        await tester.pump();
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(find.text('Ocultar 6 músicas repetidas?'), findsOneWidget);
        final others = find.byKey(const ValueKey('maintenance.pairs.all'));
        await tester.ensureVisible(others);
        await tester.pumpAndSettle();
        await tester.tap(others);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.tap(find.byKey(const ValueKey('maintenance.confirm')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await settle(
          () => !page().busy && page().checkup!.repeated.pairs.isEmpty,
        );
        await tester.pump();
        expect(
          find.byKey(const ValueKey('maintenance.message')),
          findsOneWidget,
        );
        expect(page().failed, isFalse);
        expect(page().checkup!.total, 6);
        expect(find.byKey(const ValueKey('maintenance.repeated')), findsNothing);
        expect(tester.takeException(), isNull);
        // The ones that were hidden can come back.
        final hidden = find.byKey(const ValueKey('maintenance.hidden'));
        await tester.ensureVisible(hidden);
        await tester.pump();
        await tester.tap(hidden);
        final all = find.byKey(const ValueKey('maintenance.missing.all'));
        await settle(() => all.evaluate().isNotEmpty);
        await tester.pumpAndSettle();
        await tester.tap(all);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('maintenance.forget')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await settle(() => !page().busy);
        final back = (await tester.runAsync(
          () => store.loadTracks(includeCovers: false),
        ))!;
        expect(back.where((t) => t.libraryHidden), isEmpty);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.runAsync(close);
      });
    }
  });
}

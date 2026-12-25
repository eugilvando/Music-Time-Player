import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/library/library_checkup.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/presentation/library_maintenance.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
}) => reviewLibrary((
  catalog: catalog,
  excluded: excluded,
  linked: linked,
  archived: archived,
));

void main() {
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
        await tester.pumpWidget(const SizedBox());
        await tester.runAsync(close);
      });
    }
  });
}

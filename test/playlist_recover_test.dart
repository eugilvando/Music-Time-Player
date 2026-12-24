import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/library/mix_exclusions.dart';
import 'package:music_time/library/playlist_maker.dart';
import 'package:music_time/persistence/backup_archive.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/persistence/playlist_songs.dart';
import 'package:music_time/presentation/auto_playlists.dart';
import 'package:music_time/presentation/playlist_automatic.dart';
import 'package:music_time/presentation/playlist_recover.dart';
import 'package:music_time/settings/app_settings.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'provider_auth_test.dart' show MemoryVault;

Track song(int i, {String type = 'mp3'}) => Track(
  id: 'onedrive:d:$type$i',
  title: 'Song $i',
  artist: 'Band',
  album: 'Record',
  trackNumber: i,
  driveId: 'd',
  itemId: '$type$i',
  sourceProvider: 'onedrive',
  sourcePath: '/drive/root:/Music',
  fileName: '0$i.$type',
  format: type.toUpperCase(),
);

void main() {
  late Directory dir;
  late LibraryStore from, to;
  final vault = MemoryVault();

  Future<void> begin() async {
    dir = await Directory.systemTemp.createTemp('mt-recover-');
    await Directory(p.join(dir.path, 'a')).create();
    from = await LibraryStore.open(p.join(dir.path, 'a', 'from.db'));
    to = await LibraryStore.open(p.join(dir.path, 'to.db'));
  }

  Future<void> end() async {
    await from.close();
    await to.close();
    await dir.delete(recursive: true);
  }

  Future<Map<String, dynamic>> archive() async {
    SharedPreferences.setMockInitialValues({});
    return BackupArchive.read(
      await BackupArchive.create(
        from,
        await SharedPreferences.getInstance(),
        vault,
        {'library', 'playlists', 'favorites'},
        app: '5.1.0',
      ),
    );
  }

  test('the playlists of a backup are read with the songs of today', () async {
    await begin();
    addTearDown(end);
    await from.addTracks([for (var i = 1; i <= 4; i++) song(i)]);
    await from.makePlaylistOf('Road', [
      for (final i in [3, 1, 2, 1]) song(i).id,
    ]);
    // One is the same file, one was converted and one is gone.
    await to.addTracks([song(1), song(2, type: 'opus')]);
    final lists = await BackupArchive.playlistsIn(to, await archive());
    expect(lists.single.name, 'Road');
    final places = lists.single.places;
    expect(
      [for (final place in places) place.id],
      [null, song(1).id, song(2, type: 'opus').id, song(1).id],
    );
    expect(places.first.row!['import_title'], 'Song 3');
    // Nothing was written.
    expect(await to.playlists(), isEmpty);
  });

  test('what is out of the mixes and the recipes go in the backup', () async {
    await begin();
    addTearDown(end);
    final songs = [for (var i = 1; i <= 3; i++) song(i)];
    await from.addTracks(songs);
    await to.addTracks(songs);
    await from.makePlaylistOf('Made', [
      songs.first.id,
    ], recipe: const PlaylistRecipe(from: MadeFrom.artist, values: ['Band']));
    await from.database.execute(MixExclusions.table);
    await from.database.insert('mix_exclusions', {
      'kind': 'artist',
      'key': 'band',
      'name': 'Band',
      'detail': '',
      'at': 5,
    });
    await BackupArchive.restore(
      to,
      await SharedPreferences.getInstance(),
      vault,
      await archive(),
      {'playlists', 'favorites'},
    );
    expect(
      (await to.database.query('mix_exclusions')).single['name'],
      'Band',
    );
    final recipes = await to.playlistRecipes();
    expect(recipes.keys.single, (await to.playlists()).single['id']);
  });

  Future<BuildContext> page(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(1440, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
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
    return context;
  }

  Future<void> turn(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 60));
    }
  }

  testWidgets('a playlist comes back over the one of today, with undo', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await begin();
      await to.addTracks([for (var i = 1; i <= 3; i++) song(i)]);
      await to.makePlaylistOf('Road', [song(3).id]);
    });
    addTearDown(() => tester.runAsync(end));
    final context = await page(tester);
    final lists = <SavedPlaylist>[
      (
        name: 'Road',
        places: [for (var i = 1; i <= 2; i++) (id: song(i).id, row: null)],
      ),
      (name: 'Gone', places: [(id: song(1).id, row: null)]),
    ];
    bool? changed;
    showRecoverPlaylist(
      context,
      store: to,
      lists: lists,
      at: DateTime(2026, 12, 20, 9),
      name: 'Road',
    ).then((value) => changed = value);
    await turn(tester);
    expect(find.text('2 músicas no backup, 1 hoje'), findsOneWidget);
    expect(find.text('Excluída'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('recover.replace')));
    await turn(tester);
    // Asked before replacing.
    expect(changed, isNull);
    await tester.tap(find.widgetWithText(FilledButton, 'Substituir').last);
    await turn(tester);
    expect(changed, isTrue);
    final id = (await tester.runAsync(to.playlists))!.single['id'] as int;
    expect(await tester.runAsync(() => to.playlistTrackIds(id)), [
      song(1).id,
      song(2).id,
    ]);

    // As another one, with a name of its own.
    changed = null;
    if (!context.mounted) return;
    showRecoverPlaylist(
      context,
      store: to,
      lists: lists,
      at: DateTime(2026, 12, 20, 9),
      name: 'Road',
    ).then((value) => changed = value);
    await turn(tester);
    await tester.tap(find.byKey(const ValueKey('recover.another')));
    await turn(tester);
    expect(changed, isTrue);
    expect(
      [
        for (final row in (await tester.runAsync(to.playlists))!) row['name'],
      ],
      containsAll(['Road', 'Road (backup)']),
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('an automatic playlist follows the library or is ordinary', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({autoPlaylistsKey: '[]'});
    late AppSettings settings;
    final tracks = [for (var i = 1; i <= 3; i++) song(i)];
    await tester.runAsync(() async {
      await begin();
      await to.addTracks(tracks);
      settings = AppSettings(await SharedPreferences.getInstance());
    });
    addTearDown(() => tester.runAsync(end));
    final context = await page(tester);
    AutomaticChoice? chosen;
    void open() => showAutomaticPlaylist(
      context,
      settings: settings,
      store: to,
      tracks: tracks,
    ).then((value) => chosen = value);

    open();
    await turn(tester);
    await tester.tap(find.byKey(const ValueKey('automatic.auto.never_played')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('automatic.create')));
    await turn(tester);
    expect((chosen! as AutomaticSaved).id, isNull);
    expect(loadSmartPlaylists(settings).single.id, 'auto.never_played');

    open();
    await turn(tester);
    await tester.tap(find.byKey(const ValueKey('automatic.auto.never_played')));
    await tester.tap(find.byType(Switch));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('automatic.create')));
    await turn(tester);
    final id = (chosen! as AutomaticSaved).id!;
    expect(
      await tester.runAsync(() => to.playlistTrackIds(id)),
      unorderedEquals([for (final t in tracks) t.id]),
    );

    open();
    await turn(tester);
    await tester.tap(find.byKey(const ValueKey('automatic.own')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('automatic.create')));
    await turn(tester);
    expect(chosen, isA<AutomaticRules>());
    await tester.pumpWidget(const SizedBox());
  });
}

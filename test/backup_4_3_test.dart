import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/persistence/auto_backup.dart';
import 'package:music_time/persistence/backup_archive.dart';
import 'package:music_time/persistence/backup_file.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/persistence/scrobble_archive.dart';
import 'package:music_time/presentation/backup_panel.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'provider_auth_test.dart' show MemoryVault;

Track song(int i, {String type = 'mp3', String? item}) => Track(
  id: 'onedrive:d:${item ?? '$type$i'}',
  title: 'Música $i',
  artist: 'Banda',
  album: 'Disco',
  trackNumber: i,
  driveId: 'd',
  itemId: item ?? '$type$i',
  sourceProvider: 'onedrive',
  sourcePath: '/drive/root:/Música',
  fileName: '0$i.$type',
  format: type.toUpperCase(),
);

void main() {
  late Directory dir;
  late LibraryStore from, to;
  final vault = MemoryVault();
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('mt-backup43-');
    await Directory(p.join(dir.path, 'a')).create();
    from = await LibraryStore.open(p.join(dir.path, 'a', 'from.db'));
    to = await LibraryStore.open(p.join(dir.path, 'to.db'));
  });
  tearDown(() async {
    await from.close();
    await to.close();
    await dir.delete(recursive: true);
  });
  Future<SharedPreferences> preferences(Map<String, Object> values) async {
    SharedPreferences.setMockInitialValues(values);
    return SharedPreferences.getInstance();
  }

  Future<Map<String, dynamic>> archive(
    SharedPreferences prefs,
    Set<String> sections,
  ) async => BackupArchive.read(
    await BackupArchive.create(from, prefs, vault, sections, app: '4.3.0'),
  );
  Future<Map<String, List<String>>> playlists(LibraryStore store) async => {
    for (final row in await store.playlists())
      row['name'] as String: await store.playlistTrackIds(row['id'] as int),
  };

  test('a preference that is not understood does not stop the backup', () async {
    final prefs = await preferences({
      'visual.style': 'vinyl',
      // Values left by another version, of a type that is no longer valid.
      'visual.smart_flow': 'yes',
      'visual.home_modes': 'not json',
      'lastfm.sync_favorites': true,
      'listenbrainz.recommendations': true,
    });
    final data = await archive(prefs, {'preferences', 'providers'});
    expect(data['document']['preferences'], {'visual.style': 'vinyl'});
    await prefs.clear();
    // Switches of the integrations that used to be left out.
    await BackupArchive.restore(to, prefs, vault, data, {'providers'});
    expect(prefs.getBool('lastfm.sync_favorites'), isTrue);
    expect(prefs.getBool('listenbrainz.recommendations'), isTrue);
    // And one from a newer version is skipped, not refused.
    (data['document']['preferences'] as Map)['visual.dock_blur'] = 'soft';
    final file = File(p.join(dir.path, 'newer.json'));
    await file.writeAsString(
      jsonEncode({
        'format': 'music_time_archive',
        'version': 2,
        'sections': ['preferences'],
        'document': data['document'],
        'providers': <String, Object>{},
        'secrets': <String, String>{},
      }),
    );
    final newer = await BackupFile.read(file);
    expect(newer['skipped'], 1);
    await prefs.clear();
    final report = RestoreReport();
    await BackupArchive.restore(to, prefs, vault, newer, {
      'preferences',
    }, report: report);
    expect(prefs.getString('visual.style'), 'vinyl');
    expect(report.skippedPreferences, 1);
  });

  test('the plays read from the services come back with the history', () async {
    final prefs = await preferences({});
    final plays = ScrobbleArchive(from.database);
    await plays.save('listenbrainz', 'gil', (from: 100, until: 900), [
      Scrobble(
        'Música',
        'Banda',
        'Disco',
        DateTime.fromMillisecondsSinceEpoch(500 * 1000, isUtc: true),
      ),
    ]);
    final data = await archive(prefs, {'history'});
    expect(BackupSummary.of(data).counts['history'], 1);
    final report = RestoreReport();
    await BackupArchive.restore(to, prefs, vault, data, {
      'history',
    }, report: report);
    expect(report.scrobbles, 1);
    final restored = ScrobbleArchive(to.database);
    expect(
      (await restored.plays('listenbrainz', 'gil', 0, 1000)).single.title,
      'Música',
    );
    // Nothing of that period is asked for again.
    expect(await restored.gaps('listenbrainz', 'gil', 100, 900), isEmpty);
    // Restoring twice adds nothing.
    final again = RestoreReport();
    await BackupArchive.restore(to, prefs, vault, data, {
      'history',
    }, report: again);
    expect(again.scrobbles, 0);
  });

  test('equal playlists are not repeated and different ones keep both', () async {
    final prefs = await preferences({
      'collections.smart_playlists': jsonEncode([
        {'id': 's1', 'name': 'Rock'},
        {'id': 's2', 'name': 'Anos 90'},
      ]),
    });
    for (final store in [from, to]) {
      await store.addTracks([song(1), song(2)]);
      await store.importPlaylist('Igual', [song(1).id, song(2).id]);
    }
    await from.importPlaylist('Festa', [song(1).id]);
    await to.importPlaylist('Festa', [song(2).id]);
    await from.importPlaylist('Só no backup', [song(2).id, song(2).id]);
    final data = await archive(prefs, {'playlists'});
    await prefs.setString(
      'collections.smart_playlists',
      jsonEncode([
        {'id': 's1', 'name': 'Rock editado'},
      ]),
    );
    final report = RestoreReport();
    for (var i = 0; i < 2; i++) {
      await BackupArchive.restore(to, prefs, vault, data, {
        'playlists',
      }, report: i == 0 ? report : null);
      if (i == 0) {
        expect((report.playlistsAdded, report.playlistsKept), (2, 1));
      }
    }
    final lists = await playlists(to);
    expect(lists['Igual'], [song(1).id, song(2).id]);
    expect(lists['Festa'], [song(2).id]);
    expect(lists['Festa (backup)'], [song(1).id]);
    expect(lists['Só no backup'], [song(2).id, song(2).id]);
    final smart = jsonDecode(prefs.getString('collections.smart_playlists')!);
    expect([for (final s in smart as List) s['name']], [
      'Rock editado',
      'Anos 90',
    ]);
  });

  test('a backup from before the conversion finds the new files', () async {
    final prefs = await preferences({});
    await from.addTracks([song(1), song(2)]);
    await from.setUserMetadata([song(1).id], {'genre': 'Rock'});
    await from.importPlaylist('Viagem', [song(2).id, song(1).id]);
    await from.recordHistory(
      song(1).id,
      DateTime.utc(2026, 5),
      const Duration(minutes: 3),
    );
    final data = await archive(prefs, {'library', 'playlists', 'history'});
    final now = [song(1, type: 'opus'), song(2, type: 'opus')];
    await to.addTracks(now);
    final report = RestoreReport();
    await BackupArchive.restore(to, prefs, vault, data, {
      'library',
      'playlists',
      'history',
    }, report: report);
    expect((report.tracksAdded, report.tracksUpdated, report.missing), (0, 2, 0));
    expect((await playlists(to))['Viagem'], [now[1].id, now[0].id]);
    final track = (await to.loadTracks()).firstWhere((t) => t.id == now[0].id);
    // The edit of the person comes back; the file stays the one of now.
    expect(track.genre, 'Rock');
    expect((track.fileName, track.itemId, track.format), (
      '01.opus',
      'opus1',
      'OPUS',
    ));
    expect((await to.listeningStats())[now[0].id]!['play_count'], 1);
  });

  test('the summary says what is inside before restoring', () async {
    final prefs = await preferences({
      'collections.favorites': ['artist:Banda'],
    });
    await from.addTracks([song(1), song(2)]);
    await from.importPlaylist('Uma', [song(1).id]);
    await from.setFavorite(song(1).id, true);
    final file = File(p.join(dir.path, 'x.mtbackup'));
    await BackupFile.write(
      file,
      from,
      prefs,
      vault,
      AutoBackup.sections,
      app: '4.3.0',
    );
    final summary = BackupSummary.of(await BackupFile.read(file));
    expect(summary.app, '4.3.0');
    expect(summary.createdAt!.difference(DateTime.now()).inMinutes.abs(), 0);
    expect(summary.counts['library'], 2);
    expect(summary.counts['playlists'], 1);
    expect(summary.counts['favorites'], 2);
  });

  test('pictures of artists travel with the covers', () async {
    final prefs = await preferences({});
    await from.addTracks([song(1)]);
    final name = '${'a' * 64}.jpg';
    final custom = Directory(p.join(dir.path, 'artist-custom'));
    await custom.create();
    await File(p.join(custom.path, name)).writeAsBytes([1, 2, 3]);
    await File(p.join(custom.path, 'other.txt')).writeAsString('x');
    final images = await artistImagesFor(dir);
    expect(images.keys, [name]);
    final file = File(p.join(dir.path, 'covers.mtbackup'));
    await BackupFile.write(
      file,
      from,
      prefs,
      vault,
      {'library', 'artwork'},
      artistImages: images,
    );
    final written = <String, Uint8List>{};
    await BackupArchive.restore(
      to,
      prefs,
      vault,
      await BackupFile.read(file),
      {'library', 'artwork'},
      onArtistImage: (name, bytes) async => written[name] = bytes,
    );
    expect(written[name], [1, 2, 3]);
  });

  test('automatic backups follow the calendar and keep the newest', () async {
    final prefs = await preferences({});
    await from.addTracks([song(1)]);
    var now = DateTime(2026, 12, 1, 10), idle = false;
    final backup = AutoBackup(
      store: from,
      preferences: prefs,
      vault: vault,
      canRun: () => idle,
      now: () => now,
    );
    addTearDown(backup.dispose);
    expect(await backup.tick(), isFalse);
    idle = true;
    expect(await backup.tick(), isTrue);
    expect(await backup.tick(), isFalse);
    now = now.add(const Duration(days: 6));
    expect(backup.due, isFalse);
    await backup.choose(every: 'day', keep: 3);
    expect(backup.due, isTrue);
    // A file of the person in the same folder is never removed.
    final mine = File(p.join(backup.folder.path, 'Meu backup.mtbackup'));
    await mine.writeAsString('x');
    expect(await backup.make(safety: true), isNotNull);
    for (var i = 0; i < 5; i++) {
      now = now.add(const Duration(days: 1));
      expect(await backup.tick(), isTrue);
    }
    final kept = await backup.kept();
    expect(kept.where((b) => !b.safety), hasLength(3));
    expect(kept.where((b) => b.safety), hasLength(1));
    expect(kept.first.at, now);
    expect(await mine.exists(), isTrue);
    expect(
      (await BackupFile.read(kept.first.file))['document']['tables']['tracks'],
      hasLength(1),
    );
    await backup.choose(every: 'off');
    now = now.add(const Duration(days: 90));
    expect(await backup.tick(), isFalse);
    // A folder that cannot be used is reported, and the last ones stay.
    await backup.choose(folder: p.join(mine.path, 'inside a file'));
    expect(await backup.make(), isNull);
    expect(backup.error, isNotNull);
    expect(await backup.kept(), hasLength(4));
  });

  testWidgets('the panel makes a backup and offers to restore it', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(900, 1200);
    addTearDown(tester.view.reset);
    final prefs = (await tester.runAsync(() => preferences({})))!;
    await tester.runAsync(() => from.addTracks([song(1)]));
    final backup = AutoBackup(store: from, preferences: prefs, vault: vault);
    File? chosen;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: BackupPanel(
              backup: backup,
              onRestore: (file) async => chosen = file,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Toda semana'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('backup.now')));
    for (var i = 0; i < 150 && find.text('Restaurar').evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump(const Duration(milliseconds: 40));
    }
    expect(backup.error, isNull);
    expect(find.text('Backups guardados'), findsOneWidget);
    await tester.tap(find.text('Restaurar'));
    await tester.pump();
    expect(chosen, isNotNull);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    backup.dispose();
  });
}

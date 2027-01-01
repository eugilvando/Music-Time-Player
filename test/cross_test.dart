import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/persistence/backup_archive.dart';
import 'package:music_time/persistence/backup_file.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'provider_auth_test.dart' show MemoryVault;

class NoVault extends MemoryVault {
  @override
  Future<String?> read(String key) async => null;
  @override
  Future<void> write(String key, String value) async => throw StateError('-34018');
}

const sections = {'library', 'playlists', 'favorites', 'history', 'providers', 'credentials', 'artwork'};
const password = 'uma senha comprida';

void main() {
  final file = File(Platform.environment['CROSS_FILE']!);
  final write = Platform.environment['CROSS'] == 'write';
  test('write on ${Platform.operatingSystem}', skip: !write, () async {
    SharedPreferences.setMockInitialValues({'lastfm.scrobbling': true});
    final folder = await Directory.systemTemp.createTemp('Músicas ção ');
    final store = await LibraryStore.open('${folder.path}/from.db');
    await store.addTracks([
      for (var i = 0; i < 300; i++)
        Track(id: 'local:$i', title: 'Canção $i', artist: 'Banda', album: 'Ação', localPath: '${folder.path}\\$i.mp3', fileName: '$i.mp3'),
      for (var i = 0; i < 300; i++)
        Track(id: 'onedrive:d:$i', title: 'Nuvem $i', artist: 'Banda', album: 'Disco', driveId: 'd', itemId: '$i', sourceProvider: 'onedrive', sourcePath: '/drive/root:/Música', fileName: '$i.mp3'),
    ]);
    await store.importPlaylist('Mistura', ['local:1', 'onedrive:d:1', 'local:2']);
    for (var i = 0; i < 50; i++) {
      await store.recordHistory('onedrive:d:$i', DateTime.utc(2026, 5, 1, i % 24, i), const Duration(minutes: 3));
    }
    await store.setFavorite('onedrive:d:3', true);
    final vault = MemoryVault();
    await vault.write('lastfm.session', 'x');
    final sections = {'library', 'playlists', 'favorites', 'history', 'providers', 'credentials'};
    await BackupFile.write(file, store, await SharedPreferences.getInstance(), vault, sections, password: password);
    print('CROSS wrote ${await file.length()} bytes on ${Platform.operatingSystem}');
    await store.close();
  });
  for (final refuses in [false, true]) {
    test('restore, vault refuses: $refuses', skip: write, () async {
      SharedPreferences.setMockInitialValues({});
      final store = await LibraryStore.open(':memory:');
      final where = 'CROSS ${Platform.environment['CROSS_VERSION']} on ${Platform.operatingSystem}, passwords ${refuses ? 'refused' : 'kept'}';
      try {
        final archive = await BackupFile.read(file, password: password);
        await BackupArchive.restore(store, await SharedPreferences.getInstance(), refuses ? NoVault() : MemoryVault(), archive, sections.difference({'artwork'}));
        Future<Object?> count(String table) async => (await store.database.rawQuery('SELECT COUNT(*) AS n FROM $table')).single['n'];
        print('$where: RESTORED tracks ${await count('tracks')} playlists ${await count('playlists')} entries ${await count('playlist_entries')} history ${await count('history')} favorites ${await count('favorites')}');
      } catch (e) {
        final tracks = (await store.database.rawQuery('SELECT COUNT(*) AS n FROM tracks')).single['n'];
        print('$where: FAILED $e, tracks $tracks');
      }
      await store.close();
    });
  }
}

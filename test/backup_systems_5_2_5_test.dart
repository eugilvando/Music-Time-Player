import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/persistence/backup_archive.dart';
import 'package:music_time/persistence/backup_file.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'provider_auth_test.dart' show MemoryVault;

/// Linux without a place for passwords, or a Mac that refuses the app.
class NoVault extends MemoryVault {
  int asked = 0;
  @override
  Future<String?> read(String key) async => throw StateError('no keyring');
  @override
  Future<void> write(String key, String value) async {
    asked++;
    throw StateError('no keyring');
  }
}

Track local(int i, String folder) => Track(
  id: 'local:$folder$i',
  title: 'Canção $i',
  artist: 'Banda',
  album: 'Ação',
  trackNumber: i,
  localPath: '$folder$i.mp3',
  fileName: '$i.mp3',
);
Track cloud(int i) => Track(
  id: 'onedrive:d:$i',
  title: 'Nuvem $i',
  artist: 'Banda',
  album: 'Disco',
  trackNumber: i,
  driveId: 'd',
  itemId: '$i',
  sourceProvider: 'onedrive',
  sourcePath: '/drive/root:/Música',
  fileName: '$i.mp3',
);

void main() {
  late Directory dir;
  late LibraryStore from, to;
  const windows = r'D:\Músicas\', here = '/home/gil/Músicas/';
  const everything = {
    'library', 'playlists', 'favorites', 'history', 'providers', //
    'credentials',
  };
  setUp(() async {
    BackupArchive.windows = false;
    dir = await Directory.systemTemp.createTemp('mt-backup525-');
    from = await LibraryStore.open(p.join(dir.path, 'from.db'));
    to = await LibraryStore.open(p.join(dir.path, 'to.db'));
  });
  tearDown(() async {
    BackupArchive.windows = Platform.isWindows;
    await from.close();
    await to.close();
    await dir.delete(recursive: true);
  });

  Future<(Map<String, dynamic>, SharedPreferences)> backup() async {
    SharedPreferences.setMockInitialValues({
      'lastfm.scrobbling': true,
      'microsoft.client_id': '11111111-1111-1111-1111-111111111111',
    });
    final prefs = await SharedPreferences.getInstance();
    final vault = MemoryVault();
    for (final key in ['lastfm.session', 'listenbrainz.session']) {
      await vault.write(key, 'secret of $key');
    }
    await from.addTracks([local(1, windows), local(2, windows), cloud(3)]);
    await from.importPlaylist('Mistura', [
      local(1, windows).id,
      cloud(3).id,
      local(2, windows).id,
    ]);
    for (final track in [local(1, windows), cloud(3)]) {
      await from.recordHistory(
        track.id,
        DateTime.utc(2026, 5),
        const Duration(minutes: 3),
      );
    }
    final file = File(p.join(dir.path, 'Cópia do Windows.mtbackup'));
    await BackupFile.write(
      file,
      from,
      prefs,
      vault,
      everything,
      password: 'uma senha comprida',
    );
    final archive = await BackupFile.read(file, password: 'uma senha comprida');
    await prefs.clear();
    return (archive, prefs);
  }

  test('no place for passwords does not stop the rest', () async {
    final (archive, prefs) = await backup();
    final vault = NoVault(), report = RestoreReport();
    await BackupArchive.restore(
      to,
      prefs,
      vault,
      archive,
      everything,
      report: report,
    );
    expect(report.lostSecrets, 2);
    expect(vault.asked, 2);
    expect(await to.playlists(), hasLength(1));
    expect(prefs.getBool('lastfm.scrobbling'), isTrue);
  });

  test('folders of Windows wait for their folder here', () async {
    final (archive, prefs) = await backup();
    final first = RestoreReport();
    final vault = MemoryVault();
    await BackupArchive.restore(
      to,
      prefs,
      vault,
      archive,
      everything,
      report: first,
    );
    expect((first.tracksAdded, first.elsewhere, first.lostSecrets), (1, 2, 0));
    expect(await vault.read('lastfm.session'), 'secret of lastfm.session');
    expect([for (final t in await to.loadTracks()) t.id], [cloud(3).id]);
    final list = (await to.playlists()).single['id'] as int;
    expect(await to.playlistTrackIds(list), [cloud(3).id]);

    // The folder is added here, and the same backup restored again.
    await to.addTracks([local(1, here), local(2, here)]);
    final again = RestoreReport();
    await BackupArchive.restore(
      to,
      prefs,
      vault,
      archive,
      everything,
      report: again,
    );
    expect((again.tracksAdded, again.elsewhere), (0, 0));
    expect(await to.playlists(), hasLength(1));
    expect(await to.playlistTrackIds(list), [
      local(1, here).id,
      cloud(3).id,
      local(2, here).id,
    ]);
    expect(
      [for (final t in await to.loadTracks()) ?t.localPath],
      unorderedEquals([local(1, here).localPath, local(2, here).localPath]),
    );
    expect(again.plays, 1);
  });
}

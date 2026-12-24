// What only 5.1 has: a source out of the air must cost nothing.
import 'dart:async';

import 'package:music_time/domain/track.dart';
import 'package:music_time/library/play_history.dart';
import 'package:music_time/persistence/scrobble_archive.dart';
import 'package:music_time/offline/download_manager.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/presentation/navigation.dart';
import 'package:music_time/sources/source_health.dart';

import 'memory_check.dart';

Future<void> check51(dynamic library) async {
  final tracks = List<Track>.of(library.tracks as List<Track>);
  final store = library.widget.store as LibraryStore;
  final downloads = library.downloads as DownloadManager;
  var there = false, asked = 0;
  final health = SourceHealth((_) async {
    asked++;
    // As a server that does not answer.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    return there;
  });
  SourceHealth.shared = health;
  downloads.health = health;
  health.addListener(() {});
  library.widget.onNavigate(AppSection.songs);
  await wait(4);
  await measure('songs, everything answers', 10);
  await during('choose 3000 songs to download', () async {
    await store.selectOffline('album:probe', tracks.sublist(0, 3000));
  });
  await during('a source goes down', () => health.confirm('onedrive'));
  await during('pass over 3000 waiting downloads', downloads.process);
  await during('what the app does when it goes down', () async {
    await library.sourceDown('onedrive');
  });
  asked = 0;
  await measure('songs, source down, with its checks', 100);
  write('  asked $asked times in 100 s');
  await scroll('songs with the source down');
  for (final section in [AppSection.home, AppSection.albums, AppSection.artists]) {
    await visit(library, section, 'with the source down');
  }
  // A server that comes and goes for a minute.
  asked = 0;
  await during('a source that drops and returns 30 times', () async {
    for (var i = 0; i < 30; i++) {
      there = false;
      await health.confirm('onedrive');
      await Future<void>.delayed(const Duration(milliseconds: 500));
      health.succeeded('onedrive');
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
  });
  write('  asked $asked times, steady ${health.steady('onedrive')}');
  await store.database.delete('offline_tasks').catchError((Object _) => 0);
  downloads.health = null;
  SourceHealth.shared = null;
  health.dispose();
  await measure('after the source', 10);
}

/// Fifty plays more, after the hundred thousand of [checkNew].
Future<void> checkPlays(dynamic library) async {
  final store = library.widget.store as LibraryStore;
  final tracks = List<Track>.of(library.tracks as List<Track>);
  final history = PlayHistory(store, library: () => tracks, enabled: () => true);
  await history.fold();
  final archive = ScrobbleArchive(store.database);
  final now = DateTime.now().toUtc();
  final from = now.subtract(const Duration(hours: 40));
  int at(DateTime time) => time.millisecondsSinceEpoch ~/ 1000;
  final kept = await archive.plays('listenbrainz', 'probe', at(from), at(now));
  await archive.save('listenbrainz', 'probe', (from: at(from), until: at(now)), [
    ...kept,
    for (var i = 0; i < 50; i++)
      Scrobble(
        'Música inventada número ${i * 311}',
        'Artista Fictício ${i * 311 ~/ 36}',
        'Álbum inventado ${i * 311 ~/ 12}',
        from.add(Duration(minutes: 20 + i * 41)),
        duration: const Duration(seconds: 200),
      ),
  ]);
  await during('50 plays more', history.fold);
  write('  ${history.worked}');
  await store.database.execute('UPDATE catalog_version SET n=n+1');
  await during('the library changed, the same names', history.fold);
  write('  ${history.worked}');
  history.dispose();
}

// What only 5.1 has: a source out of the air must cost nothing.
import 'dart:async';

import 'package:music_time/domain/track.dart';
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

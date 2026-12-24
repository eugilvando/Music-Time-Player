// What only 5.0.1 has. See memory_check.dart.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:music_time/application/past_queues.dart';
import 'package:music_time/application/player_controller.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/library/play_history.dart';
import 'package:music_time/library/playlist_open.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/presentation/navigation.dart';

import 'bench.dart';
import 'cpu.dart';
import 'memory_check.dart';

Future<void> checkNew(dynamic library) async {
  final tracks = List<Track>.of(library.tracks as List<Track>);
  final past = library.pastQueues as PastQueues;
  final player = library.controller as PlayerController;
  final store = library.widget.store as LibraryStore;
  final wav = Platform.environment['MEMORY_CHECK_WAV']!;
  final songs = [
    for (var i = 0; i < 12; i++)
      Track(id: 'other$i', title: 'Other $i', artist: 'Probe', localPath: wav, duration: const Duration(minutes: 20)),
  ];
  Future<void> until(bool Function() ready) async {
    for (var i = 0; i < 2000 && !ready(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    if (!ready()) write('  NOT READY after 10 s');
  }

  // The whole library in the queue, changed for a list by mistake.
  await player.playQueue(tracks, 5000, title: 'Whole library');
  await wait(6);
  past.items = const [];
  await store.database.delete('past_queues');
  await during('leave a queue of ${tracks.length}', () async {
    await player.playQueue(songs, 0, title: 'By mistake');
    await until(() => past.items.isNotEmpty);
  });
  await wait(2);
  await during('resume a queue of ${tracks.length}', () async {
    await past.resume(past.items.first);
    await until(() => player.queue.length == tracks.length);
  });
  write('  back at ${player.queueIndex} of ${player.queue.length}, title ${player.queueTitle}');
  await wait(3);

  // A common one.
  await player.playQueue(tracks.sublist(100, 180), 20, title: 'Playlist');
  await wait(3);
  await during('leave a queue of 80', () async {
    final before = past.items.length;
    await player.playQueue(songs, 0, title: 'By mistake');
    await until(() => past.items.any((q) => q.name == 'Playlist') || past.items.length > before);
  });
  await wait(2);
  await during('resume a queue of 80 to its sound', () async {
    // Songs that exist, to hear it.
    await player.playQueue(songs, 4, title: 'Heard');
    await until(() => player.playing && player.position > const Duration(milliseconds: 300));
    await player.playQueue(tracks.sublist(0, 10), 1, title: 'Another');
    await until(() => past.items.any((q) => q.name == 'Heard'));
    final item = past.items.firstWhere((q) => q.name == 'Heard');
    final clock = Stopwatch()..start();
    await past.resume(item);
    await until(() => player.playing && player.position > Duration.zero);
    write('  resumed with sound in ${clock.elapsedMilliseconds} ms');
  });

  // Twenty of the biggest there can be.
  await during('twenty queues of ${tracks.length}', () async {
    for (var i = 0; i < 20; i++) {
      final other = [...tracks.skip(i * 7 + 1), tracks[i]]..removeLast();
      player.onLeft!(
        LeftQueue(tracks: other, index: 9000 + i, position: const Duration(minutes: 1), finished: false, title: 'Big $i'),
      );
      await until(() => past.items.any((q) => q.name == 'Big $i'));
    }
  });
  final size = (await store.database.rawQuery('SELECT COUNT(*) n, SUM(LENGTH(tracks)) b FROM past_queues')).first;
  write('  kept ${size['n']}, ${((size['b'] as int) / 1048576).toStringAsFixed(1)} MB in the database');
  await during('read the list of queues', past.load);
  await measure('with twenty big queues', 5);
  await visit(library, AppSection.songs, 'before');
  await visit(library, AppSection.home, 'with Continue listening');
  await scroll('home with Continue listening');
  await during('remove all and undo', () async {
    final back = await past.remove(past.items);
    await back();
  });
  await past.remove(past.items);

  // An album drawn again and again.
  library.widget.onNavigate(AppSection.discover);
  await wait(6);
  final discover = stateNamed('DiscoverPage');
  if (discover != null) {
    await during('draw another album, 20 times', () async {
      for (var i = 0; i < 20; i++) {
        await discover.draw();
        await Future<void>.delayed(const Duration(milliseconds: 450));
      }
    });
  }

  // A playlist file of 5,000 songs, some of them not here.
  final file = File('${Directory.systemTemp.path}/probe.m3u8');
  await file.writeAsString([
    '#EXTM3U',
    for (var i = 0; i < 5000; i++) ...[
      '#EXTINF:200,Artista Fictício ${(i * 5) ~/ 36} - Música inventada número ${i * 5}',
      i % 10 == 9
          ? 'C:/nowhere/$i.mp3'
          : '/Músicas/Artista Fictício ${(i * 5) ~/ 36}/Álbum inventado ${(i * 5) ~/ 12}/${(i * 5) % 12 + 1} - Música inventada número ${i * 5}.flac',
    ],
  ].join('\n'));
  final read = await during('open a playlist file of 5000', () => readPlaylistFile(store, file.path, tracks));
  write('  ${read.songs.length} songs, ${read.missing} missing');

  await seedOutside(store);
  final db = store.database;
  final history = PlayHistory(store, library: () => tracks, enabled: () => true);
  await during('put 100000 plays of other players together', history.fold);
  final rows = await db.rawQuery("SELECT COUNT(*) n, SUM(track_id<>'') m FROM outside_plays");
  write('  ${rows.first['n']} plays, ${rows.first['m']} recognized');
  await during('the same again, nothing new', history.fold);
  for (final section in [AppSection.home, AppSection.history, AppSection.insights, AppSection.discover]) {
    await visit(library, section, 'with 140000 plays');
  }
  history.dispose();
  await measure('at the end', 10);
}

Future<void> seedOutside(LibraryStore store) async {
  // The plays of years in other players.
  final db = store.database;
  final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  await db.transaction((txn) async {
    for (final statement in const [
      'CREATE TABLE IF NOT EXISTS scrobble_archive(source TEXT NOT NULL,user TEXT NOT NULL,at INTEGER NOT NULL,artist TEXT NOT NULL,title TEXT NOT NULL,album TEXT NOT NULL,duration_ms INTEGER NOT NULL DEFAULT 0,mapped_title TEXT NOT NULL DEFAULT \'\',mapped_artist TEXT NOT NULL DEFAULT \'\',PRIMARY KEY(source,user,at,artist,title)) WITHOUT ROWID',
      'CREATE TABLE IF NOT EXISTS scrobble_ranges(source TEXT NOT NULL,user TEXT NOT NULL,start INTEGER NOT NULL,stop INTEGER NOT NULL,PRIMARY KEY(source,user,start))',
    ]) {
      await txn.execute(statement);
    }
    var batch = txn.batch();
    for (var i = 0; i < 100000; i++) {
      final n = (i * 7919) % 28000;
      final own = i % 5 != 0;
      batch.insert('scrobble_archive', {
        'source': 'listenbrainz',
        'user': 'probe',
        'at': now - 90000 - i * 900,
        'artist': own ? 'Artista Fictício ${n ~/ 36}' : 'Fora $n',
        'title': own ? 'Música inventada número $n' : 'Outra $n',
        'album': own ? 'Álbum inventado ${n ~/ 12}' : '',
        'duration_ms': 200000,
      });
      if (i % 5000 == 4999) {
        await batch.commit(noResult: true);
        batch = txn.batch();
      }
    }
    await txn.insert('scrobble_ranges', {
      'source': 'listenbrainz',
      'user': 'probe',
      'start': now - 100000 * 900 - 100000,
      'stop': now - 80000,
    });
  });
}

Future<void> profileNew(dynamic library) async {
  for (final section in [
    AppSection.home,
    AppSection.artists,
    AppSection.insights,
    AppSection.favorites,
  ]) {
    await profile(section.name, () => visit(library, section, 'profiled'));
    await wait(2);
  }
  final store = library.widget.store as LibraryStore;
  final tracks = List<Track>.of(library.tracks as List<Track>);
  await seedOutside(store);
  final history = PlayHistory(store, library: () => tracks, enabled: () => true);
  await during('put 100000 plays together', history.fold);
  library.setState(() {});
  await visit(library, AppSection.home, 'before');
  await profile('insights with 140000 plays', () => visit(library, AppSection.insights, 'with 140000 plays'));
  history.dispose();
}

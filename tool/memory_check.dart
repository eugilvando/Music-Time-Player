// Memory and idle check with a fictional library of 28,000 cloud tracks.
// A separate entry point (flutter build windows --profile -t tool/memory_check.dart),
// so nothing of it is part of the app. See .github/workflows/memory-check.yml.
//
// It reads the state of the library screen dynamically: names used here must
// follow the ones in lib/presentation/library_screen.dart.
import 'dart:async';
import 'dart:convert';
import 'dart:ffi' hide Size;
import 'dart:io';
import 'dart:ui' show FrameTiming;

import 'package:ffi/ffi.dart';
import 'package:flutter/material.dart';
import 'package:music_time/main.dart' as app;
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/platform/background_mode.dart';
import 'package:music_time/presentation/navigation.dart';
import 'package:path/path.dart' as path;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart';

final _log = File(Platform.environment['MEMORY_CHECK_LOG']!);
void write(String line) =>
    _log.writeAsStringSync('$line\n', mode: FileMode.append, flush: true);

final _kernel = DynamicLibrary.open('kernel32.dll');
final _process = _kernel.lookupFunction<IntPtr Function(), int Function()>(
  'GetCurrentProcess',
);
final _memory = _kernel
    .lookupFunction<
      Int32 Function(IntPtr, Pointer<Uint8>, Uint32),
      int Function(int, Pointer<Uint8>, int)
    >('K32GetProcessMemoryInfo');
final _times = _kernel
    .lookupFunction<
      Int32 Function(
        IntPtr,
        Pointer<Uint64>,
        Pointer<Uint64>,
        Pointer<Uint64>,
        Pointer<Uint64>,
      ),
      int Function(
        int,
        Pointer<Uint64>,
        Pointer<Uint64>,
        Pointer<Uint64>,
        Pointer<Uint64>,
      )
    >('GetProcessTimes');

int get workingSet {
  final data = calloc<Uint8>(80);
  data.cast<Uint32>().value = 80;
  _memory(_process(), data, 80);
  final result = (data.cast<Uint64>() + 2).value ~/ (1024 * 1024);
  calloc.free(data);
  return result;
}

double get cpuSeconds {
  final data = calloc<Uint64>(4);
  _times(_process(), data, data + 1, data + 2, data + 3);
  final result = (data[2] + data[3]) / 1e7;
  calloc.free(data);
  return result;
}

int frames = 0;
Future<void> wait(int seconds) =>
    Future<void>.delayed(Duration(seconds: seconds));

Future<({int memory, double frames, double cpu})> measure(
  String stage, [
  int seconds = 15,
]) async {
  final startFrames = frames, startCpu = cpuSeconds;
  await wait(seconds);
  final result = (
    memory: workingSet,
    frames: (frames - startFrames) / seconds,
    cpu: (cpuSeconds - startCpu) / seconds * 100,
  );
  final images = PaintingBinding.instance.imageCache;
  write(
    '$stage: ${result.memory} MB, ${result.frames.toStringAsFixed(1)} frames/s, CPU ${result.cpu.toStringAsFixed(1)}% of a core, images ${images.currentSize} (${images.currentSizeBytes ~/ (1024 * 1024)} MB)',
  );
  return result;
}

dynamic stateNamed(String name) {
  dynamic found;
  void visit(Element element) {
    if (found != null) return;
    if (element is StatefulElement &&
        element.widget.runtimeType.toString() == name) {
      found = element.state;
      return;
    }
    element.visitChildElements(visit);
  }

  WidgetsBinding.instance.rootElement?.visitChildElements(visit);
  return found;
}

ScrollPosition? longestList() {
  ScrollPosition? best;
  void visit(Element element) {
    if (element is StatefulElement && element.state is ScrollableState) {
      final position = (element.state as ScrollableState).position;
      if (position.hasContentDimensions &&
          position.axis == Axis.vertical &&
          (best == null || position.maxScrollExtent > best!.maxScrollExtent)) {
        best = position;
      }
    }
    element.visitChildElements(visit);
  }

  WidgetsBinding.instance.rootElement?.visitChildElements(visit);
  return best;
}

Future<void> browse(dynamic library, AppSection section, int pages) async {
  library.widget.onNavigate(section);
  await wait(7);
  for (var i = 0; i < pages; i++) {
    final list = longestList();
    if (list == null) return;
    list.jumpTo(
      (list.pixels + list.viewportDimension * .8).clamp(
        0,
        list.maxScrollExtent,
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 450));
  }
}

/// Whether something under the page still says that it is loading.
bool stillLoading() {
  var found = false;
  void visit(Element element) {
    if (found) return;
    final widget = element.widget;
    if (widget is Offstage && widget.offstage) return;
    if (widget is ProgressIndicator && widget.value == null ||
        const {'HomeSkeleton', 'GroupsSkeleton', 'PageWait', 'PageBusy'}.contains(
          widget.runtimeType.toString(),
        )) {
      found = true;
      return;
    }
    element.visitChildElements(visit);
  }

  WidgetsBinding.instance.rootElement?.visitChildElements(visit);
  return found;
}

/// How long each page takes until nothing in it is loading, twice.
Future<void> opening(dynamic library) async {
  var longest = 0;
  void timings(List<FrameTiming> list) {
    for (final frame in list) {
      final took = frame.totalSpan.inMilliseconds;
      if (took > longest) longest = took;
    }
  }

  WidgetsBinding.instance.addTimingsCallback(timings);
  for (final visit in ['first', 'second']) {
    for (final section in [
      AppSection.insights,
      AppSection.songs,
      AppSection.discover,
      AppSection.history,
      AppSection.playlists,
      AppSection.folders,
      AppSection.years,
      AppSection.genres,
      AppSection.artists,
      AppSection.albums,
      AppSection.favorites,
      AppSection.library,
      AppSection.downloads,
      AppSection.home,
    ]) {
      longest = 0;
      final clock = Stopwatch()..start();
      library.widget.onNavigate(section);
      await WidgetsBinding.instance.endOfFrame;
      await WidgetsBinding.instance.endOfFrame;
      var calm = 0, ready = -1;
      while (clock.elapsedMilliseconds < 20000 && calm < 6) {
        if (stillLoading()) {
          calm = 0;
        } else if (++calm == 1) {
          ready = clock.elapsedMilliseconds;
        }
        await WidgetsBinding.instance.endOfFrame;
      }
      // Far enough from the next one: what a page leaves working would count
      // as time of the page after it.
      await wait(4);
      write(
        'open $visit ${section.name}: ${calm < 6 ? 'never' : '$ready ms'}, longest frame $longest ms',
      );
    }
  }
  WidgetsBinding.instance.removeTimingsCallback(timings);
}

Future<void> check() async {
  final failures = <String>[];
  void expect(bool ok, String message) {
    write('${ok ? 'ok' : 'FAIL'}: $message');
    if (!ok) failures.add(message);
  }

  try {
    WidgetsBinding.instance.addPersistentFrameCallback((_) => frames++);
    // The validation profile first changes styles and hides the window.
    await wait(45);
    final dynamic library = stateNamed('LibraryScreen');
    write('tracks: ${library.tracks.length}');
    await opening(library);
    library.widget.onNavigate(AppSection.nowPlaying);
    await wait(3);
    // The heaviest look: background with the colors of the cover, and the
    // transparent bars, which are on by default.
    await library.widget.settings.updateVisual('background', 'cover');
    await measure('Now playing');
    await browse(library, AppSection.home, 4);
    await browse(library, AppSection.albums, 40);
    await browse(library, AppSection.artists, 15);
    await browse(library, AppSection.songs, 40);
    final visible = await measure('After browsing, visible', 10);
    await browse(library, AppSection.albums, 6);

    // What a cloud track that finished caching costs with the window open.
    final dynamic catalog = stateNamed('CatalogBrowser');
    var start = cpuSeconds;
    await catalog.refresh();
    await wait(8);
    write('full refresh: ${(cpuSeconds - start).toStringAsFixed(1)} s of CPU in the next seconds');
    start = cpuSeconds;
    await catalog.refreshAvailability();
    await wait(8);
    write('offline marks only: ${(cpuSeconds - start).toStringAsFixed(1)} s of CPU in the next seconds');

    BackgroundMode.instance.enter();
    await windowManager.hide();
    await wait(2);
    await measure('Hidden, before the release', 10);
    await wait(15);
    final hidden = await measure('Hidden', 30);
    // Three cloud tracks cached while hidden.
    start = cpuSeconds;
    for (var i = 0; i < 3; i++) {
      library.mediaCache.notifyListeners();
      await wait(5);
    }
    write('3 cached tracks while hidden: ${(cpuSeconds - start).toStringAsFixed(1)} s of CPU');
    final later = await measure('Hidden, later', 60);
    final playing = library.controller.playing as bool;
    final before = library.controller.position as Duration;
    await wait(3);
    final after = library.controller.position as Duration;
    await windowManager.show();
    BackgroundMode.instance.leave();
    await wait(3);
    final back = await measure('Back on screen', 10);

    expect(playing && after > before, 'audio keeps playing while hidden');
    expect(hidden.frames == 0, 'no frames while hidden');
    expect(hidden.cpu < 15, 'CPU below 15% of a core while hidden');
    expect(back.frames > 0, 'frames again when the window comes back');
    expect(visible.memory < 680, 'visible memory below 680 MB');
    expect(later.memory < 480, 'hidden memory below 480 MB');
  } catch (error, stack) {
    failures.add('$error');
    write('FAIL: $error\n$stack');
  }
  write(failures.isEmpty ? 'PASSED' : 'FAILED');
}

Future<void> seed(String covers) async {
  final folder = Directory(
    path.join(Directory.systemTemp.path, 'music_time_validation_profile'),
  );
  await folder.create(recursive: true);
  final store = await LibraryStore.open(path.join(folder.path, 'music_time.db'));
  final files = Directory(covers).listSync().whereType<File>().toList();
  final db = store.database;
  final now = DateTime(2025);
  await db.transaction((txn) async {
    var batch = txn.batch();
    for (var i = 0; i < files.length; i++) {
      final bytes = files[i].readAsBytesSync();
      batch.insert('artworks', {
        'hash': 'fake$i',
        'bytes': bytes,
        'byte_count': bytes.length,
      });
      if (i % 50 == 49) {
        await batch.commit(noResult: true);
        batch = txn.batch();
      }
    }
    await batch.commit(noResult: true);
    batch = txn.batch();
    for (var i = 0; i < 28000; i++) {
      final album = i ~/ 12, artist = album ~/ 3, n = i % 12 + 1;
      final name = 'Artista Fictício $artist';
      batch.insert('tracks', {
        'id': 'onedrive:fakedrive:${i.toRadixString(16).padLeft(34, '0')}',
        'title': 'Música inventada número $i',
        'artist': name,
        'album': 'Álbum inventado $album',
        'path': 'onedrive:fakedrive:$i',
        'cover_hash': 'fake${album % files.length}',
        'added_at': now.add(Duration(minutes: i)).toIso8601String(),
        'metadata': jsonEncode({
          'driveId': 'fakedrive',
          'itemId': i.toRadixString(16).padLeft(34, '0'),
          'sourcePath': '/drive/root:/Músicas/$name/Álbum inventado $album',
          'fileName': '$n - Música inventada número $i.flac',
          'revision': 'rev-${i.toRadixString(16).padLeft(40, '0')}',
          'duration': 200000 + i,
          'albumArtist': name,
          'genre': ['Rock', 'Pop', 'MPB', 'Jazz', 'Samba'][artist % 5],
          'year': 1970 + album % 55,
          'trackNumber': n,
          'discNumber': 1,
          'artists': [name],
          'albumArtists': [name],
          'genres': [
            ['Rock', 'Pop', 'MPB', 'Jazz', 'Samba'][artist % 5],
          ],
          'format': 'FLAC',
          'sourceProvider': 'onedrive',
          'sourceAccount': 'fakedrive',
        }),
      });
      if (i % 1000 == 999) {
        await batch.commit(noResult: true);
        batch = txn.batch();
      }
    }
  });
  await store.rebuildCatalogIndex();
  // Three years of plays, the first songs the most.
  final today = DateTime.now().toUtc();
  await db.transaction((txn) async {
    var batch = txn.batch();
    for (var i = 0; i < 100000; i++) {
      final song = (i * i * 7 + i * 31) % (i.isEven ? 28000 : 2500);
      batch.rawInsert(
        'INSERT OR IGNORE INTO history(track_id,started_at,listened_ms) VALUES(?,?,?)',
        [
          'onedrive:fakedrive:${song.toRadixString(16).padLeft(34, '0')}',
          today.subtract(Duration(minutes: i * 15)).toIso8601String(),
          200000,
        ],
      );
      if (i % 1000 == 999) {
        await batch.commit(noResult: true);
        batch = txn.batch();
      }
    }
  });
  for (var p = 0; p < 100; p++) {
    await store.appendTracksToPlaylist(
      await store.createPlaylist('Playlist inventada $p'),
      [
        for (var i = 0; i < 40; i++)
          'onedrive:fakedrive:${((p * 211 + i * 13) % 28000).toRadixString(16).padLeft(34, '0')}',
      ],
    );
  }
  await store.close();
  write('SEEDED');
}

Future<void> main(List<String> arguments) async {
  final covers = Platform.environment['MEMORY_CHECK_SEED'];
  if (covers != null) {
    WidgetsFlutterBinding.ensureInitialized();
    await seed(covers);
    exit(0);
  }
  // The app chooses the preferences of the validation profile.
  await app.main(arguments);
  final preferences = await SharedPreferences.getInstance();
  await preferences.setBool('integrations.local_only', true);
  await preferences.setBool('visual.artist_photos', false);
  unawaited(check());
}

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
import 'dart:math';
import 'dart:ui' show FrameTiming;

import 'package:ffi/ffi.dart';
import 'package:flutter/material.dart';
import 'package:music_time/main.dart' as app;
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/platform/background_mode.dart';
import 'package:music_time/presentation/navigation.dart';
import 'package:path/path.dart' as path;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' show ConflictAlgorithm;
import 'package:music_time/domain/track.dart';

import 'cpu.dart';
import 'memory_51.dart';
import 'memory_new.dart';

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


final timings = <FrameTiming>[];
/// Since the process was created, in milliseconds.
int sinceStart() {
  final data = calloc<Uint64>(4);
  _times(_process(), data, data + 1, data + 2, data + 3);
  final created = data[0] ~/ 10000 - 11644473600000;
  calloc.free(data);
  return DateTime.now().millisecondsSinceEpoch - created;
}

/// Runs [work] and says how long it took and the longest time in which the
/// interface could not answer.
Future<T> during<T>(String name, Future<T> Function() work) async {
  timings.clear();
  final clock = Stopwatch()..start();
  var done = false, worst = 0;
  final watch = () async {
    while (!done) {
      final before = clock.elapsedMilliseconds;
      await Future<void>.delayed(const Duration(milliseconds: 5));
      worst = max(worst, clock.elapsedMilliseconds - before - 5);
    }
  }();
  final result = await work();
  final took = clock.elapsedMilliseconds;
  final rest = await settled(8000);
  done = true;
  await watch;
  write('$name: $took ms, interface held at most $worst ms, then busy $rest ms; ${spent()}');
  return result;
}

int pendingCovers() {
  var count = 0;
  void visit(Element element) {
    if (element.widget.runtimeType.toString() == 'PendingArtwork') count++;
    element.visitChildElements(visit);
  }
  WidgetsBinding.instance.rootElement?.visitChildElements(visit);
  return count;
}

/// Goes down Home and back, counting the covers that had to load again.
Future<void> backAndForth(dynamic library) async {
  library.widget.onNavigate(AppSection.home);
  await wait(4);
  final list = longestList();
  if (list == null) return;
  final stops = [for (var i = 0; i < 7; i++) i * list.viewportDimension * .9];
  for (final at in stops) {
    list.jumpTo(at.clamp(0, list.maxScrollExtent));
    await wait(2);
  }
  timings.clear();
  var empty = 0, late = 0;
  for (var round = 0; round < 3; round++) {
    for (final at in [...stops.reversed, ...stops.skip(1)]) {
      list.jumpTo(at.clamp(0, list.maxScrollExtent));
      await WidgetsBinding.instance.endOfFrame;
      await WidgetsBinding.instance.endOfFrame;
      empty += pendingCovers();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      late += pendingCovers();
    }
  }
  write('home down and up: $empty covers empty in the first frames of ${13 * 3} steps, $late after 300 ms; ${spent()}');
}

/// From asking for a song to its sound.
Future<void> clicks(dynamic library) async {
  final wav = Platform.environment['MEMORY_CHECK_WAV']!;
  final songs = [
    for (var i = 0; i < 12; i++)
      Track(id: 'wav$i', title: 'Wav $i', artist: 'Probe', localPath: wav, duration: const Duration(minutes: 20)),
  ];
  final times = <int>[];
  for (var i = 0; i < 12; i++) {
    final clock = Stopwatch()..start();
    final open = library.controller.playQueue(songs, i, title: 'Probe') as Future;
    await open;
    while (clock.elapsedMilliseconds < 8000 &&
        ((library.controller.position as Duration) <= Duration.zero ||
            library.controller.playing != true)) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    times.add(clock.elapsedMilliseconds);
    await Future<void>.delayed(const Duration(milliseconds: 700));
  }
  times.sort();
  write('song to sound: median ${times[6]} ms, worst ${times.last} ms');
}

final started = Stopwatch()..start();

String ms(num micros) => (micros / 1000).toStringAsFixed(0);

/// What the interface thread spent on the frames since [timings] was cleared.
String spent() {
  final builds = [for (final t in timings) t.buildDuration.inMicroseconds]
    ..sort();
  if (builds.isEmpty) return 'no frames';
  int at(double p) => builds[((builds.length - 1) * p).round()];
  return '${builds.length} frames, build total ${ms(builds.fold(0, (a, b) => a + b))} ms, '
      'p50 ${ms(at(.5))}, p95 ${ms(at(.95))}, max ${ms(builds.last)} ms, '
      '>16ms ${builds.where((b) => b > 16000).length}, >100ms ${builds.where((b) => b > 100000).length}';
}

/// Until the interface thread answers quickly for a while.
Future<int> settled([int limit = 15000]) async {
  final clock = Stopwatch()..start();
  var quiet = 0, last = 0;
  while (clock.elapsedMilliseconds < limit) {
    final before = clock.elapsedMilliseconds;
    await Future<void>.delayed(const Duration(milliseconds: 10));
    final late = clock.elapsedMilliseconds - before;
    if (late > 34) {
      quiet = 0;
      last = clock.elapsedMilliseconds;
    } else {
      quiet += late;
    }
    if (quiet > 900) break;
  }
  return last;
}

Future<void> visit(dynamic library, AppSection section, String note) async {
  timings.clear();
  library.widget.onNavigate(section);
  final busy = await settled();
  await wait(1);
  write('open ${section.name} $note: busy until $busy ms; ${spent()}');
}

Future<void> scroll(String name) async {
  final list = longestList();
  if (list == null) return;
  timings.clear();
  final cpu = cpuSeconds;
  await list.animateTo(
    (list.pixels + 6000).clamp(0, list.maxScrollExtent),
    duration: const Duration(seconds: 4),
    curve: Curves.linear,
  );
  await Future<void>.delayed(const Duration(milliseconds: 300));
  write('scroll $name: ${spent()}; ${(cpuSeconds - cpu).toStringAsFixed(1)} s of CPU');
}

Future<void> check() async {
  try {
    WidgetsBinding.instance.addPersistentFrameCallback((_) => frames++);
    WidgetsBinding.instance.addTimingsCallback(timings.addAll);
    dynamic library;
    while (library == null) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      library = stateNamed('LibraryScreen');
    }
    write('library screen after ${sinceStart()} ms');
    while ((library.tracks as List).isEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    write('tracks after ${sinceStart()} ms');
    if (Platform.environment['MEMORY_CHECK_ONLY'] == 'start') {
      await wait(40);
      write('settled, $workingSet MB');
      await library.widget.store.close();
      write('PASSED');
      return;
    }
    if (Platform.environment['MEMORY_CHECK_ONLY'] == 'cpu') {
      await wait(45);
      library = stateNamed('LibraryScreen');
      await profileNew(library);
      write('PASSED');
      return;
    }
    await wait(45);
    library = stateNamed('LibraryScreen');
    write('tracks: ${library.tracks.length}');
    await measure('at rest', 10);
    final db = library.widget.store.database;
    write('history: ${(await db.rawQuery('SELECT COUNT(*) n FROM history')).first['n']}');
    for (final note in ['first', 'again']) {
      for (final section in AppSection.values) {
        if (section == AppSection.settings) continue;
        await visit(library, section, note);
        if (note == 'first' &&
            const {
              AppSection.home,
              AppSection.discover,
              AppSection.songs,
              AppSection.albums,
              AppSection.artists,
              AppSection.genres,
              AppSection.playlists,
              AppSection.history,
              AppSection.insights,
            }.contains(section)) {
          await scroll(section.name);
        }
      }
    }
    await visit(library, AppSection.settings, 'first');
    // Search, letter by letter.
    library.widget.onNavigate(AppSection.home);
    await wait(3);
    for (final text in ['m', 'mú', 'mús', 'músi', 'música', 'música 27', 'artista 12']) {
      timings.clear();
      library.setState(() {
        library.searchOpen = true;
        library.query = text;
      });
      final busy = await settled(8000);
      write('search "$text": busy until $busy ms; ${spent()}');
    }
    library.setState(() {
      library.searchOpen = false;
      library.query = '';
    });
    await wait(2);
    // Playing, still, on each page.
    for (final section in [
      AppSection.home,
      AppSection.nowPlaying,
      AppSection.albums,
    ]) {
      library.widget.onNavigate(section);
      await wait(4);
      for (final blur in [true, false]) {
        await library.widget.settings.updateVisual('dock_blur', blur);
        await wait(1);
        timings.clear();
        await measure('still ${section.name}, transparent bar $blur', 10);
        write('  ${spent()}');
      }
    }
    await library.widget.settings.updateVisual('dock_blur', true);
    // Changing one option of the interface.
    timings.clear();
    await library.widget.settings.updateVisual('show_queue', true);
    var busy = await settled(8000);
    write('open the queue: busy until $busy ms; ${spent()}');
    timings.clear();
    await library.widget.settings.update(theme: ThemeMode.light);
    busy = await settled(8000);
    write('change the theme: busy until $busy ms; ${spent()}');
    await library.widget.settings.update(theme: ThemeMode.dark);
    await library.widget.settings.updateVisual('show_queue', false);
    await wait(3);
    await backAndForth(library);
    await clicks(library);
    await measure('after everything', 10);
    await check51(library);
    await checkNew(library);
    await checkPlays(library);
    write('PASSED');
  } catch (error, stack) {
    write('FAIL: $error\n$stack');
    write('FAILED');
  }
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
  final random = Random(7);
  final today = DateTime.now();
  await db.transaction((txn) async {
    var batch = txn.batch();
    String id(int i) =>
        'onedrive:fakedrive:${i.toRadixString(16).padLeft(34, '0')}';
    for (var i = 0; i < 40000; i++) {
      // Some songs are played much more than others.
      final track = (pow(random.nextDouble(), 2.2) * 27999).floor();
      batch.insert('history', {
        'track_id': id(track),
        'started_at': today
            .subtract(Duration(minutes: 5 + i * 40))
            .toIso8601String(),
        'listened_ms': 180000,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
      if (i % 1000 == 999) {
        await batch.commit(noResult: true);
        batch = txn.batch();
      }
    }
    for (var i = 0; i < 1500; i++) {
      batch.insert('favorites', {
        'track_id': id(i * 17),
        'added_at': today.subtract(Duration(hours: i)).toIso8601String(),
      });
    }
    await batch.commit(noResult: true);
  });
  for (var i = 0; i < 60; i++) {
    await store.importPlaylist('Playlist $i', [
      for (var n = 0; n < 80; n++)
        'onedrive:fakedrive:${((i * 311 + n * 53) % 28000).toRadixString(16).padLeft(34, '0')}',
    ]);
  }
  await store.rebuildCatalogIndex();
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

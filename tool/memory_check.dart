// Memory and idle check with a fictional library of 28,000 cloud tracks.
// A separate entry point (flutter build windows --profile -t tool/memory_check.dart),
// so nothing of it is part of the app. See .github/workflows/memory-check.yml.
//
// It reads the state of the library screen dynamically: names used here must
// follow the ones in lib/presentation/library_screen.dart.
import 'dart:async';
import 'dart:convert';
import 'dart:developer' as dev;
import 'dart:ffi' hide Size;
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:vm_service/vm_service.dart' as vm;
import 'package:vm_service/vm_service_io.dart';
import 'package:music_time/main.dart' as app;
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/platform/background_mode.dart';
import 'package:music_time/platform/native_memory.dart';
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

int get privateBytes {
  final data = calloc<Uint8>(80);
  data.cast<Uint32>().value = 80;
  _memory(_process(), data, 80);
  final result = (data.cast<Uint64>() + 9).value ~/ (1024 * 1024);
  calloc.free(data);
  return result;
}

vm.VmService? _vm;
String? _isolate;
Future<void> heap(String stage, {bool gc = false}) async {
  try {
    if (_vm == null) {
      final info = await dev.Service.controlWebServer(enable: true);
      _vm = await vmServiceConnectUri('${info.serverWebSocketUri}');
      _isolate = (await _vm!.getVM()).isolates!.first.id;
    }
    if (gc) {
      await _vm!.getAllocationProfile(_isolate!, gc: true);
      await wait(4);
    }
    final m = await _vm!.getMemoryUsage(_isolate!);
    int mb(int? v) => (v ?? 0) ~/ (1024 * 1024);
    write('  [$stage${gc ? ' +GC' : ''}] WS $workingSet private $privateBytes | dart used ${mb(m.heapUsage)} capacity ${mb(m.heapCapacity)} external ${mb(m.externalUsage)}');
  } catch (e) {
    write('  heap: $e');
  }
}

Future<void> top(String stage) async {
  try {
    final p = await _vm!.getAllocationProfile(_isolate!);
    final list = [...p.members!]..sort((a, b) => b.bytesCurrent!.compareTo(a.bytesCurrent!));
    write('  top $stage: ${[for (final c in list.take(14)) '${c.classRef!.name} ${c.bytesCurrent! ~/ (1024 * 1024)}MB/${c.instancesCurrent}'].join(', ')}');
  } catch (e) {
    write('  top: $e');
  }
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

Future<void> check() async {
  try {
    WidgetsBinding.instance.addPersistentFrameCallback((_) => frames++);
    await wait(45);
    await windowManager.setSize(const Size(1900, 1000));
    final dynamic library = stateNamed('LibraryScreen');
    write('tracks: ${library.tracks.length}, view ${WidgetsBinding.instance.platformDispatcher.views.first.physicalSize.width}x${WidgetsBinding.instance.platformDispatcher.views.first.physicalSize.height}');
    await measure('Now playing');
    await heap('Now playing');
    await browse(library, AppSection.home, 4);
    await browse(library, AppSection.albums, 40);
    await browse(library, AppSection.artists, 15);
    await browse(library, AppSection.songs, 40);
    await measure('Browsed', 8);
    await heap('Browsed');
    await heap('Browsed', gc: true);

    final folder = Directory('D:/probe/OneDrive/Playlists')..createSync(recursive: true);
    for (var p = 0; p < 105; p++) {
      final lines = StringBuffer('#EXTM3U\n');
      for (var t = 0; t < 75; t++) {
        final i = (p * 251 + t * 37) % 28000;
        final album = i ~/ 12, artist = album ~/ 3, n = i % 12 + 1;
        lines.writeln('/Músicas/Artista Fictício $artist/Álbum inventado $album/$n - Música inventada número $i.flac');
      }
      File('${folder.path}/Lista $p.m3u8').writeAsStringSync('$lines');
      File('D:/probe/covers/$p.jpg').copySync('${folder.path}/Lista $p.jpg');
    }
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString('playlists.folder', folder.path);
    var peak = 0;
    final watch = Timer.periodic(const Duration(milliseconds: 300), (_) {
      final now = privateBytes;
      if (now > peak) peak = now;
    });
    final clock = Stopwatch()..start();
    var worst = 0, reads = 0, going = true;
    unawaited(() async {
      while (going) {
        final one = Stopwatch()..start();
        final id = 'onedrive:fakedrive:${((reads * 977) % 28000).toRadixString(16).padLeft(34, '0')}';
        await library.widget.store.trackCover(id);
        reads++;
        if (one.elapsedMilliseconds > worst) worst = one.elapsedMilliseconds;
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }());
    final dynamic report = await library.playlistFolder.sync();
    going = false;
    write('covers during the sync: $reads reads, slowest $worst ms');
    write('sync 1: ${clock.elapsed.inSeconds}s imported ${report?.imported} covers ${report?.covers} failed ${report?.failed.length} peak private $peak');
    await heap('Synced');
    await wait(20);
    await heap('Synced 20 s later');
    await heap('Synced', gc: true);
    peak = 0; clock.reset();
    await library.playlistFolder.sync();
    write('sync 2: ${clock.elapsed.inSeconds}s peak private $peak');
    await browse(library, AppSection.playlists, 10);
    await measure('Playlists page', 8);
    await heap('Playlists page');
    await heap('Playlists page', gc: true);
    peak = 0; clock.reset();
    final dynamic file = await library.autoBackup.make();
    write('backup: ${clock.elapsed.inSeconds}s ${file == null ? library.autoBackup.error : file.lengthSync() ~/ 1024} KB peak private $peak');
    await heap('Backup');
    await wait(20);
    await heap('Backup 20 s later');
    await browse(library, AppSection.albums, 20);
    await heap('Albums again');
    BackgroundMode.instance.enter();
    await windowManager.hide();
    await wait(10);
    await heap('Hidden 10 s');
    await wait(20);
    await heap('Hidden 30 s');
    await wait(60);
    await heap('Hidden 90 s');
    await releaseNativeMemory();
    await heap('Hidden, native heaps released again');
    peak = 0;
    await library.playlistFolder.sync();
    write('sync hidden, peak $peak');
    await wait(30);
    await heap('Hidden after a sync');
    await heap('Hidden', gc: true);
    await top('hidden');
    await SystemChannels.skia.invokeMethod<Object?>('Skia.setResourceCacheMaxBytes', 1024 * 1024);
    await wait(5);
    await heap('Hidden, skia 1 MB');
    library.widget.store.remembered.clear();
    await wait(1);
    await heap('Hidden, remembered cleared', gc: true);
    final dynamic catalog = library.catalogMemory;
    for (final m in [catalog.pages, catalog.derived, catalog.home, catalog.homeMixes, catalog.favorites, catalog.letters]) {
      m.clear();
    }
    catalog.index = null;
    await heap('Hidden, catalog memory cleared', gc: true);
    await library.widget.store.database.rawQuery('PRAGMA shrink_memory');
    await heap('Hidden, sqlite');
    await library.controller.toggle();
    await wait(5);
    await heap('Hidden, paused');
    watch.cancel();
  } catch (error, stack) {
    write('FAIL: $error\n$stack');
  }
  write('PASSED');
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

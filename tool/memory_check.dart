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
import 'dart:isolate';
import 'dart:math' show Random;
import 'dart:ui' show FrameTiming, PlatformDispatcher;

import 'package:ffi/ffi.dart';
import 'package:flutter/gestures.dart';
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


final _errors = <String>{};
int _errorCount = 0;
String _doing = 'start';

void _watch((SendPort, String) start) {
  final (port, log) = start;
  final beats = ReceivePort();
  port.send(beats.sendPort);
  var last = DateTime.now(), doing = '', told = false;
  beats.listen((m) { last = DateTime.now(); doing = '$m'; told = false; });
  Timer.periodic(const Duration(seconds: 1), (_) {
    final gone = DateTime.now().difference(last).inSeconds;
    if (gone >= 6 && !told) {
      told = true;
      File(log).writeAsStringSync('HUNG for $gone s, last: $doing\n', mode: FileMode.append, flush: true);
    }
  });
}

dynamic _keyed(String key) {
  Element? found;
  void visit(Element e) {
    if (found != null) return;
    if (e.widget is Offstage && (e.widget as Offstage).offstage) return;
    if (e.widget.key == ValueKey(key)) { found = e; return; }
    e.visitChildElements(visit);
  }
  WidgetsBinding.instance.rootElement?.visitChildElements(visit);
  return found;
}

int _pointer = 900;
Future<void> tapAt(Offset at) async {
  final id = ++_pointer;
  GestureBinding.instance.handlePointerEvent(PointerAddedEvent(pointer: id, position: at, kind: PointerDeviceKind.mouse, device: id));
  GestureBinding.instance.handlePointerEvent(PointerDownEvent(pointer: id, position: at, kind: PointerDeviceKind.mouse, device: id, buttons: 1));
  await Future<void>.delayed(const Duration(milliseconds: 40));
  GestureBinding.instance.handlePointerEvent(PointerUpEvent(pointer: id, position: at, kind: PointerDeviceKind.mouse, device: id));
  GestureBinding.instance.handlePointerEvent(PointerRemovedEvent(position: at, kind: PointerDeviceKind.mouse, device: id));
}

Future<bool> tapKey(String key) async {
  final Element? e = _keyed(key);
  final box = e?.renderObject;
  if (box is! RenderBox || !box.attached || !box.hasSize) return false;
  await tapAt(box.localToGlobal(box.size.center(Offset.zero)));
  return true;
}

void wheel(double by) {
  final view = WidgetsBinding.instance.platformDispatcher.views.first;
  final size = view.physicalSize / view.devicePixelRatio;
  GestureBinding.instance.handlePointerEvent(PointerScrollEvent(
    position: Offset(size.width * .35, size.height * .5), scrollDelta: Offset(0, by), kind: PointerDeviceKind.mouse));
}

ScrollPosition? homeList() {
  ScrollPosition? found;
  void visit(Element e) {
    if (found != null) return;
    if (e is StatefulElement && e.state is ScrollableState) {
      final p = (e.state as ScrollableState).position;
      if (p.axis == Axis.vertical) { found = p; return; }
    }
    e.visitChildElements(visit);
  }
  final dynamic home = stateNamed('HomePage');
  if (home == null) return null;
  (home.context as Element).visitChildElements(visit);
  return found;
}

Future<void> check() async {
  final port = ReceivePort();
  await Isolate.spawn(_watch, (port.sendPort, _log.path));
  final beats = await port.first as SendPort;
  Timer.periodic(const Duration(milliseconds: 500), (_) => beats.send(_doing));
  final before = FlutterError.onError;
  FlutterError.onError = (d) {
    _errorCount++;
    final text = d.exceptionAsString().split('\n').take(6).join(' / ');
    if (_errors.add(text.substring(0, text.length.clamp(0, 160)))) {
      write('ERROR during "$_doing": ${d.context} $text');
      write((d.stack.toString().split('\n').where((l) => l.contains('music_time')).take(8)).join('\n'));
      final more = d.informationCollector?.call().map((n) => n.toString()).join(' ') ?? '';
      write(more.substring(0, more.length.clamp(0, 900)));
    }
    before?.call(d);
  };
  PlatformDispatcher.instance.onError = (e, st) {
    if (_errors.add('$e')) write('ASYNC during "$_doing": $e\n${st.toString().split('\n').take(10).join('\n')}');
    return true;
  };
  var longest = 0;
  WidgetsBinding.instance.addTimingsCallback((l) {
    for (final f in l) { final b = f.buildDuration.inMilliseconds; if (b > longest) longest = b; }
  });
  var bad = 0;
  try {
    await wait(30);
    final dynamic library = stateNamed('LibraryScreen');
    final dynamic settings = library.widget.settings;
    write('tracks: ${library.tracks.length}, current: ${library.controller.current?.title}');
    final random = Random(int.parse(Platform.environment['FUZZ_SEED'] ?? '1'));
    T pick<T>(List<T> l) => l[random.nextInt(l.length)];
    const away = [AppSection.insights, AppSection.insights, AppSection.insights, AppSection.discover, AppSection.library, AppSection.albums, AppSection.playlists, AppSection.settings, AppSection.nowPlaying, AppSection.history, AppSection.years, AppSection.downloads, AppSection.favorites];
    const names = ['continue', 'quick_picks', 'mixes', 'recent_albums', 'favorite_playlists', 'favorite_tracks', 'favorite_albums', 'favorite_artists', 'discover_albums', 'discover_artists', 'recent_artists', 'most_played_artists', 'history', 'numbers', 'unfinished', 'month'];
    const looks = ['grid', 'compact_grid', 'compact_cards_grid', 'detailed', 'compact', 'compact_cards_list', 'carousel', 'carousel_small', 'carousel_compact', 'carousel_3', 'carousel_5'];
    final modes = <String, String>{};
    Future<void> go(AppSection to) async {
      _doing = '$_doing > ${to.name}';
      library.widget.onNavigate(to);
      await Future<void>.delayed(Duration(milliseconds: pick([80, 400, 1500, 4000])));
    }
    final end = DateTime.now().add(Duration(seconds: int.parse(Platform.environment['FUZZ_TIME'] ?? '420')));
    var round = 0;
    while (DateTime.now().isBefore(end) && bad < 6) {
      round++;
      _doing = '#$round home';
      library.widget.onNavigate(AppSection.home);
      await Future<void>.delayed(Duration(milliseconds: pick([200, 1200, 2500])));
      for (var i = random.nextInt(12); i > 0; i--) { wheel(pick([240, 480, 900])); await Future<void>.delayed(const Duration(milliseconds: 60)); }
      if (random.nextInt(3) > 0) {
        for (var i = 0; i < 40; i++) { wheel(-900); }
        await Future<void>.delayed(const Duration(milliseconds: 250));
        final opened = await tapKey('home.customize');
        _doing = '$_doing > editor $opened';
        await Future<void>.delayed(const Duration(milliseconds: 500));
        for (var i = 1 + random.nextInt(4); i > 0; i--) {
          switch (random.nextInt(5)) {
            case 0 || 1:
              final k = pick(names), m = pick(looks);
              modes[k] = m; _doing = '$_doing, $k=$m';
              await settings.updateVisual('home_modes', jsonEncode(modes));
            case 2:
              final next = [...names]..shuffle(random);
              final some = next.take(4 + random.nextInt(12)).toList();
              _doing = '$_doing, order';
              await settings.updateVisual('home_sections', some);
            case 3:
              await settings.updateVisual('home_section_spacing', pick([0.0, 12.0, 24.0, 48.0]));
            case 4:
              final k = pick(names); _doing = '$_doing, count $k';
              await settings.updateVisual('home_count_$k', pick([1.0, 3.0, 12.0, 50.0]));
          }
          await Future<void>.delayed(Duration(milliseconds: pick([50, 300, 900])));
          wheel(pick([-400, 400]));
        }
        if (random.nextInt(3) > 0) {
          Element? close; 
          void visit(Element e) { if (close != null) return; if (e.widget.runtimeType.toString() == 'DialogHeading') { void inner(Element x) { if (x.widget is IconButton || x.widget.runtimeType.toString() == 'RoundButton') close = x; x.visitChildElements(inner); } inner(e); return; } e.visitChildElements(visit); }
          WidgetsBinding.instance.rootElement?.visitChildElements(visit);
          final box = close?.renderObject;
          if (box is RenderBox && box.hasSize) await tapAt(box.localToGlobal(box.size.center(Offset.zero)));
          _doing = '$_doing > closed';
        }
      }
      if (random.nextInt(4) == 0) await library.controller.toggle();
      for (var i = 1 + random.nextInt(3); i > 0; i--) { await go(pick(away)); wheel(600); await Future<void>.delayed(const Duration(milliseconds: 100)); wheel(-300); }
      longest = 0;
      final steps = _doing;
      _doing = '$steps > BACK';
      library.widget.onNavigate(AppSection.home);
      await Future<void>.delayed(const Duration(milliseconds: 2500));
      final list = homeList();
      var moved = false;
      if (list != null && list.hasContentDimensions) {
        final at = list.pixels;
        for (final by in [300.0, -600.0, 300.0]) {
          wheel(by);
          await Future<void>.delayed(const Duration(milliseconds: 250));
          if (list.pixels != at) moved = true;
        }
        if (list.maxScrollExtent < 20) moved = true;
      }
      if (!moved || longest > 700) {
        bad++;
        write('ROUND $round: moved=$moved list=${list != null} extent=${list?.hasContentDimensions == true ? list!.maxScrollExtent.round() : null} longest=$longest ms errors=$_errorCount :: $steps');
        final view = WidgetsBinding.instance.platformDispatcher.views.first;
        final size = view.physicalSize / view.devicePixelRatio;
        final hits = HitTestResult();
        try {
          WidgetsBinding.instance.hitTestInView(hits, Offset(size.width * .35, size.height * .5), view.viewId);
          write('hits: ${hits.path.take(6).map((h) => h.target.runtimeType).join(', ')} of ${hits.path.length}');
        } catch (e) { write('hit test fails: ${'$e'.split('\n').take(3).join(' ')}'); }
      }
    }
    write('rounds $round, bad $bad, errors $_errorCount');
    write('PASSED');
  } catch (error, stack) {
    write('$error\n$stack\nFAILED');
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
  for (var i = 0; i < 1500; i++) {
    await store.setFavorite(
      'onedrive:fakedrive:${(i * 17 % 28000).toRadixString(16).padLeft(34, '0')}',
      true,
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
  await preferences.setString('lastfm.profile_user', 'nobody-here');
  await preferences.setBool('visual.artist_photos', false);
  unawaited(check());
}

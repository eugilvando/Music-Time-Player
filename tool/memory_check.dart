// Memory and idle check with a fictional library of 28,000 cloud tracks.
// A separate entry point (flutter build windows --profile -t tool/memory_check.dart),
// so nothing of it is part of the app. See .github/workflows/memory-check.yml.
//
// It reads the state of the library screen dynamically: names used here must
// follow the ones in lib/presentation/library_screen.dart.
import 'dart:async';
import 'dart:convert';
import 'dart:developer' show Service;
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
import 'package:music_time/library/local_metadata.dart' show albumKey;
import 'package:music_time/library/library_desk.dart' show deskLog;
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

Future<void> _samples(String log, String uri, int seconds) async {
  void say(String t) => File(log).writeAsStringSync('$t\n', mode: FileMode.append, flush: true);
  try {
    final u = Uri.parse(uri);
    final ws = await WebSocket.connect(u.replace(scheme: 'ws', path: '${u.path}ws').toString()).timeout(const Duration(seconds: 8));
    final waiting = <String, Completer<Map>>{};
    ws.listen((m) { final d = jsonDecode(m as String) as Map; waiting.remove('${d['id']}')?.complete(d); });
    var n = 0;
    Future<Map> ask(String method, [Map params = const {}]) {
      final id = '${++n}'; final c = waiting[id] = Completer<Map>();
      ws.add(jsonEncode({'jsonrpc': '2.0', 'id': id, 'method': method, 'params': params}));
      return c.future.timeout(const Duration(seconds: 25));
    }
    final vm = (await ask('getVM'))['result'] as Map;
    for (final i in (vm['isolates'] as List).where((i) => i['name'] == 'main')) {
      final now = ((await ask('getVMTimelineMicros'))['result'] as Map)['timestamp'] as int;
      final d = await ask('getCpuSamples', {'isolateId': i['id'], 'timeOriginMicros': now - seconds * 1000000, 'timeExtentMicros': seconds * 1000000});
      final result = d['result'] as Map?;
      if (result == null) { say('samples: $d'); continue; }
      final functions = result['functions'] as List, samples = result['samples'] as List;
      String name(int f) { final fn = functions[f]['function'] as Map; final o = fn['owner']; return '${o is Map ? o['name'] : ''}.${fn['name']} ${'${functions[f]['resolvedUrl']}'.split('/').last}'; }
      final self = <String, int>{}, whole = <String, int>{};
      for (final x in samples) {
        final st = (x['stack'] as List).cast<int>(); if (st.isEmpty) continue;
        self.update(name(st.first), (v) => v + 1, ifAbsent: () => 1);
        for (final f in st.map(name).toSet()) { whole.update(f, (v) => v + 1, ifAbsent: () => 1); }
      }
      List<String> top(Map<String, int> m, int k, [bool Function(String)? w]) => ((m.entries.where((e) => w == null || w(e.key)).toList())..sort((a, b) => b.value - a.value)).take(k).map((e) => '${e.value} ${e.key}').toList();
      say('SAMPLES ${samples.length} in $seconds s\n self: ${top(self, 14).join(' | ')}\n app: ${top(whole, 30, (n) => '${functions.firstWhere((f) => true)}'.isNotEmpty && !RegExp(r'(framework|binding|object|box|sliver|viewport|proxy_box|stack|flex|zone|hooks|async|timer|isolate|future_impl)[a-z_]*\.dart').hasMatch(n)).join(' | ')}');
      if (samples.isNotEmpty) say(' stack: ${(samples.last['stack'] as List).cast<int>().take(60).map(name).join(' < ')}');
    }
    await ws.close();
  } catch (e) { say('no samples: $e'); }
}

void _watch((SendPort, String, String?) start) {
  final (port, log, uri) = start;
  final beats = ReceivePort();
  port.send(beats.sendPort);
  var last = DateTime.now(), doing = '', told = false;
  beats.listen((m) {
    final gone = DateTime.now().difference(last).inMilliseconds;
    if (told) File(log).writeAsStringSync('BACK after ${gone + 0} ms\n', mode: FileMode.append, flush: true);
    last = DateTime.now(); doing = '$m'; told = false; });
  Timer.periodic(const Duration(milliseconds: 200), (_) {
    final gone = DateTime.now().difference(last).inMilliseconds;
    if (gone >= 1300 && !told) {
      told = true;
      File(log).writeAsStringSync('HUNG for $gone ms, last: $doing\n', mode: FileMode.append, flush: true);
      if (uri != null) unawaited(_samples(log, uri, 4));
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

/// What was never measured, and where it is.
String unmeasured() {
  final out = <String>[];
  void visit(Element e) {
    if (out.length > 4) return;
    final box = e is RenderObjectElement ? e.renderObject : null;
    if (box is RenderBox && box.attached && !box.hasSize) {
      final up = <String>[e.widget.runtimeType.toString()];
      e.visitAncestorElements((a) {
        final w = a.widget; final n = w.runtimeType.toString();
        if (!const {'Semantics', 'Padding', 'Builder', 'DecoratedBox', 'MediaQuery', 'Actions', 'KeyedSubtree', 'RepaintBoundary', '_InheritedTheme', 'IconTheme', 'DefaultTextStyle', 'AnimatedBuilder', 'Listener', 'Focus', 'SizedBox', 'Align', 'ConstrainedBox', 'ColoredBox'}.contains(n)) up.add('$n${w.key == null ? '' : ' ${w.key}'}${w is Tooltip ? ' "${w.message}"' : ''}${w is Offstage ? ' ${w.offstage}' : ''}');
        return up.length < 60;
      });
      out.add('NOSIZE ${up.join(' < ')}');
      return;
    }
    e.visitChildElements(visit);
  }
  WidgetsBinding.instance.rootElement?.visitChildElements(visit);
  return out.isEmpty ? 'everything has a size' : out.join('\n');
}

int _dead = 0;
Future<void> autopsy(String when, Object error) async {
  if (++_dead > 12) return;
  write('DEAD $when during "$_doing": ${'$error'.split('\n').first}');
  write(unmeasured());
  final view = WidgetsBinding.instance.platformDispatcher.views.first;
  final size = view.physicalSize / view.devicePixelRatio;
  final clock = Stopwatch()..start();
  while (clock.elapsedMilliseconds < 20000) {
    try { WidgetsBinding.instance.hitTestInView(HitTestResult(), Offset(size.width * .35, size.height * .5), view.viewId); break; } catch (_) {}
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  write('ALIVE after ${clock.elapsedMilliseconds} ms');
}
Future<void> guarded(String when, void Function() event) async {
  try { event(); } catch (e) { await autopsy(when, e); }
}

int _pointer = 900;
Future<void> tapAt(Offset at) async {
  final id = ++_pointer;
  await guarded('added', () => GestureBinding.instance.handlePointerEvent(PointerAddedEvent(pointer: id, position: at, kind: PointerDeviceKind.mouse, device: id)));
  await guarded('down', () => GestureBinding.instance.handlePointerEvent(PointerDownEvent(pointer: id, position: at, kind: PointerDeviceKind.mouse, device: id, buttons: 1)));
  await Future<void>.delayed(const Duration(milliseconds: 40));
  await guarded('up', () => GestureBinding.instance.handlePointerEvent(PointerUpEvent(pointer: id, position: at, kind: PointerDeviceKind.mouse, device: id)));
  await guarded('removed', () => GestureBinding.instance.handlePointerEvent(PointerRemovedEvent(position: at, kind: PointerDeviceKind.mouse, device: id)));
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
  unawaited(guarded('wheel', () => GestureBinding.instance.handlePointerEvent(PointerScrollEvent(
    position: Offset(size.width * .35, size.height * .5), scrollDelta: Offset(0, by), kind: PointerDeviceKind.mouse))));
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


bool _busy() {
  var found = false;
  void visit(Element e) {
    if (found) return;
    if (e.widget is Offstage && (e.widget as Offstage).offstage) return;
    final n = e.widget.runtimeType.toString();
    if (n == 'PageBusy' || n == 'PageWait') { found = true; return; }
    e.visitChildElements(visit);
  }
  WidgetsBinding.instance.rootElement?.visitChildElements(visit);
  return found;
}
Future<void> _tick() => Future<void>.delayed(const Duration(milliseconds: 15));

Future<void> check() async {
  final stage = Platform.environment['EARLY'] ?? 'hearts';
  write('=== $stage');
  PlatformDispatcher.instance.onError = (e, st) { if (_errors.add('$e')) write('ASYNC $e\n${st.toString().split('\n').take(8).join('\n')}'); return true; };
  dynamic library;
  while (library == null) { await _tick(); library = stateNamed('LibraryScreen'); }
  final dynamic settings = library.widget.settings;
  while (library.tracks.length < 1000) { await _tick(); }
  final up = Stopwatch()..start();
  write('songs: ${library.tracks.length}, hearts ${settings.collectionFavorites.length}');
  var worst = 0; var last = 0;
  Timer.periodic(const Duration(milliseconds: 10), (_) { final n = up.elapsedMilliseconds; if (n - last - 10 > worst) worst = n - last - 10; last = n; });
  try {
    if (stage == 'hearts') {
      final marks = <String, Iterable<String>>{};
      final all = library.tracks as List;
      for (var i = 0; i < 50; i++) { marks['album:${albumKey(all[i * 600])}'] = const []; }
      for (var i = 0; i < 50; i++) { marks['artist:Artista Fictício ${i * 45}'] = const []; }
      await settings.setCollectionFavorites(marks, true);
      await wait(6);
    } else {
      final after = int.parse(stage.split('-').last);
      // What the app prepares by itself; the profile of the tests leaves it out.
      Timer(const Duration(seconds: 6), () async { try { await library.prepareTotals(); await library.preparePlaylists(); } catch (_) {} });
      await Future<void>.delayed(Duration(milliseconds: after));
      final favorites = stage.startsWith('favorites');
      final page0 = stage.split('-').first;
      library.widget.onNavigate(AppSection.values.byName(page0));
      final clock = Stopwatch()..start();
      worst = 0;
      await WidgetsBinding.instance.endOfFrame;
      var page = -1, done = -1, since = -1;
      while (clock.elapsedMilliseconds < (page0 == 'discover' ? 9000 : 60000) && done < 0) {
        final busy = _busy();
        if (page0 != 'favorites' && page0 != 'discover') {
          final dynamic b = stateNamed('CatalogBrowser');
          final bool shown = b != null && b.mounted == true && b.groupsCategory == page0 && b.awaitingGroups == false && b.derivingCatalog == false && (b.cachedGroups as List).isNotEmpty && !busy;
          if (shown) { if (since < 0) since = clock.elapsedMilliseconds; if (clock.elapsedMilliseconds - since > 400) done = since; } else { since = -1; }
        } else if (favorites) {
          final dynamic b = stateNamed('CatalogBrowser');
          final bool shown = b != null && b.mounted == true && b.favoriteDataKey != '' && b.preparingFavorites == false && (b.favoriteData.artists as List).length > 30 && !busy;
          if (shown) { if (since < 0) since = clock.elapsedMilliseconds; if (clock.elapsedMilliseconds - since > 400) done = since; } else { since = -1; }
        } else {
          final dynamic m = stateNamed('MoodSection');
          if (m != null && page < 0) page = clock.elapsedMilliseconds;
          final List? moods = m?.moods as List?;
          if (moods != null) { done = clock.elapsedMilliseconds; write('moods: ${moods.map((x) => '${x.mood} ${x.fits}/${x.ids.length}').join(', ')}'); }
        }
        await _tick();
      }
      write('RESULT $stage: ready $done ms${favorites ? '' : ', section at $page ms'}; interface held at most $worst ms');
      await wait(4);
      if (page0 == 'discover') {
        for (var n = 0; n < 2; n++) { final c = Stopwatch()..start(); await library.workshop.moments(seed: n); write('moments again: ${c.elapsedMilliseconds} ms'); }
      }
      write('DESK\n  ${deskLog.join('\n  ')}');
    }
    write('PASSED');
  } catch (e, st) { write('$e\n$st'); write('FAILED'); }
}

const _kinds = ['Bossa Nova', 'Heavy Metal', 'Rock', 'Pop', 'Dance', 'MPB', 'Jazz', 'Punk', 'Soul', 'Alternative Rock', 'Hip Hop', 'Blues', 'Reggae', 'Classical', 'Sertanejo', 'Indie Rock'];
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
    for (var i = 0; i < 31000; i++) {
      final album = i ~/ 12, artist = album * 7 % 2300, n = i % 12 + 1;
      final name = 'Artista Fictício $artist';
      batch.insert('tracks', {
        'id': 'onedrive:fakedrive:${i.toRadixString(16).padLeft(34, '0')}',
        'title': 'Música inventada número $i${const ['', '', ' (Remastered 2011)', ' - Live', ' (feat. Alguém)'][i % 5]}',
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
          'genre': _kinds[artist % _kinds.length],
          'year': 1970 + album % 55,
          'trackNumber': n,
          'discNumber': 1,
          'artists': [name, if (i % 3 == 0) 'Convidado ${i * 13 % 6000}'],
          'albumArtists': [name],
          'genres': [
            _kinds[artist % _kinds.length],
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
  for (var i = 0; i < 200; i++) {
    await store.setFavorite(
      'onedrive:fakedrive:${(i * 151 % 28000).toRadixString(16).padLeft(34, '0')}',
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

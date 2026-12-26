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
import 'dart:ui' show FramePhase, FrameTiming, PlatformDispatcher;

import 'package:ffi/ffi.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:music_time/main.dart' as app;
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/library/local_metadata.dart' show albumKey;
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
      say('SAMPLES ${samples.length} in $seconds s\n self: ${top(self, 20).join(' | ')}\n app: ${top(whole, 45, (n) => '${functions.firstWhere((f) => true)}'.isNotEmpty && !RegExp(r'(framework|binding|object|box|sliver|viewport|proxy_box|stack|flex|zone|hooks|async|timer|isolate|future_impl)[a-z_]*\.dart').hasMatch(n)).join(' | ')}');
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

Future<void> Function() _sampler(String log, String uri) => () => _samples(log, uri, 5);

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

Future<void> check() async {
  final port = ReceivePort();
  final service = await Service.controlWebServer(enable: true, silenceOutput: true);
  write('service: ${service.serverUri != null}');
  await Isolate.spawn(_watch, (port.sendPort, _log.path, service.serverUri?.toString()));
  final beats = await port.first as SendPort;
  Timer.periodic(const Duration(milliseconds: 200), (_) => beats.send(_doing));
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
    {
      final marks = <String, Iterable<String>>{};
      final all = library.tracks as List;
      for (var i = 0; i < all.length; i += 620) { marks['album:${albumKey(all[i])}'] = const []; }
      for (var i = 0; i < 2300; i += 65) { marks['artist:Artista Fictício $i'] = const []; }
      for (var i = 0; i < 6000; i += 400) { marks['artist:Convidado $i'] = const []; }
      await settings.setCollectionFavorites(marks, true);
      write('collection favorites: ${settings.collectionFavorites.length}');
      await wait(8);
    }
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
    final end = DateTime.now().add(Duration(seconds: int.parse(Platform.environment['FUZZ_TIME'] ?? '400')));
    var round = 0;

    ScrollPosition? pageList() {
      ScrollPosition? best; double size = 0;
      void visit(Element e) {
        if (e.widget is Offstage && (e.widget as Offstage).offstage) return;
        if (e is StatefulElement && e.state is ScrollableState) {
          final p = (e.state as ScrollableState).position; final box = e.renderObject;
          if (p.axis == Axis.vertical && box is RenderBox && box.hasSize && box.size.width * box.size.height > size) { best = p; size = box.size.width * box.size.height; }
        }
        e.visitChildElements(visit);
      }
      WidgetsBinding.instance.rootElement?.visitChildElements(visit);
      return best;
    }
    Rect? tile() {
      final all = <Rect>[];
      void visit(Element e) {
        if (e.widget is Offstage && (e.widget as Offstage).offstage) return;
        if (e.widget is InkWell && (e.widget as InkWell).onTap != null) {
          final box = e.renderObject;
          if (box is RenderBox && box.attached && box.hasSize) {
            final rect = box.localToGlobal(Offset.zero) & box.size;
            if (rect.top > 260 && rect.bottom < 640 && rect.width > 90 && rect.height > 60) all.add(rect);
          }
        }
        e.visitChildElements(visit);
      }
      WidgetsBinding.instance.rootElement?.visitChildElements(visit);
      return all.isEmpty ? null : pick(all);
    }
    void hover(Offset at) => unawaited(guarded('hover', () => GestureBinding.instance.handlePointerEvent(PointerHoverEvent(position: at, kind: PointerDeviceKind.mouse, device: 7))));
    Offset? tip() { final all = <Offset>[]; void visit(Element e) { if (e.widget is Offstage && (e.widget as Offstage).offstage) return; if (e.widget is Tooltip) { final b = e.renderObject; if (b is RenderBox && b.attached && b.hasSize) { final p = b.localToGlobal(b.size.center(Offset.zero)); if (p.dy > 0 && p.dy < 700 && p.dx > 0 && p.dx < 1270) all.add(p); } } e.visitChildElements(visit); } WidgetsBinding.instance.rootElement?.visitChildElements(visit); return all.isEmpty ? null : pick(all); }
    GestureBinding.instance.handlePointerEvent(PointerAddedEvent(position: const Offset(300, 400), kind: PointerDeviceKind.mouse, device: 7));
    const pages = [AppSection.home, AppSection.home, AppSection.artists, AppSection.albums, AppSection.artists, AppSection.albums, AppSection.insights, AppSection.songs, AppSection.genres, AppSection.years, AppSection.library, AppSection.discover, AppSection.playlists, AppSection.favorites, AppSection.history];
    final trail = <String>[];
    void did(String x) { trail.add(x); if (trail.length > 14) trail.removeAt(0); _doing = '#$round ${trail.join(' > ')}'; }

    final uri = service.serverUri?.toString();
    final spans = <FrameTiming>[];
    WidgetsBinding.instance.addTimingsCallback((l) => spans.addAll(l));
    Future<void> visit(String name, AppSection from, AppSection to, int stay, {bool next = false}) async {
      _doing = '$name: ${from.name}';
      library.widget.onNavigate(from);
      await Future<void>.delayed(Duration(milliseconds: stay));
      if (next) { await library.controller.next(); await Future<void>.delayed(const Duration(milliseconds: 1500)); }
      spans.clear();
      _doing = '$name: ${to.name}';
      final clock = Stopwatch()..start();
      library.widget.onNavigate(to);
      var bar = 0, seen = false;
      while (clock.elapsedMilliseconds < 5000) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        if (stillLoading()) { bar = clock.elapsedMilliseconds; seen = true; }
      }
      final slow = spans.toList()..sort((a, b) => b.totalSpan.compareTo(a.totalSpan));
      final first = spans.isEmpty ? 0 : spans.first.timestampInMicroseconds(FramePhase.vsyncStart);
      write('VISIT $name ${from.name}>${to.name} stay $stay: bar ${seen ? bar : 0} ms; frames ${[for (final f in slow.take(9)) '${f.totalSpan.inMilliseconds} (build ${f.buildDuration.inMilliseconds}, raster ${f.rasterDuration.inMilliseconds}, at ${(f.timestampInMicroseconds(FramePhase.vsyncStart) - first) ~/ 1000})'].join(', ')}');
      if (uri != null && slow.isNotEmpty && slow.first.buildDuration.inMilliseconds > 90) {
        await Isolate.run(_sampler(_log.path, uri));
      }
    }
    await library.controller.toggle();
    Future<void> played() async {
      final track = library.tracks[Random().nextInt(20000)];
      await library.widget.store.recordHistory(track.id, DateTime.now().toUtc().subtract(Duration(seconds: Random().nextInt(5000))), const Duration(minutes: 3));
      library.catalogMemory.played?.add(track.id);
      library.catalogRevision++; library.historyRevision++;
      library.setState(() {});
    }
    String mixes() { final dynamic home = stateNamed('HomePage'); return home == null ? '-' : '${(home.mixes as Map).values.map((l) => (l as List).take(3).map((t) => t.id.hashCode).join()).join().hashCode}'; }
    var kept = '';
    Future<void> told(String what) async { final now = mixes(); write('MIXES $what ${now == kept ? 'the same' : 'changed'}'); kept = now; }
    await visit('settings', AppSection.home, AppSection.settings, 4000);
    await visit('first', AppSection.discover, AppSection.home, 1500); await told('first');
    for (var n = 0; n < 1; n++) {
      await visit('again', AppSection.discover, AppSection.home, 3000); await told('again');
      library.widget.onNavigate(AppSection.discover); await wait(2); await played();
      await visit('played', AppSection.discover, AppSection.home, 2000); await told('played');
      library.widget.onNavigate(AppSection.discover); await played(); await wait(23);
      await visit('played long ago', AppSection.discover, AppSection.home, 2000); await told('played long ago');
      library.widget.onNavigate(AppSection.discover); await wait(1); await library.reloadTracks([library.tracks[n * 700 + 5].id as String]);
      await visit('one song read', AppSection.discover, AppSection.home, 2000); await told('one song read');
      _doing = 'played at home'; spans.clear(); await played(); await wait(6);
      final top = spans.toList()..sort((a, b) => b.totalSpan.compareTo(a.totalSpan));
      write('VISIT at home, played: ${[for (final f in top.take(3)) '${f.totalSpan.inMilliseconds} (build ${f.buildDuration.inMilliseconds}, raster ${f.rasterDuration.inMilliseconds})'].join(', ')}');
      await visit('settings', AppSection.home, AppSection.settings, 4000);
      final sections = List<String>.of(settings.visualList('home_sections', const <String>['continue','quick_picks','mixes','recent_albums','favorite_albums','favorite_artists','history','numbers']));
      library.widget.onNavigate(AppSection.home); await wait(3);
      spans.clear();
      await settings.updateVisual('home_sections', [...sections.where((x) => x != 'history'), if (n.isEven) 'popular' else 'recent']);
      await wait(5); await told('sections edited');
      final edit = spans.toList()..sort((a, b) => b.totalSpan.compareTo(a.totalSpan));
      write('VISIT home edited: ${[for (final f in edit.take(3)) '${f.totalSpan.inMilliseconds} (build ${f.buildDuration.inMilliseconds}, raster ${f.rasterDuration.inMilliseconds})'].join(', ')}');
    }
    var slow = 0;
    write('slow $slow');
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
    for (var i = 0; i < 31000; i++) {
      final album = i ~/ 12, artist = album * 7 % 2300, n = i % 12 + 1;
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
          'genre': 'Gênero ${artist % 40}',
          'year': 1970 + album % 55,
          'trackNumber': n,
          'discNumber': 1,
          'artists': [name, if (i % 3 == 0) 'Convidado ${i * 13 % 6000}'],
          'albumArtists': [name],
          'genres': [
            'Gênero ${artist % 40}',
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

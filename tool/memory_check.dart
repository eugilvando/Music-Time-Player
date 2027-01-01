// Memory and idle check with a fictional library of 28,000 cloud tracks.
// A separate entry point (flutter build windows --profile -t tool/memory_check.dart),
// so nothing of it is part of the app. See .github/workflows/memory-check.yml.
//
// It reads the state of the library screen dynamically: names used here must
// follow the ones in lib/presentation/library_screen.dart.
import 'dart:async';
import 'package:music_time/library/home_catalog.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/library/catalog.dart';
import 'package:music_time/library/library_desk.dart';
import 'package:music_time/presentation/home_page.dart' show homeSectionsShown;
import 'dart:convert';
import 'dart:developer' show Service, Timeline;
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


final _trim = _kernel.lookupFunction<Int32 Function(IntPtr), int Function(int)>('K32EmptyWorkingSet');

/// What the VM says it did for long between two times.
Future<void> Function() _teller(String log, String uri, int from, int to, bool samples) => () => _timeline(log, uri, from, to, samples);
Future<void> _timeline(String log, String uri, int from, int to, bool samples) async {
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
      return c.future.timeout(const Duration(seconds: 40));
    }
    if (from == 0) {
      final d = await ask('setVMTimelineFlags', {'recordedStreams': ['GC', 'Dart', 'Embedder']});
      say('timeline: ${d['result'] ?? d['error']}'); await ws.close(); return;
    }
    final d = await ask('getVMTimeline', {'timeOriginMicros': from, 'timeExtentMicros': to - from});
    final events = ((d['result'] as Map?)?['traceEvents'] as List?) ?? const [];
    final threads = <String, String>{for (final e in events) if (e['ph'] == 'M' && e['name'] == 'thread_name') '${e['tid']}': '${(e['args'] as Map)['name']}'};
    final open = <String, List<Map>>{}; final found = <(int, String)>[];
    for (final e in events.cast<Map>()) {
      final ph = e['ph']; final t = threads['${e['tid']}'] ?? '${e['tid']}';
      void add(Map b, int dur) { if (dur > 25000) found.add((b['ts'] as int, '+${((b['ts'] as int) - from) ~/ 1000} ${dur ~/ 1000}ms ${b['name']} [$t] ${'${b['args'] ?? ''}'.replaceAll('\n', ' ').substring(0, '${b['args'] ?? ''}'.length.clamp(0, 130))}')); }
      if (ph == 'X') add(e, (e['dur'] as num).toInt());
      if (ph == 'B') (open['${e['tid']}'] ??= []).add(e);
      if (ph == 'E') { final l = open['${e['tid']}']; if (l != null && l.isNotEmpty) { final b = l.removeLast(); add(b, (e['ts'] as int) - (b['ts'] as int)); } }
    }
    found.sort((a, b) => a.$1.compareTo(b.$1));
    say('  TIMELINE ${events.length} events\n    ${found.take(45).map((f) => f.$2).join('\n    ')}');
    if (samples) {
      final vm = (await ask('getVM'))['result'] as Map;
      for (final i in (vm['isolates'] as List).where((i) => i['name'] == 'main')) {
        final d = await ask('getCpuSamples', {'isolateId': i['id'], 'timeOriginMicros': from, 'timeExtentMicros': to - from});
        final result = d['result'] as Map?;
        if (result == null) { say('  samples: ${d['error']}'); continue; }
        final functions = result['functions'] as List, list = result['samples'] as List;
        String name(int f) { final fn = functions[f]['function'] as Map; final o = fn['owner']; return '${o is Map ? o['name'] : ''}.${fn['name']}'; }
        bool own(int f) => '${functions[f]['resolvedUrl']}'.contains('music_time');
        final self = <String, int>{}, whole = <String, int>{};
        for (final x in list) { final st = (x['stack'] as List).cast<int>(); if (st.isEmpty) continue; self.update(name(st.first), (v) => v + 1, ifAbsent: () => 1); for (final f in st.where(own).map(name).toSet()) whole.update(f, (v) => v + 1, ifAbsent: () => 1); }
        String top(Map<String, int> m, int k) => ((m.entries.toList())..sort((a, b) => b.value - a.value)).take(k).map((e) => '${e.value} ${e.key}').join(' | ');
        say('  SAMPLES ${list.length}\n    self: ${top(self, 14)}\n    app: ${top(whole, 26)}');
      }
    }
    await ws.close();
  } catch (e) { say('  no timeline: $e'); }
}

final _start = Stopwatch()..start();
bool _busy() {
  var found = false;
  void visit(Element e) {
    if (found) return;
    if (e.widget is Offstage && (e.widget as Offstage).offstage) return;
    if (e.widget.runtimeType.toString() == 'PageBusy') { found = true; return; }
    e.visitChildElements(visit);
  }
  WidgetsBinding.instance.rootElement?.visitChildElements(visit);
  return found;
}
/// Pictures in sight that are still to come.
int _blank() {
  var found = 0;
  final view = WidgetsBinding.instance.platformDispatcher.views.first;
  final screen = Offset.zero & (view.physicalSize / view.devicePixelRatio);
  void visit(Element e) {
    if (e.widget is Offstage && (e.widget as Offstage).offstage) return;
    final pending = e.widget.runtimeType.toString() == 'PendingArtwork' || e.widget is RawImage && (e.widget as RawImage).image == null;
    if (pending) {
      final box = e.findRenderObject();
      if (box is RenderBox && box.attached && box.hasSize) {
        final rect = box.localToGlobal(Offset.zero) & box.size;
        if (rect.overlaps(screen)) found++;
      }
      return;
    }
    e.visitChildElements(visit);
  }
  WidgetsBinding.instance.rootElement?.visitChildElements(visit);
  return found;
}
/// How long until nothing waits, for at least 400 ms.
Future<int> _ready([int most = 30000]) async {
  final clock = Stopwatch()..start();
  await WidgetsBinding.instance.endOfFrame;
  var free = -1;
  while (clock.elapsedMilliseconds < most) {
    if (_busy()) { free = -1; } else { if (free < 0) free = clock.elapsedMilliseconds; if (clock.elapsedMilliseconds - free > 400) return free; }
    await Future<void>.delayed(const Duration(milliseconds: 12));
  }
  return -1;
}
final _all = <FrameTiming>[]; bool _heard = false;
Future<void> _open(dynamic library, AppSection to, String name) async {
  if (!_heard) { _heard = true; WidgetsBinding.instance.addTimingsCallback((l) => _all.addAll(l)); }
  _doing = '$name ${to.name}'; _all.clear();
  library.widget.onNavigate(to);
  final clock = Stopwatch()..start();
  var drawn = 0;
  final pictures = Timer.periodic(const Duration(milliseconds: 20), (_) { if (_blank() > 0) drawn = clock.elapsedMilliseconds; });
  if (name == 'cold' && to == AppSection.home) {
    final dynamic home = stateNamed('HomePage');
    final since = Stopwatch()..start();
    var seen = '';
    while (since.elapsedMilliseconds < 15000) {
      final now = 'collections ${(home?.preparedCollections as Map?)?.length} mixes ${(home?.mixes as Map?)?.length} desk ${deskLog.length}';
      if (now != seen) { write('HOME at ${since.elapsedMilliseconds} ms: $now'); seen = now; }
      if (((home?.mixes as Map?)?.length ?? 0) > 0) break;
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }
  final ms = await _ready();
  await Future<void>.delayed(const Duration(milliseconds: 1300));
  pictures.cancel();
  _all.sort((a, b) => b.totalSpan.compareTo(a.totalSpan));
  final w = _all.isEmpty ? null : _all.first;
  write('PAGE $name ${to.name}: ready $ms ms, pictures $drawn ms, worst frame ${w?.totalSpan.inMilliseconds} (build ${w?.buildDuration.inMilliseconds} raster ${w?.rasterDuration.inMilliseconds})');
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

    dynamic early;
    while (early == null) { await Future<void>.delayed(const Duration(milliseconds: 10)); early = stateNamed('LibraryScreen'); }
    write('START screen at ${_start.elapsedMilliseconds} ms');
    while (early.tracks.length == 0) { await Future<void>.delayed(const Duration(milliseconds: 10)); }
    write('START section ${(early.widget.section as AppSection).name}, loading ${early.loading}');
    write('START songs at ${_start.elapsedMilliseconds} ms');
    {
      var was = true, last = _start.elapsedMilliseconds;
      while (_start.elapsedMilliseconds - last < 2500 || was) {
        final now = _busy();
        if (now != was) { write('START home ${now ? 'waits' : 'free'} at ${_start.elapsedMilliseconds} ms'); was = now; last = _start.elapsedMilliseconds; }
        await Future<void>.delayed(const Duration(milliseconds: 12));
        if (_start.elapsedMilliseconds > 40000) break;
      }
    }
    // What the app prepares by itself some seconds after opening; the profile of the tests leaves it out.
    try { await early.prepareTotals(); } catch (_) {}
    try { await early.preparePlaylists(); write('playlists prepared'); } catch (_) {}
    if (Platform.environment['PAGES_COLD'] != 'no') {
      for (final s in const [AppSection.playlists, AppSection.favorites, AppSection.library, AppSection.songs, AppSection.folders, AppSection.history, AppSection.downloads, AppSection.artists, AppSection.home]) { await _open(early, s, 'cold'); }
    }
    try { await early.warmStatistics(); write('statistics prepared'); } catch (_) {}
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

    final uri = service.serverUri!.toString();
    await Isolate.run(_teller(_log.path, uri, 0, 0, false));
    final spans = <FrameTiming>[];
    WidgetsBinding.instance.addTimingsCallback((l) => spans.addAll(l));
    var last = Timeline.now; final gaps = <(int, int)>[];
    Timer.periodic(const Duration(milliseconds: 10), (_) { final now = Timeline.now; if (now - last > 60000) gaps.add((last, now - last)); last = now; });
    Future<void> tour(String name, List<AppSection> to, int each) async {
      spans.clear(); gaps.clear(); deskLog.clear();
      final from = Timeline.now;
      for (final s in to) {
        _doing = '$name ${s.name}';
        final at = Timeline.now;
        library.widget.onNavigate(s);
        await Future<void>.delayed(Duration(milliseconds: each));
        final late = gaps.where((g) => g.$1 + g.$2 > at).fold(0, (int m, g) => g.$2 > m ? g.$2 : m);
        if (late > 0) write('  ${s.name}: held ${late ~/ 1000} ms');
      }
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      final until = Timeline.now;
      final slow = spans.toList()..sort((a, b) => b.totalSpan.compareTo(a.totalSpan));
      String frame(FrameTiming f) { int t(FramePhase p) => f.timestampInMicroseconds(p); return '${f.totalSpan.inMilliseconds}=wait ${(t(FramePhase.buildStart) - t(FramePhase.vsyncStart)) ~/ 1000}+build ${f.buildDuration.inMilliseconds}+queue ${(t(FramePhase.rasterStart) - t(FramePhase.buildFinish)) ~/ 1000}+raster ${f.rasterDuration.inMilliseconds} @${(t(FramePhase.vsyncStart) - from) ~/ 1000}'; }
      gaps.sort((a, b) => b.$2.compareTo(a.$2));
      write('TOUR $name: worst ${slow.take(5).map(frame).join('; ')}\n  held: ${gaps.take(6).map((g) => '${g.$2 ~/ 1000}@${(g.$1 - from) ~/ 1000}').join(', ')}\n  desk: ${deskLog.take(12).join(', ')}');
      if (slow.isNotEmpty && slow.first.totalSpan.inMilliseconds > 150 || gaps.isNotEmpty && gaps.first.$2 > 150000) await Isolate.run(_teller(_log.path, uri, from, until, true));
    }

    {
      final CatalogIndex whole = library.catalogMemory.index;
      Future<int> cost(Set<String> sections) async {
        final clock = Stopwatch()..start();
        await homeInBackground((index: whole, tracks: List<Track>.of(library.tracks), quick: 'all', limit: 20, lastfm: false), sections);
        return clock.elapsedMilliseconds;
      }
      write('section now ${(library.widget.section as AppSection).name}, indexed ${whole.tracks.length}');
      await cost({});
      write('HOME cost none ${await cost({})} ms');
      for (final name in names) { write('HOME cost $name ${await cost({name})} ms'); }
      write('HOME cost all ${await cost(names.toSet())} ms');
      write('HOME cost shown ${homeSectionsShown(settings)} ${await cost(homeSectionsShown(settings).toSet())} ms');
      final clock = Stopwatch()..start();
      final fresh = LibraryDesk();
      await homeInBackground((index: whole, tracks: List<Track>.of(library.tracks), quick: 'all', limit: 20, lastfm: false), {}, desk: fresh);
      write('HOME cost of a new copy ${clock.elapsedMilliseconds} ms');
      fresh.close();
    }
    const visits = [AppSection.home, AppSection.library, AppSection.playlists, AppSection.favorites, AppSection.songs, AppSection.artists, AppSection.albums, AppSection.genres, AppSection.years, AppSection.folders, AppSection.history, AppSection.downloads, AppSection.discover, AppSection.insights];
    for (var n = 0; n < 3; n++) {
      for (final s in visits) { await _open(library, s, 'pass$n'); if (n == 2) await _open(library, AppSection.home, 'back from ${s.name}'); }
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
  for (var p = 0; p < 60; p++) {
    await store.setPlaylistCover(await store.createPlaylist('A capa $p'), files[p].readAsBytesSync());
  }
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

// Where the time of the interface goes, asked to the VM service of the app.
import 'dart:async';
import 'dart:convert';
import 'dart:developer' as dev;
import 'dart:io';
import 'dart:isolate';

import 'memory_check.dart' show write;

Future<void> profile(String name, Future<void> Function() work, {int top = 45}) async {
  final info = await dev.Service.getInfo();
  final server = info.serverWebSocketUri;
  if (server == null) {
    write('no VM service');
    return work();
  }
  final socket = await WebSocket.connect('$server');
  final waiting = <String, Completer<Map<String, dynamic>>>{};
  socket.listen((data) {
    final map = jsonDecode(data as String) as Map<String, dynamic>;
    waiting.remove(map['id'])?.complete(map);
  });
  var next = 0;
  Future<Map<String, dynamic>> ask(String method, Map<String, Object?> params) {
    final id = '${next++}';
    final done = waiting[id] = Completer();
    socket.add(jsonEncode({'jsonrpc': '2.0', 'id': id, 'method': method, 'params': params}));
    return done.future;
  }
  final isolate = dev.Service.getIsolateId(Isolate.current)!;
  await ask('clearCpuSamples', {'isolateId': isolate});
  final from = dev.Timeline.now;
  await work();
  final until = dev.Timeline.now;
  final answer = await ask('getCpuSamples', {
    'isolateId': isolate,
    'timeOriginMicros': from,
    'timeExtentMicros': until - from,
  });
  await socket.close();
  final result = answer['result'] as Map<String, dynamic>?;
  if (result == null) {
    write('PROFILE $name: ${answer['error']}');
    return;
  }
  final functions = result['functions'] as List;
  String label(int i) {
    final f = functions[i] as Map;
    final inner = f['function'] as Map;
    var text = inner['name'] as String? ?? '?';
    var owner = inner['owner'];
    while (owner is Map && owner['type'] != '@Library') {
      text = '${owner['name']}.$text';
      owner = owner['owner'];
    }
    return '$text  ${(f['resolvedUrl'] as String? ?? '').replaceFirst('package:', '')}';
  }
  final samples = result['samples'] as List;
  final all = <int, int>{}, own = <int, int>{};
  for (final sample in samples) {
    final stack = (sample['stack'] as List).cast<int>();
    if (stack.isEmpty) continue;
    own.update(stack.first, (n) => n + 1, ifAbsent: () => 1);
    for (final f in stack.toSet()) {
      all.update(f, (n) => n + 1, ifAbsent: () => 1);
    }
  }
  final period = (result['samplePeriod'] as int) / 1000;
  write('PROFILE $name: ${samples.length} samples of $period ms');
  void list(String title, Map<int, int> of, bool Function(String) keep) {
    write('  $title');
    final order = of.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    var shown = 0;
    for (final e in order) {
      final text = label(e.key);
      if (!keep(text)) continue;
      write('    ${(e.value * period).round()} ms  $text');
      if (++shown >= top) break;
    }
  }
  list('with what they call, in the app', all, (t) => t.contains('music_time/'));
  list('by themselves', own, (_) => true);
}

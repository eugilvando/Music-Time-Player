import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Reads pictures through a connection of its own. The main connection runs
/// one statement at a time, so covers used to wait for everything in front of
/// them: a synchronization, a backup or the preparation of the library.
class CoverReader {
  CoverReader(this.path);
  final String path;

  SendPort? _worker;
  ReceivePort? _answers;
  Future<bool>? _starting;
  final _waiting = <int, Completer<Uint8List?>>{};
  int _next = 0;
  bool _closed = false;

  /// Null in [found] is a query without a picture. False means that this
  /// reader cannot be used, and the main connection must answer.
  Future<(bool usable, Uint8List? found)> read(String sql, Object? id) async {
    if (_closed || !await (_starting ??= _start())) return (false, null);
    if (_closed) return (false, null);
    final number = _next++;
    final answer = _waiting[number] = Completer<Uint8List?>();
    _worker!.send((number, sql, id));
    try {
      return (true, await answer.future);
    } catch (_) {
      return (false, null);
    }
  }

  Future<bool> _start() async {
    // A database in memory, or in a test without a file, has one connection.
    if (path == inMemoryDatabasePath || !await File(path).exists()) {
      return false;
    }
    final answers = _answers = ReceivePort();
    final ready = Completer<bool>();
    answers.listen((message) {
      switch (message) {
        case SendPort port:
          _worker = port;
          if (!ready.isCompleted) ready.complete(true);
        case (int number, TransferableTypedData? bytes):
          _waiting
              .remove(number)
              ?.complete(bytes?.materialize().asUint8List());
        case (int number, String error):
          _waiting.remove(number)?.completeError(StateError(error));
        case _:
          // The worker ended.
          if (!ready.isCompleted) ready.complete(false);
          _fail();
      }
    });
    try {
      await Isolate.spawn(
        _work,
        (answers.sendPort, path),
        onExit: answers.sendPort,
        onError: answers.sendPort,
        debugName: 'covers',
      );
    } catch (_) {
      if (!ready.isCompleted) ready.complete(false);
    }
    return ready.future.timeout(
      const Duration(seconds: 10),
      onTimeout: () => false,
    );
  }

  void _fail() {
    for (final answer in _waiting.values) {
      answer.completeError(StateError('Cover reader closed'));
    }
    _waiting.clear();
    _worker = null;
    _starting = Future.value(false);
    _answers?.close();
  }

  /// Waits for the connection to close: the file may be moved next.
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    if (_starting == null || !await _starting!) return;
    final worker = _worker;
    if (worker == null) return;
    final done = ReceivePort();
    worker.send(done.sendPort);
    await done.first.timeout(const Duration(seconds: 5), onTimeout: () => null);
    done.close();
    _fail();
  }
}

Future<void> _work((SendPort, String) start) async {
  final (answers, path) = start;
  final factory = createDatabaseFactoryFfi(
    ffiInit: sqfliteFfiInit,
    noIsolate: true,
  );
  final Database db;
  try {
    db = await factory.openDatabase(
      path,
      options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
    );
    await db.rawQuery('PRAGMA busy_timeout=4000');
    await db.rawQuery('PRAGMA cache_size=-1024');
  } catch (_) {
    answers.send(null);
    return;
  }
  final requests = ReceivePort();
  answers.send(requests.sendPort);
  await for (final request in requests) {
    if (request is SendPort) {
      requests.close();
      await db.close();
      request.send(true);
      return;
    }
    final (number, sql, id) = request as (int, String, Object?);
    try {
      final rows = await db.rawQuery(sql, [id]);
      final bytes = rows.isEmpty ? null : rows.first.values.first;
      answers.send((
        number,
        bytes is Uint8List ? TransferableTypedData.fromList([bytes]) : null,
      ));
    } catch (error) {
      answers.send((number, '$error'));
    }
  }
}

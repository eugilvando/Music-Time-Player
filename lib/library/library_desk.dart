import 'dart:async';
import 'dart:collection';
import 'dart:isolate';

import 'package:flutter/foundation.dart';

import '../domain/track.dart';
import 'catalog.dart';

/// For the measure.
final deskLog = <String>[];
final _since = Stopwatch()..start();

/// Where the lists of the library are worked out, away from the interface.
///
/// Before, each list copied the whole library to an isolate of its own, and
/// the interface waited for the copy. Here the library goes once, in small
/// parts, and stays for the next questions. After some time without any the
/// copy is thrown away, so that at rest nothing more is kept.
class LibraryDesk {
  LibraryDesk({this.patience = const Duration(seconds: 20)});

  /// The one of the app.
  static final shared = LibraryDesk();

  /// How long the copy waits for another question.
  final Duration patience;

  /// Songs in each part: a few milliseconds of the interface.
  static const _share = 500;

  final _waiting = Queue<_Question>();

  /// What is prepared before anyone needs it.
  final _calm = Queue<_Question>();
  _Question? _current;
  Iterator<Object>? _parts;
  Isolate? _worker;
  SendPort? _port;
  RawReceivePort? _answers;

  // What the worker already has.
  List<Track>? _tracks;
  Map<String, Map<String, Object?>>? _stats;
  Map<String, List<Map<String, Object?>>>? _sources;

  /// How many times songs were sent, for the tests.
  @visibleForTesting
  int copies = 0;

  /// How many times only the songs that changed were sent, for the tests.
  @visibleForTesting
  int updates = 0;

  /// Counts that changed in the map the worker already has.
  final _played = <String, Map<String, Object?>>{};

  /// [rows] of [stats] changed. Without them, all of it is sent again.
  void played(
    Map<String, Map<String, Object?>> stats, [
    Map<String, Map<String, Object?>>? rows,
  ]) {
    if (!identical(_stats, stats)) return;
    if (rows == null) {
      _stats = null;
      _played.clear();
    } else {
      _played.addAll(rows);
    }
  }

  @visibleForTesting
  bool get awake => _worker != null;

  /// [work] over [index], in the worker. [work] has to be a function of its
  /// own, without anything of the interface. With [ahead], nobody waits for
  /// it: everything else that is asked goes first. [name] is for [hurry].
  Future<R> ask<Q, R>(
    CatalogIndex index,
    R Function(CatalogIndex index, Q question) work,
    Q question, {
    bool ahead = false,
    String? name,
  }) => _ask(index, true, work, question, ahead: ahead, name: name);

  /// Somebody is looking at a page that waits for the question of this
  /// [name]: it is the next one, whatever it was asked for.
  void hurry(String name) {
    for (final line in [_calm, _waiting]) {
      for (final question in line) {
        if (question.name != name) continue;
        line.remove(question);
        _waiting.addFirst(question);
        return;
      }
    }
  }

  /// The same for a question that only needs the songs.
  Future<R> askTracks<Q, R>(
    List<Track> tracks,
    R Function(CatalogIndex index, Q question) work,
    Q question, {
    bool ahead = false,
    String? name,
  }) => _ask(
    CatalogIndex(
      tracks: tracks,
      favorites: const {},
      offline: const {},
      stats: const {},
      sources: const {},
    ),
    false,
    work,
    question,
    ahead: ahead,
    name: name,
  );

  Future<R> _ask<Q, R>(
    CatalogIndex index,
    bool whole,
    R Function(CatalogIndex index, Q question) work,
    Q question, {
    bool ahead = false,
    String? name,
  }) {
    final asked = _Question<R>(index, whole, _Job<Q, R>(work, question), name);
    (ahead ? _calm : _waiting).add(asked);
    _next();
    return asked.answer.future;
  }

  void _next() {
    if (_current != null) return;
    final line = _waiting.isNotEmpty ? _waiting : _calm;
    if (line.isEmpty) return;
    final question = _current = line.removeFirst();
    question.began = _since.elapsedMilliseconds;
    _parts = _pack(question).iterator;
    if (_port != null) return _send();
    if (_worker != null) return;
    final answers = _answers = RawReceivePort(null, 'library desk');
    answers.handler = (Object? message) {
      // A late word of a worker already gone.
      if (identical(answers, _answers)) _hear(message);
    };
    Isolate.spawn(
      _work,
      (answers.sendPort, patience),
      onExit: answers.sendPort,
      debugName: 'library',
    ).then(
      (worker) {
        if (identical(answers, _answers)) {
          _worker = worker;
        } else {
          worker.kill(priority: Isolate.immediate);
        }
      },
      onError: (Object error, StackTrace stack) {
        if (identical(answers, _answers)) _gone(error, stack);
      },
    );
  }

  /// The parts are made one at a time, as the worker takes them.
  Iterable<Object> _pack(_Question<Object?> question) sync* {
    final index = question.index;
    final change = _change(_tracks, index.tracks);
    if (change != null) {
      updates++;
      _tracks = List.of(index.tracks);
      final (places, fresh) = change;
      for (var i = 0; i < fresh.length; i += _share) {
        yield _Fresh(fresh.sublist(i, _end(i, fresh.length)));
      }
      yield _Places(places);
    } else if (!_same(_tracks, index.tracks)) {
      copies++;
      final tracks = _tracks = List.of(index.tracks);
      yield const _Clear('tracks');
      for (var i = 0; i < tracks.length; i += _share) {
        yield _Songs(tracks.sublist(i, _end(i, tracks.length)));
      }
    }
    if (question.whole && !identical(_stats, index.stats)) {
      _stats = index.stats;
      _played.clear();
      final rows = index.stats.entries.toList();
      yield const _Clear('stats');
      for (var i = 0; i < rows.length; i += _share) {
        yield _Stats([
          for (final row in rows.getRange(i, _end(i, rows.length)))
            (row.key, row.value),
        ]);
      }
    }
    if (question.whole && _played.isNotEmpty) {
      final rows = [for (final e in _played.entries) (e.key, e.value)];
      _played.clear();
      yield _Stats(rows);
    }
    if (question.whole && !identical(_sources, index.sources)) {
      _sources = index.sources;
      final rows = index.sources.entries.toList();
      yield const _Clear('sources');
      for (var i = 0; i < rows.length; i += _share) {
        yield _Sources([
          for (final row in rows.getRange(i, _end(i, rows.length)))
            (row.key, row.value),
        ]);
      }
    }
    if (question.whole) {
      yield _Marks(
        index.favorites,
        index.offline,
        index.collectionFavorites,
        index.mergeArtists,
        index.mergeAlbums,
        index.outOfMixes,
      );
    }
    yield question.job;
  }

  static int _end(int from, int length) =>
      from + _share < length ? from + _share : length;

  /// How to make [next] out of the songs the worker has: the place of each
  /// one, or -1 for the next of the new songs. Null when nothing changed or
  /// when it is not worth it.
  static (Int32List, List<Track>)? _change(
    List<Track>? before,
    List<Track> next,
  ) {
    if (before == null || before.isEmpty || next.isEmpty) return null;
    if (_same(before, next)) return null;
    final most = next.length ~/ 4;
    final places = Int32List(next.length);
    final fresh = <Track>[];
    Map<Track, int>? elsewhere;
    for (var i = 0; i < next.length; i++) {
      final track = next[i];
      if (i < before.length && identical(before[i], track)) {
        places[i] = i;
        continue;
      }
      elsewhere ??= () {
        final all = Map<Track, int>.identity();
        for (var n = 0; n < before.length; n++) {
          all[before[n]] = n;
        }
        return all;
      }();
      final place = elsewhere[track];
      places[i] = place ?? -1;
      if (place != null) continue;
      fresh.add(track);
      if (fresh.length > most) return null;
    }
    return (places, fresh);
  }

  static bool _same(List<Track>? a, List<Track> b) {
    if (a == null || a.length != b.length) return false;
    for (var i = 0; i < b.length; i++) {
      if (!identical(a[i], b[i])) return false;
    }
    return true;
  }

  void _send() {
    try {
      final parts = _parts;
      if (parts != null && parts.moveNext()) { if (parts.current is _Job) _current!.sent = _since.elapsedMilliseconds; _port!.send(parts.current); }
    } catch (error, stack) {
      // Something that cannot go to another isolate.
      _gone(error, stack);
    }
  }

  void _hear(Object? message) {
    switch (message) {
      case SendPort():
        _port = message;
        _send();
      case _Taken():
        _send();
      case _Answer(:final value):
        final question = _current!;
        final now = _since.elapsedMilliseconds;
        deskLog.add('${RegExp(r"'([^']+)'").firstMatch('${question.job.name}')?[1]}: asked ${question.asked}, waited ${question.began - question.asked}, copy ${question.sent - question.began}, work ${now - question.sent}');
        _current = _parts = null;
        question.finish(value);
        _next();
      case _Failure(:final error, :final stack):
        final question = _current!;
        _current = _parts = null;
        question.answer.completeError(RemoteError(error, stack));
        _next();
      case _Idle():
        if (_current == null) _forget();
      case null:
        _gone(StateError('The library worker ended'), StackTrace.current);
    }
  }

  void _forget() {
    // Also when the name of the worker did not arrive yet.
    _port?.send(null);
    _worker?.kill(priority: Isolate.immediate);
    _answers?.close();
    _worker = _port = _answers = null;
    _tracks = _stats = _sources = null;
    _played.clear();
  }

  void _gone(Object error, StackTrace stack) {
    _forget();
    final question = _current;
    _current = _parts = null;
    question?.answer.completeError(error, stack);
    _next();
  }

  /// Ends the worker, with what it was doing.
  void close() {
    _waiting.clear();
    _calm.clear();
    _current = _parts = null;
    _forget();
  }
}

class _Question<R> {
  _Question(this.index, this.whole, this.job, this.name);
  final CatalogIndex index;
  final bool whole;
  final _Job<Object?, R> job;
  final asked = _since.elapsedMilliseconds;
  int began = 0, sent = 0;
  final String? name;
  final answer = Completer<R>();
  void finish(Object? value) => answer.complete(value as R);
}

class _Job<Q, R> {
  const _Job(this.work, this.question);
  final R Function(CatalogIndex index, Q question) work;
  final Q question;
  Object get name => work;
  R run(CatalogIndex index) => work(index, question);
}

class _Clear {
  const _Clear(this.what);
  final String what;
}

class _Songs {
  const _Songs(this.tracks);
  final List<Track> tracks;
}

class _Fresh {
  const _Fresh(this.tracks);
  final List<Track> tracks;
}

class _Places {
  const _Places(this.places);
  final Int32List places;
}

class _Stats {
  const _Stats(this.rows);
  final List<(String, Map<String, Object?>)> rows;
}

class _Sources {
  const _Sources(this.rows);
  final List<(String, List<Map<String, Object?>>)> rows;
}

class _Marks {
  const _Marks(
    this.favorites,
    this.offline,
    this.collections,
    this.mergeArtists,
    this.mergeAlbums,
    this.out,
  );
  final Set<String> favorites, offline, collections, out;
  final bool mergeArtists, mergeAlbums;
}

class _Taken {
  const _Taken();
}

class _Idle {
  const _Idle();
}

class _Answer {
  const _Answer(this.value);
  final Object? value;
}

class _Failure {
  const _Failure(this.error, this.stack);
  final String error, stack;
}

/// The other side.
void _work((SendPort, Duration) start) {
  final (answers, patience) = start;
  final port = ReceivePort();
  var tracks = <Track>[];
  final fresh = <Track>[];
  var stats = <String, Map<String, Object?>>{};
  var sources = <String, List<Map<String, Object?>>>{};
  var marks = const _Marks({}, {}, {}, false, false, {});
  // Keeps what was worked out for the songs between questions.
  CatalogIndex? index;
  Timer? rest;
  port.listen((message) {
    rest?.cancel();
    switch (message) {
      case null:
        port.close();
        return;
      case _Clear(:final what):
        index = null;
        if (what == 'tracks') tracks = [];
        if (what == 'stats') stats = {};
        if (what == 'sources') sources = {};
      case _Songs(tracks: final more):
        tracks.addAll(more);
      case _Fresh(tracks: final more):
        fresh.addAll(more);
      case _Places(:final places):
        index = null;
        var next = 0;
        tracks = [
          for (final place in places)
            place < 0 ? fresh[next++] : tracks[place],
        ];
        fresh.clear();
      case _Stats(:final rows):
        for (final (id, row) in rows) {
          stats[id] = row;
        }
        index?.forgetPlays([for (final (id, _) in rows) id]);
      case _Sources(:final rows):
        for (final (id, row) in rows) {
          sources[id] = row;
        }
      case _Marks():
        if (!setEquals(marks.favorites, message.favorites) ||
            !setEquals(marks.offline, message.offline) ||
            !setEquals(marks.collections, message.collections) ||
            !setEquals(marks.out, message.out) ||
            marks.mergeArtists != message.mergeArtists ||
            marks.mergeAlbums != message.mergeAlbums) {
          index = null;
          marks = message;
        }
      case _Job():
        try {
          final own = index ??= CatalogIndex(
            tracks: tracks,
            favorites: marks.favorites,
            offline: marks.offline,
            stats: stats,
            sources: sources,
            collectionFavorites: marks.collections,
            mergeArtists: marks.mergeArtists,
            mergeAlbums: marks.mergeAlbums,
            outOfMixes: marks.out,
          );
          answers.send(_Answer(message.run(own)));
        } catch (error, stack) {
          answers.send(_Failure('$error', '$stack'));
        }
        rest = Timer(patience, () => answers.send(const _Idle()));
        return;
    }
    answers.send(const _Taken());
  });
  answers.send(port.sendPort);
}

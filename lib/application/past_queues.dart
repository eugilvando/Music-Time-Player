import 'dart:async';
import 'dart:convert';
import 'dart:io' show gzip;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../domain/track.dart';
import 'player_controller.dart';

/// A queue that was changed for another before its end.
@immutable
class PastQueue {
  const PastQueue({
    required this.id,
    required this.name,
    required this.song,
    required this.covers,
    required this.index,
    required this.length,
    required this.position,
    required this.at,
    required this.mark,
  });

  final int id, index, length;

  /// The playlist, album or mix it came from; empty when there is none.
  final String name;

  /// The song it stopped at.
  final String song;

  /// Songs whose covers stand for the queue, at most two.
  final List<String> covers;
  final Duration position;
  final DateTime at;

  /// The same for queues with the same songs, in any order.
  final String mark;
}

/// The last queues that did not get to the end, to go back to them.
class PastQueues extends ChangeNotifier {
  PastQueues(this.database, this.player, this.library) {
    player.onLeft = (left) => unawaited(_left(left));
  }
  static const most = 20;

  final Database database;
  final PlayerController player;
  final Iterable<Track> Function() library;

  List<PastQueue> items = const [];

  /// The panel of the queue is showing these and not the current one.
  bool get shown => _shown;
  bool _shown = false;
  set shown(bool value) {
    if (_shown == value) return;
    _shown = value;
    notifyListeners();
  }

  /// Opens the panel of the queue on these.
  VoidCallback? onShowAll;

  /// Keeps the queue of the player after a change made from here.
  Future<void> Function()? onSave;

  /// Asks for a name and makes a playlist.
  Future<void> Function(List<Track> tracks)? onSavePlaylist;

  /// A queue was just left for another.
  void Function(PastQueue queue)? onKept;

  /// Songs of the queues left since the app opened: music that is not in the
  /// library can only come from here.
  final _live = <int, List<Track>>{};
  final _coverTracks = <String, Track>{};
  int _quiet = 0;
  bool _disposed = false;
  Future<void> _work = Future.value();

  Future<T> _after<T>(Future<T> Function() task) {
    final next = _work.then((_) => task());
    _work = next.then((_) {}, onError: (_) {});
    return next;
  }

  Future<void> load() => _after(_read);

  Future<void> _read() async {
    final rows = await database.query(
      'past_queues',
      columns: [
        'id',
        'name',
        'song',
        'covers',
        'current_index',
        'length',
        'position_ms',
        'at',
        'mark',
      ],
      orderBy: 'at DESC, id DESC',
    );
    if (_disposed) return;
    items = [
      for (final row in rows)
        PastQueue(
          id: row['id'] as int,
          name: row['name'] as String,
          song: row['song'] as String,
          covers: (jsonDecode(row['covers'] as String) as List).cast<String>(),
          index: row['current_index'] as int,
          length: row['length'] as int,
          position: Duration(milliseconds: row['position_ms'] as int),
          at: DateTime.fromMillisecondsSinceEpoch(row['at'] as int),
          mark: row['mark'] as String,
        ),
    ];
    final wanted = {for (final item in items) ...item.covers};
    if (wanted.any((id) => !_coverTracks.containsKey(id))) {
      for (final track in library()) {
        if (wanted.contains(track.id)) _coverTracks[track.id] = track;
      }
    }
    notifyListeners();
  }

  Track? cover(String id) => _coverTracks[id];

  static String _markOf(List<Track> tracks) {
    var sum = 0;
    for (final track in tracks) {
      var hash = 0x811c9dc5;
      for (final unit in track.id.codeUnits) {
        hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
      }
      sum = (sum + hash) & 0xffffffffffff;
    }
    return '${tracks.length}:$sum';
  }

  static List<int> _pack((List<String>, List<int>?) queue) => gzip.encode(
    utf8.encode(jsonEncode({'t': queue.$1, 'o': ?queue.$2})),
  );

  Future<(List<String>, List<int>?)> _unpack(int id) async {
    final rows = await database.query(
      'past_queues',
      columns: ['tracks'],
      where: 'id=?',
      whereArgs: [id],
    );
    if (rows.isEmpty) return (const <String>[], null);
    final value =
        jsonDecode(
              utf8.decode(gzip.decode(rows.first['tracks'] as List<int>)),
            )
            as Map;
    return (
      (value['t'] as List).cast<String>(),
      (value['o'] as List?)?.cast<int>(),
    );
  }

  /// The same list, even if a song came in or out of it since.
  Future<bool> _same(PastQueue item, String name, Set<String> ids) async {
    if (name.isEmpty || item.name != name) return false;
    final (old, _) = await _unpack(item.id);
    return old.where(ids.contains).length * 2 >= old.length;
  }

  Future<void> _left(LeftQueue left) async {
    final quiet = _quiet > 0;
    try {
      final kept = await _after(() async {
        final mark = _markOf(left.tracks), name = left.title?.trim() ?? '';
        final ids = [for (final track in left.tracks) track.id];
        final known = ids.toSet();
        for (final item in items) {
          if (item.mark == mark || await _same(item, name, known)) {
            await _delete(item.id);
          }
        }
        if (left.finished) {
          await _read();
          return null;
        }
        final now = left.tracks[left.index];
        final covers = <String, Track>{};
        for (final track in [now, ...left.tracks]) {
          if (covers.length == 2) break;
          if (track.hasArtwork || track.cover != null) {
            covers.putIfAbsent(track.album.trim().toLowerCase(), () => track);
          }
        }
        if (covers.isEmpty) covers[''] = now;
        for (final track in covers.values) {
          _coverTracks[track.id] = track;
        }
        // The whole library in a queue must not hold the interface.
        final packed = ids.length > 2000
            ? await compute(_pack, (ids, left.order))
            : _pack((ids, left.order));
        final id = await database.insert('past_queues', {
          'name': name,
          'song': now.title,
          'covers': jsonEncode([for (final track in covers.values) track.id]),
          'current_index': left.index,
          'length': ids.length,
          'position_ms': left.position.inMilliseconds,
          'at': DateTime.now().millisecondsSinceEpoch,
          'mark': mark,
          'tracks': packed,
        });
        _live[id] = left.tracks;
        await _read();
        for (final old in items.skip(most).toList()) {
          await _delete(old.id);
        }
        if (items.length > most) await _read();
        return items.where((item) => item.id == id).firstOrNull;
      });
      if (kept != null && !quiet && !_disposed) onKept?.call(kept);
    } catch (_) {
      // The music goes on; only the way back to that queue is lost.
    }
  }

  Future<void> _delete(int id) async {
    await database.delete('past_queues', where: 'id=?', whereArgs: [id]);
    _live.remove(id);
  }

  /// Its songs that still exist and where it stopped among them.
  Future<({List<Track> tracks, int index, Duration position, List<int>? order})>
  read(PastQueue item) async {
    final (ids, order) = await _after(() => _unpack(item.id));
    final wanted = ids.toSet();
    final found = {
      for (final track in _live[item.id] ?? const <Track>[]) track.id: track,
    };
    for (final track in library()) {
      if (wanted.contains(track.id)) found[track.id] = track;
    }
    final tracks = [for (final id in ids) ?found[id]];
    final there =
        ids.isNotEmpty &&
        found.containsKey(ids[item.index.clamp(0, ids.length - 1)]);
    final index = ids.take(item.index).where(found.containsKey).length;
    return (
      tracks: tracks,
      index: tracks.isEmpty ? 0 : index.clamp(0, tracks.length - 1),
      position: there ? item.position : Duration.zero,
      order: tracks.length == ids.length ? order : null,
    );
  }

  /// Changes the queue without offering the way back: the one that was playing
  /// only goes to the list.
  Future<void> quietly(Future<void> Function() change) async {
    _quiet++;
    try {
      await change();
    } finally {
      _quiet--;
    }
  }

  Future<void> _drop(PastQueue item) => _after(() async {
    await _delete(item.id);
    await _read();
  });

  /// Plays it from where it stopped or [again] from its first song, and what
  /// was playing takes its place. False when none of its songs exists anymore.
  Future<bool> resume(PastQueue item, {bool again = false}) async {
    final kept = await read(item);
    await _drop(item);
    if (kept.tracks.isEmpty) return false;
    await quietly(
      () => player.resumeQueue(
        kept.tracks,
        again ? 0 : kept.index,
        again ? Duration.zero : kept.position,
        title: item.name.isEmpty ? null : item.name,
        order: kept.order,
      ),
    );
    await onSave?.call();
    return true;
  }

  /// Puts what was left of it after the current queue, without the songs that
  /// are already there. Says how many came in, or null when it was not possible.
  Future<int?> merge(PastQueue item) async {
    final kept = await read(item);
    if (!await player.opened()) return null;
    final there = {for (final track in player.queue) track.id};
    final rest = [
      for (final track in kept.tracks.skip(kept.index))
        if (there.add(track.id)) track,
    ];
    if (rest.isNotEmpty) {
      await player.insertTracks(rest, player.queue.length);
    }
    await _drop(item);
    await onSave?.call();
    return rest.length;
  }

  /// Takes queues out of the list. The answer puts them back.
  Future<Future<void> Function()> remove(List<PastQueue> gone) =>
      _after(() async {
        final live = {for (final item in gone) item.id: ?_live[item.id]};
        final rows = <Map<String, Object?>>[];
        for (final item in gone) {
          rows.addAll(
            await database.query(
              'past_queues',
              where: 'id=?',
              whereArgs: [item.id],
            ),
          );
          await _delete(item.id);
        }
        await _read();
        return () => _after(() async {
          for (final row in rows) {
            await database.insert('past_queues', Map.of(row));
          }
          _live.addAll(live);
          await _read();
        });
      });

  @override
  void dispose() {
    _disposed = true;
    player.onLeft = null;
    super.dispose();
  }

  static PastQueues? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PastQueuesScope>()?.notifier;
}

class PastQueuesScope extends InheritedNotifier<PastQueues> {
  const PastQueuesScope({
    super.key,
    required PastQueues queues,
    required super.child,
  }) : super(notifier: queues);
}

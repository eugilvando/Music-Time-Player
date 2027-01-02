import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;

import '../domain/track.dart';
import 'library_store.dart';

/// A number for [texts], the same in every opening of the app.
int textsMark(Iterable<String> texts) {
  var mark = 0xcbf29ce484222325;
  for (final text in texts) {
    for (var i = 0; i < text.length; i++) {
      mark = (mark ^ text.codeUnitAt(i)) * 0x100000001b3;
    }
    mark = (mark ^ 0x1ffff) * 0x100000001b3;
  }
  return mark;
}

/// The places of songs as text, to keep with other values.
String placesText(Uint32List places) => base64Encode(
  places.buffer.asUint8List(places.offsetInBytes, places.lengthInBytes),
);
Uint32List placesOfText(Object? text) =>
    Uint32List.sublistView(base64Decode(text! as String));

/// Groups of songs in two lists of numbers and one of texts: a library has
/// thousands of them.
Map<String, Object?> groupsKept(List<(String, String, Uint32List)> groups) {
  final places = BytesBuilder(copy: false);
  for (final (_, _, songs) in groups) {
    places.add(
      songs.buffer.asUint8List(songs.offsetInBytes, songs.lengthInBytes),
    );
  }
  return {
    'names': [for (final (id, name, _) in groups) ...[id, name]],
    'sizes': placesText(
      Uint32List.fromList([for (final (_, _, songs) in groups) songs.length]),
    ),
    'places': base64Encode(places.takeBytes()),
  };
}

List<(String, String, Uint32List)> groupsFrom(Object? kept) {
  final values = kept! as Map<String, dynamic>, names = values['names'] as List;
  final places = placesOfText(values['places']);
  final result = <(String, String, Uint32List)>[];
  var from = 0;
  for (final (i, size) in placesOfText(values['sizes']).indexed) {
    result.add((
      names[i * 2] as String,
      names[i * 2 + 1] as String,
      Uint32List.sublistView(places, from, from += size),
    ));
  }
  return result;
}

String _encode(Object? body) => jsonEncode(body);

/// Lists that take a whole reading of the library, kept for the next openings
/// of the app: they are worked out again only when what they were made of
/// changed. Songs are kept by their places in the library.
class ReadyLists {
  const ReadyLists(this.store);
  final LibraryStore store;

  static final _marks = Expando<(int, int)>();

  /// Names exactly [tracks], with what is written in them, and [more]. Null
  /// when the library changed after they were read: what comes from them is
  /// for now only.
  Future<String?> stamp(
    List<Track> tracks, [
    Iterable<String> more = const [],
  ]) async {
    try {
      final version = await store.catalogVersion();
      if (version != store.listedVersion) return null;
      final known = _marks[tracks];
      final mark = known != null && known.$1 == tracks.length
          ? known.$2
          : textsMark([for (final t in tracks) t.id]);
      _marks[tracks] = (tracks.length, mark);
      return '1|$version|${tracks.length}|$mark|${textsMark(more)}';
    } catch (_) {
      return null;
    }
  }

  Future<void> _table() => store.database.execute(
    'CREATE TABLE IF NOT EXISTS ready_lists(name TEXT PRIMARY KEY,stamp TEXT NOT NULL,body TEXT NOT NULL)',
  );

  /// What was kept of [name]; null when it is of other songs.
  Future<Map<String, dynamic>?> read(String name, String stamp) async {
    try {
      await _table();
      final row = (await store.database.query(
        'ready_lists',
        where: 'name=? AND stamp=?',
        whereArgs: [name, stamp],
      )).firstOrNull;
      final text = row?['body'] as String?;
      if (text == null) return null;
      // A large one is taken apart away from the interface.
      return (text.length > 100000
              ? await compute(jsonDecode, text)
              : jsonDecode(text))
          as Map<String, dynamic>;
    } catch (_) {
      return null; // It is worked out again.
    }
  }

  /// [make], or what it gave in another opening of the app when nothing it is
  /// made of changed: the library and [marks]. Without marks it is never
  /// kept, and without [keep] it is not written.
  Future<T> once<T>(
    String name,
    List<Track> tracks,
    List<String>? marks, {
    required T Function(Map<String, dynamic> kept) from,
    required Map<String, Object?> Function(T value) to,
    required Future<T> Function() make,
    bool keep = true,
  }) async {
    final stamp = marks == null ? null : await this.stamp(tracks, marks);
    if (stamp == null) return make();
    if (await read(name, stamp) case final kept?) {
      try {
        return from(kept);
      } catch (_) {
        // Written by another version.
      }
    }
    final value = await make();
    if (keep && await this.stamp(tracks, marks!) == stamp) {
      unawaited(save(name, stamp, to(value), large: tracks.length > 1000));
    }
    return value;
  }

  Future<void> save(
    String name,
    String stamp,
    Map<String, Object?> body, {
    bool large = false,
  }) async {
    try {
      await _table();
      await store.database.rawInsert(
        'INSERT OR REPLACE INTO ready_lists(name,stamp,body) VALUES(?,?,?)',
        [name, stamp, large ? await compute(_encode, body) : jsonEncode(body)],
      );
    } catch (_) {
      // The next opening works it out.
    }
  }
}

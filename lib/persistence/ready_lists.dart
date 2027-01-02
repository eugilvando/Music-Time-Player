import 'dart:convert';
import 'dart:typed_data';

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
      return row == null
          ? null
          : jsonDecode(row['body'] as String) as Map<String, dynamic>;
    } catch (_) {
      return null; // It is worked out again.
    }
  }

  Future<void> save(String name, String stamp, Map<String, Object?> body) async {
    try {
      await _table();
      await store.database.rawInsert(
        'INSERT OR REPLACE INTO ready_lists(name,stamp,body) VALUES(?,?,?)',
        [name, stamp, jsonEncode(body)],
      );
    } catch (_) {
      // The next opening works it out.
    }
  }
}

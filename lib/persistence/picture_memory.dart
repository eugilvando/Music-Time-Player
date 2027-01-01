import 'dart:typed_data';

import 'package:flutter/foundation.dart' show listEquals;

/// The last covers of playlists that were read, for the page to open with
/// them. At most [limit] bytes: the ones used longer ago go first.
class PictureMemory {
  PictureMemory({this.limit = 16 * 1024 * 1024});
  final int limit;
  final _pictures = <int, Uint8List>{};
  int _size = 0;

  /// How much more fits.
  int get room => limit - _size;
  bool has(int id) => _pictures.containsKey(id);

  Uint8List? peek(int id) {
    final picture = _pictures.remove(id);
    if (picture != null) _pictures[id] = picture;
    return picture;
  }

  /// Keeps what was read now and gives it back; when it is the same as
  /// before, the one of before, so that nothing is drawn again.
  Uint8List? keep(int id, Uint8List? picture) {
    final before = _pictures.remove(id);
    if (before != null) _size -= before.length;
    if (picture == null) return null;
    final value = before != null && listEquals(before, picture)
        ? before
        : picture;
    if (value.length > limit) return value;
    _pictures[id] = value;
    _size += value.length;
    while (_size > limit) {
      _size -= _pictures.remove(_pictures.keys.first)!.length;
    }
    return value;
  }

  void clear() {
    _pictures.clear();
    _size = 0;
  }
}

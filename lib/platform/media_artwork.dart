import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as path;

/// Cover files handed to the operating system media controls.
///
/// Only the current and the previous image are kept, because the system may
/// still be reading the previous one while the new track is published.
class MediaArtworkFiles {
  // The second prefix matches the per-track files written up to 3.0.11.
  static final _owned = RegExp(
    r'^(?:smtc-art|[a-f0-9]{64})-(?:[a-f0-9]{64}|fallback)\.(?:jpg|png)$',
  );
  String? _current;

  Future<String> write(Directory directory, Uint8List bytes, String hash) async {
    final jpeg = bytes.length > 2 && bytes[0] == 0xff && bytes[1] == 0xd8;
    final target = File(
      path.join(directory.path, 'smtc-art-$hash.${jpeg ? 'jpg' : 'png'}'),
    );
    if (!await target.exists()) {
      await target.writeAsBytes(bytes, flush: true);
    }
    final previous = _current;
    _current = target.path;
    if (previous != target.path) {
      await _removeStale(directory, {target.path, ?previous});
    }
    return target.path;
  }

  Future<void> _removeStale(Directory directory, Set<String> keep) async {
    try {
      await for (final file in directory.list(followLinks: false)) {
        if (file is! File ||
            !_owned.hasMatch(path.basename(file.path)) ||
            keep.any((value) => path.equals(value, file.path))) {
          continue;
        }
        try {
          await file.delete();
        } on FileSystemException {
          // A file still open by the system is retried with a later cover.
        }
      }
    } on FileSystemException {
      // Artwork maintenance never blocks the media controls.
    }
  }
}

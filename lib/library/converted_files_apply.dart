import 'dart:io';

import 'package:path/path.dart' as path;
import 'package:shared_preferences/shared_preferences.dart';

import '../persistence/library_store.dart';
import 'converted_files.dart';

const _copyPrefix = 'music_time-antes-do-vinculo-';

Future<ConversionReview> findConvertedFiles(LibraryStore store) async {
  final catalog = await store.loadTracks(
    includeCovers: false,
    includeHidden: true,
  );
  final state = await store.conversionState();
  return reviewConversion(
    catalog,
    ignored: state.excluded,
    linked: state.linked,
  );
}

/// Saves a copy of the database beside it, then moves the data of every pair.
/// Returns the copy. Only the newest copy made here is kept.
Future<String> applyConversion(
  LibraryStore store,
  SharedPreferences preferences,
  List<ConvertedPair> pairs, {
  bool hidePrevious = false,
  Directory? copies,
  DateTime? at,
}) async {
  final folder = copies ?? Directory(path.dirname(store.database.path));
  final stamp = (at ?? DateTime.now()).millisecondsSinceEpoch;
  final target = path.join(folder.path, '$_copyPrefix$stamp.db');
  await store.copyDatabase(target);
  await for (final file in folder.list()) {
    final name = path.basename(file.path);
    if (file is File &&
        name.startsWith(_copyPrefix) &&
        name != path.basename(target)) {
      try {
        await file.delete();
      } on FileSystemException {
        // An older copy in use is only extra disk space.
      }
    }
  }
  await store.relinkTracks({
    for (final pair in pairs) pair.previous.id: pair.converted.id,
  }, hidePrevious: hidePrevious);
  for (final pair in pairs) {
    final offset = preferences.getInt('lyrics.offset.${pair.previous.id}');
    if (offset != null) {
      await preferences.setInt('lyrics.offset.${pair.converted.id}', offset);
    }
  }
  return target;
}

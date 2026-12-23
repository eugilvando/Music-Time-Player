import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../domain/track.dart';
import '../persistence/library_store.dart';
import '../platform/incoming_files.dart';
import 'local_metadata.dart';
import 'm3u8.dart';
import 'playlist_batch_import.dart';
import 'playlist_reference.dart';

/// The songs of a playlist file, in its order: from the library or, when it
/// does not have them, from this computer. Nothing is added to the library.
Future<({String name, List<Track> songs, int missing})> readPlaylistFile(
  LibraryStore store,
  String file,
  List<Track> library,
) async {
  final drives = {
    for (final track in library)
      if (track.provider == 'onedrive') ?track.driveId,
  };
  final report = await compute(parsePlaylistInBackground, (
    content: await compute(readPlaylistText, file),
    filePath: file,
    tracks: library,
    drive: drives.length == 1 ? drives.single : null,
  ));
  final byId = {for (final track in library) track.id: track};
  String? place(PlaylistImportEntry entry) {
    final path = PlaylistReference.local(entry.reference, file);
    // References are compared in the Windows way; the file has its own.
    return Platform.isWindows ? path : path?.replaceAll(r'\', '/');
  }

  final loose = {
    for (final entry in report.entries)
      if (entry.trackId == null) ?place(entry),
  }.where(audioFile.hasMatch).toList();
  final here = loose.isEmpty
      ? const <String>[]
      : await compute(songsInside, loose);
  final outside = <String, Track>{};
  for (var i = 0; i < here.length; i += 25) {
    final read = await compute(
      readLocalTracks,
      here.skip(i).take(25).toList(),
    );
    for (final track in await store.addForPlayback(read)) {
      if (track.localPath != null) {
        outside[track.localPath!.toLowerCase()] = track;
      }
    }
  }
  final songs = <Track>[];
  var missing = 0;
  for (final entry in report.entries) {
    final track =
        byId[entry.trackId] ?? outside[place(entry)?.toLowerCase()];
    track == null ? missing++ : songs.add(track);
  }
  final name = report.name ?? '';
  return (
    name: name.isEmpty ? p.basenameWithoutExtension(file) : name,
    songs: songs,
    missing: missing,
  );
}

import 'package:flutter/foundation.dart';

import '../domain/track.dart';
import '../persistence/library_store.dart';
import 'converted_files.dart';
import 'library_health.dart';
import 'repair_pairs.dart';

/// Everything the maintenance page looks for, found in one reading of the
/// library. Looking changes nothing.
class LibraryCheckup {
  const LibraryCheckup({
    required this.total,
    required this.converted,
    required this.moved,
    required this.repeated,
    required this.missing,
    required this.health,
    required this.similar,
  });

  /// Songs that are in the library.
  final int total;

  /// Files that came back in another format, or under another name or folder,
  /// and the same song in two files.
  final ConversionReview converted, moved, repeated;

  /// Files that are gone and that nothing replaces.
  final List<Track> missing;

  /// Songs with something missing.
  final LibraryHealth health;

  /// Songs that look the same and that only the person can tell apart.
  final List<List<Track>> similar;

  int get incomplete => {
    for (final list in [
      health.untagged,
      health.noArtwork,
      health.unread,
      health.noDuration,
    ])
      for (final track in list) track.id,
  }.length;

  bool get clean =>
      converted.pairs.isEmpty &&
      moved.pairs.isEmpty &&
      repeated.pairs.isEmpty &&
      similar.isEmpty &&
      missing.isEmpty &&
      incomplete == 0;
}

typedef CheckupInput = ({
  List<Track> catalog,
  Set<String> excluded,
  Set<String> linked,
  Set<String> archived,
});

LibraryCheckup reviewLibrary(CheckupInput input) {
  final converted = reviewConversion(
    input.catalog,
    ignored: input.excluded,
    linked: input.linked,
  );
  // One song is in one place only: a file converted and renamed at once is
  // not offered twice.
  final taken = {
    ...input.linked,
    for (final pair in converted.pairs) ...[
      pair.previous.id,
      pair.converted.id,
    ],
  };
  final moved = reviewMoved([
    for (final track in input.catalog)
      if (!track.available || !input.excluded.contains(track.id)) track,
  ], linked: taken);
  final present = [
    for (final track in input.catalog)
      if (track.available &&
          !track.libraryHidden &&
          !input.excluded.contains(track.id) &&
          !input.linked.contains(track.id))
        track,
  ];
  final repeated = reviewDuplicates(present, linked: input.linked);
  final health = libraryHealth(present);
  final paired = {
    for (final pair in repeated.pairs) ...[
      pair.previous.id,
      pair.converted.id,
    ],
  };
  final replaced = {
    ...taken,
    for (final pair in moved.pairs) pair.previous.id,
  };
  return LibraryCheckup(
    total: present.length,
    converted: converted,
    moved: moved,
    repeated: repeated,
    missing: [
      for (final track in input.catalog)
        if (!track.available &&
            !track.libraryHidden &&
            !replaced.contains(track.id) &&
            !input.archived.contains(track.id))
          track,
    ],
    health: health,
    similar: [
      for (final group in health.duplicates)
        if (!group.every((track) => paired.contains(track.id))) group,
    ],
  );
}

Future<LibraryCheckup> checkLibrary(LibraryStore store) async {
  final catalog = await store.loadTracks(
    includeCovers: false,
    includeHidden: true,
  );
  final state = await store.conversionState();
  return compute(reviewLibrary, (
    catalog: catalog,
    excluded: state.excluded,
    linked: state.linked,
    archived: state.archived,
  ));
}

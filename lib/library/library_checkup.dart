import '../domain/track.dart';
import '../persistence/library_store.dart';
import 'catalog.dart';
import 'converted_files.dart';
import 'library_desk.dart';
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
    this.kept = 0,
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

  /// Repeated songs that the person keeps in both files.
  final int kept;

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
  Set<String> together,
});

/// Names two songs that stay together, whatever their order.
String pairKey(String a, String b) =>
    a.compareTo(b) < 0 ? '$a|$b' : '$b|$a';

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
  final all = reviewDuplicates(present, linked: input.linked);
  bool together(Track a, Track b) =>
      input.together.contains(pairKey(a.id, b.id));
  final repeated = ConversionReview(
    pairs: [
      for (final pair in all.pairs)
        if (!together(pair.previous, pair.converted)) pair,
    ],
    unmatched: all.unmatched,
    ambiguous: all.ambiguous,
    kept: all.kept,
  );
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
        if (!group.every((track) => paired.contains(track.id)) &&
            !(group.length == 2 && together(group.first, group.last)))
          group,
    ],
    kept: all.pairs.length - repeated.pairs.length,
  );
}

LibraryCheckup _review(CatalogIndex index, CheckupInput input) => reviewLibrary((
  catalog: index.tracks,
  excluded: input.excluded,
  linked: input.linked,
  archived: input.archived,
  together: input.together,
));

Future<LibraryCheckup> checkLibrary(
  LibraryStore store, {
  Set<String> together = const {},
}) async {
  final catalog = await store.loadTracks(
    includeCovers: false,
    includeHidden: true,
  );
  final state = await store.conversionState();
  return LibraryDesk.shared.askTracks(catalog, _review, (
    catalog: const <Track>[],
    excluded: state.excluded,
    linked: state.linked,
    archived: state.archived,
    together: together,
  ));
}

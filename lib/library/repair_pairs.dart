import '../domain/track.dart';
import '../persistence/library_store.dart';
import 'converted_files.dart';

String _clean(String value) =>
    value.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

/// Same source, artist, album, disc, number and title.
String? _tagKey(Track track) {
  final title = _clean(track.title);
  final artist = _clean(track.artist);
  final album = _clean(track.album);
  if (title.isEmpty || artist.isEmpty || album.isEmpty) return null;
  return '${track.provider}|${track.account.toLowerCase()}|$artist|$album|'
      '${track.discNumber ?? 1}|${track.trackNumber ?? 0}|$title';
}

/// A missing file whose song is present again under another name or folder.
/// Only exactly one missing and one present file per song are paired.
ConversionReview reviewMoved(
  List<Track> catalog, {
  Set<String> linked = const {},
}) {
  final missing = <String, List<Track>>{};
  final present = <String, List<Track>>{};
  for (final track in catalog) {
    if (linked.contains(track.id)) continue;
    final key = _tagKey(track);
    if (key == null) continue;
    ((track.available ? present : missing)[key] ??= []).add(track);
  }
  final pairs = <ConvertedPair>[];
  final unmatched = <Track>[];
  final ambiguous = <Track>[];
  for (final entry in missing.entries) {
    final found = present[entry.key] ?? const <Track>[];
    if (found.isEmpty) {
      unmatched.addAll(entry.value);
    } else if (found.length == 1 && entry.value.length == 1) {
      pairs.add(ConvertedPair(entry.value.single, found.single));
    } else {
      ambiguous.addAll(entry.value);
    }
  }
  return ConversionReview(
    pairs: pairs,
    unmatched: unmatched,
    ambiguous: ambiguous,
    kept: 0,
  );
}

/// Two available copies of the same song. The older one is paired to the
/// newer one, whose copy stays visible.
ConversionReview reviewDuplicates(
  List<Track> catalog, {
  Set<String> linked = const {},
}) {
  final groups = <String, List<Track>>{};
  for (final track in catalog) {
    if (linked.contains(track.id) || !track.available || track.libraryHidden) {
      continue;
    }
    final key = _tagKey(track);
    if (key != null) (groups[key] ??= []).add(track);
  }
  final pairs = <ConvertedPair>[];
  final ambiguous = <Track>[];
  for (final group in groups.values) {
    if (group.length < 2) continue;
    if (group.length > 2) {
      ambiguous.addAll(group);
      continue;
    }
    final a = group[0];
    final b = group[1];
    final apart = (a.duration - b.duration).inMilliseconds.abs();
    final known = a.duration > Duration.zero && b.duration > Duration.zero;
    if (known && apart > 2000) {
      ambiguous.addAll(group);
      continue;
    }
    final epoch = DateTime.fromMillisecondsSinceEpoch(0);
    final order = (a.addedAt ?? epoch).compareTo(b.addedAt ?? epoch);
    final older = order < 0 || (order == 0 && a.id.compareTo(b.id) < 0)
        ? a
        : b;
    pairs.add(ConvertedPair(older, older == a ? b : a));
  }
  return ConversionReview(
    pairs: pairs,
    unmatched: const [],
    ambiguous: ambiguous,
    kept: 0,
  );
}

Future<ConversionReview> findMovedFiles(LibraryStore store) async {
  final catalog = await store.loadTracks(
    includeCovers: false,
    includeHidden: true,
  );
  final state = await store.conversionState();
  return reviewMoved(catalog, linked: state.linked);
}

Future<ConversionReview> findDuplicateFiles(LibraryStore store) async {
  final catalog = await store.loadTracks(
    includeCovers: false,
    includeHidden: true,
  );
  final state = await store.conversionState();
  return reviewDuplicates(catalog, linked: state.linked);
}

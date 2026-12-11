import '../domain/track.dart';

/// A missing file and the one that replaced it in another format.
class ConvertedPair {
  const ConvertedPair(this.previous, this.converted);
  final Track previous, converted;
}

class ConversionReview {
  const ConversionReview({
    required this.pairs,
    required this.unmatched,
    required this.ambiguous,
    required this.kept,
  });

  /// One missing file and exactly one replacement.
  final List<ConvertedPair> pairs;

  /// Missing files with no replacement yet, and files with more than one.
  final List<Track> unmatched, ambiguous;

  /// Replacements whose original file is still present.
  final int kept;
}

({String name, String extension})? _fileIdentity(Track track) {
  final local = track.provider == 'local';
  if (!local && track.fileName.isEmpty) return null;
  final file = (local ? track.localPath ?? '' : track.sourceFilePath)
      .replaceAll(r'\', '/');
  final dot = file.lastIndexOf('.');
  if (dot <= file.lastIndexOf('/') + 1) return null;
  return (
    name:
        '${track.provider}|${track.account.toLowerCase()}|'
        '${file.substring(0, dot).toLowerCase()}',
    extension: file.substring(dot + 1).toLowerCase(),
  );
}

/// Pairs files by source, folder and name, ignoring only the extension.
/// [ignored] holds tracks that are excluded from the catalog or already linked.
ConversionReview reviewConversion(
  List<Track> catalog, {
  Set<String> ignored = const {},
  Set<String> linked = const {},
}) {
  final missing = <String, List<(Track, String)>>{};
  final present = <String, List<(Track, String)>>{};
  for (final track in catalog) {
    if (linked.contains(track.id)) continue;
    if (track.available && ignored.contains(track.id)) continue;
    final identity = _fileIdentity(track);
    if (identity == null) continue;
    ((track.available ? present : missing)[identity.name] ??= []).add((
      track,
      identity.extension,
    ));
  }
  final pairs = <ConvertedPair>[];
  final unmatched = <Track>[];
  final ambiguous = <Track>[];
  for (final entry in missing.entries) {
    final found = present[entry.key] ?? const <(Track, String)>[];
    for (final (track, extension) in entry.value) {
      final others = found.where((other) => other.$2 != extension).toList();
      if (others.isEmpty) {
        unmatched.add(track);
      } else if (others.length == 1 && entry.value.length == 1) {
        pairs.add(ConvertedPair(track, others.single.$1));
      } else {
        ambiguous.add(track);
      }
    }
  }
  var kept = 0;
  for (final group in present.values) {
    if (group.map((item) => item.$2).toSet().length > 1) kept++;
  }
  return ConversionReview(
    pairs: pairs,
    unmatched: unmatched,
    ambiguous: ambiguous,
    kept: kept,
  );
}

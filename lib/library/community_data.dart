import '../infrastructure/lastfm.dart';
import 'mood_playlist.dart' show MoodTag;

/// Services that can provide recommendations. The user picks which comes first.
enum DataSource {
  listenbrainz('ListenBrainz'),
  lastfm('Last.fm');

  const DataSource(this.label);
  final String label;
}

/// The `visual.` prefix keeps this choice in backups.
const dataSourcePriorityKey = 'visual.data_source_priority';

DataSource dataSourcePriority(String? stored) =>
    stored == DataSource.lastfm.name
    ? DataSource.lastfm
    : DataSource.listenbrainz;

/// A service next to the Last.fm code already in the app. A new one is added by
/// implementing the capabilities it offers.
abstract interface class RecommendationSource {
  DataSource get source;

  /// False when the user has not connected or turned on the service. A disabled
  /// source is never queried.
  bool get enabled;
}

abstract interface class ArtistTopSource implements RecommendationSource {
  /// Most listened tracks of an artist, most popular first.
  Future<List<LastFmTrack>> artistTop(
    String artist, {
    bool offline = false,
    bool refresh = false,
  });
}

abstract interface class RelatedArtistsSource implements RecommendationSource {
  Future<List<String>> relatedArtists(
    String artist, {
    bool offline = false,
    bool refresh = false,
  });
}

abstract interface class TagTopSource implements RecommendationSource {
  /// Songs and artists with any of [tags]. [key] names the answer kept for
  /// later.
  Future<List<MoodTag>> tagged(
    String key,
    Set<String> tags, {
    bool offline = false,
  });
}

/// Values returned by one service.
typedef SourceList<T> = ({DataSource source, List<T> values});

class CommunityData {
  const CommunityData({
    required this.priority,
    this.artistTop = const [],
    this.related = const [],
    this.tags = const [],
  });
  final DataSource Function() priority;
  final List<ArtistTopSource> artistTop;
  final List<RelatedArtistsSource> related;
  final List<TagTopSource> tags;
}

/// Prioritised service first, then the others in the order given. Empty
/// answers are dropped.
List<SourceList<T>> bySourcePriority<T>(
  Iterable<SourceList<T>> lists,
  DataSource first,
) {
  final filled = lists.where((l) => l.values.isNotEmpty).toList();
  return [
    ...filled.where((l) => l.source == first),
    ...filled.where((l) => l.source != first),
  ];
}

/// The first list defines the order; later ones only add what is missing.
List<T> mergeSources<T>(
  Iterable<SourceList<T>> lists,
  String Function(T) key,
) {
  final merged = <String, T>{};
  for (final list in lists) {
    for (final value in list.values) {
      merged.putIfAbsent(key(value), () => value);
    }
  }
  return merged.values.toList();
}

String sourceNames(Iterable<DataSource> sources) =>
    sources.toSet().map((s) => s.label).join(' + ');

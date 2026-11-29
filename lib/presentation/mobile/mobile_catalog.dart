import 'package:flutter/foundation.dart';

import '../../domain/track.dart';
import '../../library/catalog.dart';
import '../../library/home_catalog.dart';
import '../../library/local_metadata.dart' show albumKey;
import 'mobile_host.dart';

class MobileData {
  const MobileData(this.mixes, this.recent, this.albums, this.offline);
  final Map<String, List<Track>> mixes;
  final List<CatalogGroup> recent, albums;
  final Set<String> offline;
}

MobileData prepareMobileData((CatalogIndex, List<Track>, int) work) {
  final (index, tracks, limit) = work;
  final home = prepareHome(
    (index: index, tracks: tracks, quick: 'all', limit: limit, lastfm: false),
    sections: {'mixes', 'recent_albums'},
  );
  final albums = index.sortGroups(
    index
        .groups('albums', home.lists['values']!)
        .where((g) => g.tracks.any((t) => t.album.isNotEmpty))
        .toList(),
    'name',
    false,
  );
  final recent = home.collections['recent_albums'] ?? const <CatalogGroup>[];
  return MobileData(
    home.mixes,
    (recent.isEmpty ? albums : recent).take(20).toList(),
    albums,
    index.offline,
  );
}

/// Home and library data, rebuilt when the catalogue changes.
class MobileCatalog extends ChangeNotifier {
  MobileCatalog(this.host);
  final MobileHost host;
  MobileData? data;
  String _signature = '';
  bool _busy = false, _disposed = false, failed = false;

  String get _next =>
      '${host.revision}|${host.tracks.length}|${host.favorites.length}';

  void refresh() {
    if (_busy || _disposed || host.loading || _next == _signature) return;
    _busy = true;
    _load(_next);
  }

  void retry() {
    failed = false;
    _signature = '';
    notifyListeners();
    refresh();
  }

  Future<void> _load(String signature) async {
    try {
      final tracks = List<Track>.of(host.tracks);
      final stats = await host.store.listeningStats();
      final sources = await host.store.sourceMemberships();
      final offline = await host.offlineIds();
      final settings = host.settings;
      final index = CatalogIndex(
        tracks: tracks,
        favorites: Set.of(host.favorites),
        offline: offline,
        stats: stats,
        sources: sources,
        collectionFavorites: settings.collectionFavorites,
        mergeArtists: settings.visualBool('merge_artists', fallback: true),
        mergeAlbums: settings.visualBool('merge_albums', fallback: true),
      );
      final work = (
        index,
        tracks,
        settings.visualNumber('home_mix_size', 20).round(),
      );
      // Large libraries are grouped away from the interface thread.
      final result = tracks.length > 1000
          ? await compute(prepareMobileData, work)
          : prepareMobileData(work);
      if (_disposed) return;
      data = result;
      failed = false;
    } catch (_) {
      failed = true;
    }
    _signature = signature;
    _busy = false;
    if (!_disposed) notifyListeners();
  }

  /// The tracks of the album containing [seed], in disc and track order.
  List<Track> album(String seed) {
    List<Track>? values;
    for (final group in data?.albums ?? const <CatalogGroup>[]) {
      if (group.tracks.any((t) => t.id == seed)) {
        final ids = group.tracks.map((t) => t.id).toSet();
        values = host.tracks.where((t) => ids.contains(t.id)).toList();
        break;
      }
    }
    if (values == null) {
      final found = host.tracks.where((t) => t.id == seed).firstOrNull;
      if (found == null) return const [];
      final key = albumKey(found);
      values = host.tracks.where((t) => albumKey(t) == key).toList();
    }
    return values.where((t) => !t.libraryHidden).toList()..sort((a, b) {
      final disc = (a.discNumber ?? 1).compareTo(b.discNumber ?? 1);
      if (disc != 0) return disc;
      final number = (a.trackNumber ?? 0).compareTo(b.trackNumber ?? 0);
      return number != 0 ? number : a.title.compareTo(b.title);
    });
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

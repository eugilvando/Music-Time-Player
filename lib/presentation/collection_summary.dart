import 'design_icon.dart';
import 'ui_language.dart';

import 'package:flutter/material.dart';

import '../library/catalog_query.dart' show catalogVisibility;
import '../persistence/library_store.dart';
import 'information_cards.dart';

class CollectionSummary extends StatefulWidget {
  const CollectionSummary({super.key, required this.store});
  final LibraryStore store;
  @override
  State<CollectionSummary> createState() => _CollectionSummaryState();
}

class _CollectionSummaryState extends State<CollectionSummary> {
  late Future<Map<String, String>> data = read();
  Future<Map<String, String>> read() =>
      widget.store.remembered.read('collection.summary', load);
  Future<Map<String, String>> load() async {
    final db = widget.store.database;
    // Same rule as the library list: replaced or excluded files are not counted.
    final visible = catalogVisibility('t');
    final base = (await db.rawQuery(
      'SELECT COUNT(*) AS tracks, COUNT(DISTINCT c.album_identity) AS albums, COALESCE(SUM(c.duration_ms),0) AS duration, SUM(CASE WHEN c.duration_ms<=0 THEN 1 ELSE 0 END) AS unknown_duration FROM catalog_search c JOIN tracks t ON t.id=c.track_id WHERE $visible',
    )).single;
    final artists = (await db.rawQuery(
      'SELECT COUNT(DISTINCT lower(j.value)) AS count FROM catalog_search c JOIN tracks t ON t.id=c.track_id,json_each(c.artists) j WHERE $visible',
    )).single['count'];
    final genres = (await db.rawQuery(
      'SELECT COUNT(DISTINCT lower(j.value)) AS count FROM catalog_search c JOIN tracks t ON t.id=c.track_id,json_each(c.genres) j WHERE $visible',
    )).single['count'];
    final lists = (await db.rawQuery('SELECT COUNT(*) AS count FROM playlists'))
        .single['count'];
    final favorites = (await widget.store.favoriteIds()).length;
    final duration = Duration(milliseconds: (base['duration'] as num).toInt());
    return {
      'Tracks in the library': '${base['tracks']}',
      'Albums': '${base['albums']}',
      'Artists': '$artists',
      'Genres': '$genres',
      'Playlists': '$lists',
      'Faixas favoritas': '$favorites',
      'Total duration': '${duration.inHours} h ${duration.inMinutes % 60} min',
      'Unknown duration': '${base['unknown_duration'] ?? 0}',
    };
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, String>>(
    future: data,
    initialData: widget.store.remembered.peek<Map<String, String>>(
      'collection.summary',
    ),
    builder: (context, snapshot) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (snapshot.hasData) InformationCards(values: snapshot.data!),
        if (!snapshot.hasData && !snapshot.hasError)
          const LinearProgressIndicator(),
        if (snapshot.hasError)
          const UiText('Could not calculate collection summary.'),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => setState(() => data = read()),
            icon: const MtIcon(Icons.refresh),
            label: const UiText('Refresh summary'),
          ),
        ),
      ],
    ),
  );
}

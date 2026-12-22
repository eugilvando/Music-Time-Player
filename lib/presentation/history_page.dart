import 'item_action_region.dart';
import 'design_tokens.dart';
import 'ui_language.dart';

import 'package:flutter/material.dart';

import '../domain/track.dart';
import '../persistence/library_store.dart';
import 'now_playing_artwork.dart';

class HistoryPage extends StatefulWidget {
  const HistoryPage({
    super.key,
    required this.store,
    required this.onPlay,
    required this.trackActions,
  });
  final LibraryStore store;
  final Future<void> Function(List<Track>, int) onPlay;
  final Widget Function(Track) trackActions;
  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  late Future<List<Map<String, Object?>>> rows = read();
  Future<List<Map<String, Object?>>> read() => widget.store.remembered.read(
    'history',
    widget.store.history,
    version: widget.store.historyVersion,
  );
  String historyDate(BuildContext context, Object? value) {
    final date = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    if (date == null) return '';
    final labels = MaterialLocalizations.of(context);
    return '${labels.formatMediumDate(date)} · ${labels.formatTimeOfDay(TimeOfDay.fromDateTime(date))}';
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: rows,
    initialData: widget.store.remembered.peek<List<Map<String, Object?>>>(
      'history',
    ),
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Center(
          child: TextButton(
            onPressed: () => setState(() => rows = read()),
            child: const UiText('Tentar carregar o histórico novamente'),
          ),
        );
      }
      if (!snapshot.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      final data = snapshot.data!;
      if (data.isEmpty) {
        return const Center(
          child: UiText('Ouça músicas para preencher o histórico.'),
        );
      }
      return ListView.builder(
        padding: dockPadding(
          context,
          const EdgeInsets.symmetric(horizontal: 24),
        ),
        itemCount: data.length,
        itemBuilder: (context, i) {
          final track = widget.store.trackFromRow(data[i]);
          return ItemActionRegion(
            child: InkWell(
              onTap: () => widget.onPlay([track], 0),
              child: Container(
                height: 56,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: SizedBox.square(
                        dimension: 40,
                        child: TrackCover(track: track, indicators: false),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            track.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            '${track.artist} · ${historyDate(context, data[i]['started_at'])}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    widget.trackActions(track),
                  ],
                ),
              ),
            ),
          );
        },
      );
    },
  );
}

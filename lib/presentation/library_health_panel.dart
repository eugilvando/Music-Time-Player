import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../domain/track.dart';
import '../library/library_health.dart';
import '../persistence/library_store.dart';
import 'design_icon.dart';
import 'ui_language.dart';

const _listed = 100;

/// Finds tracks that need attention and exports the catalog. Nothing is changed.
class LibraryHealthPanel extends StatefulWidget {
  const LibraryHealthPanel({super.key, required this.store});
  final LibraryStore store;
  @override
  State<LibraryHealthPanel> createState() => _LibraryHealthPanelState();
}

class _LibraryHealthPanelState extends State<LibraryHealthPanel> {
  LibraryHealth? health;
  bool busy = false;
  String? message;

  Future<List<Track>> catalog() =>
      widget.store.loadTracks(includeCovers: false, includeHidden: true);

  Future<void> run(Future<void> Function() work, String failure) async {
    if (busy) return;
    setState(() {
      busy = true;
      message = null;
    });
    try {
      await work();
    } catch (_) {
      if (mounted) setState(() => message = failure);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> analyze() => run(() async {
    final result = await compute(libraryHealth, await catalog());
    if (mounted) setState(() => health = result);
  }, 'Não foi possível analisar a biblioteca.');

  Future<void> export() {
    final english = uiFormat(context, 'pt', 'en') == 'en';
    return run(() async {
      final location = await getSaveLocation(
        suggestedName: 'MusicTime-catalogo.csv',
        acceptedTypeGroups: [
          const XTypeGroup(label: 'CSV', extensions: ['csv']),
        ],
      );
      if (location == null) return;
      final text = await compute(libraryCsv, (await catalog(), english));
      await XFile.fromData(
        utf8.encode(text),
        mimeType: 'text/csv',
      ).saveTo(location.path);
      if (mounted) setState(() => message = 'Catálogo exportado.');
    }, 'Não foi possível exportar o catálogo.');
  }

  Widget list(String pt, String en, int count, Widget Function(int) item) =>
      ExpansionTile(
        title: Text(uiFormat(context, '$pt ($count)', '$en ($count)')),
        enabled: count > 0,
        children: [
          for (var i = 0; i < count && i < _listed; i++) item(i),
          if (count > _listed)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                uiFormat(
                  context,
                  'Mostrando $_listed de $count. A exportação em CSV traz o catálogo completo.',
                  'Showing $_listed of $count. The CSV export has the whole catalog.',
                ),
              ),
            ),
        ],
      );

  Widget row(Track t) => ListTile(
    dense: true,
    title: Text(t.artist.isEmpty ? t.title : '${t.title} — ${t.artist}'),
    subtitle: Text(t.sourceFilePath),
  );

  @override
  Widget build(BuildContext context) {
    final result = health;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const UiText(
          'Encontre faixas sem informações, sem capa ou possivelmente repetidas. Nenhum arquivo é alterado.',
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.tonalIcon(
              key: const ValueKey('health.analyze'),
              onPressed: busy ? null : analyze,
              icon: const MtIcon(Icons.refresh),
              label: const UiText('Analisar biblioteca'),
            ),
            OutlinedButton.icon(
              key: const ValueKey('health.export'),
              onPressed: busy ? null : export,
              icon: const MtIcon(Icons.arrow_downward),
              label: const UiText('Exportar catálogo em CSV'),
            ),
          ],
        ),
        if (busy) const LinearProgressIndicator(),
        if (message case final text?)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: UiText(text),
          ),
        if (result != null) ...[
          list(
            'Sem artista ou álbum',
            'Missing artist or album',
            result.untagged.length,
            (i) => row(result.untagged[i]),
          ),
          list(
            'Sem capa',
            'Missing artwork',
            result.noArtwork.length,
            (i) => row(result.noArtwork[i]),
          ),
          list(
            'Tags não lidas na sincronização',
            'Tags not read during synchronization',
            result.unread.length,
            (i) => row(result.unread[i]),
          ),
          list(
            'Sem duração',
            'Missing duration',
            result.noDuration.length,
            (i) => row(result.noDuration[i]),
          ),
          list(
            'Possíveis duplicadas',
            'Possible duplicates',
            result.duplicates.length,
            (i) {
              final group = result.duplicates[i];
              return ListTile(
                dense: true,
                title: Text(
                  '${group.first.title} — ${group.first.artist} (${group.length})',
                ),
                subtitle: Text(group.map((t) => t.sourceFilePath).join('\n')),
              );
            },
          ),
        ],
      ],
    );
  }
}

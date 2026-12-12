import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:shared_preferences/shared_preferences.dart';

import '../library/repair_apply.dart';
import '../persistence/library_store.dart';
import 'converted_files_panel.dart';
import 'design_icon.dart';
import 'ui_language.dart';

/// Repairs that never change plays, favorites or playlists.
class RepairPanel extends StatefulWidget {
  const RepairPanel({
    super.key,
    required this.store,
    this.onChanged,
    this.preferences,
    this.onApply,
  });
  final LibraryStore store;
  final VoidCallback? onChanged;

  /// With these, the panel also offers the repairs that move data.
  final SharedPreferences? preferences;
  final Future<void> Function(Future<void> Function())? onApply;

  @override
  State<RepairPanel> createState() => _RepairPanelState();
}

class _RepairPanelState extends State<RepairPanel> {
  bool busy = false;
  String? message;

  Future<void> run(Future<String> Function() work, String failure) async {
    if (busy) return;
    setState(() {
      busy = true;
      message = null;
    });
    try {
      final done = await work();
      if (mounted) setState(() => message = done);
    } catch (_) {
      if (mounted) setState(() => message = failure);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<String> rebuild() async {
    await widget.store.rebuildCatalogIndex();
    widget.onChanged?.call();
    return 'Busca reconstruída.';
  }

  Future<String> fullSync() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const UiText('Sincronização completa'),
        content: const UiText(
          'Na próxima sincronização o app confere todas as pastas das fontes de novo. Pode demorar em bibliotecas grandes. Reproduções, favoritas e playlists não mudam.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const UiText('Cancelar'),
          ),
          FilledButton(
            key: const ValueKey('repair.fullsync.confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const UiText('Continuar'),
          ),
        ],
      ),
    );
    if (sure != true) return '';
    await widget.store.requestFullSync();
    widget.onChanged?.call();
    return 'Pronto. A próxima sincronização vai conferir tudo.';
  }

  Future<bool> confirm(String title, String body, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const UiText('Cancelar'),
            ),
            FilledButton(
              key: const ValueKey('repair.confirm'),
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  Future<String> cleanOrphans() async {
    final ids = await widget.store.orphanTrackIds();
    if (!mounted) return '';
    if (ids.isEmpty) return uiFormat(context, 'Nenhuma faixa órfã.', 'No orphan tracks.');
    final sure = await confirm(
      uiFormat(context, 'Limpar faixas órfãs?', 'Clean orphan tracks?'),
      uiFormat(
        context,
        '${ids.length} faixas saíram da fonte e não têm reproduções, favoritas, playlists, fila nem arquivos offline. Serão removidas do banco. Antes, o app salva uma cópia do banco de dados.',
        '${ids.length} tracks left their source and have no plays, favorites, playlists, queue or offline files. They will be removed from the database. First the app saves a copy of the database.',
      ),
      uiFormat(context, 'Limpar', 'Clean'),
    );
    if (!sure) return '';
    Future<void> change() async {
      final done = await removeOrphans(widget.store);
      removed = done.removed;
      backup = done.backup;
    }

    final apply = widget.onApply;
    await (apply == null ? change() : apply(change));
    widget.onChanged?.call();
    if (!mounted) return '';
    return uiFormat(
      context,
      '$removed faixas removidas. Cópia salva em $backup',
      '$removed tracks removed. Copy saved to $backup',
    );
  }

  int removed = 0;
  String backup = '';

  Future<String> archive() async {
    final sources = await widget.store.repairSources();
    if (!mounted) return '';
    if (sources.isEmpty) {
      return uiFormat(context, 'Nenhuma fonte para arquivar.', 'No source to archive.');
    }
    final chosen = await showDialog<RepairSource>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(
          uiFormat(context, 'Qual fonte arquivar?', 'Which source to archive?'),
        ),
        children: [
          for (final source in sources)
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(source),
              child: Text(source.label),
            ),
        ],
      ),
    );
    if (chosen == null || !mounted) return '';
    final sure = await confirm(
      uiFormat(context, 'Arquivar "${chosen.label}"?', 'Archive "${chosen.label}"?'),
      uiFormat(
        context,
        'A fonte sai do app, mas as faixas, reproduções, favoritas e playlists ficam guardadas. Os arquivos de música não são apagados. Ao adicionar a fonte de novo e sincronizar, as faixas voltam com os mesmos dados. Antes, o app salva uma cópia do banco de dados.',
        'The source leaves the app, but its tracks, plays, favorites and playlists are kept. Music files are not deleted. Adding the source again and syncing brings the tracks back with the same data. First the app saves a copy of the database.',
      ),
      uiFormat(context, 'Arquivar', 'Archive'),
    );
    if (!sure) return '';
    Future<void> change() async {
      backup = await archiveSource(widget.store, chosen);
    }

    final apply = widget.onApply;
    await (apply == null ? change() : apply(change));
    widget.onChanged?.call();
    if (!mounted) return '';
    return uiFormat(
      context,
      'Fonte arquivada. Cópia salva em $backup',
      'Source archived. Copy saved to $backup',
    );
  }

  Future<String> copyReport() async {
    final counts = await widget.store.repairCounts();
    await Clipboard.setData(
      ClipboardData(
        text: [
          'Music Time library report',
          for (final entry in counts.entries) '${entry.key}: ${entry.value}',
        ].join('\n'),
      ),
    );
    return 'Relatório copiado.';
  }

  Future<String> showUnavailable() async {
    final tracks = await widget.store.unavailableTracks();
    if (!mounted) return '';
    if (tracks.isEmpty) return 'Nenhuma faixa indisponível.';
    final text = [
      for (final track in tracks)
        '${track.artist} - ${track.album} - ${track.title} [${track.provider}] ${track.location}',
    ].join('\n');
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const UiText('Faixas indisponíveis'),
        content: SizedBox(
          width: 560,
          height: 360,
          child: ListView.builder(
            key: const ValueKey('repair.unavailable.list'),
            itemCount: tracks.length,
            itemBuilder: (context, index) => ListTile(
              dense: true,
              title: Text(tracks[index].title),
              subtitle: Text(
                '${tracks[index].artist} · ${tracks[index].album} · ${tracks[index].provider}',
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Clipboard.setData(ClipboardData(text: text)),
            child: const UiText('Copiar lista'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const UiText('Fechar'),
          ),
        ],
      ),
    );
    return '';
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        uiFormat(
          context,
          'Reconstruir a busca, listar e copiar o relatório não mudam nada. Os reparos que movem ou removem dados pedem confirmação e salvam uma cópia do banco antes.',
          'Rebuilding the search, listing and copying the report change nothing. Repairs that move or remove data ask for confirmation and save a copy of the database first.',
        ),
      ),
      if (busy) const LinearProgressIndicator(),
      if (message != null && message!.isNotEmpty) UiText(message!),
      const SizedBox(height: 8),
      Wrap(
        spacing: 12,
        runSpacing: 8,
        children: [
          OutlinedButton.icon(
            key: const ValueKey('repair.rebuild'),
            onPressed: busy
                ? null
                : () => run(
                    rebuild,
                    'Não foi possível reconstruir a busca. Aguarde a sincronização terminar.',
                  ),
            icon: const MtIcon(Icons.sync),
            label: const UiText('Reconstruir a busca'),
          ),
          OutlinedButton.icon(
            key: const ValueKey('repair.fullsync'),
            onPressed: busy
                ? null
                : () => run(
                    fullSync,
                    'Não foi possível preparar a sincronização completa.',
                  ),
            icon: const MtIcon(Icons.restore),
            label: const UiText('Forçar sincronização completa'),
          ),
          OutlinedButton.icon(
            key: const ValueKey('repair.unavailable'),
            onPressed: busy
                ? null
                : () => run(
                    showUnavailable,
                    'Não foi possível listar as faixas indisponíveis.',
                  ),
            icon: const MtIcon(Icons.search),
            label: const UiText('Ver faixas indisponíveis'),
          ),
          if (widget.preferences != null) ...[
            OutlinedButton.icon(
              key: const ValueKey('repair.orphans'),
              onPressed: busy
                  ? null
                  : () => run(
                      cleanOrphans,
                      'Não foi possível limpar. Pause a música e aguarde a sincronização terminar.',
                    ),
              icon: const MtIcon(Icons.delete_outline),
              label: const UiText('Limpar faixas órfãs'),
            ),
            OutlinedButton.icon(
              key: const ValueKey('repair.archive'),
              onPressed: busy
                  ? null
                  : () => run(
                      archive,
                      'Não foi possível arquivar. Pause a música e aguarde a sincronização terminar.',
                    ),
              icon: const MtIcon(Icons.restore),
              label: const UiText('Arquivar fonte mantendo os dados'),
            ),
          ],
          OutlinedButton.icon(
            key: const ValueKey('repair.report'),
            onPressed: busy
                ? null
                : () => run(copyReport, 'Não foi possível gerar o relatório.'),
            icon: const MtIcon(Icons.file_download),
            label: const UiText('Copiar relatório'),
          ),
        ],
      ),
      if (widget.preferences != null) ...[
        const SizedBox(height: 12),
        ExpansionTile(
          title: Text(
            uiFormat(
              context,
              'Arquivos movidos ou renomeados',
              'Moved or renamed files',
            ),
          ),
          children: [
            ConvertedFilesPanel(
              mode: PairMode.moved,
              store: widget.store,
              preferences: widget.preferences!,
              onApply: widget.onApply,
            ),
          ],
        ),
        ExpansionTile(
          title: Text(
            uiFormat(context, 'Músicas duplicadas', 'Duplicate songs'),
          ),
          children: [
            ConvertedFilesPanel(
              mode: PairMode.duplicates,
              store: widget.store,
              preferences: widget.preferences!,
              onApply: widget.onApply,
            ),
          ],
        ),
      ],
    ],
  );
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../persistence/library_store.dart';
import 'design_icon.dart';
import 'ui_language.dart';

/// Repairs that never change plays, favorites or playlists.
class RepairPanel extends StatefulWidget {
  const RepairPanel({super.key, required this.store, this.onChanged});
  final LibraryStore store;
  final VoidCallback? onChanged;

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
      const UiText(
        'Não mudam reproduções, favoritas nem playlists. Reconstruir a busca resolve resultados que não aparecem.',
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
    ],
  );
}

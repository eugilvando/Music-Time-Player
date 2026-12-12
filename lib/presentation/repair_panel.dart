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

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const UiText(
        'Não mudam reproduções, favoritas nem playlists. Reconstruir a busca resolve resultados que não aparecem.',
      ),
      if (busy) const LinearProgressIndicator(),
      if (message != null) UiText(message!),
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
            icon: const MtIcon(Icons.manage_search),
            label: const UiText('Reconstruir a busca'),
          ),
          OutlinedButton.icon(
            key: const ValueKey('repair.report'),
            onPressed: busy
                ? null
                : () => run(copyReport, 'Não foi possível gerar o relatório.'),
            icon: const MtIcon(Icons.content_copy),
            label: const UiText('Copiar relatório'),
          ),
        ],
      ),
    ],
  );
}

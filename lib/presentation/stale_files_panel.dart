import 'vivid_dialog.dart';
import 'package:flutter/material.dart';

import '../offline/download_manager.dart';
import '../persistence/library_store.dart';
import 'design_icon.dart';
import 'storage_settings.dart' show storageSize;
import 'ui_language.dart';

/// Finds cache and downloads left by files that are no longer used, such as
/// the MP3 files after a conversion, and removes them after confirmation.
class StaleFilesPanel extends StatefulWidget {
  const StaleFilesPanel({super.key, required this.manager});
  final DownloadManager manager;

  @override
  State<StaleFilesPanel> createState() => _StaleFilesPanelState();
}

class _StaleFilesPanelState extends State<StaleFilesPanel> {
  List<StaleOfflineFile>? found;
  bool busy = false;
  String? message;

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

  Future<void> search() => run(() async {
    final result = await widget.manager.store.staleOfflineFiles();
    if (mounted) setState(() => found = result);
  }, 'Não foi possível procurar arquivos antigos.');

  Future<void> clear() async {
    final files = found;
    if (files == null || files.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => MtDialog(
        title: const UiText('Limpar arquivos antigos?'),
        content: const UiText(
          'Remove o cache e os downloads de faixas que saíram da fonte ou foram vinculadas a outro arquivo. Reproduções, favoritas e playlists não mudam.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const UiText('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const UiText('Limpar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await run(() async {
      await widget.manager.removeStaleFiles([for (final f in files) f.id]);
      final rest = await widget.manager.store.staleOfflineFiles();
      if (mounted) {
        setState(() {
          found = rest;
          message = 'Arquivos antigos removidos.';
        });
      }
    }, 'Não foi possível limpar. Pause a música e aguarde os downloads terminarem.');
  }

  @override
  Widget build(BuildContext context) {
    final files = found;
    final cacheFiles = files?.where((f) => f.cached).length ?? 0;
    final downloads = files?.where((f) => f.downloaded).length ?? 0;
    final bytes =
        files?.fold<int>(0, (sum, f) => sum + f.cacheBytes + f.downloadBytes) ??
        0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const UiText('Arquivos de faixas antigas'),
        const SizedBox(height: 4),
        const UiText(
          'Cache e downloads de faixas que saíram da fonte ou foram vinculadas a outro arquivo, como os MP3 depois de converter para Opus.',
        ),
        const SizedBox(height: 12),
        if (files != null)
          files.isEmpty
              ? const UiText('Nada para limpar.')
              : UiText(
                  uiFormat(
                    context,
                    '$cacheFiles no cache e $downloads downloads permanentes, ${storageSize(bytes, context)} no total.',
                    '$cacheFiles in the cache and $downloads permanent downloads, ${storageSize(bytes, context)} in total.',
                  ),
                ),
        if (busy) const LinearProgressIndicator(),
        if (message != null) UiText(message!),
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              key: const ValueKey('stale.search'),
              onPressed: busy ? null : search,
              icon: const MtIcon(Icons.search),
              label: const UiText('Procurar arquivos antigos'),
            ),
            if (files != null && files.isNotEmpty)
              FilledButton.icon(
                key: const ValueKey('stale.clear'),
                onPressed: busy ? null : clear,
                icon: const MtIcon(Icons.delete_outline),
                label: const UiText('Limpar'),
              ),
          ],
        ),
      ],
    );
  }
}

import 'dart:io';
import 'design_icon.dart';
import 'ui_language.dart';
import 'additional_source_settings.dart' show sourceRemovalWarning;

import 'package:flutter/material.dart';

import 'dart:convert';

import '../library/local_source_sync.dart';

import '../persistence/library_store.dart';

class LocalSourcesPanel extends StatefulWidget {
  const LocalSourcesPanel({
    super.key,
    required this.store,
    required this.onAddFiles,
    required this.onAddFolder,
    required this.onChanged,
    required this.onSync,
    required this.sync,
  });
  final LibraryStore store;
  final LocalSourceSync sync;
  final Future<void> Function(String) onSync;
  final Future<void> Function() onAddFiles, onAddFolder, onChanged;
  @override
  State<LocalSourcesPanel> createState() => _LocalSourcesPanelState();
}

class _LocalSourcesPanelState extends State<LocalSourcesPanel> {
  List<Map<String, Object?>> sources = [];
  bool busy = false;
  String? error;
  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    final values = await widget.store.localSources();
    if (mounted) setState(() => sources = values);
  }

  Future<void> run(
    Future<void> Function() action, {
    bool syncing = false,
  }) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
      if (syncing && widget.sync.error != null) error = widget.sync.error;
      await refresh();
      await widget.onChanged();
    } catch (failure) {
      if (mounted) {
        setState(
          () => error = failure is StateError
              ? failure.message.toString()
              : 'Não foi possível atualizar as fontes.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> remove(String id) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
        contentPadding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        title: const UiText('Remover fonte local?'),
        content: const UiText(sourceRemovalWarning),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const UiText('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const UiText('Remover fonte'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      final stuck = ui(
        context,
        'A remoção não terminou. Pause a reprodução e tente novamente.',
      );
      await run(() async {
        // A synchronization of this folder would register it again.
        await widget.sync.stop();
        await widget.store
            .removeLocalSource(id)
            .timeout(
              const Duration(minutes: 2),
              onTimeout: () => throw StateError(stuck),
            );
      });
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.sync,
    builder: (context, _) => ExpansionTile(
      key: const PageStorageKey('sources.local.expanded'),
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(top: 16),
      leading: const MtIcon(Icons.folder),
      title: UiText(
        'Fontes locais',
        style: Theme.of(context).textTheme.titleLarge,
      ),
      subtitle: Text(
        uiFormat(
          context,
          '${sources.length} fontes neste computador',
          '${sources.length} sources on this computer',
        ),
      ),
      children: [
        const UiText('Adicione pastas ou grupos de arquivos deste computador.'),
        if (error != null) UiText(error!),
        if (busy) const LinearProgressIndicator(),
        if (widget.sync.running) ...[
          Text(
            uiFormat(
              context,
              '${widget.sync.cancelled ? "Cancelando" : "Sincronizando"}: ${widget.sync.processed} músicas; ${widget.sync.examined} itens examinados.',
              '${widget.sync.cancelled ? "Cancelling" : "Synchronizing"}: ${widget.sync.processed} tracks; ${widget.sync.examined} items checked.',
            ),
          ),
          TextButton(
            onPressed: widget.sync.cancelled ? null : widget.sync.cancel,
            child: const UiText('Cancelar sincronização local'),
          ),
        ],
        for (final source in sources) sourceCard(context, source),
        const SizedBox(height: 8),
      ],
    ),
  );
  final expanded = <String>{};

  /// 4.0 design: one card per source that opens into its details.
  Widget sourceCard(BuildContext context, Map<String, Object?> source) {
    final id = source['id'] as String;
    final files = id.startsWith('files:');
    final label = source['label'] as String;
    final name = files
        ? label
        : label.split(RegExp(r'[\\/]')).where((p) => p.isNotEmpty).lastOrNull ??
              label;
    final open = expanded.contains(id);
    final colors = Theme.of(context).colorScheme;
    Map<String, dynamic> data = const {};
    try {
      if (source['sync_summary'] is String) {
        data = jsonDecode(source['sync_summary'] as String) as Map<String, dynamic>;
      }
    } catch (_) {}
    String two(int n) => n.toString().padLeft(2, '0');
    final date = DateTime.tryParse('${data['completedAt']}')?.toLocal();
    final available = files || id == 'legacy' || Directory(id).existsSync();
    Widget detail(String title, String value) => SizedBox(
      width: 170,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          UiText(
            title,
            style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
    final locked = busy || widget.sync.running;
    return Padding(
      key: ValueKey('sources.local.$id'),
      padding: const EdgeInsets.only(top: 12),
      child: Material(
        color: colors.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: colors.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: () => setState(
                () => open ? expanded.remove(id) : expanded.add(id),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                child: Row(
                  children: [
                    MtIcon(
                      files ? Icons.music_note : Icons.folder,
                      size: 20,
                      color: colors.primary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (!files)
                            Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                    MtIcon(open ? Icons.expand_less : Icons.expand_more),
                  ],
                ),
              ),
            ),
            if (open)
              Container(
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Theme.of(context).cardColor,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 16,
                      runSpacing: 14,
                      children: [
                        detail(
                          'Tipo',
                          ui(
                            context,
                            files ? 'Arquivos selecionados' : 'Pasta local',
                          ),
                        ),
                        detail(
                          'Status',
                          ui(
                            context,
                            available ? 'Disponível' : 'Pasta indisponível',
                          ),
                        ),
                        detail(
                          'Última sincronização',
                          date == null
                              ? '—'
                              : '${two(date.day)}/${two(date.month)}/${date.year} ${two(date.hour)}:${two(date.minute)}',
                        ),
                        detail('Músicas', '${data['total'] ?? '—'}'),
                        detail('Ausentes', '${data['missing'] ?? 0}'),
                        detail('Somente online', '${data['placeholders'] ?? 0}'),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (id != 'legacy' && !files)
                          FilledButton.icon(
                            key: ValueKey('sources.local.sync.$id'),
                            style: FilledButton.styleFrom(
                              shape: const StadiumBorder(),
                            ),
                            onPressed: locked
                                ? null
                                : () => run(
                                    () => widget.onSync(id),
                                    syncing: true,
                                  ),
                            icon: const MtIcon(Icons.sync, size: 18),
                            label: const UiText('Sincronizar agora'),
                          ),
                        OutlinedButton.icon(
                          key: ValueKey('sources.local.remove.$id'),
                          style: OutlinedButton.styleFrom(
                            shape: const StadiumBorder(),
                            foregroundColor: colors.error,
                            side: BorderSide(color: colors.error),
                          ),
                          onPressed: locked ? null : () => remove(id),
                          icon: const MtIcon(Icons.delete_outline, size: 18),
                          label: const UiText('Remover fonte'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }


}

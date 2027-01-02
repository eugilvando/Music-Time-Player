import 'package:flutter/material.dart';

import '../application/sync_all.dart';
import 'design_icon.dart';
import 'ui_language.dart';

/// Every source at once, at the top of the sources in Settings.
class SyncAllPanel extends StatelessWidget {
  const SyncAllPanel({
    super.key,
    required this.sync,
    required this.canStart,
    required this.last,
  });
  final SyncAll sync;

  /// Whether nothing else is reading the sources now.
  final bool Function() canStart;
  final DateTime? Function() last;

  String _date(BuildContext context, DateTime? value) {
    if (value == null) return ui(context, 'Ainda não sincronizadas de uma vez.');
    final date = value.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    final text =
        '${two(date.day)}/${two(date.month)}/${date.year} ${two(date.hour)}:${two(date.minute)}';
    return uiFormat(
      context,
      'Última sincronização de todas: $text.',
      'Last time all were synced: $text.',
    );
  }

  String _state(BuildContext context) {
    if (sync.running) {
      final task = sync.current;
      if (sync.cancelled) return ui(context, 'Cancelando…');
      if (task == null) return ui(context, 'Preparando…');
      final done = task.done();
      return uiFormat(
        context,
        'Fonte ${sync.place} de ${sync.total}: ${task.name}${done > 0 ? ' · $done músicas lidas' : ''}',
        'Source ${sync.place} of ${sync.total}: ${task.name}${done > 0 ? ' · $done songs read' : ''}',
      );
    }
    return switch (sync.end) {
      null => _date(context, last()),
      SyncEnd.news => uiFormat(
        context,
        sync.added == 1
            ? 'Pronto: 1 música nova.'
            : 'Pronto: ${sync.added} músicas novas.',
        sync.added == 1 ? 'Done: 1 new song.' : 'Done: ${sync.added} new songs.',
      ),
      SyncEnd.changed => ui(context, 'Pronto: biblioteca atualizada.'),
      SyncEnd.nothing =>
        sync.failed.isEmpty
            ? ui(context, 'Tudo em dia: nada novo nas fontes.')
            : ui(context, 'Nada novo nas outras fontes.'),
      SyncEnd.cancelled => ui(
        context,
        'Sincronização cancelada. O que já entrou continua na biblioteca.',
      ),
      SyncEnd.empty => ui(context, 'Nenhuma fonte conectada para sincronizar.'),
    };
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: sync,
    builder: (context, _) {
      final colors = Theme.of(context).colorScheme;
      final quiet = TextStyle(fontSize: 13, color: colors.onSurfaceVariant);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 16,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              sync.running
                  ? OutlinedButton.icon(
                      key: const ValueKey('sync.all.cancel'),
                      onPressed: sync.cancelled ? null : sync.cancel,
                      icon: const MtIcon(Icons.close, size: 18),
                      label: const UiText('Cancelar sincronização'),
                    )
                  : FilledButton.icon(
                      key: const ValueKey('sync.all.start'),
                      onPressed: canStart() ? sync.start : null,
                      icon: const MtIcon(Icons.sync, size: 18),
                      label: const UiText('Sincronizar todas as fontes'),
                    ),
              Text(
                _state(context),
                key: const ValueKey('sync.all.state'),
                style: quiet,
              ),
            ],
          ),
          if (sync.running) ...[
            const SizedBox(height: 12),
            const LinearProgressIndicator(),
          ],
          for (final (:name, :error) in sync.failed)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                [if (name.isNotEmpty) name, ui(context, error)].join(': '),
                style: quiet.copyWith(color: colors.error),
              ),
            ),
        ],
      );
    },
  );
}

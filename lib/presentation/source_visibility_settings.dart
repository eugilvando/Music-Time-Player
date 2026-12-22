import 'vivid_dialog.dart';
import 'package:flutter/material.dart';

import '../sources/additional_sources.dart' show additionalSourceTypes;
import '../sources/provider_connections.dart';
import 'design_icon.dart';
import 'ui_language.dart';

class SourceVisibilitySettings extends StatefulWidget {
  const SourceVisibilitySettings({
    super.key,
    required this.providers,
    required this.onChanged,
  });
  final ProviderConnections providers;
  final VoidCallback onChanged;
  @override
  State<SourceVisibilitySettings> createState() =>
      _SourceVisibilitySettingsState();
}

class _SourceVisibilitySettingsState extends State<SourceVisibilitySettings> {
  List<Map<String, Object?>> local = [];
  bool busy = false;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final values = await widget.providers.store.localSources();
    if (mounted) setState(() => local = values);
  }

  Future<void> update(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
      await load();
      widget.onChanged();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          Notice.error(
            content: const UiText('Não foi possível atualizar a fonte.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget row({
    required IconData icon,
    required String title,
    required String detail,
    required bool value,
    required Future<void> Function(bool) onChanged,
  }) {
    final colors = Theme.of(context).colorScheme;
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      secondary: MtIcon(
        icon,
        size: 20,
        color: value ? colors.onSurface : colors.onSurfaceVariant,
      ),
      title: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
      ),
      subtitle: detail.isEmpty
          ? null
          : Text(
              detail,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
            ),
      value: value,
      onChanged: busy ? null : (next) => update(() => onChanged(next)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final rows = <(bool, Widget)>[
      for (final item in local)
        (
          item['visible'] != 0,
          row(
            icon: Icons.folder,
            title: ui(context, item['label'] as String),
            detail: ui(context, 'Neste computador'),
            value: item['visible'] != 0,
            onChanged: (value) => widget.providers.store.database.update(
              'local_sources',
              {'visible': value ? 1 : 0},
              where: 'id=?',
              whereArgs: [item['id']],
            ),
          ),
        ),
      for (final source in widget.providers.microsoftSources)
        if (source.microsoftFolderSelected)
          (
            source.microsoftVisible,
            row(
              icon: Icons.cloud,
              title: ui(context, source.microsoftSourceLabel),
              detail: uiSourceFolder(context, source.selectedFolderLabel),
              value: source.microsoftVisible,
              onChanged: source.setMicrosoftVisible,
            ),
          ),
      for (final source in widget.providers.additional.connections)
        (
          source.visible,
          row(
            icon: source.type == 'google' ? Icons.cloud : Icons.dns,
            title: source.label,
            detail: additionalSourceTypes[source.type] ?? source.type,
            value: source.visible,
            onChanged: (value) =>
                widget.providers.additional.setVisible(source, value),
          ),
        ),
    ];
    final shown = rows.where((row) => row.$1).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(
              child: UiText(
                'Fontes na biblioteca',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
            ),
            if (rows.isNotEmpty)
              Text(
                uiFormat(
                  context,
                  '$shown de ${rows.length} visíveis',
                  '$shown of ${rows.length} shown',
                ),
                key: const ValueKey('sources.visible'),
                style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant),
              ),
          ],
        ),
        const SizedBox(height: 4),
        UiText(
          rows.isEmpty
              ? 'Nenhuma fonte adicionada.'
              : 'Ocultar só tira da vista: nada é apagado.',
          style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant),
        ),
        const SizedBox(height: 8),
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) const Divider(height: 1),
          rows[i].$2,
        ],
      ],
    );
  }
}

import 'design_icon.dart';
import 'settings_card.dart';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import '../offline/download_manager.dart';
import 'collection_browser.dart';
import 'storage_settings.dart' show storageSize;
import 'information_cards.dart';
import 'design_tokens.dart';
import 'ui_language.dart';

class DownloadsDialog extends StatefulWidget {
  const DownloadsDialog({
    super.key,
    required this.manager,
    this.embedded = false,
    this.fixedCacheTab,
    this.shrinkWrap = false,
    this.overviewOnly = false,
  });
  final DownloadManager manager;
  final bool embedded;
  final bool? fixedCacheTab;
  final bool shrinkWrap, overviewOnly;
  @override
  State<DownloadsDialog> createState() => _DownloadsDialogState();
}

class _DownloadsDialogState extends State<DownloadsDialog> {
  List<Map<String, Object?>> downloads = [], cache = [], selections = [];
  Set<String> valid = {};
  bool loading = true, busy = false, again = false;
  String? error;
  bool cacheTab = false;
  DownloadManager get manager => widget.manager;
  @override
  void initState() {
    super.initState();
    cacheTab = widget.fixedCacheTab ?? false;
    manager.addListener(refresh);
    manager.cache?.addListener(refresh);
    final known = manager.store.remembered
        .peek<
          (
            List<Map<String, Object?>>,
            List<Map<String, Object?>>,
            List<Map<String, Object?>>,
            Set<String>,
          )
        >('downloads');
    if (known != null) {
      downloads = known.$1;
      cache = known.$2;
      selections = known.$3;
      valid = known.$4;
      loading = false;
    }
    refresh();
  }

  @override
  void dispose() {
    manager.removeListener(refresh);
    manager.cache?.removeListener(refresh);
    super.dispose();
  }

  Future<void> refresh() async {
    if (busy) {
      again = true;
      return;
    }
    busy = true;
    try {
      final tasks = await manager.store.downloadTasks(includeCovers: false);
      final cached =
          await manager.cache?.rows(validOnly: true) ??
          <Map<String, Object?>>[];
      final selected = await manager.store.offlineSelections();
      final files = <Map<String, Object?>>[
        for (final row in tasks)
          if (row['status'] == 'complete' && row['download_path'] is String)
            {
              'id': 'download:${row['id']}',
              'path': row['download_path'],
              if ((row['received'] as int) > 0) 'bytes': row['received'],
            },
        for (final row in cached)
          {
            'id': 'cache:${row['track_id']}',
            'path': row['path'],
            'bytes': row['bytes'],
          },
      ];
      final available = await compute(validOfflineFiles, files);
      manager.store.remembered.put('downloads', (
        tasks,
        cached,
        selected,
        available,
      ));
      if (mounted) {
        setState(() {
          downloads = tasks;
          cache = cached;
          selections = selected;
          valid = available;
          loading = false;
          error = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          loading = false;
          error = 'Não foi possível consultar os downloads.';
        });
      }
    } finally {
      busy = false;
      if (again && mounted) {
        again = false;
        refresh();
      }
    }
  }

  Future<bool> confirm(String message) => showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
      contentPadding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      title: const UiText('Remover arquivos gerenciados?'),
      content: UiText(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const UiText('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const UiText('Remover'),
        ),
      ],
    ),
  ).then((v) => v == true);
  Future<void> clearPermanent(List<Map<String, Object?>> rows) async {
    if (!await confirm(
      'Remove todas as cópias permanentes listadas. As faixas continuam no catálogo e nas playlists; originais e cache automático são preservados. Faixas em uso são mantidas.',
    )) {
      return;
    }
    var kept = 0;
    for (final row in rows) {
      try {
        await manager.removePermanentTrack(row['id'] as String);
      } catch (_) {
        kept++;
      }
    }
    await refresh();
    if (mounted && kept > 0) {
      setState(
        () => error = 'Algumas faixas estão em uso e foram mantidas.',
      );
    }
  }

  Future<void> clearCache() async {
    if (!await confirm(
      'Remove somente cache automático. Downloads explícitos, músicas originais e a faixa em reprodução são preservados.',
    )) {
      return;
    }
    try {
      await manager.cache?.clear();
      await refresh();
    } catch (_) {
      if (mounted) setState(() => error = 'Não foi possível limpar o cache.');
    }
  }

  Widget filesCard(
    String key,
    String title,
    String subtitle,
    List<Map<String, Object?>> rows, {
    bool cached = false,
    bool expanded = true,
    VoidCallback? onClear,
  }) => SettingsCard(
    padding: 0,
    child: ExpansionTile(
      key: PageStorageKey('downloads.files.$key'),
      initiallyExpanded: expanded,
      title: Text(
        '$title (${rows.length})',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      subtitle: Text(subtitle),
      childrenPadding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
      children: [
        if (rows.isEmpty)
          const ListTile(title: UiText('No files'))
        else ...[
          if (onClear != null)
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.only(right: 4),
                child: TextButton.icon(
                  key: ValueKey('downloads.clear.$key'),
                  onPressed: onClear,
                  icon: const MtIcon(Icons.delete_outline, size: 18),
                  label: Text(uiFormat(context, 'Apagar tudo', 'Delete all')),
                ),
              ),
            ),
          filesTable(key, rows, cached: cached),
        ],
      ],
    ),
  );

  static const rowHeight = 36.0;
  String statusLabel(Object? status) => ui(context, switch (status) {
    'complete' => 'Concluído',
    'failed' => 'Falhou',
    'paused' => 'Pausado',
    'pending' => 'Pendente',
    _ => 'Baixando',
  });
  String formatOf(Map<String, Object?> row) {
    final path = '${row['path'] ?? ''}';
    final dot = path.lastIndexOf('.');
    final extension = dot < 0 ? '' : path.substring(dot + 1);
    return RegExp(r'^[A-Za-z0-9]{2,5}$').hasMatch(extension)
        ? extension.toUpperCase()
        : '—';
  }

  String whenOf(Map<String, Object?> row) {
    final value = DateTime.tryParse(
      '${row['last_played'] ?? row['cached_at'] ?? ''}',
    )?.toLocal();
    if (value == null) return '—';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(value.day)}/${two(value.month)}/${value.year} ${two(value.hour)}:${two(value.minute)}';
  }

  /// Compact table: one 36 px line per file, with the details in columns.
  Widget filesTable(
    String key,
    List<Map<String, Object?>> rows, {
    required bool cached,
  }) => LayoutBuilder(
    builder: (context, box) {
      final wide = box.maxWidth >= 760;
      final muted = Theme.of(context).textTheme.labelMedium?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      );
      final text = Theme.of(context).textTheme.bodyMedium;
      Widget cell(String value, int flex, TextStyle? style) => Expanded(
        flex: flex,
        child: Padding(
          padding: const EdgeInsets.only(right: 12),
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
      );
      List<Widget> line(List<String> values, TextStyle? style) {
        final flexes = cached
            ? const [5, 3, 2, 3]
            : wide
            ? const [5, 3, 3, 1, 2, 2]
            : const [5, 3, 2, 2];
        return [
          for (var n = 0; n < values.length; n++)
            cell(values[n], flexes[n], style),
        ];
      }

      final head = cached
          ? [
              uiFormat(context, 'Faixa', 'Track'),
              uiFormat(context, 'Artista', 'Artist'),
              uiFormat(context, 'Tamanho', 'Size'),
              uiFormat(context, 'Último uso', 'Last used'),
            ]
          : [
              uiFormat(context, 'Faixa', 'Track'),
              uiFormat(context, 'Artista', 'Artist'),
              if (wide) uiFormat(context, 'Álbum', 'Album'),
              if (wide) uiFormat(context, 'Formato', 'Format'),
              uiFormat(context, 'Estado', 'Status'),
              uiFormat(context, 'Tamanho', 'Size'),
            ];
      List<String> values(Map<String, Object?> row) => cached
          ? [
              '${row['title']}',
              '${row['artist']}',
              storageSize((row['bytes'] as num).toInt()),
              whenOf(row),
            ]
          : [
              '${row['title']}',
              '${row['artist']}',
              if (wide) '${row['album'] ?? ''}',
              if (wide) formatOf(row),
              statusLabel(row['status']),
              storageSize((row['received'] as num).toInt()),
            ];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [...line(head, muted), const SizedBox(width: 40)],
            ),
          ),
          const Divider(height: 8),
          SizedBox(
            height: (rows.length * rowHeight).clamp(rowHeight, 504.0),
            child: ListView.builder(
              key: PageStorageKey('downloads.scroll.$key'),
              primary: false,
              itemExtent: rowHeight,
              itemCount: rows.length,
              itemBuilder: (_, i) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    ...line(values(rows[i]), text),
                    SizedBox(
                      width: 40,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: cached
                            ? cachedAction(rows[i])
                            : taskAction(rows[i]),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    },
  );

  Widget rowButton(
    String tooltip,
    IconData icon,
    VoidCallback? onPressed, {
    Key? key,
  }) => IconButton(
    key: key,
    tooltip: ui(context, tooltip),
    icon: MtIcon(icon, size: 18),
    visualDensity: VisualDensity.compact,
    padding: EdgeInsets.zero,
    constraints: const BoxConstraints.tightFor(width: 36, height: 32),
    onPressed: onPressed,
  );

  Widget? taskAction(Map<String, Object?> row) {
    final id = row['id'] as String;
    switch (row['status']) {
      case 'downloading':
        return rowButton('Pausar download', Icons.pause, () => manager.pause(id));
      case 'failed' || 'paused':
        return rowButton('Tentar novamente', Icons.refresh, () => manager.retry(id));
      case 'complete':
        return rowButton(
          'Remover download desta faixa',
          Icons.delete_outline,
          manager.cache?.pinned == id
              ? null
              : () async {
                  if (!await confirm(
                    'Remove esta cópia permanente de todas as seleções offline. A faixa continua no catálogo e nas playlists; originais e cache automático são preservados.',
                  )) {
                    return;
                  }
                  try {
                    await manager.removePermanentTrack(id);
                    await refresh();
                  } catch (_) {
                    if (mounted) {
                      setState(
                        () => error = 'Não foi possível remover o download. A faixa pode estar em uso.',
                      );
                    }
                  }
                },
          key: ValueKey('download.remove.$id'),
        );
    }
    return null;
  }

  Widget cachedAction(Map<String, Object?> row) => rowButton(
    'Remover do cache',
    Icons.delete_outline,
    manager.cache?.pinned == row['track_id']
        ? null
        : () async {
            if (await confirm(
              'Remove somente esta cópia automática; original e downloads explícitos são preservados.',
            )) {
              try {
                await manager.cache?.remove(row['track_id'] as String);
                await refresh();
              } catch (_) {
                if (mounted) {
                  setState(
                    () => error = 'Não foi possível remover a cópia em cache.',
                  );
                }
              }
            }
          },
  );

  Widget body() {
    if (loading) return const Center(child: CircularProgressIndicator());
    final active = downloads
        .where((r) => {'pending', 'downloading'}.contains(r['status']))
        .toList();
    final complete = downloads
        .where(
          (r) =>
              r['status'] == 'complete' &&
              valid.contains('download:${r['id']}'),
        )
        .toList();
    final others = downloads
        .where((r) => {'failed', 'paused'}.contains(r['status']))
        .toList();
    final items = <Widget>[
      if (!widget.overviewOnly && widget.fixedCacheTab == null)
        DefaultTabController(
          length: 2,
          initialIndex: cacheTab ? 1 : 0,
          child: Align(
            alignment: Alignment.centerLeft,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SegmentedButton<bool>(
                key: const ValueKey('downloads.tabs'),
                showSelectedIcon: false,
                selected: {cacheTab},
                onSelectionChanged: (v) => setState(() => cacheTab = v.single),
                style: ButtonStyle(
                  minimumSize: const WidgetStatePropertyAll(Size(0, 40)),
                  side: const WidgetStatePropertyAll(BorderSide.none),
                  backgroundColor: WidgetStateProperty.resolveWith(
                    (states) => states.contains(WidgetState.selected)
                        ? Theme.of(context).colorScheme.secondaryContainer
                        : Theme.of(context).colorScheme.surfaceContainerLow,
                  ),
                ),
                segments: const [
                  ButtonSegment(
                    value: false,
                    label: UiText('Permanent downloads'),
                  ),
                  ButtonSegment(value: true, label: UiText('Automatic cache')),
                ],
              ),
            ),
          ),
        ),
      const SizedBox(height: 20),
      InformationCards(
        values: {
          if (!cacheTab || widget.overviewOnly)
            'Active downloads': '${active.length}',
          if (!cacheTab || widget.overviewOnly)
            'Available downloads': '${complete.length}',
          if (!cacheTab && !widget.overviewOnly)
            'Download size': storageSize(
              complete.fold<int>(
                0,
                (sum, row) => sum + (row['received'] as num).toInt(),
              ),
            ),
          if (cacheTab || widget.overviewOnly)
            'Cached tracks':
                '${cache.where((r) => valid.contains('cache:${r['track_id']}')).length}',
          if (cacheTab || widget.overviewOnly)
            'Cache size': storageSize(
              cache
                  .where((r) => valid.contains('cache:${r['track_id']}'))
                  .fold<int>(
                    0,
                    (sum, row) => sum + (row['bytes'] as num).toInt(),
                  ),
            ),
          if (!cacheTab && !widget.overviewOnly)
            'Paused or failed': '${others.length}',
          if (cacheTab && !widget.overviewOnly)
            'Preloaded tracks': '${manager.cache?.pending.length ?? 0}',
          if (cacheTab && !widget.overviewOnly)
            'Retention': ui(context, '30 dias'),
        },
      ),
      const SizedBox(height: 20),
      if (error != null) UiText(error!),
      if (active.isNotEmpty || manager.cache?.current != null) ...[
        if (active.isNotEmpty)
          filesCard(
            'active',
            ui(context, 'Downloads ativos'),
            uiFormat(
              context,
              'Aguardando ou em andamento',
              'Waiting or in progress',
            ),
            active,
            expanded: false,
          ),
        if (manager.cache?.current != null)
          ListTile(
            title: const UiText('Pré-carregamento automático'),
            subtitle: Text(
              '${manager.cache!.pending.length} ${ui(context, 'faixas aguardando cache')}',
            ),
          ),
      ],
      const SizedBox(height: 24),
      if (!widget.overviewOnly && !cacheTab) ...[
        filesCard(
          'permanent',
          ui(context, 'Arquivos baixados · permanentes'),
          ui(context, 'arquivos disponíveis. Não expiram automaticamente.'),
          complete,
          onClear: () => clearPermanent(complete),
        ),
        if (others.isNotEmpty)
          filesCard(
            'failed',
            ui(context, 'Pausados ou com falha'),
            uiFormat(
              context,
              'Tente novamente pelo botão da linha',
              'Retry with the button on the row',
            ),
            others,
          ),
        ExpansionTile(
          title: const UiText('Seleções de downloads explícitos'),
          children: [
            for (final row in selections)
              ListTile(
                title: Text('${row['selection']}'),
                subtitle: Text(uiCount(context, row['count'], 'faixa', 'faixas')),
                trailing: IconButton(
                  tooltip: ui(context, 'Remover seleção offline'),
                  icon: const MtIcon(Icons.delete_outline),
                  onPressed: () async {
                    if (await confirm(
                      'Remove a seleção. Arquivos usados por outra seleção, cache automático e músicas originais são preservados.',
                    )) {
                      await manager.unselect(row['selection'] as String);
                    }
                  },
                ),
              ),
          ],
        ),
        TextButton(
          onPressed: manager.process,
          child: const UiText('Processar pendentes'),
        ),
      ] else if (!widget.overviewOnly) ...[
        ListTile(
          title: const UiText('Cache automático · 30 dias'),
          subtitle: Text(
            '${cache.where((r) => valid.contains('cache:${r['track_id']}')).length} ${ui(context, 'arquivos completos. Removidos após 30 dias sem uso ou ao atingir o limite.')}',
          ),
          leading: const MtIcon(Icons.cached),
          trailing: TextButton(
            onPressed: clearCache,
            child: const UiText('Limpar'),
          ),
        ),
        filesCard(
          'cache',
          ui(context, 'Automatic cache'),
          ui(context, 'Available offline'),
          cache.where((r) => valid.contains('cache:${r['track_id']}')).toList(),
          cached: true,
          onClear: clearCache,
        ),
      ],
    ];
    return ListView.builder(
      shrinkWrap: widget.shrinkWrap,
      physics: widget.shrinkWrap ? const NeverScrollableScrollPhysics() : null,
      padding: dockPadding(
        context,
        widget.embedded ? EdgeInsets.zero : const EdgeInsets.all(24),
      ),
      itemCount: items.length,
      itemBuilder: (context, i) {
        final item = items[i];
        if (item is SettingsCard ||
            item is InformationCards ||
            item is SizedBox ||
            item is DefaultTabController ||
            item is UiText) {
          return item;
        }
        return SettingsCard(padding: 8, child: item);
      },
    );
  }

  @override
  Widget build(BuildContext context) => widget.embedded
      ? body()
      : AlertDialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 24,
            vertical: 24,
          ),
          titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
          contentPadding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          title: const UiText('Downloads'),
          content: SizedBox(width: 660, height: 560, child: body()),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const UiText('Fechar'),
            ),
          ],
        );
}

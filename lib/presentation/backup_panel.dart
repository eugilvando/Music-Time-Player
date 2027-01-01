import 'dart:async';
import 'vivid_dialog.dart';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../persistence/auto_backup.dart';
import '../persistence/backup_archive.dart';
import '../application/playlist_workshop.dart';
import 'design_icon.dart';
import 'playlist_recover.dart';
import 'design_tokens.dart';
import 'settings_controls.dart';
import 'storage_settings.dart' show storageSize;
import 'ui_language.dart';

/// "22 de dez. de 2026 · 01:31".
String backupDate(BuildContext context, DateTime date) {
  final labels = MaterialLocalizations.of(context);
  return '${labels.formatMediumDate(date)} · ${labels.formatTimeOfDay(TimeOfDay.fromDateTime(date))}';
}

/// Automatic backups: when, where, how many, and the ones already made.
class BackupPanel extends StatefulWidget {
  const BackupPanel({
    super.key,
    required this.backup,
    this.onRestore,
    this.pickFolder,
  });
  final AutoBackup backup;

  /// Starts the restoration of one of the kept backups.
  final Future<void> Function(File file)? onRestore;
  final Future<String?> Function()? pickFolder;
  @override
  State<BackupPanel> createState() => _BackupPanelState();
}

class _BackupPanelState extends State<BackupPanel> {
  AutoBackup get backup => widget.backup;
  List<KeptBackup> kept = const [];
  bool all = false, wasRunning = false;

  @override
  void initState() {
    super.initState();
    backup.addListener(changed);
    read();
  }

  @override
  void dispose() {
    backup.removeListener(changed);
    super.dispose();
  }

  void changed() {
    if (!mounted) return;
    setState(() {});
    if (wasRunning && !backup.running) read();
    wasRunning = backup.running;
  }

  Future<void> read() async {
    try {
      final values = await backup.kept();
      if (mounted) setState(() => kept = values);
    } catch (_) {
      if (mounted) setState(() => kept = const []);
    }
  }

  Future<void> choose() async {
    final path =
        await (widget.pickFolder?.call() ??
            getDirectoryPath(
              initialDirectory: backup.customFolder
                  ? backup.folder.path
                  : Platform.environment['OneDrive'],
            ));
    if (path == null) return;
    await backup.choose(folder: path);
    await read();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final muted = TextStyle(fontSize: 13, color: colors.onSurfaceVariant);
    final shown = all ? kept : kept.take(3).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingRow(
          label: 'Backup automático',
          description:
              'Biblioteca, playlists, favoritos, histórico, fila, preferências e fontes. Só com o app aberto e nada tocando.',
          controlWidth: 200,
          control: MtSelect<String>(
            key: const ValueKey('backup.every'),
            value: backup.every,
            items: const {
              'off': 'Desligado',
              'day': 'Todo dia',
              'week': 'Toda semana',
            },
            onChanged: (value) => backup.choose(every: value),
          ),
        ),
        if (backup.every != 'off')
          SettingRow(
            label: 'Quantos guardar',
            description: 'O mais antigo sai quando entra um novo.',
            controlWidth: 200,
            control: MtSelect<int>(
              key: const ValueKey('backup.keep'),
              value: const [3, 5, 10, 20].contains(backup.keep)
                  ? backup.keep
                  : 5,
              items: const {3: '3', 5: '5', 10: '10', 20: '20'},
              onChanged: (value) => backup.choose(keep: value),
            ),
          ),
        const SizedBox(height: 8),
        Row(
          children: [
            MtIcon(Icons.folder, size: 20, color: colors.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    backup.folder.path,
                    key: const ValueKey('backup.folder'),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (!backup.customFolder)
                    UiText(
                      'No mesmo disco do app. Uma pasta no OneDrive protege também se o computador falhar.',
                      style: muted,
                    ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              key: const ValueKey('backup.now'),
              onPressed: backup.running ? null : () => backup.make(),
              icon: const MtIcon(Icons.save_alt, size: 18),
              label: UiText(
                backup.running ? 'Fazendo backup…' : 'Fazer backup agora',
              ),
            ),
            OutlinedButton(
              key: const ValueKey('backup.choose'),
              onPressed: backup.running ? null : choose,
              child: const UiText('Mudar pasta'),
            ),
            if (backup.customFolder)
              TextButton(
                onPressed: backup.running
                    ? null
                    : () async {
                        await backup.useDataFolder();
                        await read();
                      },
                child: const UiText('Usar a pasta do app'),
              ),
            if (kept.isNotEmpty)
              TextButton(
                onPressed: () => launchUrl(Uri.directory(backup.folder.path)),
                child: const UiText('Abrir pasta'),
              ),
          ],
        ),
        if (backup.error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: UiText(
              backup.error!,
              style: TextStyle(fontSize: 13, color: colors.error),
            ),
          ),
        const SizedBox(height: 20),
        UiText(
          kept.isEmpty ? 'Nenhum backup guardado ainda.' : 'Backups guardados',
          style: kept.isEmpty
              ? muted
              : TextStyle(
                  fontFamily: MtDesign.headingFont,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
        ),
        for (final item in shown)
          Padding(
            key: ValueKey('backup.kept.${item.at.toIso8601String()}'),
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        backupDate(context, item.at),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      Text(
                        [
                          storageSize(item.bytes, context),
                          if (item.safety)
                            uiFormat(
                              context,
                              'Cópia feita antes de restaurar ou apagar',
                              'Copy made before restoring or erasing',
                            ),
                        ].join(' · '),
                        style: muted,
                      ),
                    ],
                  ),
                ),
                if (PlaylistWorkshop.shared?.recover case final recover?)
                  IconButton(
                    key: ValueKey('backup.recover.${item.file.path}'),
                    tooltip: ui(context, 'Recuperar uma playlist'),
                    onPressed: backup.running
                        ? null
                        : () => unawaited(
                            recover(context, file: item.file).catchError((
                              Object _,
                            ) {
                              if (context.mounted) recoverFailed(context);
                              return false;
                            }),
                          ),
                    icon: const MtIcon(Icons.queue_music, size: 20),
                  ),
                if (widget.onRestore != null)
                  TextButton(
                    onPressed: backup.running
                        ? null
                        : () => widget.onRestore!(item.file),
                    child: const UiText('Restaurar'),
                  ),
              ],
            ),
          ),
        if (kept.length > 3)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() => all = !all),
              child: UiText(all ? 'Ver menos' : 'Ver todos'),
            ),
          ),
      ],
    );
  }
}

/// How many items of each part a backup has: "28.012 músicas".
String? backupCount(BuildContext context, String section, BackupSummary data) {
  final n = data.counts[section];
  if (n == null) return null;
  return switch (section) {
    'library' => uiCount(context, n, 'música', 'músicas'),
    'playlists' => uiFormat(
      context,
      n == 1 ? '1 playlist' : '$n playlists',
      n == 1 ? '1 playlist' : '$n playlists',
    ),
    'history' => uiFormat(
      context,
      n == 1 ? '1 reprodução' : '$n reproduções',
      n == 1 ? '1 play' : '$n plays',
    ),
    'queue' => uiCount(context, n, 'faixa', 'faixas'),
    _ => uiFormat(
      context,
      n == 1 ? '1 item' : '$n itens',
      n == 1 ? '1 item' : '$n items',
    ),
  };
}

/// What the restoration did.
Future<void> showRestoreReport(
  BuildContext context,
  RestoreReport report, {
  bool restart = false,
  bool saved = false,
}) {
  final lines = <(int, String, String)>[
    (report.tracksAdded, 'músicas adicionadas', 'songs added'),
    (report.tracksUpdated, 'músicas atualizadas', 'songs updated'),
    (report.playlistsAdded, 'playlists adicionadas', 'playlists added'),
    (
      report.playlistsKept,
      'playlists já estavam iguais',
      'playlists were already equal',
    ),
    (report.favorites, 'favoritas adicionadas', 'favorites added'),
    (
      report.plays + report.scrobbles,
      'reproduções adicionadas',
      'plays added',
    ),
    (
      report.missing,
      'referências sem música nesta biblioteca',
      'references without a song in this library',
    ),
    (
      report.skippedPreferences,
      'preferências de outra versão ignoradas',
      'preferences of another version ignored',
    ),
  ];
  return showDialog<void>(
    context: context,
    builder: (context) => MtDialog(
      title: const UiText('Backup restaurado'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (count, pt, en) in lines)
              if (count > 0)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Text('$count ${uiFormat(context, pt, en)}'),
                ),
            if (lines.every((line) => line.$1 == 0) &&
                report.elsewhere == 0 &&
                report.lostSecrets == 0)
              const UiText('Tudo já estava como no backup.'),
            if (report.elsewhere > 0)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  uiFormat(
                    context,
                    '${report.elsewhere} músicas estão em pastas do outro computador e ficaram de fora. Adicione a pasta delas aqui e restaure de novo: nada se repete.',
                    '${report.elsewhere} songs are in folders of the other computer and were left out. Add their folder here and restore again: nothing is repeated.',
                  ),
                ),
              ),
            if (report.lostSecrets > 0)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: UiText(
                  'As senhas não puderam ser guardadas neste computador. Conecte as contas de novo em Integrações e em Fontes.',
                ),
              ),
            if (saved)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: UiText(
                  'Como estava antes ficou guardado na lista de backups.',
                ),
              ),
            if (restart)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: UiText(
                  'Reinicie o app antes de conectar as fontes restauradas.',
                ),
              ),
          ],
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const UiText('Fechar'),
        ),
      ],
    ),
  );
}

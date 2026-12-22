import 'vivid_dialog.dart';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import '../library/repair_apply.dart';
import '../offline/download_manager.dart';
import 'artist_portrait.dart';
import 'design_icon.dart';
import 'stale_files_panel.dart';
import 'storage_settings.dart' show ownedCacheFiles, storageSize;
import 'ui_language.dart';

/// Every cleanup action of the app in one list: what it removes, how much
/// space it holds when that is known, and a confirmation before it runs.
class CleanupPanel extends StatefulWidget {
  const CleanupPanel({
    super.key,
    required this.manager,
    this.onApply,
    this.onChanged,
  });
  final DownloadManager manager;

  /// Runs a change with playback paused and syncs stopped.
  final Future<void> Function(Future<void> Function())? onApply;
  final VoidCallback? onChanged;

  @override
  State<CleanupPanel> createState() => _CleanupPanelState();
}

class _CleanupPanelState extends State<CleanupPanel> {
  bool busy = false;
  String? message;
  int? photoBytes, textBytes, databaseBytes;
  int orphans = -1;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    try {
      final support = await getApplicationSupportDirectory();
      Future<int> size(String name, bool Function(String) accepts) =>
          ownedCacheFiles(
            Directory(path.join(support.path, name)),
            accepts: accepts,
          );
      final photos = await size('artist-photos', (_) => true);
      final text =
          await size('artist-biographies', (name) => name.endsWith('.txt')) +
          await size('lyrics-cache', (name) => name.endsWith('.txt'));
      final database = await File(
        widget.manager.store.database.path,
      ).length();
      final lost = (await widget.manager.store.orphanTrackIds()).length;
      if (mounted) {
        setState(() {
          photoBytes = photos;
          textBytes = text;
          databaseBytes = database;
          orphans = lost;
        });
      }
    } catch (_) {
      // Sizes are a convenience; the actions still work without them.
    }
  }

  Future<bool> confirm(String title, String body, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialog) => MtDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const UiText('Cancelar'),
            ),
            FilledButton(
              key: const ValueKey('cleanup.confirm'),
              onPressed: () => Navigator.pop(dialog, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  /// Asks, runs [work] and reports [done]. [change] actions run with playback
  /// paused and sync stopped, because they change the database.
  Future<void> act({
    required String title,
    required String body,
    required String action,
    required Future<String> Function() work,
    bool change = false,
  }) async {
    if (busy) return;
    if (!await confirm(title, body, action) || !mounted) return;
    setState(() {
      busy = true;
      message = null;
    });
    final failure = uiFormat(
      context,
      'Não foi possível concluir. Pause a música e aguarde sincronizações e downloads terminarem.',
      'Could not finish. Pause the music and wait for syncs and downloads to end.',
    );
    try {
      var result = '';
      Future<void> run() async => result = await work();
      final apply = widget.onApply;
      await (change && apply != null ? apply(run) : run());
      if (change) widget.onChanged?.call();
      await refresh();
      if (mounted) setState(() => message = result);
    } catch (_) {
      if (mounted) setState(() => message = failure);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget tile({
    required String id,
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback? onTap,
  }) => ListTile(
    key: ValueKey('cleanup.$id'),
    leading: MtIcon(icon),
    title: Text(title),
    subtitle: Text(subtitle),
    enabled: !busy && onTap != null,
    onTap: busy ? null : onTap,
  );

  String withSize(String text, int? bytes) =>
      bytes == null ? text : '$text · ${storageSize(bytes, context)}';

  Future<String> clearFolder(
    String name,
    bool Function(String) accepts,
    String done,
  ) async {
    final support = await getApplicationSupportDirectory();
    await ownedCacheFiles(
      Directory(path.join(support.path, name)),
      accepts: accepts,
      clear: true,
    );
    return done;
  }

  @override
  Widget build(BuildContext context) {
    String t(String pt, String en) => uiFormat(context, pt, en);
    final manager = widget.manager;
    final locked = manager.running;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          t(
            'Cada ação mostra o que remove e pede confirmação. Músicas originais, favoritas, playlists e credenciais nunca são apagadas por aqui.',
            'Each action shows what it removes and asks for confirmation. Original music, favorites, playlists and credentials are never deleted here.',
          ),
        ),
        const SizedBox(height: 8),
        if (busy) const LinearProgressIndicator(),
        if (message != null && message!.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(message!),
          ),
        if (manager.cache != null)
          tile(
            id: 'audio',
            icon: Icons.delete_outline,
            title: t('Limpar cache de áudio', 'Clear audio cache'),
            subtitle: t(
              'Remove as faixas guardadas pelo cache automático. Downloads e a faixa tocando ficam.',
              'Removes tracks kept by the automatic cache. Downloads and the playing track stay.',
            ),
            onTap: () => act(
              title: t('Limpar cache de áudio?', 'Clear audio cache?'),
              body: t(
                'Os downloads permanentes, as músicas originais e a faixa que está tocando não são apagados.',
                'Explicit downloads, original music and the playing track are kept.',
              ),
              action: t('Limpar', 'Clear'),
              work: () async {
                await manager.cache!.clear();
                return t('Cache de áudio limpo.', 'Audio cache cleared.');
              },
            ),
          ),
        tile(
          id: 'incomplete',
          icon: Icons.delete_outline,
          title: t('Limpar downloads incompletos', 'Clear incomplete downloads'),
          subtitle: t(
            'Remove arquivos temporários de downloads interrompidos. Downloads concluídos ficam.',
            'Removes temporary files of interrupted downloads. Finished downloads stay.',
          ),
          onTap: locked
              ? null
              : () => act(
                  title: t(
                    'Limpar downloads incompletos?',
                    'Clear incomplete downloads?',
                  ),
                  body: t(
                    'Remove apenas arquivos temporários de downloads interrompidos.',
                    'Removes only temporary files of interrupted downloads.',
                  ),
                  action: t('Limpar', 'Clear'),
                  work: () async {
                    await manager.clearIncomplete();
                    return t(
                      'Downloads incompletos removidos.',
                      'Incomplete downloads removed.',
                    );
                  },
                ),
        ),
        tile(
          id: 'photos',
          icon: Icons.delete_outline,
          title: t('Limpar fotos de artistas', 'Clear artist photos'),
          subtitle: withSize(
            t(
              'As fotos baixadas são buscadas de novo quando precisar.',
              'Downloaded photos are fetched again when needed.',
            ),
            photoBytes,
          ),
          onTap: locked
              ? null
              : () => act(
                  title: t('Limpar fotos de artistas?', 'Clear artist photos?'),
                  body: t(
                    'As fotos serão buscadas novamente quando necessário. Músicas, capas e downloads são preservados.',
                    'Photos will be fetched again when needed. Music, covers and downloads are kept.',
                  ),
                  action: t('Limpar', 'Clear'),
                  work: () async {
                    final support = await getApplicationSupportDirectory();
                    await ArtistPhotos.instance.clearDiskCache(() async {
                      await ownedCacheFiles(
                        Directory(path.join(support.path, 'artist-photos')),
                        accepts: (_) => true,
                        clear: true,
                      );
                    });
                    return t('Fotos removidas.', 'Photos removed.');
                  },
                ),
        ),
        tile(
          id: 'text',
          icon: Icons.delete_outline,
          title: t(
            'Limpar biografias e letras baixadas',
            'Clear downloaded biographies and lyrics',
          ),
          subtitle: withSize(
            t(
              'Textos baixados da internet. Letras dos seus arquivos não são afetadas.',
              'Texts downloaded from the internet. Lyrics in your own files are not affected.',
            ),
            textBytes,
          ),
          onTap: () => act(
            title: t(
              'Limpar biografias e letras?',
              'Clear biographies and lyrics?',
            ),
            body: t(
              'Serão baixadas de novo quando necessário, se a opção online estiver ligada.',
              'They will be downloaded again when needed, if the online option is on.',
            ),
            action: t('Limpar', 'Clear'),
            work: () async {
              await clearFolder(
                'artist-biographies',
                (name) => name.endsWith('.txt'),
                '',
              );
              return clearFolder(
                'lyrics-cache',
                (name) => name.endsWith('.txt'),
                t('Textos removidos.', 'Texts removed.'),
              );
            },
          ),
        ),
        tile(
          id: 'orphans',
          icon: Icons.delete_outline,
          title: t('Limpar faixas órfãs', 'Clean orphan tracks'),
          subtitle: orphans < 0
              ? t(
                  'Faixas que saíram da fonte e não têm reproduções, favoritas nem playlists.',
                  'Tracks that left their source with no plays, favorites or playlists.',
                )
              : t(
                  '$orphans faixas sem nenhum dado seu. O app salva uma cópia do banco antes.',
                  '$orphans tracks with none of your data. The app saves a database copy first.',
                ),
          onTap: orphans == 0 || locked
              ? null
              : () => act(
                  title: t('Limpar faixas órfãs?', 'Clean orphan tracks?'),
                  body: t(
                    'Faixas que saíram da fonte e não têm reproduções, favoritas, playlists, fila nem arquivos offline serão removidas do banco. Antes, o app salva uma cópia do banco de dados.',
                    'Tracks that left their source with no plays, favorites, playlists, queue or offline files will be removed from the database. First the app saves a copy of the database.',
                  ),
                  action: t('Limpar', 'Clean'),
                  change: true,
                  work: () async {
                    final done = await removeOrphans(manager.store);
                    return t(
                      '${done.removed} faixas removidas. Cópia salva em ${done.backup}',
                      '${done.removed} tracks removed. Copy saved to ${done.backup}',
                    );
                  },
                ),
        ),
        tile(
          id: 'compact',
          icon: Icons.sync,
          title: t('Compactar banco de dados', 'Compact database'),
          subtitle: withSize(
            t(
              'Devolve ao disco o espaço livre dentro do banco. Precisa de espaço livre igual ao tamanho dele.',
              'Gives free space inside the database back to the disk. Needs free disk space as large as the database.',
            ),
            databaseBytes,
          ),
          onTap: locked
              ? null
              : () => act(
                  title: t('Compactar o banco?', 'Compact the database?'),
                  body: t(
                    'O banco é reescrito e pode demorar em bibliotecas grandes. Feche outros programas pesados e não desligue o computador.',
                    'The database is rewritten and can take a while on large libraries. Close other heavy programs and keep the computer on.',
                  ),
                  action: t('Compactar', 'Compact'),
                  change: true,
                  work: () async {
                    final file = File(manager.store.database.path);
                    final before = await file.length();
                    await manager.store.database.execute('VACUUM');
                    // In WAL mode the compacted pages reach the file at a checkpoint.
                    await manager.store.database.rawQuery(
                      'PRAGMA wal_checkpoint(TRUNCATE)',
                    );
                    final after = await file.length();
                    return t(
                      'Banco compactado: de ${storageSize(before)} para ${storageSize(after)}.',
                      'Database compacted: from ${storageSize(before)} to ${storageSize(after)}.',
                    );
                  },
                ),
        ),
        const Divider(height: 32),
        StaleFilesPanel(manager: manager),
      ],
    );
  }
}

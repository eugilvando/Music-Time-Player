import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as image_ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../library/artwork.dart';
import '../library/playlist_folder.dart';
import 'design_icon.dart';
import 'ui_language.dart';

/// Choices about the folder. They belong to this computer, so they are not
/// part of backups.
class PlaylistFolderChoice {
  const PlaylistFolderChoice(this.preferences);
  final SharedPreferences preferences;
  static const folderKey = 'playlists.folder', sendKey = 'playlists.send_new';

  String? get folder => preferences.getString(folderKey);
  bool get sendNew => preferences.getBool(sendKey) ?? true;
}

/// The picture itself when it is light, or up to 600 px in PNG, from any
/// format the system reads.
/// Null when it is not a picture.
Future<Uint8List?> playlistCoverFrom(Uint8List bytes) async {
  image_ui.Codec? codec;
  try {
    // A light JPEG or PNG is kept as it is: written again as PNG it would
    // take twice the space.
    if (bytes.length <= 600 * 1024 && validatedArtwork(bytes) != null) {
      codec = await image_ui.instantiateImageCodec(bytes, targetWidth: 32);
      (await codec.getNextFrame()).image.dispose();
      return bytes;
    }
    codec = await image_ui.instantiateImageCodec(
      bytes,
      targetWidth: 600,
      allowUpscaling: false,
    );
    final frame = await codec.getNextFrame();
    try {
      return (await frame.image.toByteData(
        format: image_ui.ImageByteFormat.png,
      ))?.buffer.asUint8List();
    } finally {
      frame.image.dispose();
    }
  } catch (_) {
    return null;
  } finally {
    codec?.dispose();
  }
}

/// Folder where the playlists live as M3U8 files. The same panel opens from
/// the Playlists page and from Settings.
class PlaylistFolderPanel extends StatefulWidget {
  const PlaylistFolderPanel({
    super.key,
    required this.folder,
    required this.preferences,
    this.pickFolder,
  });
  final PlaylistFolder folder;
  final SharedPreferences preferences;
  final Future<String?> Function()? pickFolder;
  @override
  State<PlaylistFolderPanel> createState() => _PlaylistFolderPanelState();
}

class _PlaylistFolderPanelState extends State<PlaylistFolderPanel> {
  PlaylistFolderChoice get choice => PlaylistFolderChoice(widget.preferences);
  PlaylistFolder get sync => widget.folder;
  bool busy = false;
  String? problem;

  Future<void> choose() async {
    // OneDrive tells Windows where its folder is.
    final path =
        await (widget.pickFolder?.call() ??
            getDirectoryPath(
              initialDirectory:
                  choice.folder ?? Platform.environment['OneDrive'],
            ));
    if (path == null || !mounted) return;
    setState(() {
      busy = true;
      problem = null;
    });
    try {
      final preview = await sync.preview(path);
      if (!mounted) return;
      final send = await showDialog<bool>(
        context: context,
        builder: (_) => _FolderPreviewDialog(path: path, preview: preview),
      );
      if (send == null || !mounted) return;
      await widget.preferences.setString(PlaylistFolderChoice.folderKey, path);
      await sync.reset(sendExisting: send);
      if (mounted) setState(() => busy = false);
      await sync.sync();
    } on PlaylistFolderException catch (failure) {
      problem = failure.message;
    } catch (_) {
      problem = 'Não foi possível abrir esta pasta.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> stop() async {
    await widget.preferences.remove(PlaylistFolderChoice.folderKey);
    await sync.reset();
    if (mounted) setState(() {});
  }

  String summary(BuildContext context, PlaylistFolderReport report) {
    String count(int n, String pt, String pts, String en, String ens) =>
        uiFormat(
          context,
          '$n ${n == 1 ? pt : pts}',
          '$n ${n == 1 ? en : ens}',
        );
    final parts = [
      if (report.imported > 0)
        count(report.imported, 'nova no app', 'novas no app', 'new in the app', 'new in the app'),
      if (report.updated > 0)
        count(report.updated, 'atualizada pela pasta', 'atualizadas pela pasta', 'updated from the folder', 'updated from the folder'),
      if (report.sent > 0)
        count(report.sent, 'enviada', 'enviadas', 'sent', 'sent'),
      if (report.covers > 0)
        count(report.covers, 'capa', 'capas', 'cover', 'covers'),
      if (report.kept > 0)
        count(report.kept, 'cópia guardada', 'cópias guardadas', 'copy kept', 'copies kept'),
      if (report.detached > 0)
        count(report.detached, 'saiu da pasta', 'saíram da pasta', 'left the folder', 'left the folder'),
    ];
    return parts.isEmpty
        ? uiFormat(context, 'Tudo igual nos dois lados', 'Both sides are equal')
        : parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: sync,
    builder: (context, _) {
      final colors = Theme.of(context).colorScheme;
      final muted = TextStyle(fontSize: 13, color: colors.onSurfaceVariant);
      final path = choice.folder, report = sync.shown;
      final failed = sync.last?.failed ?? const <String>[];
      final working = busy || sync.running;
      final error = problem ?? sync.error;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const UiText(
            'As playlists do app e os arquivos M3U8 desta pasta ficam iguais. Dentro do OneDrive, elas chegam ao Symfonium no celular, e o que mudar lá volta para cá.',
          ),
          const SizedBox(height: 8),
          UiText(
            'A imagem com o mesmo nome da playlist, ao lado do arquivo, vira a capa.',
            style: muted,
          ),
          const SizedBox(height: 16),
          if (path != null) ...[
            Container(
              key: const ValueKey('playlist_folder.path'),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: colors.outlineVariant),
              ),
              child: Row(
                children: [
                  MtIcon(Icons.folder, size: 22, color: colors.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          path,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        if (sync.running && (!sync.quiet || report == null))
                          UiText('Sincronizando…', style: muted)
                        else if (report != null)
                          Text(
                            '${TimeOfDay.fromDateTime(sync.shownAt!).format(context)} · ${summary(context, report)}',
                            key: const ValueKey('playlist_folder.summary'),
                            style: muted,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (failed.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                uiFormat(
                  context,
                  'Não foi possível sincronizar: ${failed.take(5).join(', ')}',
                  'Could not sync: ${failed.take(5).join(', ')}',
                ),
                style: TextStyle(fontSize: 13, color: colors.error),
              ),
            ],
            const SizedBox(height: 4),
            SwitchListTile(
              key: const ValueKey('playlist_folder.send_new'),
              contentPadding: EdgeInsets.zero,
              title: const UiText(
                'Salvar na pasta as playlists criadas no app',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
              ),
              value: choice.sendNew,
              onChanged: (value) async {
                await widget.preferences.setBool(
                  PlaylistFolderChoice.sendKey,
                  value,
                );
                if (mounted) setState(() {});
                if (value) sync.schedule();
              },
            ),
          ],
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: UiText(
                error,
                style: TextStyle(fontSize: 13, color: colors.error),
              ),
            ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (path == null)
                FilledButton.icon(
                  key: const ValueKey('playlist_folder.choose'),
                  onPressed: working ? null : choose,
                  icon: const MtIcon(Icons.folder_open, size: 18),
                  label: const UiText('Escolher pasta'),
                )
              else ...[
                FilledButton.icon(
                  key: const ValueKey('playlist_folder.sync'),
                  onPressed: working ? null : () => sync.sync(),
                  icon: const MtIcon(Icons.sync, size: 18),
                  label: const UiText('Sincronizar agora'),
                ),
                OutlinedButton(
                  onPressed: working ? null : choose,
                  child: const UiText('Mudar pasta'),
                ),
                TextButton(
                  key: const ValueKey('playlist_folder.stop'),
                  onPressed: working ? null : stop,
                  child: const UiText('Parar de sincronizar'),
                ),
              ],
            ],
          ),
        ],
      );
    },
  );
}

/// What will happen with the chosen folder, before the first change.
class _FolderPreviewDialog extends StatefulWidget {
  const _FolderPreviewDialog({required this.path, required this.preview});
  final String path;
  final PlaylistFolderPreview preview;
  @override
  State<_FolderPreviewDialog> createState() => _FolderPreviewDialogState();
}

class _FolderPreviewDialogState extends State<_FolderPreviewDialog> {
  bool send = true;

  @override
  Widget build(BuildContext context) {
    final p = widget.preview, fresh = p.files - p.alreadyHere;
    Widget line(IconData icon, String text) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          MtIcon(icon, size: 18, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(child: Text(text)),
        ],
      ),
    );
    return AlertDialog(
      insetPadding: const EdgeInsets.all(24),
      titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
      contentPadding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      title: const UiText('Usar esta pasta?'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.path,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              line(
                Icons.playlist_play,
                uiFormat(
                  context,
                  p.files == 1
                      ? '1 playlist na pasta'
                      : '${p.files} playlists na pasta',
                  p.files == 1
                      ? '1 playlist in the folder'
                      : '${p.files} playlists in the folder',
                ),
              ),
              if (fresh > 0)
                line(
                  Icons.add,
                  uiFormat(
                    context,
                    fresh == 1 ? '1 entra no app' : '$fresh entram no app',
                    fresh == 1
                        ? '1 will be added to the app'
                        : '$fresh will be added to the app',
                  ),
                ),
              if (p.alreadyHere > 0)
                line(
                  Icons.sync,
                  uiFormat(
                    context,
                    '${p.alreadyHere} ${p.alreadyHere == 1 ? 'já existe' : 'já existem'} no app com o mesmo nome. Se as músicas forem diferentes, vale a da pasta e a do app fica guardada como cópia.',
                    '${p.alreadyHere} already in the app with the same name. If the songs differ, the folder wins and the one in the app is kept as a copy.',
                  ),
                ),
              if (p.covers > 0)
                line(
                  Icons.album,
                  uiFormat(
                    context,
                    p.covers == 1 ? '1 capa ao lado' : '${p.covers} capas ao lado',
                    p.covers == 1
                        ? '1 cover beside them'
                        : '${p.covers} covers beside them',
                  ),
                ),
              if (p.onlyInApp > 0)
                CheckboxListTile(
                  key: const ValueKey('playlist_folder.send_existing'),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: send,
                  onChanged: (value) => setState(() => send = value ?? false),
                  title: Text(
                    uiFormat(
                      context,
                      p.onlyInApp == 1
                          ? 'Salvar na pasta a playlist que só existe no app'
                          : 'Salvar na pasta as ${p.onlyInApp} playlists que só existem no app',
                      p.onlyInApp == 1
                          ? 'Save to the folder the playlist that is only in the app'
                          : 'Save to the folder the ${p.onlyInApp} playlists that are only in the app',
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const UiText('Cancelar'),
        ),
        FilledButton(
          key: const ValueKey('playlist_folder.confirm'),
          onPressed: () => Navigator.pop(context, send),
          child: const UiText('Usar pasta'),
        ),
      ],
    );
  }
}

Future<void> showPlaylistFolder(
  BuildContext context,
  PlaylistFolder folder,
  SharedPreferences preferences,
) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    insetPadding: const EdgeInsets.all(24),
    titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
    contentPadding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
    actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
    title: const UiText('Pasta de playlists'),
    content: SizedBox(
      width: 560,
      child: SingleChildScrollView(
        child: PlaylistFolderPanel(folder: folder, preferences: preferences),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const UiText('Fechar'),
      ),
    ],
  ),
);

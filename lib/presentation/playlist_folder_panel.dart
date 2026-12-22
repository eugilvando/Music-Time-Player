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
import 'vivid.dart';
import 'vivid_dialog.dart';
import 'vivid_rows.dart';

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

  /// What the folder does, before there is one.
  Widget about(IconData icon, Tone tone, String title, String detail) => Row(
    children: [
      Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          color: tone.paper,
          borderRadius: BorderRadius.circular(16),
        ),
        alignment: Alignment.center,
        child: MtIcon(icon, size: 24, color: tone.ink),
      ),
      const SizedBox(width: 16),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 2,
          children: [
            UiText(
              title,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            UiText(
              detail,
              style: TextStyle(
                fontSize: 14,
                height: 1.4,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    ],
  );

  /// The check going on: how many files were read and which one is next.
  Widget progress() => ValueListenableBuilder(
    valueListenable: sync.step,
    builder: (context, step, _) {
      final colors = Theme.of(context).colorScheme;
      return Column(
        key: const ValueKey('playlist_folder.progress'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(7),
            child: LinearProgressIndicator(
              minHeight: 14,
              value: step == null || step.total == 0
                  ? null
                  : step.done / step.total,
              color: blueTone.ghost,
              backgroundColor: colors.surfaceContainerHighest,
            ),
          ),
          Text(
            step == null
                ? ui(context, 'Sincronizando…')
                : uiFormat(
                    context,
                    'Sincronizando, ${step.done} de ${step.total}. Agora: ${step.name}',
                    'Syncing, ${step.done} of ${step.total}. Now: ${step.name}',
                  ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 14, color: colors.onSurfaceVariant),
          ),
        ],
      );
    },
  );

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: sync,
    builder: (context, _) {
      final colors = Theme.of(context).colorScheme;
      final muted = TextStyle(fontSize: 13.5, color: colors.onSurfaceVariant);
      final path = choice.folder, report = sync.shown;
      final failed = sync.last?.failed ?? const <String>[];
      final working = busy || sync.running;
      final error = problem ?? sync.error;
      final totals = sync.totals;
      final arrived = (report?.imported ?? 0) + (report?.updated ?? 0);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        spacing: 16,
        children: [
          if (path == null) ...[
            about(
              Icons.sync,
              blueTone,
              'Vai e volta',
              'Dentro do OneDrive, as playlists chegam ao Symfonium no celular, e o que mudar lá volta para cá.',
            ),
            about(
              Icons.palette_outlined,
              amberTone,
              'Com a capa',
              'A imagem com o mesmo nome do arquivo vira a capa.',
            ),
            about(
              Icons.check,
              tealTone,
              'Nada some',
              'Se mudar nos dois lados, fica uma cópia.',
            ),
          ] else ...[
            if (error != null)
              Semantics(
                liveRegion: true,
                child: Container(
                  key: const ValueKey('playlist_folder.error'),
                  padding: const EdgeInsets.fromLTRB(12, 11, 18, 11),
                  decoration: BoxDecoration(
                    color: coralTone.paper,
                    borderRadius: BorderRadius.circular(28),
                  ),
                  child: Row(
                    children: [
                      ToneIcon(
                        Icons.info_outline,
                        Tone(coralTone.ink, coralTone.paper, coralTone.ghost),
                        size: 40,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: UiText(
                          error,
                          style: TextStyle(
                            fontSize: 14.5,
                            height: 1.4,
                            fontWeight: FontWeight.w600,
                            color: coralTone.ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else if (sync.running && (!sync.quiet || report == null))
              progress()
            else if (totals != null)
              NumberTiles([
                (
                  totals.both,
                  uiFormat(context, 'iguais nos dois lados', 'equal on both sides'),
                  tealTone,
                ),
                (
                  arrived,
                  uiFormat(context, 'vieram da pasta', 'came from the folder'),
                  amberTone,
                ),
                (
                  totals.onlyInApp,
                  uiFormat(context, 'só no app', 'only in the app'),
                  roseTone,
                ),
              ]),
            Container(
              key: const ValueKey('playlist_folder.path'),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(26),
                border: Border.all(color: colors.outlineVariant),
              ),
              child: Row(
                children: [
                  const MtIcon(Icons.folder, size: 22),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 3,
                      children: [
                        Text(
                          path,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (report != null)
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
            if (failed.isNotEmpty)
              Text(
                uiFormat(
                  context,
                  'Não foi possível sincronizar: ${failed.take(5).join(', ')}',
                  'Could not sync: ${failed.take(5).join(', ')}',
                ),
                style: TextStyle(fontSize: 13.5, color: colors.error),
              ),
            if (error != null)
              UiText(
                'As playlists do app continuam aqui. Quando a pasta voltar, o que mudou é acertado.',
                style: muted,
              ),
            SwitchListTile(
              key: const ValueKey('playlist_folder.send_new'),
              contentPadding: EdgeInsets.zero,
              title: const UiText(
                'Salvar na pasta as playlists criadas no app',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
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
          if (path == null && error != null)
            UiText(
              error,
              style: TextStyle(fontSize: 13.5, color: colors.error),
            ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.end,
            children: [
              if (path == null)
                FilledButton.icon(
                  key: const ValueKey('playlist_folder.choose'),
                  onPressed: working ? null : choose,
                  icon: const MtIcon(Icons.folder_open, size: 18),
                  label: const UiText('Escolher pasta'),
                )
              else ...[
                TextButton(
                  key: const ValueKey('playlist_folder.stop'),
                  onPressed: working ? null : stop,
                  child: const UiText('Parar de sincronizar'),
                ),
                OutlinedButton(
                  onPressed: working ? null : choose,
                  child: const UiText('Mudar pasta'),
                ),
                FilledButton.icon(
                  key: const ValueKey('playlist_folder.sync'),
                  onPressed: working ? null : () => sync.sync(),
                  icon: const MtIcon(Icons.sync, size: 18),
                  label: UiText(
                    error == null ? 'Sincronizar agora' : 'Tentar de novo',
                  ),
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
    final muted = TextStyle(
      fontSize: 14,
      height: 1.45,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    return MtDialog(
      tone: blueTone,
      title: const UiText('Antes de começar'),
      detail: Text(
        uiFormat(
          context,
          '${p.files} ${p.files == 1 ? 'playlist' : 'playlists'} na pasta. Nada mudou ainda.',
          '${p.files} ${p.files == 1 ? 'playlist' : 'playlists'} in the folder. Nothing has changed yet.',
        ),
      ),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            spacing: 16,
            children: [
              NumberTiles([
                (
                  p.alreadyHere,
                  uiFormat(context, 'já estão no app', 'already in the app'),
                  tealTone,
                ),
                (
                  fresh,
                  uiFormat(context, 'vão entrar no app', 'will join the app'),
                  amberTone,
                ),
                (
                  p.onlyInApp,
                  uiFormat(context, 'só no app', 'only in the app'),
                  roseTone,
                ),
              ]),
              Text(
                [
                  widget.path,
                  if (p.covers > 0)
                    uiCount(context, p.covers, 'capa ao lado', 'capas ao lado'),
                ].join(' · '),
                style: muted,
              ),
              if (p.alreadyHere > 0)
                UiText(
                  'Nas que têm o mesmo nome, vale a da pasta. Se as músicas forem diferentes, a do app fica guardada como cópia.',
                  style: muted,
                ),
              if (p.onlyInApp > 0)
                SwitchListTile(
                  key: const ValueKey('playlist_folder.send_existing'),
                  contentPadding: EdgeInsets.zero,
                  value: send,
                  onChanged: (value) => setState(() => send = value),
                  title: Text(
                    uiFormat(
                      context,
                      p.onlyInApp == 1
                          ? 'Enviar a do app para a pasta'
                          : 'Enviar as ${p.onlyInApp} do app para a pasta',
                      p.onlyInApp == 1
                          ? 'Send the one in the app to the folder'
                          : 'Send the ${p.onlyInApp} in the app to the folder',
                    ),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: UiText(
                    'Se desligar, continuam só aqui.',
                    style: muted,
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
          child: const UiText('Começar'),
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
  builder: (context) => MtDialog(
    tone: blueTone,
    title: const UiText('Pasta de playlists'),
    detail: const UiText(
      'As playlists do app e os arquivos de uma pasta ficam iguais.',
    ),
    content: SizedBox(
      width: 560,
      child: SingleChildScrollView(
        child: PlaylistFolderPanel(folder: folder, preferences: preferences),
      ),
    ),
  ),
);

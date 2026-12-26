import 'package:flutter/material.dart';

import '../application/app_update.dart';
import '../application/update_check.dart';
import 'design_icon.dart';
import 'storage_settings.dart' show storageSize;
import 'ui_language.dart';
import 'vivid.dart';
import 'vivid_dialog.dart';

/// "48 MB · 7 changes" of a version, with what is known.
String updateAbout(BuildContext context, AppRelease release) => [
  if (release.package != null) storageSize(release.package!.size, context),
  if (release.changes.isNotEmpty)
    uiCount(context, release.changes.length, 'mudança', 'mudanças'),
].join(' · ');

/// What changes in a version, before installing it.
Future<void> showUpdateNews(
  BuildContext context,
  AppUpdate update, {
  required void Function(Uri page) onPage,
}) async {
  final release = update.release;
  if (release == null) return;
  await showDialog<void>(
    context: context,
    builder: (context) => MtDialog(
      title: Text(
        uiFormat(
          context,
          'Novo na ${release.version}',
          'New in ${release.version}',
        ),
      ),
      tone: violetTone,
      scrollable: true,
      content: SizedBox(
        width: 540,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final line in release.changes.take(12))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: MtIcon(Icons.check, size: 18),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(line, style: const TextStyle(height: 1.4)),
                    ),
                  ],
                ),
              ),
            TextButton(
              onPressed: () => onPage(Uri.parse(allNotes)),
              child: const UiText('Notas de todas as versões'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const UiText('Depois'),
        ),
        if (update.step == UpdateStep.offered ||
            update.step == UpdateStep.none)
          FilledButton(
            key: const ValueKey('update.news.download'),
            onPressed: () {
              Navigator.pop(context);
              if (update.canDownload) {
                update.download();
              } else {
                onPage(release.page);
              }
            },
            child: const UiText('Atualizar'),
          ),
      ],
    ),
  );
}

/// The state of an update over the player: found, downloading, ready.
class UpdateNotice extends StatelessWidget {
  const UpdateNotice({
    super.key,
    required this.update,
    required this.onInstall,
    required this.onPage,
  });
  final AppUpdate update;
  final VoidCallback onInstall;
  final void Function(Uri page) onPage;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: update,
    builder: (context, _) {
      if (!update.shown || update.step == UpdateStep.none) {
        return const SizedBox.shrink();
      }
      return Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: UpdatePanel(
            key: const ValueKey('updates.notice'),
            update: update,
            onInstall: onInstall,
            onPage: onPage,
          ),
        ),
      );
    },
  );
}

/// The same content for the notice and for the page About.
class UpdatePanel extends StatelessWidget {
  const UpdatePanel({
    super.key,
    required this.update,
    required this.onInstall,
    required this.onPage,
    this.floating = true,
  });
  final AppUpdate update;
  final VoidCallback onInstall;
  final void Function(Uri page) onPage;
  final bool floating;

  @override
  Widget build(BuildContext context) {
    final release = update.release, version = update.version;
    String say(String pt, String en) => uiFormat(context, pt, en);
    final failed = update.step == UpdateStep.failed;
    final tone = failed ? coralTone : tealTone;
    Widget quiet(String key, String label, VoidCallback onPressed) =>
        TextButton(
          key: ValueKey('update.$key'),
          style: TextButton.styleFrom(
            foregroundColor: tone.ink,
            minimumSize: const Size(0, 44),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            shape: const StadiumBorder(),
          ),
          onPressed: onPressed,
          child: UiText(label),
        );
    Widget strong(String key, String label, VoidCallback onPressed) =>
        FilledButton(
          key: ValueKey('update.$key'),
          style: FilledButton.styleFrom(
            backgroundColor: tone.ink,
            foregroundColor: tone.paper,
            minimumSize: const Size(0, 44),
            padding: const EdgeInsets.symmetric(horizontal: 20),
            shape: const StadiumBorder(),
          ),
          onPressed: onPressed,
          child: UiText(label),
        );
    final alone = update.installsAlone;
    final (
      IconData icon,
      String title,
      String about,
      List<Widget> actions,
    ) = switch (update.step) {
      UpdateStep.none || UpdateStep.offered => (
        Icons.download,
        say('Music Time $version disponível', 'Music Time $version available'),
        release == null ? '' : updateAbout(context, release),
        [
          if (floating) quiet('later', 'Depois', update.hide),
          if (release?.changes.isNotEmpty ?? false)
            quiet(
              'news',
              'Ver novidades',
              () => showUpdateNews(context, update, onPage: onPage),
            ),
          if (update.canDownload)
            strong('download', 'Atualizar', () => update.download())
          else if (release != null)
            strong('page', 'Ver versão', () {
              update.hide();
              onPage(release.page);
            }),
        ],
      ),
      UpdateStep.downloading => (
        Icons.download,
        say('Baixando o Music Time $version', 'Downloading Music Time $version'),
        update.total == 0
            ? say('Preparando', 'Getting ready')
            : say(
                '${storageSize(update.received, context)} de ${storageSize(update.total, context)} · ${(update.progress * 100).floor()}%',
                '${storageSize(update.received, context)} of ${storageSize(update.total, context)} · ${(update.progress * 100).floor()}%',
              ),
        [
          if (floating) quiet('hide', 'Esconder', update.hide),
          quiet('cancel', 'Cancelar', update.cancel),
        ],
      ),
      UpdateStep.ready => (
        Icons.check,
        alone
            ? say(
                'O $version está pronto para instalar',
                '$version is ready to install',
              )
            : say('O $version foi baixado', '$version was downloaded'),
        alone
            ? say(
                'A fila e a posição da música ficam guardadas',
                'The queue and the position of the song are kept',
              )
            : update.watch.platform == 'macos'
            ? say(
                'Feche o app e troque o Music Time em Aplicativos',
                'Close the app and replace Music Time in Applications',
              )
            : say(
                'O sistema abre o instalador e pede a sua senha',
                'The system opens the installer and asks for your password',
              ),
        [
          if (alone)
            quiet('closing', 'Ao fechar o app', update.whenClosed)
          else if (floating)
            quiet('hide', 'Depois', update.hide),
          strong(
            'install',
            alone
                ? 'Reiniciar e atualizar'
                : update.watch.platform == 'macos'
                ? 'Abrir a pasta'
                : 'Abrir o instalador',
            onInstall,
          ),
        ],
      ),
      UpdateStep.scheduled => (
        Icons.history,
        say(
          'O $version será instalado quando você fechar o app',
          '$version will be installed when you close the app',
        ),
        say('Até lá, tudo continua igual', 'Until then, nothing changes'),
        [
          quiet('undo', 'Desfazer', update.notWhenClosed),
          if (floating) quiet('hide', 'Esconder', update.hide),
        ],
      ),
      UpdateStep.failed => (
        Icons.info_outline,
        say('Não foi possível atualizar', 'Could not update'),
        say(
          'Nada mudou: a versão instalada continua funcionando',
          'Nothing changed: the installed version keeps working',
        ),
        [
          if (floating) quiet('hide', 'Esconder', update.hide),
          quiet('browser', 'Baixar no navegador', () {
            update.hide();
            onPage(release?.page ?? Uri.parse('$publicRepository/releases'));
          }),
          strong('again', 'Tentar de novo', () => update.download()),
        ],
      ),
      UpdateStep.done => (
        Icons.check,
        say(
          'Music Time atualizado para o $version',
          'Music Time updated to $version',
        ),
        say('Sua fila voltou no mesmo ponto', 'Your queue is where it was'),
        [
          quiet('hide', 'Fechar', update.hide),
          strong('notes', 'Ver novidades', () {
            update.hide();
            onPage(Uri.parse(allNotes));
          }),
        ],
      ),
    };
    final mark = DecoratedBox(
      decoration: BoxDecoration(color: tone.ink, shape: BoxShape.circle),
      child: SizedBox.square(
        dimension: 46,
        child: Center(child: MtIcon(icon, size: 22, color: tone.paper)),
      ),
    );
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 16,
            height: 1.3,
            fontWeight: FontWeight.w600,
            color: tone.ink,
          ),
        ),
        if (about.isNotEmpty)
          Text(
            about,
            style: TextStyle(fontSize: 14, height: 1.35, color: tone.ink),
          ),
        if (update.step == UpdateStep.downloading) ...[
          const SizedBox(height: 7),
          LinearProgressIndicator(
            value: update.progress,
            minHeight: 6,
            borderRadius: BorderRadius.circular(3),
            color: tone.ink,
            backgroundColor: tone.ink.withValues(alpha: .28),
            semanticsLabel: say('Baixando', 'Downloading'),
          ),
        ],
      ],
    );
    return Material(
      color: tone.paper,
      elevation: floating ? 8 : 0,
      borderRadius: BorderRadius.circular(36),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: LayoutBuilder(
          builder: (context, box) {
            final row = Row(
              children: [
                mark,
                const SizedBox(width: 14),
                Expanded(child: Semantics(liveRegion: true, child: text)),
                if (box.maxWidth >= 680 * letterGrowth(context)) ...[
                  const SizedBox(width: 12),
                  ...actions,
                ],
              ],
            );
            if (box.maxWidth >= 680 * letterGrowth(context)) return row;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                row,
                const SizedBox(height: 8),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 4,
                  runSpacing: 4,
                  children: actions,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

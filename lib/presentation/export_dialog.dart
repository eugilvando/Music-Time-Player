import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as path;
import 'package:url_launcher/url_launcher.dart';

import '../domain/track.dart';
import '../library/brainz_export.dart';
import '../library/listening_dates.dart';
import '../persistence/library_store.dart';
import '../platform/reveal_file.dart';
import 'design_icon.dart';
import 'period_picker.dart';
import 'settings_controls.dart';
import 'ui_language.dart';
import 'vivid.dart';
import 'vivid_dialog.dart';

enum _Kind { brainz, sheet }

/// Saves what was heard in a file: for ListenBrainz, or the numbers of the
/// page in a spreadsheet. Nothing is sent from here.
class ExportDialog extends StatefulWidget {
  const ExportDialog({
    super.key,
    required this.store,
    required this.library,
    required this.user,
    required this.first,
    required this.onSheet,
    this.choose,
    this.now,
  });
  final LibraryStore store;
  final List<Track> library;

  /// The connected account of ListenBrainz, or empty.
  final String user;
  final Future<DateTime> Function() first;
  final Future<void> Function() onSheet;

  /// Where to save; the window of the system without it.
  final Future<String?> Function(String name)? choose;
  final DateTime? now;
  @override
  State<ExportDialog> createState() => _ExportDialogState();
}

class _ExportDialogState extends State<ExportDialog> {
  var kind = _Kind.brainz;
  PeriodChoice period = (id: 'all', days: null);

  /// Whether what is missing in the account can be known; null until read.
  bool? known;
  bool missing = true, saving = false, failed = false;
  BrainzExport? data;
  String? saved;
  int request = 0;

  DateTime get now => widget.now ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    unawaited(start());
  }

  Future<void> start() async {
    final value = await brainzKnown(widget.store, widget.user);
    if (!mounted) return;
    known = value;
    missing = value;
    await count();
  }

  Future<void> count() async {
    final ticket = ++request;
    setState(() {
      data = null;
      failed = false;
    });
    try {
      final result = await brainzExport(
        widget.store,
        widget.library,
        user: widget.user,
        onlyMissing: missing,
        days: period.days ?? spanOf(period.id, now),
      );
      if (mounted && ticket == request) setState(() => data = result);
    } catch (_) {
      if (mounted && ticket == request) setState(() => failed = true);
    }
  }

  Future<void> save() async {
    if (kind == _Kind.sheet) {
      Navigator.pop(context);
      return widget.onSheet();
    }
    final ready = data;
    if (ready == null || ready.plays == 0) return;
    setState(() {
      saving = true;
      failed = false;
    });
    try {
      final day = now.toIso8601String().substring(0, 10);
      final name = 'Music Time ListenBrainz $day.zip';
      final choose = widget.choose;
      final to = choose != null
          ? await choose(name)
          : (await getSaveLocation(
              suggestedName: name,
              acceptedTypeGroups: [
                const XTypeGroup(label: 'ZIP', extensions: ['zip']),
              ],
            ))?.path;
      if (to == null) return;
      await XFile.fromData(
        zipOf(ready.parts, now),
        mimeType: 'application/zip',
      ).saveTo(to);
      if (mounted) setState(() => saved = to);
    } catch (_) {
      if (mounted) setState(() => failed = true);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) =>
      saved == null ? form(context) : done(context, saved!);

  Widget done(BuildContext context, String file) {
    final colors = Theme.of(context).colorScheme;
    return MtDialog(
      tone: limeTone,
      title: const UiText('Arquivo salvo'),
      content: SizedBox(
        width: 620,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              uiFormat(
                context,
                '${path.basename(file)}, em ${path.basename(path.dirname(file))}',
                '${path.basename(file)}, in ${path.basename(path.dirname(file))}',
              ),
              key: const ValueKey('export.saved'),
              style: TextStyle(fontSize: 15, color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: 20),
            DecoratedBox(
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(24),
              ),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 22, vertical: 20),
                child: UiText(
                  'Falta enviar. Abra a página de importar do ListenBrainz, entre na sua conta e escolha este arquivo. O Music Time não envia nada sozinho.',
                  style: TextStyle(fontSize: 15, height: 1.5),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => unawaited(revealFile(file)),
          child: const UiText('Mostrar na pasta'),
        ),
        FilledButton(
          key: const ValueKey('export.open'),
          onPressed: () => unawaited(
            launchUrl(
              Uri.parse('https://listenbrainz.org/settings/import/'),
              mode: LaunchMode.externalApplication,
            ),
          ),
          child: const UiText('Abrir o ListenBrainz'),
        ),
      ],
    );
  }

  Widget form(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final soft = TextStyle(fontSize: 13.5, color: colors.onSurfaceVariant);
    final ready = data, brainz = kind == _Kind.brainz;
    Widget label(String text) => Padding(
      padding: const EdgeInsets.only(top: 22, bottom: 9),
      child: UiText(
        text,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
    );
    final options = [
      _option(
        _Kind.brainz,
        'Para o ListenBrainz',
        'As músicas que você ouviu, prontas para importar na sua conta',
      ),
      _option(
        _Kind.sheet,
        'Planilha (CSV)',
        'Os números desta tela, para abrir no Excel ou Planilhas',
      ),
    ];
    final left = ready?.nameless ?? 0;
    return MtDialog(
      tone: blueTone,
      scrollable: true,
      title: const UiText('Exportar'),
      content: SizedBox(
        width: 680,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MediaQuery.sizeOf(context).width < 620
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      options.first,
                      const SizedBox(height: 12),
                      options.last,
                    ],
                  )
                : IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: options.first),
                        const SizedBox(width: 12),
                        Expanded(child: options.last),
                      ],
                    ),
                  ),
            if (brainz) ...[
              label('Período'),
              Align(
                alignment: Alignment.centerLeft,
                child: PeriodButton(
                  key: const ValueKey('export.period'),
                  value: period,
                  first: widget.first,
                  now: widget.now,
                  onChanged: (value) {
                    period = value;
                    unawaited(count());
                  },
                ),
              ),
              if (known ?? false) ...[
                label('O que incluir'),
                PillChoice<bool>(
                  value: missing,
                  items: const {
                    true: 'Só o que falta na sua conta',
                    false: 'Tudo o que tocou aqui',
                  },
                  onChanged: (value) {
                    missing = value;
                    unawaited(count());
                  },
                ),
                const SizedBox(height: 10),
                UiText(
                  missing
                      ? 'O que já foi enviado ao ListenBrainz fica de fora.'
                      : 'O que já está na conta pode aparecer duas vezes.',
                  style: soft,
                ),
              ],
              const SizedBox(height: 22),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 18,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 62),
                    child: Semantics(
                      liveRegion: true,
                      child: ready == null
                          ? Align(
                              alignment: Alignment.centerLeft,
                              child: failed
                                  ? const UiText(
                                      'Não foi possível preparar o arquivo.',
                                    )
                                  : const SizedBox.square(
                                      dimension: 24,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 3,
                                      ),
                                    ),
                            )
                          : Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  ready.plays == 0
                                      ? uiFormat(
                                          context,
                                          missing
                                              ? 'Sua conta já tem tudo'
                                              : 'Nada tocou neste período',
                                          missing
                                              ? 'Your account already has everything'
                                              : 'Nothing was played in this period',
                                        )
                                      : uiFormat(
                                          context,
                                          '${thousands(context, ready.plays)} ${ready.plays == 1 ? 'reprodução' : 'reproduções'} no arquivo',
                                          '${thousands(context, ready.plays)} ${ready.plays == 1 ? 'play' : 'plays'} in the file',
                                        ),
                                  key: const ValueKey('export.count'),
                                  style: displayStyle(
                                    24,
                                    color: colors.onSurface,
                                  ),
                                ),
                                if (left > 0) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    uiFormat(
                                      context,
                                      left == 1
                                          ? '1 fica de fora: sem artista ou título'
                                          : '${thousands(context, left)} ficam de fora: sem artista ou título',
                                      left == 1
                                          ? '1 is left out: no artist or title'
                                          : '${thousands(context, left)} are left out: no artist or title',
                                    ),
                                    style: soft,
                                  ),
                                ],
                              ],
                            ),
                    ),
                  ),
                ),
              ),
              if (failed && ready != null) ...[
                const SizedBox(height: 10),
                const UiText('Não foi possível salvar o arquivo.'),
              ],
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const UiText('Cancelar'),
        ),
        FilledButton.icon(
          key: const ValueKey('export.save'),
          onPressed: saving || brainz && (ready == null || ready.plays == 0)
              ? null
              : save,
          icon: const MtIcon(Icons.file_download, size: 18),
          label: const UiText('Salvar arquivo'),
        ),
      ],
    );
  }

  Widget _option(_Kind value, String title, String detail) {
    final colors = Theme.of(context).colorScheme, on = kind == value;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: on,
      child: Material(
        color: on ? colors.surfaceContainerLow : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(26),
          side: BorderSide(
            color: on ? colors.primary : colors.outlineVariant,
            width: 2,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('export.${value.name}'),
          onTap: () => setState(() => kind = value),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                UiText(title, style: displayStyle(21, color: colors.onSurface)),
                const SizedBox(height: 6),
                UiText(
                  detail,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.4,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

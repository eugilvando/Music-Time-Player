import 'vivid_dialog.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as path;
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/track.dart';
import '../library/converted_files.dart';
import '../library/converted_files_apply.dart';
import '../library/repair_pairs.dart';
import '../persistence/library_store.dart';
import 'design_icon.dart';
import 'ui_language.dart';

const _listed = 50;

enum PairMode { converted, moved, duplicates }

/// Reviews files replaced by another format and moves their data after the
/// user confirms.
class ConvertedFilesPanel extends StatefulWidget {
  const ConvertedFilesPanel({
    super.key,
    required this.store,
    required this.preferences,
    this.onApply,
    this.mode = PairMode.converted,
  });
  final PairMode mode;
  final LibraryStore store;
  final SharedPreferences preferences;

  /// Lets the screen that owns playback run the change and reload its state.
  final Future<void> Function(Future<void> Function())? onApply;

  @override
  State<ConvertedFilesPanel> createState() => _ConvertedFilesPanelState();
}

class _ConvertedFilesPanelState extends State<ConvertedFilesPanel> {
  ConversionReview? review;
  bool busy = false;
  String? message;
  String? backup;

  Future<void> run(Future<void> Function() work, String failure) async {
    if (busy) return;
    setState(() {
      busy = true;
      message = null;
    });
    try {
      await work();
    } catch (_) {
      if (mounted) setState(() => message = failure);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> search() async {
    final result = switch (widget.mode) {
      PairMode.converted => await findConvertedFiles(widget.store),
      PairMode.moved => await findMovedFiles(widget.store),
      PairMode.duplicates => await findDuplicateFiles(widget.store),
    };
    if (mounted) setState(() => review = result);
  }

  Future<void> analyze() => run(() async {
    backup = null;
    await search();
  }, 'Não foi possível procurar arquivos convertidos.');

  Future<void> link() async {
    final pairs = review?.pairs ?? const <ConvertedPair>[];
    if (pairs.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => MtDialog(
        title: const UiText('Vincular arquivos convertidos?'),
        content: const UiText(
          'Reproduções, favoritas, playlists, fila e ajustes passam para os novos arquivos. Antes, o app salva uma cópia do banco de dados.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const UiText('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const UiText('Vincular'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await run(() async {
      Future<void> change() async {
        backup = await applyConversion(widget.store, widget.preferences, pairs);
        if (widget.mode == PairMode.duplicates) {
          await widget.store.setLibraryHidden([
            for (final pair in pairs) pair.previous.id,
          ], true);
        }
      }

      final apply = widget.onApply;
      await (apply == null ? change() : apply(change));
      await search();
      if (mounted) setState(() => message = 'Arquivos vinculados.');
    }, 'Não foi possível vincular. Pause a música, aguarde a sincronização terminar e confira o espaço livre em disco.');
  }

  Widget list(String pt, String en, List<Widget> items, int count) =>
      ExpansionTile(
        title: Text(uiFormat(context, '$pt ($count)', '$en ($count)')),
        enabled: count > 0,
        children: items,
      );

  Widget row(Track track, [Track? converted]) => ListTile(
    dense: true,
    title: Text('${track.title} — ${track.artist}'),
    subtitle: Text(
      converted == null
          ? track.sourceFilePath
          : '${path.basename(track.sourceFilePath)} → '
                '${path.basename(converted.sourceFilePath)}',
    ),
  );

  @override
  Widget build(BuildContext context) {
    final result = review;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        switch (widget.mode) {
          PairMode.converted => const UiText(
            'Depois de converter músicas (por exemplo, de MP3 para Opus) e sincronizar, passe reproduções, favoritas e playlists para os novos arquivos. Vale para arquivos na mesma pasta e com o mesmo nome.',
          ),
          PairMode.moved => Text(
            uiFormat(
              context,
              'Para arquivos que sumiram da pasta e voltaram com outro nome ou em outra pasta. A música é reconhecida por artista, álbum, número e título, e só quando há exatamente um arquivo ausente e um presente.',
              'For files that left their folder and came back under another name or folder. The song is matched by artist, album, number and title, and only when there is exactly one missing and one present file.',
            ),
          ),
          PairMode.duplicates => Text(
            uiFormat(
              context,
              'Para a mesma música em dois arquivos. Os dados passam para o arquivo mais novo e o mais antigo fica oculto da biblioteca; nenhum arquivo é apagado.',
              'For the same song in two files. The data moves to the newer file and the older one is hidden from the library; no file is deleted.',
            ),
          ),
        },
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.tonalIcon(
              key: ValueKey('converted.analyze.${widget.mode.name}'),
              onPressed: busy ? null : analyze,
              icon: const MtIcon(Icons.refresh),
              label: Text(
                switch (widget.mode) {
                  PairMode.converted => uiFormat(
                    context,
                    'Procurar arquivos convertidos',
                    'Find converted files',
                  ),
                  PairMode.moved => uiFormat(
                    context,
                    'Procurar arquivos movidos',
                    'Find moved files',
                  ),
                  PairMode.duplicates => uiFormat(
                    context,
                    'Procurar duplicadas',
                    'Find duplicates',
                  ),
                },
              ),
            ),
            if (result != null && result.pairs.isNotEmpty)
              FilledButton(
                key: ValueKey('converted.link.${widget.mode.name}'),
                onPressed: busy ? null : link,
                child: const UiText('Vincular'),
              ),
          ],
        ),
        if (busy) const LinearProgressIndicator(),
        if (message case final text?)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: UiText(text),
          ),
        if (backup case final file?)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: SelectableText(
              uiFormat(context, 'Cópia salva em $file', 'Copy saved to $file'),
            ),
          ),
        if (result != null) ...[
          if (result.kept > 0)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                uiFormat(
                  context,
                  'Músicas com o arquivo original ainda presente: ${result.kept}. Tire os originais da pasta e sincronize para vinculá-las.',
                  'Songs whose original file is still there: ${result.kept}. Move the originals out of the folder and synchronize to link them.',
                ),
              ),
            ),
          list('Prontas para vincular', 'Ready to link', [
            for (final pair in result.pairs.take(_listed))
              row(pair.previous, pair.converted),
          ], result.pairs.length),
          list('Ausentes sem substituto', 'Missing without a replacement', [
            for (final track in result.unmatched.take(_listed)) row(track),
          ], result.unmatched.length),
          list('Com mais de um substituto', 'More than one replacement', [
            for (final track in result.ambiguous.take(_listed)) row(track),
          ], result.ambiguous.length),
        ],
      ],
    );
  }
}

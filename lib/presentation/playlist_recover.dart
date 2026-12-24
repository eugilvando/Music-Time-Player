import 'dart:math';

import 'package:flutter/material.dart';

import '../library/catalog.dart';
import '../library/playlist_maker.dart';
import '../persistence/backup_archive.dart';
import '../persistence/library_store.dart';
import '../persistence/playlist_songs.dart';
import 'dialog_fields.dart';
import 'playlist_generate.dart';
import 'ui_language.dart';
import 'vivid.dart';
import 'vivid_dialog.dart';

void recoverFailed(BuildContext context) =>
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      Notice.error(
        content: const UiText('Não foi possível ler as playlists do backup.'),
      ),
    );

/// A playlist of the backup beside the one of today.
typedef _Line = ({
  SavedPlaylist saved,
  int? id,
  List<String> now,
  int today,
  PlaylistDifference difference,
});

/// The songs that are here, and the names of the ones that are not.
List<String> _ids(List<PlaylistPlace> places) => [
  for (final place in places) place.id ?? '?${place.row?['original_reference']}',
];

/// Lets the person choose a playlist of a backup and bring it back over the
/// one of today or as another one. True when something changed.
Future<bool> showRecoverPlaylist(
  BuildContext context, {
  required LibraryStore store,
  required List<SavedPlaylist> lists,
  required DateTime at,
  String? name,
}) async {
  final here = {
    for (final list in await store.playlists())
      matchKey(list['name'] as String): list['id'] as int,
  };
  final lines = <_Line>[];
  for (final saved in lists) {
    final id = here[matchKey(saved.name)];
    final now = id == null
        ? const <String>[]
        : [
            for (final row in await store.playlistOccurrences(id))
              row['track_id'] as String? ?? '?${row['original_reference']}',
          ];
    lines.add((
      saved: saved,
      id: id,
      now: now,
      today: now.length,
      difference: PlaylistDifference(now, _ids(saved.places)),
    ));
  }
  if (!context.mounted) return false;
  final result = await showDialog<(_Line, bool)>(
    context: context,
    builder: (_) => _RecoverDialog(lines: lines, at: at, name: name),
  );
  if (result == null || !context.mounted) return false;
  final (line, over) = result;
  if (over && line.id != null) {
    if (!await confirmReplacement(context, line.saved.name, line.difference) ||
        !context.mounted) {
      return false;
    }
    final undo = await store.replaceSongs({line.id!: line.saved.places});
    if (context.mounted) offerReplaced(context, 1, undo);
    return true;
  }
  var other = line.saved.name, number = 2;
  if (here.containsKey(matchKey(other))) {
    other = '${line.saved.name} (backup)';
    while (here.containsKey(matchKey(other))) {
      other = '${line.saved.name} (backup ${number++})';
    }
  }
  final id = await store.makePlaylistOf(other, const []);
  await store.replaceSongs({id: line.saved.places});
  if (context.mounted) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      Notice(
        content: Text(
          uiFormat(context, '$other recuperada.', '$other recovered.'),
        ),
      ),
    );
  }
  return true;
}

class _RecoverDialog extends StatefulWidget {
  const _RecoverDialog({required this.lines, required this.at, this.name});
  final List<_Line> lines;
  final DateTime at;
  final String? name;
  @override
  State<_RecoverDialog> createState() => _RecoverDialogState();
}

class _RecoverDialogState extends State<_RecoverDialog> {
  final search = TextEditingController();
  late _Line? chosen = widget.lines
      .where(
        (l) =>
            widget.name != null &&
            matchKey(l.saved.name) == matchKey(widget.name!),
      )
      .firstOrNull;

  /// The one that was asked for is the first of the list.
  late final lines = [
    ?chosen,
    for (final line in widget.lines)
      if (!identical(line, chosen)) line,
  ];

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  String when(BuildContext context) {
    final at = widget.at, l = MaterialLocalizations.of(context);
    return '${l.formatMediumDate(at)}, ${TimeOfDay.fromDateTime(at).format(context)}';
  }

  @override
  Widget build(BuildContext context) {
    final text = searchKey(search.text);
    final shown = [
      for (final line in lines)
        if (searchKey(line.saved.name).contains(text)) line,
    ];
    return MtDialog(
      tone: tealTone,
      title: const UiText('Recuperar uma playlist'),
      detail: Text(
        uiFormat(
          context,
          'Backup de ${when(context)}',
          'Backup of ${when(context)}',
        ),
      ),
      content: SizedBox(
        width: 640,
        height: min(460, MediaQuery.sizeOf(context).height * .58),
        child: Column(
          children: [
            DialogSearch(
              controller: search,
              hint: 'Buscar playlists',
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: shown.isEmpty
                  ? const Center(child: UiText('Nada encontrado.'))
                  : ListView.builder(
                      itemCount: shown.length,
                      itemBuilder: (_, i) => row(shown[i]),
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const UiText('Cancelar'),
        ),
        OutlinedButton(
          key: const ValueKey('recover.another'),
          onPressed: chosen == null
              ? null
              : () => Navigator.pop(context, (chosen!, false)),
          child: const UiText('Como outra'),
        ),
        FilledButton(
          key: const ValueKey('recover.replace'),
          onPressed:
              chosen == null || chosen!.id != null && chosen!.difference.none
              ? null
              : () => Navigator.pop(context, (chosen!, true)),
          child: UiText(chosen?.id == null ? 'Recuperar' : 'Substituir'),
        ),
      ],
    );
  }

  Widget row(_Line line) {
    final count = uiCount(context, line.saved.places.length, 'música', 'músicas');
    final different = max(line.difference.enter, line.difference.leave);
    return DialogLine(
      key: ValueKey('recover.${line.saved.name}'),
      picture: Center(child: RadioMark(identical(chosen, line))),
      pictureSize: 30,
      selected: identical(chosen, line),
      title: line.saved.name,
      detail: line.id == null
          ? uiFormat(context, '$count no backup', '$count in the backup')
          : uiFormat(
              context,
              '$count no backup, ${line.today} hoje',
              '$count in the backup, ${line.today} today',
            ),
      onTap: () => setState(() => chosen = line),
      end: Text(
        line.id == null
            ? ui(context, 'Excluída')
            : line.difference.none
            ? ui(context, 'Igual')
            : uiFormat(
                context,
                '$different ${different == 1 ? 'diferente' : 'diferentes'}',
                '$different different',
              ),
        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
      ),
    );
  }
}

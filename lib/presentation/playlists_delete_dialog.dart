import 'package:flutter/material.dart';

import 'design_icon.dart';
import 'ui_language.dart';

typedef PlaylistsDeletion = ({Set<int> ids, bool files});

/// Chooses several playlists to delete at once. Nothing is deleted here.
Future<PlaylistsDeletion?> choosePlaylistsToDelete(
  BuildContext context, {
  required List<Map<String, Object?>> playlists,
  Set<int> inFolder = const {},
  Set<int> initial = const {},
}) => showDialog<PlaylistsDeletion>(
  context: context,
  builder: (_) => _DeletePlaylistsDialog(playlists, inFolder, initial),
);

class _DeletePlaylistsDialog extends StatefulWidget {
  const _DeletePlaylistsDialog(this.playlists, this.inFolder, this.initial);
  final List<Map<String, Object?>> playlists;
  final Set<int> inFolder, initial;
  @override
  State<_DeletePlaylistsDialog> createState() => _DeletePlaylistsDialogState();
}

class _DeletePlaylistsDialogState extends State<_DeletePlaylistsDialog> {
  late final chosen = {...widget.initial};
  String query = '';
  bool files = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final search = query.trim().toLowerCase();
    final shown = [
      for (final list in widget.playlists)
        if ((list['name'] as String).toLowerCase().contains(search)) list,
    ];
    final all =
        shown.isNotEmpty && shown.every((list) => chosen.contains(list['id']));
    final some = shown.any((list) => chosen.contains(list['id']));
    return AlertDialog(
      insetPadding: const EdgeInsets.all(24),
      titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
      contentPadding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
      actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      title: const UiText('Excluir várias playlists'),
      content: SizedBox(
        width: 520,
        height: 560,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const UiText('As músicas não são apagadas.'),
            const SizedBox(height: 16),
            TextField(
              key: const ValueKey('playlists.delete.search'),
              onChanged: (value) => setState(() => query = value),
              decoration: InputDecoration(
                hintText: ui(context, 'Buscar playlists'),
                prefixIcon: const MtIcon(Icons.search, size: 20),
              ),
            ),
            const SizedBox(height: 8),
            CheckboxListTile(
              key: const ValueKey('playlists.delete.all'),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              tristate: true,
              value: all
                  ? true
                  : some
                  ? null
                  : false,
              onChanged: shown.isEmpty
                  ? null
                  : (_) => setState(() {
                      final ids = [for (final list in shown) list['id'] as int];
                      all ? chosen.removeAll(ids) : chosen.addAll(ids);
                    }),
              title: const UiText(
                'Selecionar tudo',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            const Divider(height: 1),
            Expanded(
              // Rows paint their ink on this surface, not outside the list.
              child: Material(
                type: MaterialType.transparency,
                clipBehavior: Clip.hardEdge,
                child: ListView.builder(
                  itemCount: shown.length,
                  itemBuilder: (context, index) {
                    final list = shown[index], id = list['id'] as int;
                    return CheckboxListTile(
                      key: ValueKey('playlists.delete.$id'),
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: chosen.contains(id),
                      onChanged: (_) => setState(
                        () =>
                            chosen.contains(id) ? chosen.remove(id) : chosen.add(id),
                      ),
                      title: Text(
                        list['name'] as String,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        uiCount(
                          context,
                          list['track_count'],
                          'música',
                          'músicas',
                        ),
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            if (chosen.any(widget.inFolder.contains)) ...[
              const Divider(height: 1),
              CheckboxListTile(
                key: const ValueKey('playlists.delete.files'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: files,
                onChanged: (value) => setState(() => files = value ?? false),
                title: const UiText(
                  'Apagar também os arquivos da pasta de playlists',
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const UiText('Cancelar'),
        ),
        FilledButton(
          key: const ValueKey('playlists.delete.confirm'),
          onPressed: chosen.isEmpty
              ? null
              : () => Navigator.pop(context, (
                  ids: {...chosen},
                  files: files && chosen.any(widget.inFolder.contains),
                )),
          child: Text(
            chosen.isEmpty
                ? ui(context, 'Excluir')
                : '${ui(context, 'Excluir')} ${uiCount(context, chosen.length, 'playlist', 'playlists')}',
          ),
        ),
      ],
    );
  }
}

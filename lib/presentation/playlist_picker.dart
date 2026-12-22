import 'package:flutter/material.dart';

import '../domain/track.dart';
import '../persistence/library_store.dart';
import 'design_icon.dart';
import 'dialog_fields.dart';
import 'playlists_dialog.dart';
import 'ui_language.dart';
import 'vivid.dart';
import 'vivid_dialog.dart';

/// Adds [tracks] to one or more playlists, which can be created here. Each
/// one says when the songs are already in it.
class PlaylistPicker extends StatefulWidget {
  const PlaylistPicker({super.key, required this.store, required this.tracks});
  final LibraryStore store;
  final List<Track> tracks;
  @override
  State<PlaylistPicker> createState() => _PlaylistPickerState();
}

class _PlaylistPickerState extends State<PlaylistPicker> {
  final search = TextEditingController(), name = TextEditingController();
  List<Map<String, Object?>>? lists;

  /// The songs of [PlaylistPicker.tracks] each playlist already has.
  Map<int, Set<String>> held = {};
  bool creating = false, busy = false;
  String? problem;

  late final ids = [for (final track in widget.tracks) track.id];

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    search.dispose();
    name.dispose();
    super.dispose();
  }

  Future<void> load() async {
    final next = await widget.store.playlists();
    final have = await widget.store.playlistsHolding(ids);
    if (!mounted) return;
    setState(() {
      lists = next;
      held = have;
    });
  }

  bool whole(int id) => held[id]?.containsAll(ids) ?? false;

  Future<void> run(Future<void> Function() act) async {
    if (busy) return;
    setState(() {
      busy = true;
      problem = null;
    });
    try {
      await act();
      await load();
    } catch (_) {
      problem = 'Não foi possível concluir a ação.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  /// Only what is missing goes in: a song is not repeated by mistake.
  Future<void> add(int id) => run(
    () => widget.store.appendTracksToPlaylist(id, [
      for (final track in ids)
        if (held[id]?.contains(track) != true) track,
    ]),
  );

  Future<void> create() async {
    final text = name.text.trim();
    if (text.isEmpty) return;
    await run(() async {
      final id = await widget.store.createPlaylist(text);
      await widget.store.appendTracksToPlaylist(id, ids);
      name.clear();
      creating = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final query = search.text.trim().toLowerCase();
    final shown = [
      for (final list in lists ?? const <Map<String, Object?>>[])
        if (query.isEmpty ||
            (list['name'] as String).toLowerCase().contains(query))
          list,
    ];
    final one = widget.tracks.length == 1 ? widget.tracks.single : null;
    final plus = Container(
      color: limeTone.paper,
      alignment: Alignment.center,
      child: MtIcon(Icons.add, size: 24, color: limeTone.ink),
    );
    return MtDialog(
      tone: limeTone,
      title: const UiText('Adicionar à playlist'),
      detail: Text(
        one == null
            ? uiCount(context, ids.length, 'faixa', 'faixas')
            : '${one.title} · ${one.artistNames.join('; ')}',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      content: SizedBox(
        width: 520,
        height: 440,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DialogSearch(
              controller: search,
              hint: 'Buscar playlists',
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            if (creating)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const ValueKey('playlist.pick.name'),
                        controller: name,
                        autofocus: true,
                        maxLength: 120,
                        onSubmitted: (_) => create(),
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          counterText: '',
                          hintText: ui(context, 'Nome da playlist'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    FilledButton(
                      key: const ValueKey('playlist.pick.create'),
                      onPressed: busy || name.text.trim().isEmpty
                          ? null
                          : create,
                      child: const UiText('Criar'),
                    ),
                  ],
                ),
              )
            else
              DialogLine(
                key: const ValueKey('playlist.pick.new'),
                picture: plus,
                title: ui(context, 'Nova playlist'),
                onTap: () => setState(() => creating = true),
              ),
            if (problem != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                child: UiText(problem!, style: TextStyle(color: colors.error)),
              ),
            Expanded(
              child: lists == null
                  ? const Center(child: CircularProgressIndicator())
                  : shown.isEmpty && query.isNotEmpty
                  ? const Center(child: UiText('Nada com esse nome.'))
                  : ListView.builder(
                      itemCount: shown.length,
                      itemBuilder: (context, i) {
                        final list = shown[i];
                        final id = list['id'] as int;
                        final count = list['track_count'] as int? ?? 0;
                        final done = whole(id);
                        return DialogLine(
                          key: ValueKey('playlist.pick.$id'),
                          picture: PlaylistArtwork(
                            store: widget.store,
                            id: id,
                            hasCover: list['has_cover'] == 1,
                            empty: count == 0,
                            revision: count,
                          ),
                          title: list['name'] as String,
                          detail: uiCount(context, count, 'faixa', 'faixas'),
                          onTap: done || busy ? null : () => add(id),
                          end: done
                              ? Row(
                                  mainAxisSize: MainAxisSize.min,
                                  spacing: 8,
                                  children: [
                                    const MtIcon(Icons.check, size: 18),
                                    UiText(
                                      'Já está',
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                )
                              : IconButton.outlined(
                                  tooltip: ui(context, 'Adicionar'),
                                  style: IconButton.styleFrom(
                                    minimumSize: const Size.square(42),
                                    side: BorderSide(
                                      color: colors.outlineVariant,
                                    ),
                                  ),
                                  onPressed: busy ? null : () => add(id),
                                  icon: const MtIcon(Icons.add, size: 20),
                                ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        FilledButton(
          key: const ValueKey('playlist.pick.done'),
          onPressed: () => Navigator.pop(context),
          child: const UiText('Concluir'),
        ),
      ],
    );
  }
}

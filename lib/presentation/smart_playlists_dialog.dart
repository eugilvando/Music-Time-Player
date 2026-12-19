import 'package:flutter/material.dart';

import '../domain/track.dart';
import '../library/smart_playlist.dart';
import '../persistence/library_store.dart';
import '../settings/app_settings.dart';
import 'design_icon.dart';
import 'ui_language.dart';

/// Kept with the other collection preferences, so it is part of backups and
/// earlier versions simply ignore it.
const smartPlaylistsKey = 'collections.smart_playlists';

const smartFieldLabels = {
  SmartField.title: 'Título',
  SmartField.artist: 'Artista',
  SmartField.album: 'Álbum',
  SmartField.genre: 'Gênero',
  SmartField.format: 'Formato',
  SmartField.year: 'Ano',
  SmartField.minutes: 'Duração em minutos',
  SmartField.plays: 'Reproduções',
  SmartField.favorite: 'Favorita',
  SmartField.added: 'Adicionada',
  SmartField.played: 'Tocada',
};

const smartOpLabels = {
  SmartOp.contains: 'contém',
  SmartOp.notContains: 'não contém',
  SmartOp.equals: 'é igual a',
  SmartOp.notEquals: 'é diferente de',
  SmartOp.greater: 'maior que',
  SmartOp.less: 'menor que',
  SmartOp.yes: 'sim',
  SmartOp.no: 'não',
  SmartOp.within: 'nos últimos (dias)',
  SmartOp.notWithin: 'fora dos últimos (dias)',
};

const smartSortLabels = {
  SmartSort.artist: 'Artista e álbum',
  SmartSort.title: 'Título',
  SmartSort.recent: 'Adicionadas recentemente',
  SmartSort.mostPlayed: 'Mais tocadas',
  SmartSort.random: 'Aleatória',
};

class SmartPlaylistsDialog extends StatefulWidget {
  const SmartPlaylistsDialog({
    super.key,
    required this.store,
    required this.settings,
    required this.tracks,
    required this.onPlay,
    this.onShuffle,
    this.onSaved,
  });
  final LibraryStore store;
  final AppSettings settings;
  final List<Track> tracks;
  final void Function(String name, List<Track> tracks) onPlay;
  final void Function(List<Track>)? onShuffle;
  final VoidCallback? onSaved;
  @override
  State<SmartPlaylistsDialog> createState() => _SmartPlaylistsDialogState();
}

class _SmartPlaylistsDialogState extends State<SmartPlaylistsDialog> {
  late List<SmartPlaylist> playlists = SmartPlaylist.decode(
    widget.settings.preferences.getString(smartPlaylistsKey),
  );
  Map<String, List<Track>>? results;
  String? message;

  @override
  void initState() {
    super.initState();
    calculate();
  }

  Future<void> calculate() async {
    try {
      final favorites = await widget.store.favoriteIds();
      final stats = await widget.store.listeningStats();
      if (!mounted) return;
      final now = DateTime.now();
      setState(
        () => results = {
          for (final p in playlists)
            p.id: p.evaluate(
              tracks: widget.tracks,
              favorites: favorites,
              stats: stats,
              now: now,
            ),
        },
      );
    } catch (_) {
      if (mounted) {
        setState(() => message = 'Não foi possível calcular as playlists.');
      }
    }
  }

  Future<void> save(List<SmartPlaylist> next) async {
    setState(() {
      playlists = next;
      results = null;
      message = null;
    });
    await widget.settings.persist(
      smartPlaylistsKey,
      SmartPlaylist.encode(next),
    );
    await calculate();
  }

  Future<void> edit([SmartPlaylist? current]) async {
    final value = await showDialog<SmartPlaylist>(
      context: context,
      builder: (_) => SmartPlaylistEditor(initial: current),
    );
    if (value == null || !mounted) return;
    await save([
      for (final p in playlists) p.id == value.id ? value : p,
      if (current == null) value,
    ]);
  }

  Future<void> remove(SmartPlaylist playlist) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const UiText('Excluir playlist inteligente?'),
        content: Text(playlist.name),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const UiText('Cancelar'),
          ),
          FilledButton(
            key: const ValueKey('smart.delete.confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const UiText('Excluir'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await save(playlists.where((p) => p.id != playlist.id).toList());
    }
  }

  Future<void> copy(SmartPlaylist playlist, List<Track> tracks) async {
    try {
      await widget.store.importPlaylist(
        playlist.name,
        tracks.map((t) => t.id).toList(),
      );
      widget.onSaved?.call();
      if (mounted) setState(() => message = 'Playlist salva.');
    } catch (_) {
      if (mounted) {
        setState(() => message = 'Não foi possível salvar a playlist.');
      }
    }
  }

  Widget item(SmartPlaylist p) {
    final tracks = results?[p.id] ?? const <Track>[];
    final usable = tracks.isNotEmpty;
    return ListTile(
      key: ValueKey('smart.item.${p.id}'),
      title: Text(p.name),
      subtitle: Text(
        results == null
            ? '…'
            : uiCount(context, tracks.length, 'faixa', 'faixas'),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            key: ValueKey('smart.play.${p.id}'),
            tooltip: ui(context, 'Reproduzir'),
            onPressed: !usable
                ? null
                : () {
                    Navigator.pop(context);
                    widget.onPlay(p.name, tracks);
                  },
            icon: const MtIcon(Icons.play_arrow),
          ),
          if (widget.onShuffle != null)
            IconButton(
              tooltip: ui(context, 'Aleatório'),
              onPressed: !usable
                  ? null
                  : () {
                      Navigator.pop(context);
                      widget.onShuffle!(tracks);
                    },
              icon: const MtIcon(Icons.shuffle),
            ),
          PopupMenuButton<String>(
            key: ValueKey('smart.menu.${p.id}'),
            tooltip: ui(context, 'Ações da coleção'),
            onSelected: (action) {
              if (action == 'edit') {
                edit(p);
              } else if (action == 'copy') {
                copy(p, tracks);
              } else {
                remove(p);
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'edit', child: UiText('Editar regras')),
              PopupMenuItem(
                value: 'copy',
                enabled: usable,
                child: const UiText('Salvar seleção como playlist'),
              ),
              const PopupMenuItem(value: 'delete', child: UiText('Excluir')),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const UiText('Playlists inteligentes'),
    content: SizedBox(
      width: 520,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const UiText(
              'Seleções por regras, recalculadas a partir da biblioteca.',
            ),
            const SizedBox(height: 8),
            if (playlists.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: UiText('Nenhuma playlist inteligente criada.'),
              ),
            for (final p in playlists) item(p),
            if (message case final text?) UiText(text),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const UiText('Fechar'),
      ),
      FilledButton.icon(
        key: const ValueKey('smart.new'),
        onPressed: edit,
        icon: const MtIcon(Icons.add),
        label: const UiText('Nova playlist inteligente'),
      ),
    ],
  );
}

class _RuleDraft {
  _RuleDraft(SmartRule rule)
    : field = rule.field,
      op = rule.op,
      value = TextEditingController(text: rule.value);
  SmartField field;
  SmartOp op;
  final TextEditingController value;
  SmartRule get rule => SmartRule(
    field,
    op,
    field.kind == SmartKind.flag ? '' : value.text,
  );
}

class SmartPlaylistEditor extends StatefulWidget {
  const SmartPlaylistEditor({super.key, this.initial});
  final SmartPlaylist? initial;
  @override
  State<SmartPlaylistEditor> createState() => _SmartPlaylistEditorState();
}

class _SmartPlaylistEditorState extends State<SmartPlaylistEditor> {
  late final name = TextEditingController(text: widget.initial?.name);
  late final limit = TextEditingController(
    text: (widget.initial?.limit ?? 0) > 0 ? '${widget.initial!.limit}' : '',
  );
  late bool matchAll = widget.initial?.matchAll ?? true;
  late SmartSort sort = widget.initial?.sort ?? SmartSort.artist;
  late final List<_RuleDraft> rules = [
    for (final rule
        in widget.initial?.rules ??
            const [SmartRule(SmartField.artist, SmartOp.contains)])
      _RuleDraft(rule),
  ];
  final removed = <_RuleDraft>[];

  @override
  void dispose() {
    name.dispose();
    limit.dispose();
    for (final draft in [...rules, ...removed]) {
      draft.value.dispose();
    }
    super.dispose();
  }

  bool get valid =>
      name.text.trim().isNotEmpty &&
      rules.isNotEmpty &&
      rules.every((draft) => draft.rule.complete);

  DropdownButtonFormField<T> dropdown<T>(
    Key key,
    T value,
    Map<T, String> options,
    ValueChanged<T> changed, [
    String? label,
  ]) => DropdownButtonFormField<T>(
    borderRadius: BorderRadius.circular(16),
    key: key,
    isExpanded: true,
    initialValue: value,
    decoration: InputDecoration(
      labelText: label == null ? null : ui(context, label),
    ),
    items: [
      for (final entry in options.entries)
        DropdownMenuItem(value: entry.key, child: UiText(entry.value)),
    ],
    onChanged: (next) {
      if (next != null) setState(() => changed(next));
    },
  );

  Widget ruleRow(int i) {
    final draft = rules[i];
    return Padding(
      key: ObjectKey(draft),
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: dropdown(
              ValueKey('smart.field.$i'),
              draft.field,
              smartFieldLabels,
              (next) {
                draft.field = next;
                if (!next.operators.contains(draft.op)) {
                  draft.op = next.operators.first;
                  draft.value.clear();
                }
              },
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 3,
            child: dropdown(
              ValueKey('smart.op.$i.${draft.field.name}'),
              draft.op,
              {for (final op in draft.field.operators) op: smartOpLabels[op]!},
              (next) => draft.op = next,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 3,
            child: draft.field.kind == SmartKind.flag
                ? const SizedBox.shrink()
                : TextField(
                    key: ValueKey('smart.value.$i'),
                    controller: draft.value,
                    keyboardType: draft.field.kind == SmartKind.text
                        ? TextInputType.text
                        : TextInputType.number,
                    decoration: InputDecoration(
                      labelText: ui(context, 'Valor'),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
          ),
          IconButton(
            tooltip: ui(context, 'Remover regra'),
            onPressed: rules.length == 1
                ? null
                : () => setState(() => removed.add(rules.removeAt(i))),
            icon: const MtIcon(Icons.delete_outline),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const UiText('Regras da playlist'),
    content: SizedBox(
      width: 640,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const ValueKey('smart.name'),
              controller: name,
              decoration: InputDecoration(labelText: ui(context, 'Nome')),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: true, label: UiText('Todas as regras (E)')),
                ButtonSegment(
                  value: false,
                  label: UiText('Qualquer regra (OU)'),
                ),
              ],
              selected: {matchAll},
              onSelectionChanged: (value) =>
                  setState(() => matchAll = value.single),
            ),
            for (var i = 0; i < rules.length; i++) ruleRow(i),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const ValueKey('smart.rule.add'),
                onPressed: rules.length >= 20
                    ? null
                    : () => setState(
                        () => rules.add(
                          _RuleDraft(
                            const SmartRule(
                              SmartField.artist,
                              SmartOp.contains,
                            ),
                          ),
                        ),
                      ),
                icon: const MtIcon(Icons.add),
                label: const UiText('Adicionar regra'),
              ),
            ),
            const SizedBox(height: 8),
            dropdown(
              const ValueKey('smart.sort'),
              sort,
              smartSortLabels,
              (next) => sort = next,
              'Ordem',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: limit,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: ui(context, 'Limite de faixas (opcional)'),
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
        key: const ValueKey('smart.save'),
        onPressed: !valid
            ? null
            : () => Navigator.pop(
                context,
                SmartPlaylist(
                  id:
                      widget.initial?.id ??
                      '${DateTime.now().microsecondsSinceEpoch}',
                  name: name.text.trim(),
                  matchAll: matchAll,
                  sort: sort,
                  limit: (int.tryParse(limit.text.trim()) ?? 0).clamp(0, 100000),
                  rules: [for (final draft in rules) draft.rule],
                ),
              ),
        child: const UiText('Salvar'),
      ),
    ],
  );
}

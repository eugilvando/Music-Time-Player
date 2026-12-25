import 'dart:async';

import 'package:flutter/material.dart';

import '../domain/track.dart';
import '../library/smart_playlist.dart';
import '../persistence/library_store.dart';
import '../settings/app_settings.dart';
import 'auto_playlists.dart';
import 'design_icon.dart';
import 'design_tokens.dart';
import 'dialog_fields.dart';
import 'settings_controls.dart';
import 'ui_language.dart';
import 'vivid.dart';
import 'vivid_dialog.dart';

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
  late List<SmartPlaylist> playlists = loadSmartPlaylists(widget.settings);
  Map<String, List<Track>>? results;
  String? message;
  Set<String> favorites = const {};
  Map<String, Map<String, Object?>> stats = const {};

  @override
  void initState() {
    super.initState();
    calculate();
  }

  Future<void> calculate() async {
    try {
      favorites = await widget.store.favoriteIds();
      stats = await widget.store.listeningStats();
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
      builder: (_) => coversOf(context)(
        SmartPlaylistEditor(
          initial: current,
          tracks: widget.tracks,
          favorites: favorites,
          stats: stats,
        ),
      ),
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
      builder: (context) => MtDialog(
        tone: coralTone,
        title: Text(
          uiFormat(
            context,
            'Excluir ${playlist.name}?',
            'Delete ${playlist.name}?',
          ),
        ),
        content: const UiText(
          'As regras somem. As músicas continuam na biblioteca.',
        ),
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
    final colors = Theme.of(context).colorScheme;
    void close(VoidCallback after) {
      Navigator.pop(context);
      after();
    }

    return DialogLine(
      key: ValueKey('smart.item.${p.id}'),
      picture: ColoredBox(
        color: smartTone(p).paper,
        child: Center(
          child: MtIcon(smartIcon(p), size: 25, color: smartTone(p).ink),
        ),
      ),
      pictureSize: 56,
      title: p.name,
      detail: [
        results == null
            ? '…'
            : uiCount(context, tracks.length, 'faixa', 'faixas'),
        smartSummary(context, p),
      ].join(' · '),
      onTap: () => edit(p),
      end: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          IconButton(
            key: ValueKey('smart.play.${p.id}'),
            tooltip: ui(context, 'Reproduzir'),
            style: IconButton.styleFrom(
              backgroundColor: colors.onSurface,
              foregroundColor: colors.surface,
              disabledBackgroundColor: colors.onSurface.withValues(alpha: .12),
              minimumSize: const Size.square(44),
            ),
            onPressed: !usable
                ? null
                : () => close(() => widget.onPlay(p.name, tracks)),
            icon: MtIcon(
              Icons.play_arrow,
              color: usable ? colors.surface : null,
            ),
          ),
          if (widget.onShuffle != null)
            IconButton(
              tooltip: ui(context, 'Aleatório'),
              onPressed: !usable
                  ? null
                  : () => close(() => widget.onShuffle!(tracks)),
              icon: const MtIcon(Icons.shuffle),
            ),
          PopupMenuButton<String>(
            key: ValueKey('smart.menu.${p.id}'),
            tooltip: ui(context, 'Ações da coleção'),
            icon: const MtIcon(Icons.more_horiz),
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
  Widget build(BuildContext context) => MtDialog(
    tone: violetTone,
    title: const UiText('Playlists inteligentes'),
    detail: const UiText('Regras que escolhem as faixas sozinhas.'),
    content: SizedBox(
      width: 600,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (playlists.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: UiText(
                  'Nenhuma playlist inteligente ainda. Crie uma com as músicas que você não ouve há meses, por exemplo.',
                  textAlign: TextAlign.center,
                ),
              ),
            for (final p in playlists) item(p),
            if (message case final text?)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: UiText(text),
              ),
          ],
        ),
      ),
    ),
    actions: [
      FilledButton.icon(
        key: const ValueKey('smart.new'),
        onPressed: edit,
        icon: MtIcon(
          Icons.add,
          size: 18,
          color: Theme.of(context).colorScheme.surface,
        ),
        label: const UiText('Nova playlist inteligente'),
      ),
    ],
  );
}

/// The color of a smart playlist, always the same for each one.
Tone smartTone(SmartPlaylist p) {
  var sum = 0;
  for (final unit in p.id.codeUnits) {
    sum = (sum * 31 + unit) & 0xffff;
  }
  return const [
    coralTone,
    tealTone,
    roseTone,
    blueTone,
    amberTone,
    limeTone,
  ][sum % 6];
}

/// What the first rule is about.
IconData smartIcon(SmartPlaylist p) => switch (p.rules.firstOrNull?.field) {
  SmartField.artist => Icons.person,
  SmartField.album => Icons.album,
  SmartField.genre => Icons.category,
  SmartField.year => Icons.calendar_month,
  SmartField.favorite => Icons.favorite,
  SmartField.added => Icons.download,
  SmartField.played || SmartField.plays => Icons.history,
  SmartField.minutes => Icons.graphic_eq,
  _ => Icons.auto_awesome,
};

/// The rules in one line: "Gênero é igual a Rock, Reproduções maior que 5".
String smartSummary(BuildContext context, SmartPlaylist p) => [
  for (final rule in p.rules)
    [
      ui(context, smartFieldLabels[rule.field]!),
      if (rule.field.kind == SmartKind.flag)
        ui(context, smartOpLabels[rule.op]!)
      else ...[
        ui(context, smartOpLabels[rule.op]!).replaceAll(RegExp(r' \(.*\)$'), ''),
        rule.value,
        if (smartUnit(rule.field, rule.op) case final unit?) ui(context, unit),
      ],
    ].join(' '),
].join(p.matchAll ? ', ' : uiFormat(context, ' ou ', ' or '));

/// What the number of a rule counts.
String? smartUnit(SmartField field, SmartOp op) =>
    op == SmartOp.within || op == SmartOp.notWithin
    ? 'dias'
    : switch (field) {
        SmartField.minutes => 'min',
        SmartField.plays => 'vezes',
        _ => null,
      };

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
  const SmartPlaylistEditor({
    super.key,
    this.initial,
    this.tracks = const [],
    this.favorites = const {},
    this.stats = const {},
  });
  final SmartPlaylist? initial;

  /// What the rules are tried on while they are written.
  final List<Track> tracks;
  final Set<String> favorites;
  final Map<String, Map<String, Object?>> stats;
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

  /// What the rules choose now; null while they are not complete.
  List<Track>? found;
  Timer? _count;
  late final genres = _values((t) => t.genreNames);
  late final formats = _values((t) => [t.format]);

  /// The values of the library, the most common first.
  List<String> _values(Iterable<String> Function(Track) of) {
    final times = <String, int>{};
    for (final track in widget.tracks) {
      for (final value in of(track)) {
        if (value.isNotEmpty) times.update(value, (n) => n + 1, ifAbsent: () => 1);
      }
    }
    final names = times.keys.toList()
      ..sort((a, b) => times[b]!.compareTo(times[a]!));
    return names.take(200).toList();
  }

  @override
  void initState() {
    super.initState();
    count();
  }

  /// Tries the rules when the writing pauses: the library can be large.
  void count() {
    _count?.cancel();
    _count = Timer(const Duration(milliseconds: 250), () {
      if (!mounted) return;
      setState(
        () => found = rules.every((draft) => draft.rule.complete)
            ? result().evaluate(
                tracks: widget.tracks,
                favorites: widget.favorites,
                stats: widget.stats,
                now: DateTime.now(),
              )
            : null,
      );
    });
  }

  void change(VoidCallback act) {
    setState(act);
    count();
  }

  SmartPlaylist result() => SmartPlaylist(
    id: widget.initial?.id ?? '${DateTime.now().microsecondsSinceEpoch}',
    name: name.text.trim(),
    matchAll: matchAll,
    sort: sort,
    limit: (int.tryParse(limit.text.trim()) ?? 0).clamp(0, 100000),
    rules: [for (final draft in rules) draft.rule],
  );

  @override
  void dispose() {
    _count?.cancel();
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

  Widget value(int i, _RuleDraft draft) {
    if (draft.field.kind == SmartKind.flag) return const SizedBox.shrink();
    final known = switch (draft.field) {
      SmartField.genre => genres,
      SmartField.format => formats,
      _ => const <String>[],
    };
    final exact = draft.op == SmartOp.equals || draft.op == SmartOp.notEquals;
    if (exact && known.isNotEmpty) {
      final chosen = draft.value.text;
      return MtSelect<String>(
        key: ValueKey('smart.pick.$i'),
        value: chosen,
        translate: false,
        items: {
          if (!known.contains(chosen))
            chosen: chosen.isEmpty ? ui(context, 'Escolher') : chosen,
          for (final name in known) name: name,
        },
        onChanged: (next) => change(() => draft.value.text = next),
      );
    }
    final unit = smartUnit(draft.field, draft.op);
    return TextField(
      key: ValueKey('smart.value.$i'),
      controller: draft.value,
      keyboardType: draft.field.kind == SmartKind.text
          ? TextInputType.text
          : TextInputType.number,
      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
      decoration: InputDecoration(
        isDense: true,
        hintText: ui(context, 'Valor'),
        suffixText: unit == null ? null : ui(context, unit),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 13,
        ),
      ),
      onChanged: (_) => change(() {}),
    );
  }

  Widget ruleRow(int i) {
    final draft = rules[i];
    final tone = const [
      coralTone,
      amberTone,
      tealTone,
      roseTone,
      blueTone,
      limeTone,
    ][i % 6];
    final field = MtSelect<SmartField>(
      key: ValueKey('smart.field.$i'),
      value: draft.field,
      items: smartFieldLabels,
      onChanged: (next) => change(() {
        draft.field = next;
        if (!next.operators.contains(draft.op)) {
          draft.op = next.operators.first;
        }
        draft.value.clear();
      }),
    );
    final op = MtSelect<SmartOp>(
      key: ValueKey('smart.op.$i'),
      value: draft.op,
      items: {
        for (final op in draft.field.operators)
          // The unit goes beside the number.
          op: smartOpLabels[op]!.replaceAll(' (dias)', ''),
      },
      onChanged: (next) => change(() => draft.op = next),
    );
    final number = ExcludeSemantics(
      child: Container(
        width: 32,
        height: 32,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: tone.paper, shape: BoxShape.circle),
        child: Text(
          '${i + 1}',
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: tone.ink,
          ),
        ),
      ),
    );
    final remove = IconButton(
      key: ValueKey('smart.remove.$i'),
      tooltip: ui(context, 'Remover regra'),
      onPressed: rules.length == 1
          ? null
          : () => change(() => removed.add(rules.removeAt(i))),
      icon: const MtIcon(Icons.close, size: 18),
    );
    final wide = MediaQuery.sizeOf(context).width >= 760;
    return Padding(
      key: ObjectKey(draft),
      padding: const EdgeInsets.only(top: 12),
      child: wide
          ? Row(
              spacing: 8,
              children: [
                number,
                Expanded(flex: 10, child: field),
                Expanded(flex: 11, child: op),
                Expanded(flex: 10, child: value(i, draft)),
                remove,
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                Row(
                  spacing: 8,
                  children: [number, Expanded(child: field), remove],
                ),
                op,
                value(i, draft),
              ],
            ),
    );
  }

  /// How many tracks the rules choose now, with some of their covers.
  Widget preview() {
    final tracks = found;
    final time = tracks == null
        ? Duration.zero
        : tracks.fold(Duration.zero, (sum, t) => sum + t.duration);
    return Semantics(
      liveRegion: true,
      child: Container(
        key: const ValueKey('smart.preview'),
        height: 132,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: coralTone.paper,
          borderRadius: BorderRadius.circular(30),
        ),
        child: Stack(
          children: [
            if (tracks != null)
              Positioned(
                right: 18,
                bottom: 4,
                child: ExcludeSemantics(
                  child: CoverFan(coverSamples(tracks, 3), 166),
                ),
              ),
            Positioned(
              left: 24,
              top: 22,
              right: 190,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  BigNumber(
                    tracks == null ? '–' : thousands(context, tracks.length),
                    50,
                    coralTone.ink,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    tracks == null
                        ? ui(context, 'Complete as regras')
                        : [
                            ui(
                              context,
                              tracks.length == 1 ? 'faixa agora' : 'faixas agora',
                            ),
                            if (time.inMinutes > 0)
                              uiFormat(
                                context,
                                '${minutesOf(context, time)} de música',
                                '${minutesOf(context, time)} of music',
                              ),
                          ].join(', '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14.5, color: coralTone.ink),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => MtDialog(
    tone: violetTone,
    title: const UiText('Regras da playlist'),
    content: SizedBox(
      width: 680,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FieldLabel(
              'Nome',
              child: TextField(
                key: const ValueKey('smart.name'),
                controller: name,
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(height: 18),
            MtSegments<bool>(
              keyPrefix: 'smart.match',
              items: const {true: 'Todas as regras', false: 'Qualquer regra'},
              value: matchAll,
              onChanged: (value) => change(() => matchAll = value),
            ),
            const SizedBox(height: 4),
            for (var i = 0; i < rules.length; i++) ruleRow(i),
            const SizedBox(height: 14),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const ValueKey('smart.rule.add'),
                onPressed: rules.length >= 20
                    ? null
                    : () => change(
                        () => rules.add(
                          _RuleDraft(
                            const SmartRule(
                              SmartField.artist,
                              SmartOp.contains,
                            ),
                          ),
                        ),
                      ),
                icon: const MtIcon(Icons.add, size: 18),
                label: const UiText('Adicionar regra'),
              ),
            ),
            const SizedBox(height: 18),
            FieldRow(
              children: [
                FieldLabel(
                  'Ordem',
                  child: MtSelect<SmartSort>(
                    key: const ValueKey('smart.sort'),
                    value: sort,
                    items: smartSortLabels,
                    onChanged: (next) => change(() => sort = next),
                  ),
                ),
                FieldLabel(
                  'Limite',
                  child: TextField(
                    key: const ValueKey('smart.limit'),
                    controller: limit,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => change(() {}),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: ui(context, 'Sem limite'),
                      suffixText: ui(context, 'faixas'),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 13,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            preview(),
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
        onPressed: !valid ? null : () => Navigator.pop(context, result()),
        child: const UiText('Salvar'),
      ),
    ],
  );
}

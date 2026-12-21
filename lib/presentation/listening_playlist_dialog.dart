import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../domain/track.dart';
import '../library/listening_insights.dart';
import '../library/listening_playlist.dart';
import '../library/insight_artist_templates.dart';
import '../library/catalog.dart';
import '../library/m3u8.dart';
import '../persistence/library_store.dart';
import 'design_icon.dart';
import 'design_tokens.dart';
import 'settings_controls.dart';
import 'playlist_import_review.dart';
import 'ui_language.dart';

String insightText(BuildContext context, String en, String pt) =>
    Localizations.of<UiLanguage>(context, UiLanguage)?.code == 'pt' ? pt : en;

class ListeningPlaylistDialog extends StatefulWidget {
  const ListeningPlaylistDialog({
    super.key,
    required this.report,
    required this.catalog,
    required this.store,
    required this.offlineIds,
    required this.onPlay,
    required this.onSaved,
    this.offlineOnly = false,
    this.sourceLabel = 'Last.fm',
    this.artistTemplates,
  });
  final ListeningReport report;
  final String sourceLabel;
  final List<Track> catalog;
  final LibraryStore store;
  final Set<String> offlineIds;
  final bool offlineOnly;
  final InsightArtistTemplates? artistTemplates;
  final Future<void> Function(List<Track>, int, String) onPlay;
  final VoidCallback onSaved;
  @override
  State<ListeningPlaylistDialog> createState() =>
      _ListeningPlaylistDialogState();
}

class _ListeningPlaylistDialogState extends State<ListeningPlaylistDialog> {
  late final name = TextEditingController(
    text:
        '${widget.sourceLabel} · ${widget.report.from.toLocal().toIso8601String().substring(0, 10)} — ${widget.report.until.toLocal().toIso8601String().substring(0, 10)}',
  );
  String criterion = 'top', genre = 'rock', mood = 'calm';
  final moods = const {
    'calm': ('Calm', 'Calmo'),
    'melancholic': ('Melancholic', 'Melancólico'),
    'energetic': ('Energetic', 'Energético'),
    'happy': ('Happy', 'Alegre'),
    'relax': ('Relaxing', 'Relaxante'),
    'chillout': ('Chill', 'Descontraído'),
    'focus': ('Focus', 'Foco'),
    'study': ('Study', 'Estudo'),
    'romantic': ('Romantic', 'Romântico'),
    'nostalgic': ('Nostalgic', 'Nostálgico'),
    'dreamy': ('Dreamy', 'Sonhador'),
    'uplifting': ('Uplifting', 'Motivador'),
    'party': ('Party', 'Festa'),
    'dance': ('Dance', 'Dançante'),
    'workout': ('Workout', 'Treino'),
    'sleep': ('Sleep', 'Sono'),
    'meditation': ('Meditation', 'Meditação'),
    'dark': ('Dark', 'Sombrio'),
    'aggressive': ('Aggressive', 'Intenso'),
  };
  bool get tagBased => criterion == 'genre' || criterion == 'mood';
  String get tag => criterion == 'genre' ? genre : mood;
  late final artists =
      {
          ...widget.catalog.expand(
            (t) => [...t.artistNames, ...t.albumArtistNames],
          ),
          ...widget.report.artists.map((r) => r.title),
        }.where((a) => a.trim().isNotEmpty).toList()
        ..sort((a, b) => artistNameKey(a).compareTo(artistNameKey(b)));
  late String artist = artists.firstOrNull ?? '';
  int limit = 30, perArtist = 3, generation = 0;
  late bool offline = widget.offlineOnly;
  bool busy = false, preparing = true;
  bool automaticName = true;
  String? error;
  PlaylistImportReport? selection;
  /// Services behind an artist ranking; empty when local plays ordered it.
  String? rankingSource;
  late final byId = {for (final track in widget.catalog) track.id: track};
  String t(String en, String pt) => insightText(context, en, pt);
  List<Track> get eligible => widget.catalog
      .where(
        (track) =>
            !track.libraryHidden &&
            (offline
                ? widget.offlineIds.contains(track.id)
                : track.available || widget.offlineIds.contains(track.id)),
      )
      .toList();
  @override
  void initState() {
    super.initState();
    prepare();
  }

  @override
  void dispose() {
    generation++;
    name.dispose();
    super.dispose();
  }

  Future<void> prepare() async {
    final request = ++generation;
    setState(() {
      preparing = true;
      error = null;
      selection = null;
      rankingSource = null;
      if (automaticName && tagBased) name.text = '${widget.sourceLabel} · $tag';
      if (automaticName && criterion.startsWith('artist_')) {
        name.text =
            '$artist · ${criterion == 'artist_radio'
                ? t('Artist radio', 'Rádio do artista')
                : criterion == 'artist_period'
                ? t('Most played in period', 'Mais ouvidas no período')
                : t('Most popular', 'Mais populares')}';
      }
    });
    try {
      final report = tagBased
          ? await widget.artistTemplates!.tagPlaylist(
              tag,
              eligible,
              limit,
              genre: criterion == 'genre',
              offline: widget.offlineOnly,
            )
          : criterion.startsWith('artist_')
          ? await widget.artistTemplates!.prepare(
              criterion: criterion,
              artist: artist,
              report: widget.report,
              catalog: eligible,
              limit: limit,
              offline: widget.offlineOnly,
              onSource: (source) {
                if (generation == request) rankingSource = source;
              },
            )
          : await compute(prepareListeningPlaylist, (
              report: widget.report,
              catalog: eligible,
              criterion: criterion,
              limit: limit,
              perArtist: perArtist,
            ));
      if (mounted && generation == request) {
        setState(() {
          selection = report;
          preparing = false;
        });
      }
    } catch (_) {
      if (mounted && generation == request) {
        setState(() {
          preparing = false;
          error = t(
            'Could not prepare the selection. Check available data. Artist radio needs related artists in your library.',
            'Não foi possível preparar a seleção. Confira os dados disponíveis. A rádio exige artistas relacionados na biblioteca.',
          );
        });
      }
    }
  }

  List<Track> get selected {
    final ids = selection?.ids.toSet() ?? <String>{};
    return [
      for (final id in ids)
        if (byId[id] != null && (!offline || widget.offlineIds.contains(id)))
          byId[id]!,
    ];
  }

  Future<void> act(bool save) async {
    if (busy || preparing || selected.isEmpty || name.text.trim().isEmpty) {
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final values = selected;
      if (save) {
        await widget.store.importPlaylist(
          name.text.trim(),
          values.map((t) => t.id).toList(),
        );
        widget.onSaved();
      } else {
        await widget.onPlay(values, 0, name.text.trim());
      }
      if (mounted) Navigator.pop(context, save);
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = t(
            'Action failed. Your selection is preserved.',
            'A ação falhou. Sua seleção foi preservada.',
          );
        });
      }
    }
  }

  /// Ways to build a playlist, grouped as in the 4.1 builder.
  late final criteria = <_Criterion>[
    _Criterion('top', 'period', Icons.bar_chart, ('Most played', 'Mais ouvidas'),
        ('Your top tracks of the period', 'Suas faixas mais tocadas no período')),
    _Criterion('balanced', 'period', Icons.people,
        ('Balanced artists', 'Artistas equilibrados'),
        ('Top tracks, a few per artist', 'As mais tocadas, poucas por artista')),
    _Criterion('rising', 'period', Icons.arrow_upward, ('On the rise', 'Em alta'),
        ('Played more than in the previous period',
            'Tocadas mais do que no período anterior'),
        compare: true),
    _Criterion('new', 'period', Icons.explore,
        ('New this period', 'Novidades do período'),
        ('Heard in this period, not in the previous one',
            'Ouvidas neste período e não no anterior'),
        compare: true),
    _Criterion('albums', 'period', Icons.album,
        ('Albums of the period', 'Álbuns do período'),
        ('Your most played albums, in track order',
            'Seus álbuns mais ouvidos, na ordem das faixas')),
    _Criterion('rediscover', 'rediscover', Icons.history,
        ('Forgotten favorites', 'Favoritas esquecidas'),
        ('Favorites of the previous period, absent in this one',
            'Favoritas do período anterior, ausentes neste'),
        compare: true),
    _Criterion('deep_cuts', 'rediscover', Icons.library_music,
        ('Deep cuts', 'Lado B dos seus artistas'),
        ('Songs of your top artists you did not play',
            'Músicas dos seus artistas preferidos que você não ouviu')),
    if (widget.artistTemplates != null) ...[
      _Criterion('artist_radio', 'artist', Icons.graphic_eq,
          ('Artist radio', 'Rádio do artista'),
          ('The artist and similar artists in your library',
              'O artista e artistas similares da sua biblioteca')),
      _Criterion('artist_period', 'artist', Icons.person,
          ('Artist · most played', 'Artista · mais ouvidas'),
          ('Your most played by the artist in the period',
              'Suas mais ouvidas do artista no período')),
      _Criterion('artist_top', 'artist', Icons.auto_awesome,
          ('Artist · most popular', 'Artista · mais populares'),
          ('Global popularity of the artist', 'Popularidade global do artista')),
      _Criterion('genre', 'style', Icons.piano, ('Genre', 'Gênero'),
          ('Online and library tags', 'Tags online e da biblioteca')),
      _Criterion('mood', 'style', Icons.palette_outlined, ('Mood', 'Humor'),
          ('Online mood tags', 'Tags de humor online')),
    ],
  ];

  static const groups = {
    'period': ('This period', 'Do período'),
    'rediscover': ('Rediscover', 'Redescobrir'),
    'artist': ('By artist', 'Por artista'),
    'style': ('By style', 'Por estilo'),
  };

  bool available(_Criterion c) {
    if (c.compare) return canCompareListening(widget.report);
    if (c.key == 'albums') return widget.report.albums.isNotEmpty;
    if (c.key == 'deep_cuts') return widget.report.artists.isNotEmpty;
    return true;
  }

  bool get usesPerArtist =>
      !criterion.startsWith('artist_') && !tagBased && criterion != 'albums';

  /// "Most played · 21/11–21/12": what the playlist is and which period.
  String automaticTitle() {
    String day(DateTime value) {
      final d = value.toLocal();
      return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
    }

    final label = criteria.firstWhere((c) => c.key == criterion).title;
    return '${t(label.$1, label.$2)} · ${day(widget.report.from)}–${day(widget.report.until)}';
  }

  bool named = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!named) {
      named = true;
      name.text = automaticTitle();
    }
  }

  void choose(String value) {
    if (value == criterion) return;
    criterion = value;
    if (automaticName && !tagBased && !criterion.startsWith('artist_')) {
      name.text = automaticTitle();
    }
    prepare();
  }

  Widget choiceTile(_Criterion c) {
    final colors = Theme.of(context).colorScheme;
    final selected = criterion == c.key;
    final open = available(c);
    return Opacity(
      opacity: open ? 1 : .5,
      child: Material(
        color: selected
            ? colors.primary.withValues(alpha: .12)
            : colors.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: selected ? colors.primary : colors.outlineVariant,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: InkWell(
          key: ValueKey('playlist.criterion.${c.key}'),
          borderRadius: BorderRadius.circular(16),
          onTap: open && !busy ? () => choose(c.key) : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                MtIcon(
                  c.icon,
                  size: 22,
                  color: selected ? colors.primary : colors.onSurfaceVariant,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t(c.title.$1, c.title.$2),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        open
                            ? t(c.description.$1, c.description.$2)
                            : t(
                                'Needs the complete history of this and the previous period.',
                                'Precisa do histórico completo deste período e do anterior.',
                              ),
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget choices() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final group in groups.entries)
        if (criteria.any((c) => c.group == group.key)) ...[
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 8),
            child: Text(
              t(group.value.$1, group.value.$2).toUpperCase(),
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                letterSpacing: .8,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          for (final c in criteria.where((c) => c.group == group.key)) ...[
            choiceTile(c),
            const SizedBox(height: 8),
          ],
        ],
    ],
  );

  Widget options() {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: name,
          enabled: !busy,
          maxLength: 120,
          onChanged: (_) => setState(() => automaticName = false),
          decoration: InputDecoration(
            labelText: t('Playlist name', 'Nome da playlist'),
            counterText: '',
          ),
        ),
        const SizedBox(height: 4),
        if (tagBased)
          SettingRow(
            label: criterion == 'genre' ? t('Genre', 'Gênero') : t('Mood', 'Humor'),
            controlWidth: 220,
            control: MtSelect<String>(
              key: ValueKey('playlist.tag.$criterion'),
              value: tag,
              translate: false,
              items: criterion == 'genre'
                  ? {
                      for (final value in ({
                        genre,
                        'pop',
                        'jazz',
                        'classical',
                        'metal',
                        'folk',
                        'soul',
                        'blues',
                        'electronic',
                        ...widget.catalog.expand((t) => t.genreNames),
                      }.where((v) => v.trim().isNotEmpty).toList()
                        ..sort()))
                        value: value,
                    }
                  : {
                      for (final entry in moods.entries)
                        entry.key: t(entry.value.$1, entry.value.$2),
                    },
              onChanged: busy
                  ? null
                  : (value) {
                      if (criterion == 'genre') {
                        genre = value;
                      } else {
                        mood = value;
                      }
                      prepare();
                    },
            ),
          ),
        if (criterion.startsWith('artist_')) ...[
          Autocomplete<String>(
            key: ValueKey('insights.artist.$criterion'),
            initialValue: TextEditingValue(text: artist),
            optionsBuilder: (value) => artists
                .where((a) => searchKey(a).contains(searchKey(value.text)))
                .take(20),
            onSelected: (value) {
              artist = value;
              prepare();
            },
            fieldViewBuilder: (context, input, focus, submit) => TextFormField(
              controller: input,
              focusNode: focus,
              onChanged: (value) {
                if (artistNameKey(value) != artistNameKey(artist)) {
                  generation++;
                  setState(() {
                    selection = null;
                    preparing = false;
                  });
                }
              },
              decoration: InputDecoration(
                labelText: t(
                  'Artist · choose a suggestion',
                  'Artista · escolha uma sugestão',
                ),
              ),
              onFieldSubmitted: (_) => submit(),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            t(
              'Only library tracks are saved. Global popularity is different from your listening counts.',
              'Somente faixas da biblioteca serão salvas. Popularidade global é diferente das suas contagens pessoais.',
            ),
            style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
          ),
        ],
        SettingRow(
          label: t('Tracks', 'Faixas'),
          controlWidth: 140,
          control: MtSelect<int>(
            key: ValueKey('playlist.limit.$limit'),
            value: limit,
            translate: false,
            items: {for (final n in [10, 20, 30, 50, 100]) n: '$n'},
            onChanged: busy
                ? null
                : (v) {
                    limit = v;
                    prepare();
                  },
          ),
        ),
        if (usesPerArtist)
          SettingRow(
            label: t('Max per artist', 'Máximo por artista'),
            controlWidth: 140,
            control: MtSelect<int>(
              key: ValueKey('playlist.perArtist.$perArtist'),
              value: perArtist,
              translate: false,
              items: {for (final n in [1, 2, 3, 5, 10, 100]) n: '$n'},
              onChanged: busy
                  ? null
                  : (v) {
                      perArtist = v;
                      prepare();
                    },
            ),
          ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(t('Only available offline', 'Somente disponíveis offline')),
          value: offline,
          onChanged: busy || widget.offlineOnly
              ? null
              : (v) {
                  offline = v;
                  prepare();
                },
        ),
        if (!widget.report.complete || widget.report.invalid > 0)
          Text(
            t(
              'Based on loaded data; history is incomplete.',
              'Baseada nos dados carregados; histórico incompleto.',
            ),
            style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
          ),
      ],
    );
  }

  Widget preview({double? height}) {
    final report = selection;
    final colors = Theme.of(context).colorScheme;
    final list = selected.isEmpty
        ? Center(
            child: Text(
              preparing
                  ? t('Preparing…', 'Preparando…')
                  : t(
                      'No matched tracks in this selection.',
                      'Nenhuma faixa localizada nesta seleção.',
                    ),
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
          )
        : ListView.builder(
            itemCount: selected.length,
            itemBuilder: (_, i) {
              final track = selected[i];
              return ListTile(
                dense: true,
                leading: SizedBox(
                  width: 24,
                  child: Text(
                    '${i + 1}',
                    textAlign: TextAlign.right,
                    style: TextStyle(color: colors.onSurfaceVariant),
                  ),
                ),
                title: Text(
                  track.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  track.artist,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: IconButton(
                  tooltip: t('Remove from selection', 'Remover da seleção'),
                  icon: const MtIcon(Icons.close, size: 18),
                  onPressed: busy || preparing
                      ? null
                      : () => setState(() {
                          for (final e in report!.entries) {
                            if (e.trackId == track.id) e.removed = true;
                          }
                        }),
                ),
              );
            },
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                report == null
                    ? t('Preview', 'Prévia')
                    : '${selected.length} ${t('matched', 'localizadas')} · ${report.unresolved} ${t('need review', 'para revisar')}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            if (report != null)
              TextButton(
                onPressed: busy || preparing || report.unresolved == 0
                    ? null
                    : () async {
                        await showDialog<List<String>>(
                          context: context,
                          builder: (_) => PlaylistImportReview(
                            report: report,
                            tracks: eligible,
                          ),
                        );
                        if (mounted) setState(() {});
                      },
                child: Text(t('Review items', 'Revisar itens')),
              ),
          ],
        ),
        if (criterion == 'artist_top' && rankingSource != null)
          Text(
            rankingSource!.isEmpty
                ? t(
                    'No online ranking: ordered by your plays.',
                    'Sem ranking online: ordenadas pelas suas reproduções.',
                  )
                : t('Ranking: $rankingSource', 'Ranking: $rankingSource'),
            style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
          ),
        if (preparing || busy) const LinearProgressIndicator(),
        if (error != null)
          Text(error!, style: TextStyle(color: colors.error)),
        const SizedBox(height: 6),
        if (height != null)
          SizedBox(height: height, child: list)
        else
          Expanded(child: list),
        Text(
          t(
            'Only matched, selected tracks will be saved. Unresolved items are excluded.',
            'Somente faixas localizadas e selecionadas serão salvas. Pendências são excluídas.',
          ),
          style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    String day(DateTime value) {
      final d = value.toLocal();
      return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
    }

    final ready =
        !busy && !preparing && selected.isNotEmpty && name.text.trim().isNotEmpty;
    return Dialog(
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1000, maxHeight: 720),
        child: LayoutBuilder(
          builder: (context, box) {
            final wide = box.maxWidth >= 820;
            final header = Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 12, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t('Create a playlist', 'Criar playlist'),
                          style: TextStyle(
                            fontFamily: MtDesign.headingFont,
                            fontSize: 26,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${t('From', 'A partir de')} ${widget.sourceLabel} · ${day(widget.report.from)} – ${day(widget.report.until)} · ${t('only music in your library', 'somente músicas da sua biblioteca')}',
                          style: TextStyle(color: colors.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: t('Close', 'Fechar'),
                    onPressed: busy ? null : () => Navigator.pop(context),
                    icon: const MtIcon(Icons.close),
                  ),
                ],
              ),
            );
            final actions = Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: 12,
                runSpacing: 8,
                children: [
                  TextButton(
                    onPressed: busy ? null : () => Navigator.pop(context),
                    child: Text(t('Cancel', 'Cancelar')),
                  ),
                  OutlinedButton(
                    onPressed: ready ? () => act(false) : null,
                    child: Text(t('Play now', 'Reproduzir agora')),
                  ),
                  FilledButton(
                    onPressed: ready ? () => act(true) : null,
                    child: Text(
                      '${t('Save playlist', 'Salvar playlist')} · ${selected.length}',
                    ),
                  ),
                ],
              ),
            );
            final body = wide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        width: 360,
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(24, 0, 16, 16),
                          child: choices(),
                        ),
                      ),
                      VerticalDivider(width: 1, color: colors.outlineVariant),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(20, 0, 24, 0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              options(),
                              const SizedBox(height: 8),
                              Expanded(child: preview()),
                            ],
                          ),
                        ),
                      ),
                    ],
                  )
                : SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        choices(),
                        const SizedBox(height: 12),
                        options(),
                        const SizedBox(height: 8),
                        preview(height: 220),
                      ],
                    ),
                  );
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                header,
                Flexible(child: body),
                actions,
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Criterion {
  const _Criterion(
    this.key,
    this.group,
    this.icon,
    this.title,
    this.description, {
    this.compare = false,
  });
  final String key, group;
  final IconData icon;
  final (String, String) title, description;

  /// Compares with the previous period (needs its complete history).
  final bool compare;
}

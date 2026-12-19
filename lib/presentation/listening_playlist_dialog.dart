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

  @override
  Widget build(BuildContext context) {
    final report = selection;
    return AlertDialog(
      title: Text(t('Create a playlist', 'Criar playlist')),
      insetPadding: const EdgeInsets.all(24),
      contentPadding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
      actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      content: SizedBox(
        width: 680,
        height: 540,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                t(
                  'From ${widget.sourceLabel} · only music in your library',
                  'A partir de ${widget.sourceLabel} · somente músicas da sua biblioteca',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: name,
                enabled: !busy,
                maxLength: 120,
                onChanged: (_) => setState(() => automaticName = false),
                decoration: InputDecoration(
                  labelText: t('Playlist name', 'Nome da playlist'),
                ),
              ),
              DropdownButtonFormField<String>(
                borderRadius: BorderRadius.circular(16),
                isExpanded: true,
                initialValue: criterion,
                decoration: InputDecoration(
                  labelText: t('Based on', 'Baseada em'),
                ),
                items: [
                  if (widget.artistTemplates != null) ...[
                    DropdownMenuItem(
                      value: 'genre',
                      child: Text(
                        t(
                          'Genre · online and library tags',
                          'Gênero · tags online e da biblioteca',
                        ),
                      ),
                    ),
                    DropdownMenuItem(
                      value: 'mood',
                      child: Text(t('Mood · online tags', 'Humor · tags online')),
                    ),
                    DropdownMenuItem(
                      value: 'artist_radio',
                      child: Text(
                        t(
                          'Artist radio · similar artists',
                          'Rádio do artista · artistas similares',
                        ),
                      ),
                    ),
                    DropdownMenuItem(
                      value: 'artist_period',
                      child: Text(
                        t(
                          'Artist most played · selected period',
                          'Mais ouvidas do artista · período selecionado',
                        ),
                      ),
                    ),
                    DropdownMenuItem(
                      value: 'artist_top',
                      child: Text(
                        t(
                          'Artist most popular · global',
                          'Mais populares do artista · global',
                        ),
                      ),
                    ),
                  ],
                  DropdownMenuItem(
                    value: 'top',
                    child: Text(t('Most played tracks', 'Faixas mais ouvidas')),
                  ),
                  DropdownMenuItem(
                    value: 'balanced',
                    child: Text(t('Balanced artists', 'Artistas equilibrados')),
                  ),
                  if (widget.report.complete &&
                      widget.report.invalid == 0 &&
                      widget.report.previousScrobbles > 0)
                    DropdownMenuItem(
                      value: 'rediscover',
                      child: Text(
                        t(
                          'Previous favorites, absent this period',
                          'Favoritas anteriores, ausentes neste período',
                        ),
                      ),
                    ),
                ],
                onChanged: busy
                    ? null
                    : (v) {
                        if (v != null) {
                          criterion = v;
                          prepare();
                        }
                      },
              ),
              const SizedBox(height: 10),
              if (tagBased)
                DropdownButtonFormField<String>(
                  borderRadius: BorderRadius.circular(16),
                  key: ValueKey(criterion),
                  isExpanded: true,
                  initialValue: tag,
                  decoration: InputDecoration(labelText: t('Tag', 'Tag')),
                  items: [
                    for (final value
                        in criterion == 'genre'
                            ? ({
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
                                ..sort())
                            : moods.keys)
                      DropdownMenuItem(
                        value: value,
                        child: Text(
                          criterion == 'genre'
                              ? value
                              : t(moods[value]!.$1, moods[value]!.$2),
                        ),
                      ),
                  ],
                  onChanged: busy
                      ? null
                      : (value) {
                          if (value == null) return;
                          if (criterion == 'genre') {
                            genre = value;
                          } else {
                            mood = value;
                          }
                          prepare();
                        },
                ),
              if (criterion.startsWith('artist_')) ...[
                Autocomplete<String>(
                  key: ValueKey('insights.artist.$criterion'),
                  initialValue: TextEditingValue(text: artist),
                  optionsBuilder: (value) => artists
                      .where(
                        (a) => searchKey(a).contains(searchKey(value.text)),
                      )
                      .take(20),
                  onSelected: (value) {
                    artist = value;
                    prepare();
                  },
                  fieldViewBuilder: (context, input, focus, submit) =>
                      TextFormField(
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
                const SizedBox(height: 10),
                Text(
                  t(
                    'Only library tracks are saved. Global popularity is different from your listening counts.',
                    'Somente faixas da biblioteca serão salvas. Popularidade global é diferente das suas contagens pessoais.',
                  ),
                ),
              ],
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      borderRadius: BorderRadius.circular(16),
                      isExpanded: true,
                      initialValue: limit,
                      decoration: InputDecoration(
                        labelText: t('Tracks', 'Faixas'),
                      ),
                      items: [
                        for (final n in [10, 20, 30, 50, 100])
                          DropdownMenuItem(value: n, child: Text('$n')),
                      ],
                      onChanged: busy
                          ? null
                          : (v) {
                              if (v != null) {
                                limit = v;
                                prepare();
                              }
                            },
                    ),
                  ),
                  if (!criterion.startsWith('artist_')) ...[
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        borderRadius: BorderRadius.circular(16),
                        isExpanded: true,
                        initialValue: perArtist,
                        decoration: InputDecoration(
                          labelText: t('Max per artist', 'Máximo por artista'),
                        ),
                        items: [
                          for (final n in [1, 2, 3, 5, 10, 100])
                            DropdownMenuItem(value: n, child: Text('$n')),
                        ],
                        onChanged: busy || criterion.startsWith('artist_')
                            ? null
                            : (v) {
                                if (v != null) {
                                  perArtist = v;
                                  prepare();
                                }
                              },
                      ),
                    ),
                  ],
                ],
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  t('Only available offline', 'Somente disponíveis offline'),
                ),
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
                ),
              if (preparing || busy) const LinearProgressIndicator(),
              if (error != null)
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              if (report != null) ...[
                if (criterion == 'artist_top' && rankingSource != null)
                  Text(
                    rankingSource!.isEmpty
                        ? t(
                            'No online ranking: ordered by your plays.',
                            'Sem ranking online: ordenadas pelas suas reproduções.',
                          )
                        : t(
                            'Ranking: $rankingSource',
                            'Ranking: $rankingSource',
                          ),
                  ),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${selected.length} ${t('matched', 'localizadas')} · ${report.unresolved} ${t('need review', 'para revisar')}',
                      ),
                    ),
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
                Text(
                  t(
                    'Only matched, selected tracks will be saved. Unresolved items are excluded.',
                    'Somente faixas localizadas e selecionadas serão salvas. Pendências são excluídas.',
                  ),
                ),
              ],
              const SizedBox(height: 8),
              SizedBox(
                height: 220,
                child: selected.isEmpty
                    ? Center(
                        child: Text(
                          t(
                            'No matched tracks in this selection.',
                            'Nenhuma faixa localizada nesta seleção.',
                          ),
                        ),
                      )
                    : ListView.builder(
                        itemCount: selected.length,
                        itemBuilder: (_, i) {
                          final track = selected[i];
                          return ListTile(
                            dense: true,
                            leading: Text('${i + 1}'),
                            title: Text(track.title),
                            subtitle: Text(track.artist),
                            trailing: IconButton(
                              tooltip: t(
                                'Remove from selection',
                                'Remover da seleção',
                              ),
                              icon: const MtIcon(Icons.close),
                              onPressed: busy || preparing
                                  ? null
                                  : () => setState(() {
                                      for (final e in report!.entries) {
                                        if (e.trackId == track.id) {
                                          e.removed = true;
                                        }
                                      }
                                    }),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: Text(t('Cancel', 'Cancelar')),
        ),
        OutlinedButton(
          onPressed:
              busy || preparing || selected.isEmpty || name.text.trim().isEmpty
              ? null
              : () => act(false),
          child: Text(t('Play now', 'Reproduzir agora')),
        ),
        FilledButton(
          onPressed:
              busy || preparing || selected.isEmpty || name.text.trim().isEmpty
              ? null
              : () => act(true),
          child: Text(
            '${t('Save playlist', 'Salvar playlist')} · ${selected.length}',
          ),
        ),
      ],
    );
  }
}

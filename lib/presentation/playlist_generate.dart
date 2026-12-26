import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../application/playlist_workshop.dart';
import '../domain/track.dart';
import '../library/catalog.dart';
import '../library/listening_dates.dart';
import '../library/listening_insights.dart';
import '../library/listening_playlist.dart';
import '../library/mood_playlist.dart';
import '../library/playlist_cover.dart';
import '../library/playlist_maker.dart';
import '../persistence/library_store.dart';
import '../persistence/playlist_songs.dart';
import 'design_icon.dart';
import 'dialog_fields.dart';
import 'mix_artist_picker.dart';
import 'period_picker.dart';
import 'playlist_cover_art.dart';
import 'settings_controls.dart';
import 'ui_language.dart';
import 'undo.dart';
import 'vivid.dart';
import 'vivid_dialog.dart';
import 'vivid_rows.dart';

/// The ways to begin a playlist.
enum PlaylistStart { empty, made, automatic, file, join }

Future<PlaylistStart?> askPlaylistStart(
  BuildContext context, {
  bool canJoin = true,
}) => showDialog<PlaylistStart>(
  context: context,
  builder: (context) => MtDialog(
    tone: nightTone(context),
    title: const UiText('Criar playlist'),
    scrollable: true,
    content: SizedBox(
      width: 760,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // A window asks for its height before it is laid out.
          Builder(
            builder: (context) {
              final cards = [
                _StartCard(
                  key: const ValueKey('playlist.start.empty'),
                  tone: limeTone,
                  icon: Icons.add,
                  title: 'Vazia',
                  detail: 'Você escolhe cada música.',
                  onTap: () => Navigator.pop(context, PlaylistStart.empty),
                ),
                _StartCard(
                  key: const ValueKey('playlist.start.made'),
                  tone: violetTone,
                  icon: Icons.auto_awesome,
                  title: 'Gerada',
                  detail: 'Um mix ou uma rádio, com base no que você ouve.',
                  onTap: () => Navigator.pop(context, PlaylistStart.made),
                ),
                _StartCard(
                  key: const ValueKey('playlist.start.automatic'),
                  tone: amberTone,
                  icon: Icons.autorenew,
                  title: 'Automática',
                  detail: 'Segue regras e se atualiza sozinha.',
                  onTap: () => Navigator.pop(context, PlaylistStart.automatic),
                ),
              ];
              if (MediaQuery.sizeOf(context).width < 760) {
                return Column(
                  children: [
                    for (final card in cards)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: SizedBox(
                          height: 132 * letterGrowth(context),
                          width: double.infinity,
                          child: card,
                        ),
                      ),
                  ],
                );
              }
              return SizedBox(
                height: 260 * letterGrowth(context),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (i, card) in cards.indexed) ...[
                      if (i > 0) const SizedBox(width: 16),
                      Expanded(child: card),
                    ],
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 22),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              OutlinedButton.icon(
                onPressed: () => Navigator.pop(context, PlaylistStart.file),
                icon: const MtIcon(Icons.file_open, size: 18),
                label: const UiText('Importar arquivo'),
              ),
              if (canJoin)
                OutlinedButton.icon(
                  key: const ValueKey('playlist.start.join'),
                  onPressed: () => Navigator.pop(context, PlaylistStart.join),
                  icon: const MtIcon(Icons.call_merge, size: 18),
                  label: const UiText('Juntar playlists'),
                ),
            ],
          ),
        ],
      ),
    ),
  ),
);

class _StartCard extends StatelessWidget {
  const _StartCard({
    super.key,
    required this.tone,
    required this.icon,
    required this.title,
    required this.detail,
    required this.onTap,
  });
  final Tone tone;
  final IconData icon;
  final String title, detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: Material(
      color: tone.paper,
      borderRadius: BorderRadius.circular(28),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Stack(
          children: [
            Positioned(
              right: -46,
              top: -46,
              child: ExcludeSemantics(
                child: CircleAvatar(
                  radius: 92,
                  backgroundColor: tone.ghost.withValues(alpha: .55),
                ),
              ),
            ),
            Positioned(
              right: 26,
              top: 26,
              child: MtIcon(icon, size: 40, color: tone.ink),
            ),
            Positioned(
              left: 22,
              right: 22,
              bottom: 20,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  UiText(title, style: displayStyle(28, color: tone.ink)),
                  const SizedBox(height: 7),
                  UiText(
                    detail,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14, height: 1.35, color: tone.ink),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Popular, mine or discover.
class PickByChoice extends StatelessWidget {
  const PickByChoice({super.key, required this.value, required this.onChanged});
  final PickBy value;
  final ValueChanged<PickBy>? onChanged;
  @override
  Widget build(BuildContext context) => PillChoice<PickBy>(
    value: value,
    items: const {
      PickBy.popular: 'Mais populares',
      PickBy.mine: 'As que mais ouço',
      PickBy.discover: 'Descobrir',
    },
    onChanged: onChanged,
  );
}

/// Why a song is in the list, in few words.
String pickReason(BuildContext context, PickReason reason) => reason.rank > 0
    ? uiFormat(
        context,
        '${reason.rank}ª no ranking global',
        'No. ${reason.rank} in the global ranking',
      )
    : reason.plays > 0
    ? uiFormat(
        context,
        reason.plays == 1
            ? '1 reprodução sua'
            : '${reason.plays} reproduções suas',
        reason.plays == 1 ? '1 play of yours' : '${reason.plays} plays of yours',
      )
    : reason.favorite
    ? ui(context, 'Favorita')
    : ui(context, 'Ainda não ouvida');

/// Why a song of a period is in the list.
String periodReason(BuildContext context, PeriodNote note, PickReason reason) {
  final n = note.number;
  return switch (note.why) {
    PeriodWhy.here => uiFormat(context, '$n no período', '$n in the period'),
    PeriodWhy.more => uiFormat(context, '+$n no período', '+$n in the period'),
    PeriodWhy.before => uiFormat(context, '$n no anterior', '$n in the one before'),
    PeriodWhy.place => uiFormat(context, 'Faixa $n', 'Track $n'),
    PeriodWhy.none => pickReason(context, reason),
  };
}

/// What each choice of a period takes, its name and one line about it.
(String, String) periodPick(BuildContext context, PeriodPick pick) {
  (String, String) of(String pt, String en, String aboutPt, String aboutEn) =>
      (uiFormat(context, pt, en), uiFormat(context, aboutPt, aboutEn));
  return switch (pick) {
    PeriodPick.top => of(
      'Mais ouvidas',
      'Most played',
      'As que você mais tocou no período.',
      'What you played the most in the period.',
    ),
    PeriodPick.rising => of(
      'Em alta',
      'On the rise',
      'Tocadas mais do que no período anterior.',
      'Played more than in the period before.',
    ),
    PeriodPick.fresh => of(
      'Novidades',
      'New',
      'Ouvidas agora e não no período anterior.',
      'Heard now and not in the period before.',
    ),
    PeriodPick.albums => of(
      'Álbuns',
      'Albums',
      'Seus álbuns mais ouvidos, na ordem das faixas.',
      'Your most played albums, in the order of their tracks.',
    ),
    PeriodPick.forgotten => of(
      'Favoritas esquecidas',
      'Forgotten favorites',
      'As que você mais ouvia no período anterior e não tocou neste.',
      'What you heard the most in the period before and did not play in this one.',
    ),
    PeriodPick.deepCuts => of(
      'Lado B',
      'Deep cuts',
      'Dos artistas que você mais ouviu, as que não tocou no período.',
      'Songs you did not play, of the artists you heard the most.',
    ),
  };
}

/// The name of each mood and what it is good for, in Portuguese and English.
const _moodNames = {
  'calm': (
    'Calmo',
    'Calm',
    'Leves e lentas, para relaxar ou dormir.',
    'Light and slow, to relax or to sleep.',
  ),
  'happy': ('Alegre', 'Happy', 'Leves e animadas.', 'Light and cheerful.'),
  'energetic': (
    'Energético',
    'Energetic',
    'Para treinar ou ganhar ânimo.',
    'To work out or to get going.',
  ),
  'aggressive': (
    'Intenso',
    'Intense',
    'Pesadas e rápidas.',
    'Heavy and fast.',
  ),
  'focus': (
    'Foco',
    'Focus',
    'Discretas, para trabalhar ou estudar.',
    'Unobtrusive, to work or to study.',
  ),
  'party': (
    'Festa',
    'Party',
    'Dançantes, para juntar gente.',
    'To dance and bring people together.',
  ),
  'romantic': ('Romântico', 'Romantic', 'Músicas de amor.', 'Love songs.'),
  'melancholic': (
    'Melancólico',
    'Melancholic',
    'Tristes ou sombrias.',
    'Sad or dark.',
  ),
};

String moodName(BuildContext context, String mood) =>
    switch (_moodNames[moodOf(mood)]) {
      (final pt, final en, _, _) => uiFormat(context, pt, en),
      // Of a playlist from before.
      null when mood == 'nostalgic' => uiFormat(
        context,
        'Nostálgico',
        'Nostalgic',
      ),
      null => mood,
    };

/// Why a song of a mood is in the list.
String moodReason(
  BuildContext context,
  String mood,
  MoodNote note,
  PickReason reason,
) {
  final (song, tagged, artist, sings) =
      _moodReasons[moodOf(mood)] ??
      (
        'Marcada com o humor',
        'Tagged with this mood',
        'Artista com o humor',
        'Artist with this mood',
      );
  return switch (note.why) {
      MoodWhy.song => uiFormat(context, song, tagged),
      MoodWhy.artist => uiFormat(context, artist, sings),
      MoodWhy.genre => uiFormat(
        context,
        'Gênero: ${note.text}',
        'Genre: ${note.text}',
      ),
      MoodWhy.near => uiFormat(
        context,
        'Parecida com ${note.text}',
        'Like ${note.text}',
      ),
      MoodWhy.none => pickReason(context, reason),
    };
}

/// What is said of a song and of an artist with each mood.
const _moodReasons = {
  'calm': (
    'Marcada como calma',
    'Tagged as calm',
    'Artista calmo',
    'Calm artist',
  ),
  'happy': (
    'Marcada como alegre',
    'Tagged as happy',
    'Artista alegre',
    'Happy artist',
  ),
  'energetic': (
    'Marcada como energética',
    'Tagged as energetic',
    'Artista energético',
    'Energetic artist',
  ),
  'aggressive': (
    'Marcada como intensa',
    'Tagged as intense',
    'Artista intenso',
    'Intense artist',
  ),
  'focus': (
    'Marcada como foco',
    'Tagged as focus',
    'Artista de foco',
    'Focus artist',
  ),
  'party': (
    'Marcada como festa',
    'Tagged as party',
    'Artista de festa',
    'Party artist',
  ),
  'romantic': (
    'Marcada como romântica',
    'Tagged as romantic',
    'Artista romântico',
    'Romantic artist',
  ),
  'melancholic': (
    'Marcada como melancólica',
    'Tagged as melancholic',
    'Artista melancólico',
    'Melancholic artist',
  ),
};

/// The name of a playlist made from [recipe].
String recipeName(BuildContext context, PlaylistRecipe recipe, Track? song) {
  final about = recipe.values.take(3).join(', ');
  final radio = ui(context, 'Rádio');
  return switch (recipe.from) {
    MadeFrom.artist when recipe.radio => '$radio $about'.trim(),
    MadeFrom.artist || MadeFrom.genre => 'Mix $about'.trim(),
    MadeFrom.decade => uiFormat(
      context,
      recipe.values.isEmpty ? 'Mix' : 'Anos ${recipe.values.join(', ')}',
      recipe.values.isEmpty ? 'Mix' : '${recipe.values.join(', ')}s',
    ),
    MadeFrom.song => '$radio ${song?.title ?? ''}'.trim(),
    MadeFrom.favorites => ui(context, 'Mix de favoritas'),
    MadeFrom.played => ui(context, 'Mix das mais ouvidas'),
    MadeFrom.mood =>
      'Mix ${moodName(context, recipe.values.firstOrNull ?? '')}'.trim(),
    MadeFrom.period => [
      periodPick(context, recipe.pick).$1,
      if (about.isNotEmpty) about,
      periodLabel(context, (
        id: recipe.days == null ? recipe.period : 'custom',
        days: recipe.days,
      )),
    ].join(' · '),
  };
}

/// The saved playlist, or null when nothing was saved.
Future<int?> showGeneratePlaylist(
  BuildContext context, {
  required PlaylistWorkshop workshop,
  PlaylistRecipe? recipe,
  ListeningReport? report,
  Future<void> Function(List<Track> tracks, String name)? onPlay,
}) {
  final covers = coversOf(context);
  return showDialog<int>(
    context: context,
    builder: (_) => covers(
      GeneratePlaylistDialog(
        workshop: workshop,
        recipe: recipe,
        report: report,
        onPlay: onPlay,
      ),
    ),
  );
}

class GeneratePlaylistDialog extends StatefulWidget {
  const GeneratePlaylistDialog({
    super.key,
    required this.workshop,
    this.recipe,
    this.report,
    this.onPlay,
  });
  final PlaylistWorkshop workshop;
  final PlaylistRecipe? recipe;

  /// The plays of the period of [recipe], already on the screen.
  final ListeningReport? report;
  final Future<void> Function(List<Track> tracks, String name)? onPlay;
  @override
  State<GeneratePlaylistDialog> createState() => GeneratePlaylistDialogState();
}

class GeneratePlaylistDialogState extends State<GeneratePlaylistDialog> {
  late PlaylistRecipe recipe =
      widget.recipe ?? const PlaylistRecipe(from: MadeFrom.artist);
  final name = TextEditingController();

  /// The person wrote a name: it is not changed any more.
  bool named = false;
  CatalogIndex? index;
  List<Track> tracks = const [];
  Map<String, PickReason> reasons = const {};
  final pins = <String>{}, turnedDown = <String>{};
  bool loading = true, saving = false, failed = false;
  int request = 0;
  Timer? soon;

  /// The plays of each period already read here.
  final reports = <String, ListeningReport>{};
  PeriodResult? period;
  MoodResult? mood;
  String _reportKey(PlaylistRecipe recipe) =>
      '${recipe.source}|${listeningKey(recipe.period, recipe.days, DateTime.now())}';

  /// Known to have nothing before it to compare with.
  bool get alone =>
      recipe.period == 'all' ||
      switch (reports[_reportKey(recipe)]) {
        final report? => !canCompareListening(report),
        null => false,
      };

  /// Artists, genres and decades to choose from, the most heard first.
  List<String> artists = const [], genres = const [], decades = const [];

  @override
  void initState() {
    super.initState();
    if (widget.report case final report?) reports[_reportKey(recipe)] = report;
    unawaited(open());
  }

  @override
  void dispose() {
    request++;
    soon?.cancel();
    name.dispose();
    super.dispose();
  }

  Future<void> open() async {
    try {
      final all = await widget.workshop.index();
      final found = await widget.workshop.desk.ask(all, _choices, 0);
      if (!mounted) return;
      setState(() {
        index = all;
        artists = found.artists;
        genres = found.genres;
        decades = found.decades;
      });
      if (recipe.values.isEmpty && widget.recipe == null) {
        recipe = recipe.copyWith(values: [?artists.firstOrNull]);
      }
      await generate();
    } catch (_) {
      if (mounted) {
        setState(() {
          loading = false;
          failed = true;
        });
      }
    }
  }

  static ({List<String> artists, List<String> genres, List<String> decades})
  _choices(CatalogIndex index, int _) {
    final artists = <String, int>{}, genres = <String, int>{};
    final decades = <int, int>{}, names = <String, String>{};
    for (final t in index.tracks) {
      if (t.libraryHidden) continue;
      final weight = 1 + index.plays(t) * 3 + (index.isFavorite(t) ? 5 : 0);
      for (final artist in t.mainArtists) {
        final key = artistNameKey(artist);
        if (key.isEmpty) continue;
        names.putIfAbsent(key, () => artist);
        artists[key] = (artists[key] ?? 0) + weight;
      }
      for (final genre in t.genreNames) {
        if (genre.trim().isEmpty) continue;
        genres[genre] = (genres[genre] ?? 0) + weight;
      }
      if (t.year case final year? when year >= 1900) {
        decades[year ~/ 10 * 10] = (decades[year ~/ 10 * 10] ?? 0) + 1;
      }
    }
    List<K> top<K>(Map<K, int> values) =>
        ((values.entries.toList()..sort((a, b) => b.value.compareTo(a.value))))
            .map((e) => e.key)
            .toList();
    return (
      artists: [for (final key in top(artists)) names[key]!],
      genres: top(genres),
      decades: [for (final d in top(decades)..sort()) '$d'],
    );
  }

  bool get empty =>
      recipe.values.isEmpty &&
      recipe.from != MadeFrom.favorites &&
      recipe.from != MadeFrom.played &&
      recipe.from != MadeFrom.period;

  /// [again] asks for another list from the same choices.
  Future<void> generate({int? seed, bool again = false}) async {
    final all = index;
    if (all == null) return;
    final ticket = ++request;
    if (!named) {
      name.text = recipeName(
        context,
        recipe,
        all.byId[recipe.values.firstOrNull],
      );
    }
    if (empty) {
      setState(() {
        tracks = const [];
        period = null;
        mood = null;
        loading = false;
      });
      return;
    }
    setState(() {
        loading = true;
        failed = false;
      });
    final kept = [
      for (final (i, t) in tracks.indexed)
        if (pins.contains(t.id)) (i, t.id),
    ];
    final asked = recipe;
    bool cancelled() => !mounted || ticket != request;
    void show(WorkshopResult result) {
      if (cancelled()) return;
      setState(() {
        tracks = result.tracks;
        period = result.period;
        mood = result.mood;
        if (result.period case final made?) {
          reports[_reportKey(asked)] = made.report;
        }
        reasons = {
          for (final (i, t) in result.tracks.indexed) t.id: result.reasons[i],
        };
        loading = false;
      });
    }

    try {
      show(
        await widget.workshop.make(
          recipe,
          kept: kept,
          without: turnedDown,
          seed: seed ?? Random().nextInt(1 << 30),
          over: all,
          again: again,
          report: reports[_reportKey(recipe)],
          // The person may already have changed the list by hand.
          better: (result) {
            if (!touched) show(result);
          },
          cancelled: cancelled,
        ),
      );
      touched = false;
    } catch (_) {
      if (!cancelled()) {
        setState(() {
          loading = false;
          failed = true;
        });
      }
    }
  }

  bool touched = false;

  void change(PlaylistRecipe next, {bool later = false}) {
    setState(() {
      if (next.from != recipe.from) {
        pins.clear();
        turnedDown.clear();
      }
      recipe = next;
    });
    soon?.cancel();
    if (later) {
      soon = Timer(const Duration(milliseconds: 350), generate);
    } else {
      unawaited(generate());
    }
  }

  void choose(MadeFrom from) => change(
    recipe.copyWith(
      from: from,
      values: switch (from) {
        MadeFrom.artist => [?artists.firstOrNull],
        MadeFrom.genre => [?genres.firstOrNull],
        MadeFrom.decade => [?decades.lastOrNull],
        MadeFrom.mood => [moods.keys.first],
        _ => const [],
      },
    ),
  );

  /// One song for another.
  Future<void> swap(Track out) async {
    final all = index;
    if (all == null || loading) return;
    touched = true;
    turnedDown.add(out.id);
    pins.remove(out.id);
    final at = tracks.indexOf(out);
    final result = await widget.workshop.make(
      recipe.copyWith(count: tracks.length),
      kept: [
        for (final (i, t) in tracks.indexed)
          if (i != at) (i, t.id),
      ],
      without: turnedDown,
      over: all,
      report: reports[_reportKey(recipe)],
    );
    if (!mounted) return;
    final now = {for (final t in tracks) t.id};
    final next = [
      for (final (i, t) in result.tracks.indexed)
        if (!now.contains(t.id)) (t, result.reasons[i]),
    ].firstOrNull;
    setState(() {
      tracks = List.of(tracks);
      if (next == null) {
        tracks.removeAt(at);
      } else {
        tracks[at] = next.$1;
        reasons = {...reasons, next.$1.id: next.$2};
        if ((period, result.period) case (final now?, final made?)) {
          period = (
            notes: {...now.notes, next.$1.id: ?made.notes[next.$1.id]},
            missing: now.missing,
            report: now.report,
          );
        }
        if ((mood, result.mood) case (final now?, final made?)) {
          mood = (
            notes: {...now.notes, next.$1.id: ?made.notes[next.$1.id]},
            fits: now.fits,
          );
        }
      }
    });
  }

  Future<void> save() async {
    if (saving || tracks.isEmpty || name.text.trim().isEmpty) return;
    setState(() => saving = true);
    try {
      final id = await savePlaylist(
        context,
        widget.workshop.store,
        name.text.trim(),
        [for (final t in tracks) t.id],
        recipe: recipe,
      );
      if (id != null && mounted) Navigator.pop(context, id);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          Notice.error(
            content: const UiText('Não foi possível salvar a playlist.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final room = MediaQuery.sizeOf(context);
    return MtDialog(
      tone: violetTone,
      title: const UiText('Gerar playlist'),
      content: SizedBox(
        width: 1060,
        height: min(620, room.height * .72),
        child: LayoutBuilder(
          builder: (context, box) => box.maxWidth < 760
              ? ListView(
                  children: [
                    options(),
                    const SizedBox(height: 24),
                    ...heading(),
                    for (final (i, t) in tracks.indexed) line(i, t),
                    ?absent(),
                  ],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: box.maxWidth * .42,
                      child: SingleChildScrollView(child: options()),
                    ),
                    const SizedBox(width: 24),
                    VerticalDivider(
                      width: 1,
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                    const SizedBox(width: 24),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ...heading(),
                          Expanded(
                            child: ListView.builder(
                              itemCount: tracks.length,
                              itemBuilder: (_, i) => line(i, tracks[i]),
                            ),
                          ),
                          ?absent(),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      ),
      actions: [
        if (widget.onPlay != null)
          OutlinedButton.icon(
            onPressed: loading || tracks.isEmpty
                ? null
                : () => widget.onPlay!(List.of(tracks), name.text.trim()),
            icon: const MtIcon(Icons.play_arrow, size: 18),
            label: const UiText('Ouvir'),
          ),
        OutlinedButton.icon(
          key: const ValueKey('generate.again'),
          onPressed: loading || empty ? null : () => generate(again: true),
          icon: const MtIcon(Icons.autorenew, size: 18),
          label: const UiText('Gerar de novo'),
        ),
        FilledButton.icon(
          key: const ValueKey('generate.save'),
          onPressed: loading || saving || tracks.isEmpty ? null : save,
          icon: const MtIcon(Icons.playlist_add, size: 18),
          label: const UiText('Salvar playlist'),
        ),
      ],
    );
  }

  List<Widget> heading() {
    final time = tracks.fold(Duration.zero, (sum, t) => sum + t.duration);
    final loved = tracks.where((t) => index?.isFavorite(t) ?? false).length;
    final field = TextField(
      key: const ValueKey('generate.name'),
      controller: name,
      maxLength: 120,
      onChanged: (text) => named = text.trim().isNotEmpty,
      decoration: InputDecoration(
        hintText: ui(context, 'Nome da playlist'),
        counterText: '',
      ),
    );
    final about = Padding(
        padding: const EdgeInsets.fromLTRB(6, 10, 6, 8),
        child: Text(
          failed
              ? ui(context, 'Não foi possível gerar a playlist.')
              : loading && tracks.isEmpty
              ? ui(context, 'Escolhendo as músicas…')
              : tracks.isEmpty
              ? ui(
                  context,
                  empty
                      ? 'Escolha de onde vêm as músicas.'
                      : 'Nenhuma música disponível para esta escolha.',
                )
              : [
                  uiCount(context, tracks.length, 'música', 'músicas'),
                  if (time.inMinutes > 0) minutesOf(context, time),
                  if (loved > 0) uiCount(context, loved, 'favorita', 'favoritas'),
                ].join(' · '),
          key: const ValueKey('generate.about'),
          style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      );
    return [
      if (MediaQuery.sizeOf(context).width < 980) ...[
        field,
        about,
      ] else
        Row(
          children: [
            ExcludeSemantics(
              child: SizedBox.square(
                dimension: 96,
                // The drawing the playlist can be given, with its name.
                child: ListenableBuilder(
                  listenable: name,
                  builder: (context, _) => PlaylistCoverArt(
                    style: const CoverStyle(model: CoverModel.name),
                    name: name.text,
                    stuff: CoverStuff(count: tracks.length),
                    radius: 20,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [field, about],
              ),
            ),
          ],
        ),
      const SizedBox(height: 6),
      SizedBox(
        height: 3,
        child: loading ? const LinearProgressIndicator() : null,
      ),
    ];
  }

  /// Few songs have the mood: says so, and offers similar ones.
  Widget? fewWithMood() {
    final fits = mood?.fits;
    if (recipe.from != MadeFrom.mood ||
        loading ||
        fits == null ||
        fits >= recipe.count) {
      return null;
    }
    final name = moodName(context, recipe.values.firstOrNull ?? '');
    final others = [
      for (final t in tracks)
        if (mood?.notes[t.id]?.why == MoodWhy.near) t,
    ].length;
    final String text;
    if (others > 0) {
      text = uiFormat(
        context,
        '$fits combinam com $name e $others são parecidas.',
        '$fits match $name and $others are similar.',
      );
    } else if (fits == 0) {
      text = uiFormat(
        context,
        'Nenhuma música sua combina com $name.',
        'None of your songs match $name.',
      );
    } else if (fits == 1) {
      text = uiFormat(
        context,
        'Só 1 música sua combina com $name.',
        'Only 1 of your songs matches $name.',
      );
    } else {
      text = uiFormat(
        context,
        'Só $fits músicas suas combinam com $name.',
        'Only $fits of your songs match $name.',
      );
    }
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            text,
            key: const ValueKey('generate.few'),
            style: TextStyle(
              fontSize: 13.5,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        // Without any song there is no artist to look like.
        if (fits > 0)
          TextButton(
            key: const ValueKey('generate.near'),
            style: TextButton.styleFrom(
              side: BorderSide.none,
              minimumSize: const Size(0, 40),
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            onPressed: () => change(recipe.copyWith(near: !recipe.near)),
            child: Text(
              recipe.near
                  ? uiFormat(context, 'Tirar as parecidas', 'Remove similar')
                  : uiFormat(
                      context,
                      'Completar com parecidas',
                      'Complete with similar',
                    ),
            ),
          ),
      ],
    );
  }

  /// What was heard in the period and is not in the library.
  Widget? absent() {
    if (fewWithMood() case final few?) return few;
    final missing = period?.missing ?? const [];
    if (missing.isEmpty || recipe.from != MadeFrom.period) return null;
    final colors = Theme.of(context).colorScheme;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          uiFormat(
            context,
            missing.length == 1
                ? '1 ouvida não está na biblioteca'
                : '${missing.length} ouvidas não estão na biblioteca',
            missing.length == 1
                ? '1 that you heard is not in the library'
                : '${missing.length} that you heard are not in the library',
          ),
          style: TextStyle(fontSize: 13.5, color: colors.onSurfaceVariant),
        ),
        TextButton(
          key: const ValueKey('generate.missing'),
          style: TextButton.styleFrom(
            side: BorderSide.none,
            minimumSize: const Size(0, 40),
            padding: const EdgeInsets.symmetric(horizontal: 12),
          ),
          onPressed: () => showDialog<void>(
            context: context,
            builder: (context) => MtDialog(
              tone: violetTone,
              title: Text(
                uiFormat(context, 'Fora da biblioteca', 'Not in the library'),
              ),
              content: SizedBox(
                width: 480,
                height: min(420, 64.0 * missing.length + 8),
                child: ListView.builder(
                  itemCount: missing.length,
                  itemBuilder: (_, i) => DialogLine(
                    picture: const MtIcon(Icons.music_note, size: 22),
                    pictureSize: 32,
                    title: missing[i].title,
                    detail: missing[i].artist,
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const UiText('Fechar'),
                ),
              ],
            ),
          ),
          child: Text(uiFormat(context, 'Ver quais', 'See which')),
        ),
      ],
    );
  }

  Widget line(int i, Track track) {
    final pinned = pins.contains(track.id);
    return DialogLine(
      key: ValueKey('generate.${track.id}'),
      picture: dialogCover(track, 44),
      pictureSize: 44,
      title: track.title,
      detail: track.mainArtist,
      end: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (reasons[track.id] case final reason?
              when MediaQuery.sizeOf(context).width > 980)
            Text(
              switch ((period?.notes[track.id], mood?.notes[track.id])) {
                (final note?, _) => periodReason(context, note, reason),
                (_, final note?) => moodReason(
                  context,
                  recipe.values.firstOrNull ?? '',
                  note,
                  reason,
                ),
                _ => pickReason(context, reason),
              },
              style: TextStyle(
                fontSize: 12.5,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          const SizedBox(width: 6),
          IconButton(
            tooltip: ui(context, pinned ? 'Soltar' : 'Manter ao gerar de novo'),
            isSelected: pinned,
            onPressed: () => setState(
              () => pinned ? pins.remove(track.id) : pins.add(track.id),
            ),
            icon: MtIcon(
              Icons.push_pin,
              size: 18,
              color: pinned
                  ? Theme.of(context).colorScheme.primary
                  : Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          IconButton(
            tooltip: ui(context, 'Trocar esta música'),
            onPressed: loading ? null : () => swap(track),
            icon: const MtIcon(Icons.autorenew, size: 18),
          ),
        ],
      ),
    );
  }

  Widget options() {
    final gap = const SizedBox(height: 18);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FieldLabel(
          'A partir de',
          child: PillChoice<MadeFrom>(
            value: recipe.from,
            items: {
              MadeFrom.artist: 'Artista',
              MadeFrom.genre: 'Gênero',
              MadeFrom.decade: 'Década',
              MadeFrom.song: 'Música',
              MadeFrom.favorites: 'Favoritas',
              MadeFrom.played: 'Mais ouvidas',
              if (widget.workshop.listening != null) MadeFrom.period: 'Período',
              MadeFrom.mood: 'Humor',
            },
            onChanged: index == null ? null : choose,
          ),
        ),
        gap,
        ...switch (recipe.from) {
          MadeFrom.artist => [
            FieldLabel(
              'Artistas',
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final artist in recipe.values)
                    InputChip(
                      label: Text(artist),
                      onDeleted: () => change(
                        recipe.copyWith(
                          values: [
                            for (final a in recipe.values)
                              if (a != artist) a,
                          ],
                        ),
                      ),
                    ),
                  if (recipe.values.length < 5)
                    ActionChip(
                      key: const ValueKey('generate.artist'),
                      avatar: const MtIcon(Icons.add, size: 16),
                      label: UiText(
                        recipe.values.isEmpty ? 'Escolher artista' : 'Outro',
                      ),
                      onPressed: addArtist,
                    ),
                ],
              ),
            ),
            gap,
            FieldLabel(
              'Tipo',
              child: PillChoice<bool>(
                value: recipe.radio,
                items: const {false: 'Mix', true: 'Rádio, com parecidos'},
                onChanged: (value) => change(recipe.copyWith(radio: value)),
              ),
            ),
            gap,
          ],
          MadeFrom.genre => [several('Gêneros', genres), gap],
          MadeFrom.decade => [several('Décadas', decades), gap],
          MadeFrom.song => [
            FieldLabel(
              'Música',
              child: OutlinedButton.icon(
                key: const ValueKey('generate.song'),
                onPressed: pickSong,
                icon: const MtIcon(Icons.search, size: 18),
                label: Text(
                  index?.byId[recipe.values.firstOrNull]?.title ??
                      ui(context, 'Escolher música'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            gap,
          ],
          MadeFrom.mood => [
            FieldLabel(
              'Humor',
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final mood in moods.keys)
                    ChoiceChip(
                      key: ValueKey('generate.mood.$mood'),
                      label: Text(moodName(context, mood)),
                      showCheckmark: false,
                      selected: recipe.values.map(moodOf).contains(mood),
                      onSelected: (_) => change(
                        recipe.copyWith(values: [mood], near: false),
                      ),
                    ),
                ],
              ),
            ),
            if (_moodNames[moodOf(recipe.values.firstOrNull ?? '')]
                case (_, _, final pt, final en))
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 9, 6, 0),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    uiFormat(context, pt, en),
                    style: TextStyle(
                      fontSize: 13.5,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            gap,
          ],
          MadeFrom.period => periodOptions(),
          _ => const <Widget>[],
        },
        if (recipe.from != MadeFrom.period)
          FieldLabel(
            'Músicas',
            child: PickByChoice(
              value: recipe.by,
              onChanged: (value) => change(recipe.copyWith(by: value)),
            ),
          ),
        const SizedBox(height: 10),
        Row(
          children: [
            const Expanded(
              child: UiText(
                'Quantidade',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
            ),
            IconButton(
              tooltip: ui(context, 'Menos'),
              onPressed: recipe.count <= PlaylistRecipe.smallest
                  ? null
                  : () => count(-5),
              icon: const MtIcon(Icons.remove, size: 18),
            ),
            SizedBox(
              width: 44,
              child: Text(
                '${recipe.count}',
                key: const ValueKey('generate.count'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            IconButton(
              tooltip: ui(context, 'Mais'),
              onPressed: recipe.count >= PlaylistRecipe.largest
                  ? null
                  : () => count(5),
              icon: const MtIcon(Icons.add, size: 18),
            ),
          ],
        ),
        Divider(color: Theme.of(context).colorScheme.outlineVariant),
        SettingSwitch(
          label: 'Sem versões repetidas',
          value: recipe.oneVersion,
          onChanged: (value) => change(recipe.copyWith(oneVersion: value)),
        ),
        if (recipe.radio && recipe.from == MadeFrom.artist ||
            recipe.from == MadeFrom.song)
          SettingSwitch(
            label: 'No máximo 3 por artista parecido',
            value: recipe.fewOfSimilar,
            onChanged: (value) => change(recipe.copyWith(fewOfSimilar: value)),
          )
        else if (recipe.from == MadeFrom.genre ||
            recipe.from == MadeFrom.decade ||
            recipe.from == MadeFrom.mood ||
            recipe.from == MadeFrom.period &&
                recipe.values.isEmpty &&
                recipe.pick != PeriodPick.albums)
          SettingSwitch(
            label: 'Poucas de cada artista',
            value: recipe.fewOfSimilar,
            onChanged: (value) => change(recipe.copyWith(fewOfSimilar: value)),
          ),
        if (widget.workshop.here != null)
          SettingSwitch(
            label: 'Só o que toca offline',
            value: recipe.offline,
            onChanged: (value) => change(recipe.copyWith(offline: value)),
          ),
      ],
    );
  }

  List<Widget> periodOptions() {
    final colors = Theme.of(context).colorScheme;
    const gap = SizedBox(height: 18);
    final alone = this.alone;
    return [
      FieldLabel(
        'De quando e de quem',
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            PeriodButton(
              key: const ValueKey('generate.period'),
              value: (
                id: recipe.days == null ? recipe.period : 'custom',
                days: recipe.days,
              ),
              all: recipe.source != 'listenbrainz',
              first: widget.workshop.firstDay == null
                  ? null
                  : () => widget.workshop.firstDay!(recipe.source),
              onChanged: (chosen) =>
                  change(recipe.during(chosen.id, chosen.days)),
            ),
            for (final artist in recipe.values)
              InputChip(
                label: Text(artist),
                onDeleted: () => change(
                  recipe.copyWith(
                    values: [
                      for (final a in recipe.values)
                        if (a != artist) a,
                    ],
                  ),
                ),
              ),
            if (recipe.values.length < 5)
              ActionChip(
                key: const ValueKey('generate.period.artist'),
                avatar: MtIcon(
                  recipe.values.isEmpty ? Icons.people : Icons.add,
                  size: 16,
                ),
                label: UiText(
                  recipe.values.isEmpty ? 'Todos os artistas' : 'Outro',
                ),
                onPressed: addArtist,
              ),
          ],
        ),
      ),
      gap,
      FieldLabel(
        'O que pegar',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final pick in PeriodPick.values)
                  ChoiceChip(
                    key: ValueKey('generate.pick.${pick.name}'),
                    label: Text(periodPick(context, pick).$1),
                    showCheckmark: false,
                    selected: recipe.pick == pick,
                    onSelected: alone && pick.compares
                        ? null
                        : (_) => change(recipe.copyWith(pick: pick)),
                  ),
              ],
            ),
            const SizedBox(height: 9),
            Semantics(
              liveRegion: true,
              child: Text(
                alone
                    ? uiFormat(
                        context,
                        recipe.period == 'all'
                            ? 'Em alta, Novidades e Favoritas esquecidas comparam com o período anterior. Para usar, escolha um período menor.'
                            : 'Em alta, Novidades e Favoritas esquecidas precisam do histórico completo deste período e do anterior.',
                        recipe.period == 'all'
                            ? 'On the rise, New and Forgotten favorites compare with the period before. To use them, choose a shorter one.'
                            : 'On the rise, New and Forgotten favorites need the complete history of this period and of the one before.',
                      )
                    : periodPick(context, recipe.pick).$2,
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.4,
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
      gap,
    ];
  }

  void count(int by) => change(
    recipe.copyWith(
      count: (recipe.count + by).clamp(
        PlaylistRecipe.smallest,
        PlaylistRecipe.largest,
      ),
    ),
    later: true,
  );

  Widget several(String label, List<String> values) => FieldLabel(
    label,
    child: Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final value in {...recipe.values, ...values.take(16)})
          FilterChip(
            label: Text(value),
            showCheckmark: false,
            selected: recipe.values.contains(value),
            onSelected: (on) => change(
              recipe.copyWith(
                values: [
                  for (final v in recipe.values)
                    if (v != value) v,
                  if (on) value,
                ],
              ),
            ),
          ),
      ],
    ),
  );

  Future<void> addArtist() async {
    final artist = await pickMixArtist(context, [
      for (final a in artists)
        if (!recipe.values.contains(a)) a,
    ]);
    if (artist != null && mounted) {
      change(recipe.copyWith(values: [...recipe.values, artist]));
    }
  }

  Future<void> pickSong() async {
    final all = index;
    if (all == null) return;
    final covers = coversOf(context);
    final song = await showDialog<Track>(
      context: context,
      builder: (_) => covers(_SongPicker(all.tracks)),
    );
    if (song != null && mounted) change(recipe.copyWith(values: [song.id]));
  }
}

class _SongPicker extends StatefulWidget {
  const _SongPicker(this.tracks);
  final List<Track> tracks;
  @override
  State<_SongPicker> createState() => _SongPickerState();
}

class _SongPickerState extends State<_SongPicker> {
  final search = TextEditingController();
  List<Track> found = const [];
  Timer? soon;

  @override
  void initState() {
    super.initState();
    find();
  }

  @override
  void dispose() {
    soon?.cancel();
    search.dispose();
    super.dispose();
  }

  void find() {
    final words = searchKey(search.text).split(' ')
      ..removeWhere((word) => word.isEmpty);
    final result = <Track>[];
    for (final track in widget.tracks) {
      if (track.libraryHidden) continue;
      if (words.isNotEmpty) {
        final text = searchKey('${track.title} ${track.artist}');
        if (!words.every(text.contains)) continue;
      }
      result.add(track);
      if (result.length == 60) break;
    }
    setState(() => found = result);
  }

  @override
  Widget build(BuildContext context) => MtDialog(
    tone: violetTone,
    title: const UiText('Escolher música'),
    content: SizedBox(
      width: 520,
      height: 440,
      child: Column(
        children: [
          DialogSearch(
            controller: search,
            autofocus: true,
            hint: 'Título ou artista',
            onChanged: (_) {
              soon?.cancel();
              soon = Timer(const Duration(milliseconds: 180), find);
            },
          ),
          const SizedBox(height: 10),
          Expanded(
            child: ListView.builder(
              itemCount: found.length,
              itemBuilder: (_, i) => DialogLine(
                picture: dialogCover(found[i], 44),
                pictureSize: 44,
                title: found[i].title,
                detail: found[i].mainArtist,
                onTap: () => Navigator.pop(context, found[i]),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// The three numbers of a change.
class DifferenceTiles extends StatelessWidget {
  const DifferenceTiles(this.difference, {super.key});
  final PlaylistDifference difference;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final (i, (value, label, tone)) in [
        (difference.stay, 'continuam', nightTone(context)),
        (difference.enter, 'entram', limeTone),
        (difference.leave, 'saem', coralTone),
      ].indexed) ...[
        if (i > 0) const SizedBox(width: 10),
        Expanded(child: FactTile('$value', ui(context, label), tone)),
      ],
    ],
  );
}

/// Asks before the songs of a playlist change. True to go on.
Future<bool> confirmReplacement(
  BuildContext context,
  String name,
  PlaylistDifference difference,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => MtDialog(
        tone: coralTone,
        title: const UiText('Substituir esta playlist?'),
        detail: Text(name, maxLines: 2, overflow: TextOverflow.ellipsis),
        content: SizedBox(width: 480, child: DifferenceTiles(difference)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const UiText('Cancelar'),
          ),
          FilledButton(
            key: const ValueKey('playlist.replace.confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const UiText('Substituir'),
          ),
        ],
      ),
    ) ==
    true;

/// Says that songs of playlists changed and offers to take it back.
void offerReplaced(
  BuildContext context,
  int count,
  Future<void> Function() undo,
) => Undo.offer(
  ScaffoldMessenger.maybeOf(context),
  count == 1
      ? uiFormat(context, 'Playlist atualizada.', 'Playlist updated.')
      : uiFormat(
          context,
          '$count playlists atualizadas.',
          '$count playlists updated.',
        ),
  undo,
);

enum _SameName { replace, join, another }

/// Saves [ids] as a playlist. When there is one with the same name, asks
/// whether to replace it, to put both together or to keep the two. Null when
/// the person gave up.
Future<int?> savePlaylist(
  BuildContext context,
  LibraryStore store,
  String name,
  List<String> ids, {
  PlaylistRecipe? recipe,
}) async {
  final key = playlistNameKey(name);
  final lists = await store.playlists();
  final same = [
    for (final list in lists)
      if (playlistNameKey(list['name'] as String) == key) list,
  ];
  if (same.isEmpty) return store.makePlaylistOf(name, ids, recipe: recipe);
  // The one with exactly this name, or else the biggest.
  same.sort((a, b) {
    int weight(Map<String, Object?> list) =>
        (matchKey(list['name'] as String) == matchKey(name) ? 1000000 : 0) +
        (list['track_count'] as int? ?? 0);
    return weight(b).compareTo(weight(a));
  });
  final old = same.first, id = old['id'] as int;
  final before = await store.playlistOccurrences(id);
  if (!context.mounted) return null;
  final now = [
    for (final row in before)
      if (row['track_id'] case final String track) track,
  ];
  final have = now.toSet();
  final joined = <PlaylistPlace>[
    for (final row in before) (id: row['track_id'] as String?, row: row),
    for (final track in ids)
      if (have.add(track)) (id: track, row: null),
  ];
  final names = {for (final list in lists) matchKey(list['name'] as String)};
  var another = name, number = 2;
  while (names.contains(matchKey(another))) {
    another = '$name (${number++})';
  }
  final difference = PlaylistDifference(now, ids);
  final choice = await showDialog<_SameName>(
    context: context,
    builder: (_) => _SameNameDialog(
      name: old['name'] as String,
      another: another,
      count: before.length,
      difference: difference,
      joined: joined.length,
    ),
  );
  if (choice == null || !context.mounted) return null;
  if (choice == _SameName.another) {
    return store.makePlaylistOf(another, ids, recipe: recipe);
  }
  final undo = await store.replaceSongs(
    {
      id: choice == _SameName.join
          ? joined
          : [for (final track in ids) (id: track, row: null)],
    },
    recipes: {if (choice == _SameName.replace) id: recipe},
  );
  if (context.mounted) offerReplaced(context, 1, undo);
  return id;
}

class _SameNameDialog extends StatefulWidget {
  const _SameNameDialog({
    required this.name,
    required this.another,
    required this.count,
    required this.joined,
    required this.difference,
  });
  final String name, another;
  final int count, joined;
  final PlaylistDifference difference;
  @override
  State<_SameNameDialog> createState() => _SameNameDialogState();
}

class _SameNameDialogState extends State<_SameNameDialog> {
  var choice = _SameName.replace;

  @override
  Widget build(BuildContext context) => MtDialog(
    tone: coralTone,
    scrollable: true,
    title: const UiText('Você já tem essa playlist'),
    detail: Text(
      '${widget.name} · ${uiCount(context, widget.count, 'música', 'músicas')}',
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    ),
    content: SizedBox(
      width: 560,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DifferenceTiles(widget.difference),
          const SizedBox(height: 18),
          option(
            _SameName.replace,
            ui(context, 'Substituir as músicas'),
            ui(context, 'Mantém o nome, a capa, a favorita e o arquivo na pasta.'),
          ),
          option(
            _SameName.join,
            ui(context, 'Juntar as duas'),
            uiCount(context, widget.joined, 'música no total', 'músicas no total'),
          ),
          option(
            _SameName.another,
            ui(context, 'Salvar como outra'),
            widget.another,
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const UiText('Cancelar'),
      ),
      FilledButton(
        key: const ValueKey('playlist.same.save'),
        onPressed: () => Navigator.pop(context, choice),
        child: UiText(switch (choice) {
          _SameName.replace => 'Substituir',
          _SameName.join => 'Juntar',
          _SameName.another => 'Salvar',
        }),
      ),
    ],
  );

  Widget option(_SameName value, String title, String detail) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Material(
      color: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(
          width: choice == value ? 2 : 1,
          color: choice == value
              ? Theme.of(context).colorScheme.onSurface
              : Theme.of(context).colorScheme.outlineVariant,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('playlist.same.${value.name}'),
        onTap: () => setState(() => choice = value),
        child: Semantics(
          inMutuallyExclusiveGroup: true,
          checked: choice == value,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            child: Row(
              children: [
                RadioMark(choice == value),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        detail,
                        style: TextStyle(
                          fontSize: 13,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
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
    ),
  );
}

/// Makes a playlist again: the one of today beside the new one. True when
/// its songs changed.
Future<bool> showRedoPlaylist(
  BuildContext context, {
  required PlaylistWorkshop workshop,
  required int id,
  required String name,
  required PlaylistRecipe recipe,
}) async {
  final covers = coversOf(context);
  final places = await workshop.store.playlistOccurrences(id);
  if (!context.mounted) return false;
  final result = await showDialog<(List<Track>, PlaylistRecipe)>(
    context: context,
    builder: (_) => covers(
      _RedoDialog(
        workshop: workshop,
        name: name,
        recipe: recipe,
        now: [
          for (final row in places)
            if (row['track_id'] case final String track) track,
        ],
      ),
    ),
  );
  if (result == null || !context.mounted) return false;
  final undo = await workshop.store.replaceSongs(
    {
      id: [for (final t in result.$1) (id: t.id, row: null)],
    },
    recipes: {id: result.$2},
  );
  if (context.mounted) offerReplaced(context, 1, undo);
  return true;
}

class _RedoDialog extends StatefulWidget {
  const _RedoDialog({
    required this.workshop,
    required this.name,
    required this.recipe,
    required this.now,
  });
  final PlaylistWorkshop workshop;
  final String name;
  final PlaylistRecipe recipe;
  final List<String> now;
  @override
  State<_RedoDialog> createState() => _RedoDialogState();
}

class _RedoDialogState extends State<_RedoDialog> {
  late var recipe = widget.recipe;
  CatalogIndex? index;
  List<Track> next = const [];
  final pins = <String>{}, turnedDown = <String>{};
  bool keepFavorites = true, loading = true, failed = false;
  int request = 0;

  @override
  void initState() {
    super.initState();
    unawaited(open());
  }

  @override
  void dispose() {
    request++;
    super.dispose();
  }

  Future<void> open() async {
    try {
      index = await widget.workshop.index();
      await generate();
    } catch (_) {
      if (mounted) {
        setState(() {
          loading = false;
          failed = true;
        });
      }
    }
  }

  Future<void> generate() async {
    final all = index;
    if (all == null || !mounted) return;
    final ticket = ++request;
    setState(() {
        loading = true;
        failed = false;
      });
    bool cancelled() => !mounted || ticket != request;
    void show(WorkshopResult result) {
      if (cancelled()) return;
      setState(() {
        next = result.tracks;
        loading = false;
      });
    }

    try {
      show(
        await widget.workshop.make(
          recipe,
          over: all,
          kept: [
            for (final (i, id) in widget.now.indexed)
              if (all.byId[id] case final track?
                  when pins.contains(id) ||
                      keepFavorites && all.isFavorite(track))
                (i, id),
          ],
          without: turnedDown,
          better: show,
          cancelled: cancelled,
        ),
      );
    } catch (_) {
      if (!cancelled()) {
        setState(() {
          loading = false;
          failed = true;
        });
      }
    }
  }

  void swap(Track track) {
    turnedDown.add(track.id);
    pins.remove(track.id);
    unawaited(generate());
  }

  @override
  Widget build(BuildContext context) {
    final difference = PlaylistDifference(widget.now, [
      for (final t in next) t.id,
    ]);
    final was = widget.now.toSet(), will = {for (final t in next) t.id};
    Widget pill(String text, Tone tone) => TonePill(ui(context, text), tone);
    final today = [
      for (final id in widget.now) ?index?.byId[id],
    ];
    Widget old(int i) => DialogLine(
      picture: dialogCover(today[i], 44),
      pictureSize: 44,
      title: today[i].title,
      detail: today[i].mainArtist,
      end: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!loading && !will.contains(today[i].id)) pill('Sai', coralTone),
          IconButton(
            tooltip: ui(context, 'Manter'),
            onPressed: () {
              setState(
                () => pins.contains(today[i].id)
                    ? pins.remove(today[i].id)
                    : pins.add(today[i].id),
              );
              unawaited(generate());
            },
            icon: MtIcon(
              Icons.push_pin,
              size: 18,
              color: pins.contains(today[i].id)
                  ? Theme.of(context).colorScheme.primary
                  : Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
    Widget made(int i) => DialogLine(
      picture: dialogCover(next[i], 44),
      pictureSize: 44,
      title: next[i].title,
      detail: next[i].mainArtist,
      end: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!was.contains(next[i].id)) pill('Nova', limeTone),
          IconButton(
            tooltip: ui(context, 'Trocar esta música'),
            onPressed: loading ? null : () => swap(next[i]),
            icon: const MtIcon(Icons.autorenew, size: 18),
          ),
        ],
      ),
    );
    Widget title(String text, String detail) => Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
      child: Text.rich(
        TextSpan(
          text: ui(context, text),
          style: displayStyle(22),
          children: [
            TextSpan(
              text: '   $detail',
              style: TextStyle(
                fontFamily: DefaultTextStyle.of(context).style.fontFamily,
                fontSize: 13,
                fontWeight: FontWeight.w400,
                letterSpacing: 0,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
    final counts = uiFormat(
      context,
      '${difference.stay} continuam, ${difference.enter} entram',
      '${difference.stay} stay, ${difference.enter} enter',
    );
    return MtDialog(
      tone: coralTone,
      title: Text(
        uiFormat(context, 'Refazer ${widget.name}', 'Redo ${widget.name}'),
      ),
      content: SizedBox(
        width: 1040,
        height: min(600, MediaQuery.sizeOf(context).height * .7),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 16,
              runSpacing: 8,
              children: [
                if (recipe.from == MadeFrom.period)
                  Text(recipeName(context, recipe, null))
                else
                PickByChoice(
                  value: recipe.by,
                  onChanged: (value) {
                    recipe = recipe.copyWith(by: value);
                    unawaited(generate());
                  },
                ),
                SizedBox(
                  width: 260,
                  child: SettingSwitch(
                    label: 'Manter as favoritas',
                    value: keepFavorites,
                    onChanged: (value) {
                      keepFavorites = value;
                      unawaited(generate());
                    },
                  ),
                ),
              ],
            ),
            SizedBox(
              height: 16,
              child: loading
                  ? const Center(child: LinearProgressIndicator())
                  : null,
            ),
            if (failed)
              const UiText('Não foi possível gerar a playlist.')
            else
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) {
                    final now = [
                      title(
                        'Hoje',
                        uiCount(context, widget.now.length, 'música', 'músicas'),
                      ),
                    ];
                    if (box.maxWidth < 700) {
                      return ListView(
                        children: [
                          title('Nova', counts),
                          for (var i = 0; i < next.length; i++) made(i),
                          const SizedBox(height: 20),
                          ...now,
                          for (var i = 0; i < today.length; i++) old(i),
                        ],
                      );
                    }
                    Widget side(Widget top, int count, Widget Function(int) row) =>
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              top,
                              Expanded(
                                child: ListView.builder(
                                  itemCount: count,
                                  itemBuilder: (_, i) => row(i),
                                ),
                              ),
                            ],
                          ),
                        );
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        side(now.single, today.length, old),
                        const SizedBox(width: 16),
                        VerticalDivider(
                          width: 1,
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
                        const SizedBox(width: 16),
                        side(title('Nova', counts), next.length, made),
                      ],
                    );
                  },
                ),
              ),
          ],
        ),
      ),
      actions: [
        OutlinedButton.icon(
          onPressed: loading ? null : generate,
          icon: const MtIcon(Icons.autorenew, size: 18),
          label: const UiText('Gerar de novo'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const UiText('Cancelar'),
        ),
        FilledButton(
          key: const ValueKey('playlist.redo.replace'),
          onPressed: loading || next.isEmpty || difference.none
              ? null
              : () async {
                  final list = List.of(next);
                  if (await confirmReplacement(
                        context,
                        widget.name,
                        difference,
                      ) &&
                      context.mounted) {
                    Navigator.pop(context, (list, recipe));
                  }
                },
          child: const UiText('Substituir'),
        ),
      ],
    );
  }
}

/// A playlist that can be made again.
typedef RedoItem = ({int id, String name, PlaylistRecipe recipe});

/// Makes several again, with the difference of each one before anything
/// changes. True when some changed.
Future<bool> showRedoSeveral(
  BuildContext context, {
  required PlaylistWorkshop workshop,
  required List<RedoItem> items,
  required Widget Function(int id) picture,
}) async {
  final result = await showDialog<Map<int, (List<String>, PlaylistRecipe)>>(
    context: context,
    builder: (_) =>
        _RedoSeveralDialog(workshop: workshop, items: items, picture: picture),
  );
  if (result == null || result.isEmpty || !context.mounted) return false;
  final undo = await workshop.store.replaceSongs(
    {
      for (final MapEntry(:key, :value) in result.entries)
        key: [for (final id in value.$1) (id: id, row: null)],
    },
    recipes: {
      for (final MapEntry(:key, :value) in result.entries) key: value.$2,
    },
  );
  if (context.mounted) offerReplaced(context, result.length, undo);
  return true;
}

class _RedoSeveralDialog extends StatefulWidget {
  const _RedoSeveralDialog({
    required this.workshop,
    required this.items,
    required this.picture,
  });
  final PlaylistWorkshop workshop;
  final List<RedoItem> items;
  final Widget Function(int id) picture;
  @override
  State<_RedoSeveralDialog> createState() => _RedoSeveralDialogState();
}

class _RedoSeveralDialogState extends State<_RedoSeveralDialog> {
  var by = PickBy.popular;
  bool keepFavorites = true;
  late final chosen = {for (final item in widget.items) item.id};
  final made = <int, (List<String>, PlaylistDifference)>{};
  final now = <int, List<String>>{};
  CatalogIndex? index;
  int request = 0;

  @override
  void initState() {
    super.initState();
    unawaited(generate());
  }

  @override
  void dispose() {
    request++;
    super.dispose();
  }

  /// One after the other, so that a hundred of them do not hold anything.
  Future<void> generate() async {
    final ticket = ++request;
    if (mounted) setState(made.clear);
    try {
      final all = index ??= await widget.workshop.index();
      for (final item in widget.items) {
        if (!mounted || ticket != request) return;
        final ids = now[item.id] ??= await widget.workshop.store
            .playlistTrackIds(item.id);
        final result = await widget.workshop.make(
          item.recipe.copyWith(by: by),
          over: all,
          kept: [
            if (keepFavorites)
              for (final (i, id) in ids.indexed)
                if (all.byId[id] case final track? when all.isFavorite(track))
                  (i, id),
          ],
        );
        if (!mounted || ticket != request) return;
        final next = [for (final t in result.tracks) t.id];
        setState(() => made[item.id] = (next, PlaylistDifference(ids, next)));
      }
    } catch (_) {
      if (mounted && ticket == request) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          Notice.error(
            content: const UiText('Não foi possível gerar a playlist.'),
          ),
        );
      }
    }
  }

  Map<int, (List<String>, PlaylistRecipe)> get result => {
    for (final item in widget.items)
      if (chosen.contains(item.id))
        if (made[item.id] case (final ids, final difference)
            when ids.isNotEmpty && !difference.none)
          item.id: (ids, item.recipe.copyWith(by: by)),
  };

  Future<void> replace() async {
    final changes = result;
    var enter = 0, leave = 0;
    for (final id in changes.keys) {
      enter += made[id]!.$2.enter;
      leave += made[id]!.$2.leave;
    }
    final agreed = await showDialog<bool>(
      context: context,
      builder: (context) => MtDialog(
        tone: coralTone,
        title: Text(
          changes.length == 1
              ? ui(context, 'Substituir esta playlist?')
              : uiFormat(
                  context,
                  'Substituir ${changes.length} playlists?',
                  'Replace ${changes.length} playlists?',
                ),
        ),
        detail: Text(
          uiFormat(
            context,
            '$enter músicas entram e $leave saem',
            '$enter songs enter and $leave leave',
          ),
        ),
        content: SizedBox(
          width: 520,
          child: Wrap(
            spacing: 14,
            runSpacing: 14,
            children: [
              for (final item in widget.items)
                if (changes.containsKey(item.id))
                  SizedBox(
                    width: 96,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox.square(
                          dimension: 96,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(18),
                            child: widget.picture(item.id),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          item.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
            ].take(12).toList(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const UiText('Cancelar'),
          ),
          FilledButton(
            key: const ValueKey('playlists.redo.confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const UiText('Substituir'),
          ),
        ],
      ),
    );
    if (agreed == true && mounted) Navigator.pop(context, changes);
  }

  @override
  Widget build(BuildContext context) {
    final ready = made.length == widget.items.length;
    final count = result.length;
    return MtDialog(
      tone: violetTone,
      title: const UiText('Refazer mixes e rádios'),
      detail: Text(
        uiCount(context, widget.items.length, 'playlist', 'playlists'),
      ),
      content: SizedBox(
        width: 780,
        height: min(560, MediaQuery.sizeOf(context).height * .66),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: PickByChoice(
                value: by,
                onChanged: (value) {
                  by = value;
                  unawaited(generate());
                },
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 3,
              child: ready
                  ? null
                  : LinearProgressIndicator(
                      value: made.length / max(1, widget.items.length),
                    ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: widget.items.length,
                itemBuilder: (_, i) => row(widget.items[i]),
              ),
            ),
            SettingSwitch(
              label: 'Manter as favoritas',
              value: keepFavorites,
              onChanged: (value) {
                keepFavorites = value;
                unawaited(generate());
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const UiText('Cancelar'),
        ),
        FilledButton(
          key: const ValueKey('playlists.redo.replace'),
          onPressed: !ready || count == 0 ? null : replace,
          child: Text(
            uiFormat(
              context,
              count == 1 ? 'Substituir 1 playlist' : 'Substituir $count playlists',
              count == 1 ? 'Replace 1 playlist' : 'Replace $count playlists',
            ),
          ),
        ),
      ],
    );
  }

  Widget row(RedoItem item) {
    final difference = made[item.id]?.$2;
    void toggle() => setState(
      () => chosen.contains(item.id)
          ? chosen.remove(item.id)
          : chosen.add(item.id),
    );
    return Row(
      children: [
        Checkbox(
          value: chosen.contains(item.id),
          onChanged: (_) => toggle(),
        ),
        Expanded(
          child: DialogLine(
            picture: widget.picture(item.id),
            title: item.name,
            detail: uiCount(
              context,
              now[item.id]?.length ?? item.recipe.count,
              'música',
              'músicas',
            ),
            onTap: toggle,
            end: difference == null
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(
                    uiFormat(
                      context,
                      '${difference.stay} continuam · ${difference.enter} entram',
                      '${difference.stay} stay · ${difference.enter} enter',
                    ),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
          ),
        ),
      ],
    );
  }
}

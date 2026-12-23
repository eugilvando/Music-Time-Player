import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../domain/track.dart';
import '../infrastructure/brainz.dart';
import '../infrastructure/lastfm.dart';
import '../library/catalog.dart';
import '../library/listening_insights.dart';
import '../library/year_review.dart';
import '../library/year_reviews.dart';
import '../settings/app_settings.dart';
import 'artist_portrait.dart';
import 'cover_scope.dart';
import 'design_icon.dart';
import 'design_tokens.dart';
import 'ui_language.dart';
import 'vivid.dart';
import 'vivid_dialog.dart';
import 'vivid_rows.dart';
import 'year_image.dart';
import 'year_playlist.dart';
import 'year_ring.dart';

/// The songs of the library a year talks about.
class _Shelf {
  _Shelf(this.review, List<Track> library)
    : byId = {for (final track in library) track.id: track};
  final YearReview review;
  final Map<String, Track> byId;

  Track? of(YearRank? row) => row == null ? null : byId[row.id];

  /// The picture of the year: the album heard the most.
  late final face =
      of(review.albums.firstOrNull) ?? of(review.tracks.firstOrNull);

  List<Track> songs(Iterable<YearRank?> rows) => [
    for (final row in rows) ?of(row),
  ];

  late final _byArtist = () {
    final wanted = {
      for (final row in review.artists.take(1)) searchKey(row.title),
    };
    return [
      for (final track in byId.values)
        if (wanted.contains(searchKey(track.mainArtist)) ||
            track.creditedArtists.any((name) => wanted.contains(searchKey(name))))
          track,
    ];
  }();

  /// Everything by the artist of the year, what was heard the most first.
  List<Track> get artist {
    final order = {
      for (final (i, row) in review.tracks.indexed)
        if (row.id.isNotEmpty) row.id: i,
    };
    return _byArtist.toList()..sort(
      (a, b) => (order[a.id] ?? 1 << 30).compareTo(order[b.id] ?? 1 << 30),
    );
  }

  /// The album of the year in its own order.
  List<Track> get album {
    final sample = of(review.albums.firstOrNull);
    if (sample == null) return const [];
    return [
      for (final track in byId.values)
        if (searchKey(track.album) == searchKey(sample.album) &&
            searchKey(track.mainArtist) == searchKey(sample.mainArtist))
          track,
    ]..sort((a, b) {
      final disc = (a.discNumber ?? 1).compareTo(b.discNumber ?? 1);
      return disc != 0
          ? disc
          : (a.trackNumber ?? 0).compareTo(b.trackNumber ?? 0);
    });
  }
}

/// The way into the year, over the statistics. Only when there is a year.
class YearEntry extends StatefulWidget {
  const YearEntry({
    super.key,
    required this.repository,
    required this.user,
    required this.catalog,
    required this.revision,
    required this.onOpen,
  });
  final ListeningInsightsRepository repository;
  final String user;
  final List<Track> catalog;
  final int revision;
  final ValueChanged<int> onOpen;
  @override
  State<YearEntry> createState() => _YearEntryState();
}

class _YearEntryState extends State<YearEntry> {
  int? year;
  _Shelf? shelf;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(YearEntry old) {
    super.didUpdateWidget(old);
    if (old.revision != widget.revision || old.user != widget.user) load();
  }

  Future<void> load() async {
    final reviews = YearReviews(widget.repository);
    final now = DateTime.now(), user = widget.user;
    try {
      // In January the year that ended is still the one to see.
      for (final each in [now.year, if (now.month == 1) now.year - 1]) {
        if (!await reviews.complete(user, each)) {
          // Not read yet: the page asks the service for it.
          if (mounted) setState(() => year = each);
          return;
        }
        final found = await reviews.read(
          user,
          each,
          widget.catalog,
          revision: widget.revision,
        );
        if (!mounted || user != widget.user) return;
        if (found == null || !found.enough) continue;
        setState(() {
          year = each;
          shelf = _Shelf(found, widget.catalog);
        });
        return;
      }
    } catch (_) {
      // Without it the statistics are complete all the same.
    }
  }

  @override
  Widget build(BuildContext context) {
    final year = this.year;
    if (year == null) return const SizedBox.shrink();
    final review = shelf?.review, tone = accentTone(context);
    String t(String pt, String en) => uiFormat(context, pt, en);
    final news = review?.discoveries.length ?? 0;
    final about = review == null
        ? t(
            'As horas, os artistas e a música de cada mês',
            'The hours, the artists and the song of each month',
          )
        : news > 0
        ? t(
            '${thousands(context, review.hours)} h, ${news == 1 ? '1 artista novo' : '$news artistas novos'} e a música de cada mês',
            '${thousands(context, review.hours)} h, ${news == 1 ? '1 new artist' : '$news new artists'} and the song of each month',
          )
        : t(
            '${thousands(context, review.hours)} h, ${review.differentArtists} artistas e a música de cada mês',
            '${thousands(context, review.hours)} h, ${review.differentArtists} artists and the song of each month',
          );
    return LayoutBuilder(
      builder: (context, box) {
        final roomy = box.maxWidth >= 860;
        return Container(
          height: 196 * letterGrowth(context) + 20,
          padding: const EdgeInsets.only(bottom: 20),
          child: VividCard(
            key: const ValueKey('insights.year'),
            tone: tone,
            radius: 40,
            onTap: () => widget.onOpen(year),
            art: [
              if (roomy)
                Positioned(
                  right: 210,
                  top: -72,
                  child: YearRing(
                    size: 340,
                    months: review?.months ?? List.filled(12, Duration.zero),
                    tone: tone,
                    face: shelf?.face,
                    letters: false,
                  ),
                ),
            ],
            action: Positioned(
              right: 36,
              top: roomy ? 0 : null,
              bottom: roomy ? 0 : 24,
              child: Center(
                child: solidButton(
                  key: const ValueKey('insights.year.open'),
                  label: t('Ver o ano', 'See the year'),
                  back: tone.ink,
                  ink: tone.paper,
                  onPressed: () => widget.onOpen(year),
                ),
              ),
            ),
            children: [
              Positioned(
                left: 38,
                right: roomy ? 560 : 38,
                top: 34,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$year',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: tone.ink,
                      ),
                    ),
                    const SizedBox(height: 8),
                    CardHeading(
                      t('Seu ano em música', 'Your year in music'),
                      tone: tone,
                      size: roomy ? 50 : 34,
                      maxLines: 1,
                      detailSize: 16,
                      detail: about,
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Everything heard in a year.
class YearPage extends StatefulWidget {
  const YearPage({
    super.key,
    required this.repository,
    required this.user,
    required this.sourceLabel,
    required this.settings,
    required this.catalog,
    required this.revision,
    required this.offline,
    required this.year,
    required this.onYear,
    required this.onBack,
    required this.onPlay,
    required this.onOpen,
    required this.onSaved,
  });
  final ListeningInsightsRepository repository;
  final String user, sourceLabel;
  final AppSettings settings;
  final List<Track> catalog;
  final int revision, year;
  final bool offline;
  final ValueChanged<int> onYear;
  final VoidCallback onBack, onSaved;
  final Future<void> Function(List<Track>, int, String) onPlay;
  final void Function(String, CatalogGroup) onOpen;
  @override
  State<YearPage> createState() => _YearPageState();
}

class _YearPageState extends State<YearPage> {
  late final reviews = YearReviews(widget.repository);
  late List<int> years = [widget.year];
  _Shelf? shelf;
  ListeningRequest? request;
  bool loading = true;
  int? percent;
  String? error;

  String t(String pt, String en) => uiFormat(context, pt, en);

  @override
  void initState() {
    super.initState();
    load();
    listYears();
  }

  @override
  void didUpdateWidget(YearPage old) {
    super.didUpdateWidget(old);
    if (old.year != widget.year) {
      shelf = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) load();
      });
    } else if (old.revision != widget.revision) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) load();
      });
    }
  }

  @override
  void dispose() {
    request?.cancelled = true;
    super.dispose();
  }

  Future<void> listYears() async {
    try {
      final found = await reviews.years(widget.user);
      if (!mounted) return;
      setState(() => years = _with(found));
      if (reviews.local || widget.offline) return;
      final first = await reviews.firstYear(widget.user, ListeningRequest());
      if (!mounted || first == null) return;
      final last = DateTime.now().year;
      if (first < 2000 || first > last) return;
      setState(
        () => years = _with([for (var y = last; y >= first; y--) y]),
      );
    } catch (_) {
      // The years already listed are enough.
    }
  }

  List<int> _with(List<int> found) =>
      {...found, widget.year}.toList()..sort((a, b) => b - a);

  Future<void> load() async {
    request?.cancelled = true;
    final token = request = ListeningRequest();
    final year = widget.year, user = widget.user;
    bool current() => mounted && !token.cancelled;
    setState(() {
      loading = true;
      percent = null;
      error = null;
    });
    Future<void> show() async {
      final found = await reviews.read(
        user,
        year,
        widget.catalog,
        revision: widget.revision,
      );
      if (!current()) return;
      setState(
        () => shelf = found == null ? null : _Shelf(found, widget.catalog),
      );
    }

    try {
      if (widget.offline || await reviews.complete(user, year)) await show();
      if (!current()) return;
      if (!reviews.local && !widget.offline) {
        await reviews.update(
          user,
          year,
          token,
          onProgress: (value) {
            if (current() && value != percent) {
              setState(() => percent = value.clamp(0, 100));
            }
          },
        );
        await show();
      }
    } on ListeningCancelled {
      return;
    } catch (exception) {
      if (!current()) return;
      try {
        await show();
      } catch (_) {
        // What went wrong is said below.
      }
      if (!current()) return;
      setState(
        () => error = exception is ListenBrainzConnectionFailure
            ? exception.message
            : exception is LastFmProRequired
            ? t(
                'Conta Last.fm grátis: só o que já foi lido é exibido.',
                'Free Last.fm account: only what was already read is shown.',
              )
            : t(
                'Não foi possível atualizar com ${widget.sourceLabel}.',
                'Could not update from ${widget.sourceLabel}.',
              ),
      );
    }
    if (current()) setState(() => loading = false);
  }

  /// The covers also inside the dialogs, which open over the page.
  Widget scoped(CatalogCoverScope? scope, Widget child) => scope == null
      ? child
      : CatalogCoverScope(
          cache: scope.cache,
          revision: scope.revision,
          child: child,
        );

  Future<void> saveImage(_Shelf shelf) async {
    final scope = context
        .getInheritedWidgetOfExactType<CatalogCoverScope>();
    final messenger = ScaffoldMessenger.maybeOf(context);
    final done = t('Imagem salva', 'Image saved');
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => scoped(
        scope,
        YearImageDialog(
          review: shelf.review,
          byId: shelf.byId,
          face: shelf.face,
        ),
      ),
    );
    if (saved == true) messenger?.showSnackBar(Notice(content: Text(done)));
  }

  Future<void> createPlaylist(_Shelf shelf) async {
    final scope = context
        .getInheritedWidgetOfExactType<CatalogCoverScope>();
    final messenger = ScaffoldMessenger.maybeOf(context);
    final english = t('', 'en') == 'en';
    final name = await showDialog<String>(
      context: context,
      builder: (_) => scoped(
        scope,
        YearPlaylistDialog(
          review: shelf.review,
          byId: shelf.byId,
          store: widget.repository.store,
        ),
      ),
    );
    if (name == null) return;
    widget.onSaved();
    messenger?.showSnackBar(
      Notice(
        content: Text(
          english ? 'Playlist "$name" created' : 'Playlist "$name" criada',
        ),
      ),
    );
  }

  Widget caption(String text, Color ink) => Text(
    text,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: ink),
  );

  Widget heading(_Shelf? shelf) {
    final colors = Theme.of(context).colorScheme;
    final title = FittedTitle(
      t('Seu ano em música', 'Your year in music'),
      maxLines: 1,
      minSize: 30,
      style: displayStyle(60, color: colors.onSurface, height: 1.1),
    );
    // The latest years, and the open one; the others are in a menu.
    final near = years.length <= 4
        ? years
        : years
              .where(
                (year) =>
                    years.indexOf(year) < 3 || year == widget.year,
              )
              .toList();
    final far = [
      for (final year in years)
        if (!near.contains(year)) year,
    ];
    final controls = Wrap(
      spacing: 10,
      runSpacing: 10,
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (years.length > 1) ...[
          MtSegments<int>(
            keyPrefix: 'year.pick',
            value: widget.year,
            items: {for (final year in near) year: '$year'},
            onChanged: widget.onYear,
          ),
          if (far.isNotEmpty)
            PopupMenuButton<int>(
              key: const ValueKey('year.more'),
              tooltip: t('Outros anos', 'Other years'),
              onSelected: widget.onYear,
              icon: const MtIcon(Icons.expand_more, size: 20),
              itemBuilder: (_) => [
                for (final year in far)
                  PopupMenuItem(value: year, child: Text('$year')),
              ],
            ),
          const SizedBox(width: 6),
        ],
        OutlinedButton.icon(
          key: const ValueKey('year.playlist'),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 48),
            padding: const EdgeInsets.symmetric(horizontal: 22),
            shape: const StadiumBorder(),
            foregroundColor: colors.onSurface,
            side: BorderSide(color: colors.onSurface.withValues(alpha: .22)),
          ),
          onPressed: shelf == null ? null : () => createPlaylist(shelf),
          icon: const MtIcon(Icons.playlist_add, size: 18),
          label: const UiText('Criar playlist'),
        ),
        PlayPill(
          key: const ValueKey('year.image'),
          label: t('Salvar imagem', 'Save image'),
          icon: Icons.image_outlined,
          onPressed: shelf == null ? null : () => saveImage(shelf),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, box) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextButton.icon(
            key: const ValueKey('year.back'),
            style: TextButton.styleFrom(
              foregroundColor: colors.onSurface,
              padding: const EdgeInsets.fromLTRB(0, 8, 14, 8),
            ),
            onPressed: widget.onBack,
            icon: const MtIcon(Icons.arrow_back, size: 19),
            label: Text(t('Estatísticas', 'Statistics')),
          ),
          const SizedBox(height: 4),
          if (box.maxWidth < 1120)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [title, const SizedBox(height: 16), controls],
            )
          else
            Row(
              children: [
                Expanded(child: title),
                const SizedBox(width: 24),
                controls,
              ],
            ),
        ],
      ),
    );
  }

  Widget hero(_Shelf shelf) {
    final review = shelf.review, tone = accentTone(context);
    final days = review.listened.inHours ~/ 24, growth = review.growth;
    final now = DateTime.now();
    final open = review.year == now.year;
    final change = growth == null ? 0 : (growth.abs() * 100).round();
    final before = open
        ? t(
            'no mesmo período de ${review.year - 1}',
            'in the same period of ${review.year - 1}',
          )
        : t('em ${review.year - 1}', 'in ${review.year - 1}');
    final words = [
      days == 0
          ? t('de música.', 'of music.')
          : days == 1
          ? t('de música, um dia inteiro.', 'of music, a whole day.')
          : t('de música, $days dias inteiros.', 'of music, $days whole days.'),
      if (growth != null)
        change == 0
            ? t('O mesmo que $before.', 'The same as $before.')
            : growth > 0
            ? t('$change% a mais que $before.', '$change% more than $before.')
            : t(
                '$change% a menos que $before.',
                '$change% less than $before.',
              ),
    ];
    return VividCard(
      key: const ValueKey('year.hours'),
      tone: tone,
      radius: 40,
      children: [
        Positioned.fill(
          child: LayoutBuilder(
            builder: (context, box) {
              final ring = math.min(box.maxHeight - 40, box.maxWidth * .46);
              final shown = box.maxWidth >= 560;
              return Stack(
                children: [
                  if (shown)
                    Positioned(
                      right: 26,
                      top: (box.maxHeight - ring) / 2,
                      child: YearRing(
                        size: ring,
                        months: review.months,
                        tone: tone,
                        face: shelf.face,
                      ),
                    ),
                  Positioned(
                    left: 40,
                    top: 36,
                    bottom: 36,
                    width: box.maxWidth - 80 - (shown ? ring + 6 : 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        caption(
                          t(
                            '${yearDay(context, review.from)} a ${yearDay(context, review.until)}',
                            '${yearDay(context, review.from)} to ${yearDay(context, review.until)}',
                          ),
                          tone.ink,
                        ),
                        const SizedBox(height: 14),
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: BigNumber(
                              '${thousands(context, review.hours)} h',
                              148,
                              tone.ink,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          words.join('\n'),
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 18,
                            height: 1.4,
                            fontWeight: FontWeight.w500,
                            color: tone.ink,
                          ),
                        ),
                        const SizedBox(height: 22),
                        Wrap(
                          spacing: 14,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                color: tone.ink,
                                borderRadius: BorderRadius.circular(22),
                              ),
                              child: Text(
                                '${thousands(context, review.plays)} ${review.plays == 1 ? t('reprodução', 'play') : t('reproduções', 'plays')}',
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                  color: tone.paper,
                                ),
                              ),
                            ),
                            if (review.estimated)
                              Text(
                                t('horas estimadas', 'estimated hours'),
                                style: TextStyle(
                                  fontSize: 14,
                                  color: tone.ink,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget artist(_Shelf shelf) {
    final top = shelf.review.artists.first, songs = shelf.artist;
    const tone = violetTone;
    return VividCard(
      key: const ValueKey('year.artist'),
      tone: tone,
      radius: 40,
      onTap: songs.isEmpty
          ? null
          : () => widget.onOpen(
              'artists',
              CatalogGroup('insights:artist:${top.title}', top.title, songs),
            ),
      art: [
        Positioned.fill(
          child: LayoutBuilder(
            builder: (context, box) {
              final side = math.min(box.maxWidth * .87, 400.0);
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: (box.maxWidth - side) / 2,
                    bottom: -side * .25,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: tone.ghost,
                        shape: BoxShape.circle,
                      ),
                      child: SizedBox.square(
                        dimension: side,
                        child: Center(
                          child: SizedBox.square(
                            dimension: side * .63,
                            child: ArtistPortrait(
                              artist: top.title,
                              fallbackTrack: shelf.of(top),
                              enabled: widget.settings.visualBool(
                                'artist_photos',
                              ),
                              cachedOnly: widget.offline,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
      action: songs.isEmpty
          ? null
          : Positioned(
              right: 26,
              bottom: 26,
              child: PlayDot(
                key: const ValueKey('year.artist.play'),
                tooltip: 'Reproduzir',
                size: 60,
                onPressed: () => widget.onPlay(songs, 0, top.title),
              ),
            ),
      children: [
        Positioned(
          left: 34,
          right: 28,
          top: 32,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              caption(t('Artista do ano', 'Artist of the year'), tone.ink),
              const SizedBox(height: 8),
              CardHeading(
                top.title,
                tone: tone,
                size: 46,
                maxLines: 2,
                detailSize: 15,
                detail:
                    '${thousands(context, top.plays)} ${t('reproduções', 'plays')}',
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget panelHeading(String title, String action, String key, VoidCallback? go) =>
      Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: displayStyle(
                  25,
                  color: Theme.of(context).colorScheme.onSurface,
                  height: 1.15,
                ),
              ),
            ),
          ),
          TextButton(
            key: ValueKey(key),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.fromLTRB(12, 8, 0, 8),
            ),
            onPressed: go,
            child: Text(action),
          ),
        ],
      );

  Widget songs(_Shelf shelf) {
    final rows = shelf.review.tracks.take(5).toList();
    final colors = Theme.of(context).colorScheme;
    final all = shelf.songs(shelf.review.tracks);
    final name = t(
      'Músicas de ${widget.year}',
      'Songs of ${widget.year}',
    );
    return PaperPanel(
      padding: const EdgeInsets.fromLTRB(32, 22, 32, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          panelHeading(
            t('Músicas do ano', 'Songs of the year'),
            t('Ver todas', 'See all'),
            'year.songs.all',
            all.isEmpty
                ? null
                : () => widget.onOpen(
                    'songs',
                    CatalogGroup('insights:year:${widget.year}', name, all),
                  ),
          ),
          const SizedBox(height: 4),
          for (final (i, row) in rows.indexed)
            RankRow(
              position: i + 1,
              picture: ToneCover(shelf.of(row), 52),
              title: row.title,
              detail: row.artist,
              value: row.plays,
              most: rows.first.plays,
              compare: rows.first.plays != rows.last.plays,
              ink: colors.onSurface,
              bar: colors.primary,
              onTap: shelf.of(row) == null
                  ? null
                  : () => widget.onPlay(
                      all,
                      all.indexOf(shelf.of(row)!),
                      name,
                    ),
            ),
        ],
      ),
    );
  }

  Widget album(_Shelf shelf) {
    final top = shelf.review.albums.firstOrNull, songs = shelf.album;
    const tone = amberTone;
    return VividCard(
      key: const ValueKey('year.album'),
      tone: tone,
      onTap: songs.isEmpty
          ? null
          : () => widget.onOpen(
              'albums',
              CatalogGroup('insights:album:${top!.title}', top.title, songs),
            ),
      art: [
        Positioned.fill(
          child: LayoutBuilder(
            builder: (context, box) {
              final side = math.min(box.maxWidth * .66, 236.0);
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: (box.maxWidth - side) / 2,
                    bottom: -side * .16,
                    child: Transform.rotate(
                      angle: -6 * math.pi / 180,
                      child: DecoratedBox(
                        decoration: const BoxDecoration(
                          boxShadow: [
                            BoxShadow(
                              color: Color(0x592e1d02),
                              blurRadius: 44,
                              offset: Offset(0, 20),
                            ),
                          ],
                        ),
                        child: ToneCover(shelf.of(top), side, radius: 22),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
      action: songs.isEmpty
          ? null
          : Positioned(
              right: 20,
              bottom: 20,
              child: PlayDot(
                tooltip: 'Reproduzir',
                onPressed: () => widget.onPlay(songs, 0, top!.title),
              ),
            ),
      children: [
        Positioned(
          left: 28,
          right: 24,
          top: 28,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              caption(t('Álbum do ano', 'Album of the year'), tone.ink),
              const SizedBox(height: 8),
              CardHeading(
                top?.title ?? '—',
                tone: tone,
                size: 34,
                maxLines: 2,
                detailSize: 14.5,
                detail: top == null
                    ? null
                    : '${top.artist} · ${thousands(context, top.plays)} ${t('reproduções', 'plays')}',
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget discoveries(_Shelf shelf) {
    final review = shelf.review, news = review.discoveries;
    const tone = limeTone;
    final known = review.newTo == NewTo.nothing;
    final faces = known ? review.artists : news;
    final many = known ? review.differentArtists : news.length;
    return VividCard(
      key: const ValueKey('year.discoveries'),
      tone: tone,
      children: [
        Positioned(
          left: 28,
          right: 22,
          top: 28,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              caption(
                known
                    ? t('Artistas', 'Artists')
                    : t('Descobertas', 'Discoveries'),
                tone.ink,
              ),
              const SizedBox(height: 4),
              BigNumber(thousands(context, many), 84, tone.ink),
              const SizedBox(height: 8),
              Text(
                known
                    ? t('diferentes no ano', 'different in the year')
                    : review.newTo == NewTo.ever
                    ? t(
                        'artistas que você ouviu pela primeira vez',
                        'artists you heard for the first time',
                      )
                    : t(
                        'artistas que não tocaram em ${review.year - 1}',
                        'artists that did not play in ${review.year - 1}',
                      ),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 15, height: 1.4, color: tone.ink),
              ),
            ],
          ),
        ),
        Positioned(
          left: 28,
          bottom: 28,
          child: ExcludeSemantics(
            child: SizedBox(
              width: 76 + 56.0 * 2,
              height: 76,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  for (final (i, row) in faces.take(3).indexed)
                    Positioned(
                      left: i * 56,
                      child: Container(
                        width: 76,
                        height: 76,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(color: tone.paper, spreadRadius: 5),
                          ],
                        ),
                        child: ArtistPortrait(
                          artist: row.artist,
                          fallbackTrack: shelf.of(row),
                          enabled: widget.settings.visualBool('artist_photos'),
                          cachedOnly: widget.offline,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget months(_Shelf shelf) {
    final review = shelf.review;
    final colors = Theme.of(context).colorScheme;
    final songs = shelf.songs(review.monthTracks);
    final name = t(
      'A música de cada mês de ${review.year}',
      'The song of each month of ${review.year}',
    );
    var top = 0;
    for (var i = 1; i < 12; i++) {
      if (review.months[i] > review.months[top]) top = i;
    }
    final most = math.max(1, review.months[top].inSeconds);
    Widget month(int i, double width) {
      final time = review.months[i], row = review.monthTracks[i];
      final track = shelf.of(row), best = i == top;
      final height = 34 + 78 * time.inSeconds / most;
      return SizedBox(
        width: width,
        child: InkWell(
          key: ValueKey('year.month.$i'),
          borderRadius: BorderRadius.circular(18),
          onTap: track == null
              ? null
              : () => widget.onPlay(songs, songs.indexOf(track), name),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 116,
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: time == Duration.zero
                      ? Container(
                          height: 5,
                          decoration: BoxDecoration(
                            color: colors.outlineVariant,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        )
                      : Container(
                          width: width,
                          height: height,
                          alignment: Alignment.topCenter,
                          padding: const EdgeInsets.only(top: 9),
                          decoration: BoxDecoration(
                            color: best
                                ? colors.primary
                                : colors.onSurface.withValues(alpha: .15),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            time.inHours == 0
                                ? '${math.max(1, time.inMinutes)} min'
                                : '${time.inHours} h',
                            textScaler: TextScaler.noScaling,
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.2,
                              fontWeight: FontWeight.w700,
                              color: best
                                  ? onAccentColor(colors.primary)
                                  : colors.onSurface,
                            ),
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 10),
              if (row == null)
                SizedBox.square(
                  dimension: width,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: colors.outlineVariant),
                    ),
                  ),
                )
              else
                ToneCover(track, width, radius: 18),
              const SizedBox(height: 9),
              Text(
                yearMonth(context, i),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: colors.onSurface,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                row?.title ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return PaperPanel(
      padding: const EdgeInsets.fromLTRB(32, 22, 32, 26),
      child: Column(
        key: const ValueKey('year.months'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          panelHeading(
            t('A música de cada mês', 'The song of each month'),
            songs.length < 2
                ? t('Tocar', 'Play')
                : t('Tocar as ${songs.length}', 'Play all ${songs.length}'),
            'year.months.play',
            songs.isEmpty ? null : () => widget.onPlay(songs, 0, name),
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, box) {
              const gap = 15.0;
              final width = math.max(76.0, (box.maxWidth - gap * 11) / 12);
              final row = Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: gap,
                children: [for (var i = 0; i < 12; i++) month(i, width)],
              );
              return width * 12 + gap * 11 <= box.maxWidth + .5
                  ? row
                  : SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: row,
                    );
            },
          ),
        ],
      ),
    );
  }

  Widget fact(Tone tone, String name, String value, String detail) => VividCard(
    tone: tone,
    children: [
      Positioned(
        left: 26,
        right: 20,
        top: 24,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            caption(name, tone.ink),
            const SizedBox(height: 10),
            BigNumber(value, 46, tone.ink),
            const SizedBox(height: 8),
            Text(
              detail,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 14.5, color: tone.ink),
            ),
          ],
        ),
      ),
    ],
  );

  List<Widget> facts(YearReview review) => [
      if (review.bestDay case final day?)
        fact(
          blueTone,
          t('Dia com mais música', 'Day with the most music'),
          yearDay(context, day),
          yearTime(review.bestDayListened),
        ),
      if (review.streakFrom case final from?)
        fact(
          tealTone,
          t('Maior sequência', 'Longest streak'),
          review.streak == 1
              ? t('1 dia', '1 day')
              : t('${review.streak} dias', '${review.streak} days'),
          review.streak == 1
              ? yearDay(context, from)
              : yearSpan(context, from, review.streakUntil!),
        ),
      if (review.genre.isNotEmpty)
        fact(
          roseTone,
          t('Gênero do ano', 'Genre of the year'),
          review.genre,
          t(
            '${wholePercent(review.genreShare)}% do que tocou',
            '${wholePercent(review.genreShare)}% of what played',
          ),
        ),
      fact(
        nightTone(context),
        t('Músicas diferentes', 'Different songs'),
        thousands(context, review.differentTracks),
        review.differentArtists == 1
            ? t('de 1 artista', 'by 1 artist')
            : t(
                'de ${thousands(context, review.differentArtists)} artistas',
                'by ${thousands(context, review.differentArtists)} artists',
              ),
      ),
  ];

  Widget cards(_Shelf shelf) => LayoutBuilder(
    builder: (context, box) {
      final grow = letterGrowth(context), width = box.maxWidth;
      Widget row(double height, List<(int, Widget)> cells) => SizedBox(
        height: height * grow,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 20,
          children: [
            for (final (share, cell) in cells)
              Expanded(flex: share, child: cell),
          ],
        ),
      );
      final wide = width >= 1080, middle = width >= 640;
      final tiles = facts(shelf.review);
      final columns = math.min(tiles.length, wide ? 4 : (middle ? 2 : 1));
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 20,
        children: [
          if (wide) ...[
            row(440, [(884, hero(shelf)), (440, artist(shelf))]),
            row(436, [
              (662, songs(shelf)),
              (331, album(shelf)),
              (311, discoveries(shelf)),
            ]),
          ] else ...[
            row(middle ? 420 : 400, [(1, hero(shelf))]),
            if (middle)
              row(400, [(1, artist(shelf)), (1, album(shelf))])
            else ...[
              row(400, [(1, artist(shelf))]),
              row(400, [(1, album(shelf))]),
            ],
            songs(shelf),
            row(320, [(1, discoveries(shelf))]),
          ],
          months(shelf),
          VividGrid(
            columns: columns,
            row: 184,
            places: flowPlaces(columns, List.filled(tiles.length, 1)),
            children: tiles,
          ),
        ],
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final shelf = this.shelf;
    final colors = Theme.of(context).colorScheme;
    final muted = TextStyle(fontSize: 13, color: colors.onSurfaceVariant);
    return SingleChildScrollView(
      key: PageStorageKey('year.scroll.${widget.year}'),
      padding: dockPadding(context, const EdgeInsets.fromLTRB(24, 12, 24, 24)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          heading(shelf),
          if (loading && !reviews.local && !widget.offline && shelf == null) ...[
            const SizedBox(height: 20),
            LinearProgressIndicator(
              value: percent == null ? null : percent! / 100,
            ),
            const SizedBox(height: 8),
            Text(
              '${t('Lendo ${widget.year} de ${widget.sourceLabel}', 'Reading ${widget.year} from ${widget.sourceLabel}')}${percent == null ? '…' : ' · $percent%'}',
              style: muted,
            ),
          ],
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(error!, style: TextStyle(color: colors.error)),
            ),
          const SizedBox(height: 24),
          if (shelf != null)
            cards(shelf)
          else if (!loading)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 60),
              child: EmptyState(
                icon: Icons.calendar_month,
                text: t(
                  'Nada tocado em ${widget.year}',
                  'Nothing played in ${widget.year}',
                ),
              ),
            ),
        ],
      ),
    );
  }
}

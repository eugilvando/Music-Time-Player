import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../domain/track.dart';
import '../library/discover.dart';
import '../persistence/library_store.dart';
import 'artist_portrait.dart';
import 'artwork_placeholder.dart';
import 'bounded_artwork.dart';
import 'design_icon.dart';
import 'design_tokens.dart';
import 'now_playing_artwork.dart';
import 'ui_language.dart';

const _paper = Color(0xfff4f0e8);

/// A big card has its own colors, the same in both themes: [paper] behind and
/// [ink] for what is written over it (4.5:1 or more).
class _Tone {
  const _Tone(this.paper, this.ink, this.ghost);
  final Color paper, ink, ghost;
}

const _yellow = _Tone(Color(0xfff2c14e), Color(0xff3a2503), Color(0xffd99b1e));
const _purple = _Tone(Color(0xff5b3fc4), Color(0xfff2edff), Color(0xff3c2a78));
const _teal = _Tone(Color(0xff1f7a6d), Color(0xffeafbf6), Color(0xff17635a));
const _blue = _Tone(Color(0xff214e9c), Color(0xfff0f5ff), Color(0xff0e2447));
const _heroTones = [
  _Tone(Color(0xffb7a2ff), Color(0xff1d1240), Color(0xff9a80f5)),
  _Tone(Color(0xfff2c14e), Color(0xff2e1d02), Color(0xffd99b1e)),
  _Tone(Color(0xff7fd1c7), Color(0xff0b2e2a), Color(0xff5fb8ad)),
  _Tone(Color(0xffffb3a8), Color(0xff3d0f08), Color(0xfff08c7d)),
];
const _forgottenTones = [
  _Tone(Color(0xffb23a78), Colors.white, Color(0xffcc5a95)),
  _Tone(Color(0xffb7e07a), Color(0xff17300b), Color(0xff9bcb57)),
  _Tone(Color(0xffffd2a1), Color(0xff43210a), Color(0xfff0b273)),
  _Tone(Color(0xff2c6e8f), Colors.white, Color(0xff4488a9)),
];
const _artistTones = [
  Color(0xff3c2a78),
  Color(0xff7a3e12),
  Color(0xff1f5f63),
  Color(0xff245a34),
];

/// "Anos 80" / "80s"; from 2000 on with the four digits.
String decadeName(BuildContext context, int decade) {
  final short = decade < 2000 ? '${decade % 100}' : '$decade';
  return uiFormat(context, 'Anos $short', '${short}s');
}

/// Ways into the part of the library that was never played.
class DiscoverPage extends StatefulWidget {
  const DiscoverPage({
    super.key,
    required this.store,
    required this.tracks,
    required this.revision,
    required this.favoriteArtists,
    required this.similar,
    required this.onPlay,
    required this.onAlbum,
    required this.onArtist,
    this.photos = true,
    this.loading = false,
    this.now,
  });
  final LibraryStore store;
  final List<Track> tracks;

  /// Changes with the library, not with what is played.
  final int revision;
  final Set<String> favoriteArtists;
  final Future<List<String>> Function(String artist) similar;
  final Future<void> Function(List<Track> tracks, int index, String title)
  onPlay;
  final void Function(Track track) onAlbum;
  final void Function(Track track) onArtist;

  /// Pictures of artists may be fetched; otherwise only the ones kept.
  final bool photos;
  final bool loading;
  final DateTime? now;

  @override
  State<DiscoverPage> createState() => _DiscoverPageState();
}

class _DiscoverPageState extends State<DiscoverPage>
    with SingleTickerProviderStateMixin {
  DiscoverResult? data;
  bool failed = false;
  int pick = 0, request = 0;
  (String, int)? selected;
  DiscoverAlbum? blind;
  late final spin = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 12),
  );
  late Map<String, Track> byId = _index();

  Map<String, Track> _index() => {
    for (final track in widget.tracks)
      if (!track.libraryHidden) track.id: track,
  };

  DateTime get now => widget.now ?? DateTime.now();
  DiscoverMemory get memory => DiscoverMemory(widget.store);

  @override
  void initState() {
    super.initState();
    data = memory.peek(now);
    unawaited(load());
  }

  @override
  void didUpdateWidget(DiscoverPage old) {
    super.didUpdateWidget(old);
    if (old.revision != widget.revision ||
        old.loading != widget.loading ||
        !identical(old.tracks, widget.tracks)) {
      byId = _index();
      unawaited(load());
    }
  }

  @override
  void dispose() {
    spin.dispose();
    super.dispose();
  }

  /// The page changes once a day, or when [fresh] is asked for.
  Future<void> load({bool fresh = false}) async {
    if (widget.loading || byId.isEmpty) return;
    final ticket = ++request, day = now;
    bool stale() => !mounted || ticket != request;
    try {
      if (!fresh) {
        final kept = await memory.load(day, byId.length);
        if (stale()) return;
        if (kept != null) {
          if (!identical(kept, data)) setState(() => data = kept);
          return;
        }
      }
      final result = await loadDiscover(
        widget.store,
        widget.tracks,
        favoriteArtists: widget.favoriteArtists,
        seed: fresh
            ? math.Random().nextInt(1 << 30)
            : day.year * 10000 + day.month * 100 + day.day,
        now: day,
      );
      if (stale()) return;
      setState(() {
        data = result;
        failed = false;
        pick = 0;
        blind = null;
        selected = null;
      });
      final near = await nearbyArtists(result, widget.similar);
      if (stale()) return;
      final whole = result.withNearby(near);
      setState(() => data = whole);
      await memory.save(day, whole);
    } catch (_) {
      if (!stale()) setState(() => failed = data == null);
    }
  }

  List<Track> found(Iterable<String> ids) => [
    for (final id in ids) ?byId[id],
  ];
  Track? coverOf(Iterable<String> ids) {
    final tracks = found(ids);
    return tracks.where((t) => t.hasArtwork).firstOrNull ?? tracks.firstOrNull;
  }

  Future<void> play(Iterable<String> ids, String title) async {
    final tracks = found(ids);
    if (tracks.isNotEmpty) await widget.onPlay(tracks, 0, title);
  }

  void draw() => setState(() => pick++);

  void openAlbum(DiscoverAlbum album) {
    final track = coverOf(album.tracks);
    if (track != null) widget.onAlbum(track);
  }

  @override
  Widget build(BuildContext context) {
    final value = data;
    final padding = topPadding(
      context,
      dockPadding(context, const EdgeInsets.fromLTRB(24, 12, 24, 40)),
    );
    if (value == null || byId.isEmpty) {
      final empty = !widget.loading && byId.isEmpty;
      return Padding(
        padding: padding,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!empty && !failed) ...[
                const SizedBox.square(
                  dimension: 28,
                  child: CircularProgressIndicator(strokeWidth: 3),
                ),
                const SizedBox(height: 16),
              ],
              UiText(
                empty
                    ? 'Adicione músicas para começar a descobrir.'
                    : failed
                    ? 'Não foi possível montar esta página.'
                    : 'Vendo o que você ainda não ouviu…',
                key: const ValueKey('discover.message'),
                textAlign: TextAlign.center,
              ),
              if (failed) ...[
                const SizedBox(height: 16),
                OutlinedButton(
                  onPressed: () => load(fresh: true),
                  child: const UiText('Tentar novamente'),
                ),
              ],
            ],
          ),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth - 48;
        final sections = [
          _Hero(
            key: const ValueKey('discover.hero'),
            page: this,
            data: value,
            width: width,
          ),
          ..._chance(value, width),
          ..._nearby(value, width),
          ..._forgotten(value, width),
          ..._discography(value, width),
          ..._map(value, width),
          const SizedBox(height: 40),
          Center(
            child: TextButton.icon(
              key: const ValueKey('discover.renew'),
              onPressed: () => load(fresh: true),
              icon: const MtIcon(Icons.refresh, size: 18),
              label: const UiText('Sortear a página de novo'),
            ),
          ),
        ];
        return ListView(
          key: const PageStorageKey('discover'),
          padding: padding,
          children: sections,
        );
      },
    );
  }

  Widget _heading(String text, {String? detail}) => Padding(
    padding: const EdgeInsets.only(top: 56, bottom: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: UiText(
            text,
            style: TextStyle(
              fontFamily: MtDesign.headingFont,
              fontWeight: FontWeight.w700,
              fontSize: 34,
              height: 1.1,
              letterSpacing: -.68,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ),
        if (detail != null) ...[
          const SizedBox(height: 6),
          UiText(
            detail,
            style: TextStyle(
              fontSize: 15,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    ),
  );

  /// Cards side by side, as many as fit with at least [least] each
  /// and at most [most], so one or two do not stretch over the page.
  Widget _row(
    double width,
    double least,
    List<Widget> cards, {
    double most = double.infinity,
  }) {
    final columns = math.max(
      1,
      math.min(cards.length, ((width + 20) / (least + 20)).floor()),
    );
    // Four cards in three columns would leave one alone in its row.
    final even = cards.length == 4 && columns == 3 ? 2 : columns;
    final each = math.min(most, (width - 20 * (even - 1)) / even);
    return Wrap(
      spacing: 20,
      runSpacing: 20,
      children: [
        for (final card in cards)
          SizedBox(width: each.floorToDouble(), child: card),
      ],
    );
  }

  List<Widget> _chance(DiscoverResult value, double width) {
    final decade = value.unheardByDecade.firstOrNull;
    final hour = found(value.fresh);
    final mystery = value.albums.length > 1
        ? value.albums[value.albums.length ~/ 2]
        : null;
    final shown = blind;
    final shownCover = shown == null ? null : coverOf(shown.tracks);
    final mosaic = <String, Track>{
      for (final track in hour)
        if (track.hasArtwork) '${track.artist}|${track.album}': track,
    }.values.take(6).toList();
    final cards = [
      if (decade != null)
        _ChanceCard(
          key: const ValueKey('discover.decade'),
          tone: _yellow,
          title: uiFormat(context, 'Uma década', 'A decade'),
          detail: uiFormat(
            context,
            '${decade.total} faixas dos ${decadeName(context, decade.decade).toLowerCase()} por ouvir',
            '${decade.total} unheard tracks from the ${decadeName(context, decade.decade)}',
          ),
          onTap: () => play(
            decade.unheard,
            decadeName(context, decade.decade),
          ),
          picture: Align(
            alignment: Alignment.bottomRight,
            child: Transform.translate(
              offset: const Offset(16, 44),
              child: Text(
                (decade.decade % 100).toString().padLeft(2, '0'),
                textScaler: TextScaler.noScaling,
                softWrap: false,
                style: TextStyle(
                  fontFamily: MtDesign.headingFont,
                  fontWeight: FontWeight.w800,
                  fontSize: 270,
                  height: 1,
                  letterSpacing: -18,
                  color: _yellow.ghost,
                ),
              ),
            ),
          ),
        ),
      if (mystery != null)
        _ChanceCard(
          key: const ValueKey('discover.blind'),
          tone: _purple,
          title: uiFormat(context, 'Disco às cegas', 'Blind album'),
          detail: shownCover == null
              ? uiFormat(
                  context,
                  'A capa só aparece depois de tocar',
                  'The cover only shows once it plays',
                )
              : '${shownCover.album} · ${shownCover.albumArtistNames.join(', ')}',
          onTap: shown != null
              ? () => openAlbum(shown)
              : () {
                  setState(() => blind = mystery);
                  unawaited(
                    play(
                      mystery.tracks,
                      uiFormat(context, 'Disco às cegas', 'Blind album'),
                    ),
                  );
                },
          picture: Align(
            alignment: Alignment.bottomCenter,
            child: Transform.translate(
              offset: const Offset(0, 24),
              child: Transform.rotate(
                angle: 6 * math.pi / 180,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(26),
                  child: SizedBox.square(
                    dimension: 236,
                    child: shownCover != null
                        ? TrackCover(
                            track: shownCover,
                            indicators: false,
                            rounded: false,
                          )
                        : ColoredBox(
                            color: _purple.ghost,
                            child: Center(
                              child: Text(
                                '?',
                                textScaler: TextScaler.noScaling,
                                style: TextStyle(
                                  fontFamily: MtDesign.headingFont,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 180,
                                  height: 1,
                                  color: const Color(0xffb7a2ff),
                                ),
                              ),
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
      if (hour.isNotEmpty)
        _ChanceCard(
          key: const ValueKey('discover.hour'),
          tone: _teal,
          title: uiFormat(context, 'Uma hora inédita', 'An unheard hour'),
          detail: uiFormat(
            context,
            '60 minutos só com o que nunca tocou',
            '60 minutes of songs you never played',
          ),
          onTap: () => play(
            value.fresh,
            uiFormat(context, 'Uma hora inédita', 'An unheard hour'),
          ),
          picture: Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(28, 0, 28, 28),
              child: LayoutBuilder(
                builder: (context, box) {
                  final side = math.min((box.maxWidth - 20) / 3, 108.0);
                  return SizedBox(
                    width: side * 3 + 20,
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (final track in mosaic)
                          ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: SizedBox.square(
                              dimension: side - .01,
                              child: TrackCover(
                                track: track,
                                indicators: false,
                                rounded: false,
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
    ];
    if (cards.isEmpty) return const [];
    return [_heading('Escolha pelo acaso'), _row(width, 270, cards)];
  }

  List<Widget> _map(DiscoverResult value, double width) {
    if (value.cells.length < 2) return const [];
    final colors = Theme.of(context).colorScheme;
    final chosen = selected == null
        ? null
        : value.cell(selected!.$1, selected!.$2);
    // Until one is tapped, the biggest part with songs to hear.
    final cell =
        chosen ??
        value.cells.reduce(
          (a, b) => b.total - b.heard > a.total - a.heard ? b : a,
        );
    final most = value.cells.fold(1, (m, c) => math.max(m, c.total));
    final label = TextStyle(
      fontFamily: MtDesign.headingFont,
      fontWeight: FontWeight.w700,
      fontSize: 20,
      height: 1.1,
      color: colors.onSurface,
    );
    // As wide as the longest word: a genre is never cut in the middle of one.
    final head = [
      for (final genre in value.genres) ...genre.split(' '),
    ].fold(112.0, (most, word) => math.max(most, _wordWidth(word, label))) + 12;
    final inner = width - 56;
    final column = math.max(100.0, (inner - head) / value.decades.length);
    final biggest = math.min(140.0, column - 10);
    double size(DiscoverCell c) =>
        52 + (biggest - 52) * math.sqrt(c.total / most);
    final left = cell.total - cell.heard;
    return [
      _heading(
        'Mapa da sua coleção',
        detail:
            'Quanto maior o disco, mais músicas. O anel aceso mostra quanto você já ouviu.',
      ),
      Container(
        key: const ValueKey('discover.map'),
        padding: const EdgeInsets.all(28),
        decoration: BoxDecoration(
          color: colors.surfaceContainer,
          borderRadius: BorderRadius.circular(36),
          border: Border.all(color: colors.outlineVariant),
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  SizedBox(width: head),
                  for (final decade in value.decades)
                    SizedBox(
                      width: column,
                      child: Text(
                        decadeName(context, decade),
                        maxLines: 1,
                        textAlign: TextAlign.center,
                        style: label.copyWith(
                          fontSize: 18,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              for (final genre in value.genres)
                Row(
                  children: [
                    SizedBox(
                      width: head,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Text(
                          genre,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: label,
                        ),
                      ),
                    ),
                    for (final decade in value.decades)
                      SizedBox(
                        width: column,
                        height: biggest + 14,
                        child: switch (value.cell(genre, decade)) {
                          null => null,
                          final c => Center(
                            child: _Disc(
                              key: ValueKey('discover.disc.$genre.$decade'),
                              size: size(c),
                              cell: c,
                              selected: identical(c, cell),
                              onTap: () => setState(
                                () => selected = (genre, decade),
                              ),
                            ),
                          ),
                        },
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 16),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 18),
        decoration: BoxDecoration(
          color: colors.primary,
          borderRadius: BorderRadius.circular(28),
        ),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 16,
          runSpacing: 12,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(
                left == 0
                    ? uiFormat(
                        context,
                        '${cell.genre}, ${decadeName(context, cell.decade).toLowerCase()}: você já ouviu tudo',
                        '${cell.genre}, ${decadeName(context, cell.decade)}: you heard it all',
                      )
                    : uiFormat(
                        context,
                        '${cell.genre}, ${decadeName(context, cell.decade).toLowerCase()}: ${_percent(1 - cell.share)}% ainda por ouvir',
                        '${cell.genre}, ${decadeName(context, cell.decade)}: ${_percent(1 - cell.share)}% still to hear',
                      ),
                key: const ValueKey('discover.map.selected'),
                style: label.copyWith(fontSize: 22, color: colors.onPrimary),
              ),
            ),
            _solid(
              key: const ValueKey('discover.map.play'),
              label: 'Tocar o que falta',
              back: colors.onPrimary,
              ink: colors.primary,
              onPressed: cell.unheard.isEmpty
                  ? null
                  : () => play(
                      cell.unheard,
                      '${cell.genre} · ${decadeName(context, cell.decade)}',
                    ),
            ),
          ],
        ),
      ),
    ];
  }

  double _wordWidth(String word, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(
        text: word,
        style: DefaultTextStyle.of(context).style.merge(style),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width.ceilToDouble();
    painter.dispose();
    return width;
  }

  List<Widget> _nearby(DiscoverResult value, double width) {
    final cards = [
      for (final (i, near) in value.nearby.indexed)
        if (byId[near.artist.sample] case final sample?)
          _ArtistCard(
            key: ValueKey('discover.artist.${near.artist.name}'),
            tone: _artistTones[i % _artistTones.length],
            near: near,
            sample: sample,
            photos: widget.photos,
            onTap: () => widget.onArtist(sample),
            onPlay: () => play(near.artist.unheard, near.artist.name),
          ),
    ];
    if (cards.isEmpty) return const [];
    return [
      _heading('Perto do que você tem ouvido'),
      _row(width, 236, cards, most: 460),
    ];
  }

  List<Widget> _forgotten(DiscoverResult value, double width) {
    final cards = [
      for (final (i, album) in value.forgotten.indexed)
        if (coverOf(album.tracks) case final track?)
          _ForgottenCard(
            key: ValueKey('discover.forgotten.$i'),
            tone: _forgottenTones[i % _forgottenTones.length],
            album: album,
            track: track,
            why: _whyForgotten(album),
            onTap: () => widget.onAlbum(track),
            onPlay: () => play(album.tracks, track.album),
          ),
    ];
    if (cards.isEmpty) return const [];
    return [_heading('Você amava e esqueceu'), _row(width, 440, cards)];
  }

  String _whyForgotten(DiscoverAlbum album) {
    final months = math.max(
      12,
      (now.difference(album.last ?? now).inDays / 30.4).floor(),
    );
    final (pt, en) = months < 24
        ? ('há $months meses', '$months months ago')
        : ('há ${months ~/ 12} anos', '${months ~/ 12} years ago');
    return album.year == null || album.year == 0
        ? uiFormat(context, 'A última vez foi $pt', 'Last played $en')
        : uiFormat(
            context,
            '${album.yearPlays} ${album.yearPlays == 1 ? 'reprodução' : 'reproduções'} em ${album.year}, a última $pt',
            '${album.yearPlays} ${album.yearPlays == 1 ? 'play' : 'plays'} in ${album.year}, the last one $en',
          );
  }

  static bool known(DiscoverAlbum album) =>
      album.heard >= album.tracks.length * .5;

  List<Widget> _discography(DiscoverResult value, double width) {
    final artist = value.discographyArtist;
    final all = [
      for (final album in value.discography)
        if (coverOf(album.tracks) != null) album,
    ];
    final missing = [
      for (final album in all)
        if (!known(album)) album,
    ];
    if (artist == null || missing.isEmpty) return const [];
    // Up to twelve covers, the missing ones first in line for a place.
    final shown = {...missing.take(12)};
    for (final album in all) {
      if (shown.length >= 12) break;
      shown.add(album);
    }
    final covers = [
      for (final album in all)
        if (shown.contains(album)) album,
    ];
    final wide = width >= 980;
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedTitle(
          artist,
          style: TextStyle(
            fontFamily: MtDesign.headingFont,
            fontWeight: FontWeight.w800,
            fontSize: 48,
            height: 1,
            letterSpacing: -1.4,
            color: _blue.ink,
          ),
        ),
        const SizedBox(height: 14),
        Text(
          uiFormat(
            context,
            '${all.length - missing.length} de ${all.length} álbuns ouvidos',
            '${all.length - missing.length} of ${all.length} albums heard',
          ),
          style: TextStyle(fontSize: 16, color: _blue.ink),
        ),
        const SizedBox(height: 22),
        _solid(
          key: const ValueKey('discover.discography.play'),
          label: missing.length == 1
              ? uiFormat(context, 'Ouvir o que falta', 'Play the missing one')
              : uiFormat(
                  context,
                  'Ouvir os ${missing.length} que faltam',
                  'Play the ${missing.length} missing',
                ),
          back: _blue.ink,
          ink: const Color(0xff12305f),
          onPressed: () =>
              play([for (final album in missing) ...album.tracks], artist),
        ),
      ],
    );
    final grid = LayoutBuilder(
      builder: (context, box) {
        final fits = ((box.maxWidth + 16) / 160).floor();
        final columns = covers.length > 8 && fits >= 6
            ? 6
            : fits.clamp(2, 4);
        final side = ((box.maxWidth - 16 * (columns - 1)) / columns)
            .floorToDouble();
        return Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            for (final album in covers)
              _DiscographyCover(
                side: side,
                track: coverOf(album.tracks)!,
                heard: known(album),
                onTap: () => openAlbum(album),
              ),
          ],
        );
      },
    );
    return [
      _heading('Termine a discografia'),
      Container(
        key: const ValueKey('discover.discography'),
        padding: EdgeInsets.all(wide ? 40 : 28),
        decoration: BoxDecoration(
          color: _blue.paper,
          borderRadius: BorderRadius.circular(40),
        ),
        child: wide
            ? Row(
                children: [
                  SizedBox(width: 280, child: info),
                  const SizedBox(width: 40),
                  Expanded(child: grid),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [info, const SizedBox(height: 28), grid],
              ),
      ),
    ];
  }
}

int _percent(double share) {
  final value = (share * 100).round();
  // "0%" and "100%" only when it is exactly that.
  if (value == 0 && share > 0) return 1;
  if (value == 100 && share < 1) return 99;
  return value;
}

Widget _solid({
  Key? key,
  required String label,
  required Color back,
  required Color ink,
  required VoidCallback? onPressed,
}) => FilledButton(
  key: key,
  style: FilledButton.styleFrom(
    backgroundColor: back,
    foregroundColor: ink,
    disabledBackgroundColor: back.withValues(alpha: .25),
    disabledForegroundColor: back,
    minimumSize: const Size(0, 50),
    padding: const EdgeInsets.symmetric(horizontal: 26),
    shape: const StadiumBorder(),
    textStyle: TextStyle(
      fontFamily: MtDesign.bodyFont,
      fontSize: 15,
      fontWeight: FontWeight.w600,
    ),
  ),
  onPressed: onPressed,
  child: UiText(label),
);

/// Room a text gets when the person makes the letters bigger.
double _grow(BuildContext context) =>
    (MediaQuery.textScalerOf(context).scale(20) / 20).clamp(1.0, 1.6);

class _Hero extends StatelessWidget {
  const _Hero({
    super.key,
    required this.page,
    required this.data,
    required this.width,
  });
  final _DiscoverPageState page;
  final DiscoverResult data;
  final double width;

  String _why(BuildContext context, DiscoverAlbum album) {
    if (album.heard > 0) {
      return uiFormat(
        context,
        album.heard == 1
            ? 'Só 1 das ${album.tracks.length} faixas já tocou'
            : 'Só ${album.heard} das ${album.tracks.length} faixas já tocaram',
        'Only ${album.heard} of its ${album.tracks.length} tracks played so far',
      );
    }
    final added = album.added;
    final days = added == null ? -1 : page.now.difference(added).inDays;
    if (days < 0) return uiFormat(context, 'Nunca tocado', 'Never played');
    if (days < 31) {
      return uiFormat(
        context,
        'Chegou há pouco e ainda não tocou',
        'Just arrived, not played yet',
      );
    }
    final months = days ~/ 30;
    final (pt, en) = months < 24
        ? (
            '$months ${months == 1 ? 'mês' : 'meses'}',
            '$months ${months == 1 ? 'month' : 'months'}',
          )
        : ('${days ~/ 365} anos', '${days ~/ 365} years');
    return uiFormat(
      context,
      'Na sua biblioteca há $pt, nunca tocado',
      'In your library for $en, never played',
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = width >= 1080;
    final explored = _Explored(data: data, fill: wide);
    final album = data.albums.isEmpty
        ? null
        : data.albums[page.pick % data.albums.length];
    final track = album == null ? null : page.coverOf(album.tracks);
    if (album == null || track == null) return explored;
    final colors = Theme.of(context).colorScheme;
    final tone = page.pick == 0
        ? _Tone(colors.primary, colors.onPrimary, colors.primary)
        : _heroTones[(page.pick - 1) % _heroTones.length];
    final still = MediaQuery.disableAnimationsOf(context);
    final heroWidth = wide ? width - 340 : width;
    final row = heroWidth >= 700;
    // As long as the pointer is over the card the record turns.
    final cover = MouseRegion(
      onEnter: (_) {
        if (!still) page.spin.repeat();
      },
      onExit: (_) => page.spin.stop(),
      child: Semantics(
        button: true,
        label: track.album,
        child: GestureDetector(
          onTap: () => page.widget.onAlbum(track),
          child: VinylSleeve(
            track: track,
            out: true,
            still: still,
            toward: Alignment.centerRight,
            turns: page.spin,
          ),
        ),
      ),
    );
    final kind = page.pick == 0
        ? uiFormat(context, 'Álbum do dia', 'Album of the day')
        : uiFormat(context, 'Sorteio', 'Random pick');
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          kind,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: tone.ink,
          ),
        ),
        const SizedBox(height: 10),
        FittedTitle(
          track.album,
          key: const ValueKey('discover.hero.title'),
          style: TextStyle(
            fontFamily: MtDesign.headingFont,
            fontWeight: FontWeight.w800,
            fontSize: track.album.length > 34
                ? 40
                : row
                ? 60
                : 44,
            height: 1,
            letterSpacing: -1.6,
            color: tone.ink,
          ),
        ),
        const SizedBox(height: 14),
        Text(
          [
            track.albumArtistNames.join(', '),
            if (track.year != null) '${track.year}',
          ].join(' · '),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 18, color: tone.ink),
        ),
        const SizedBox(height: 6),
        Semantics(
          liveRegion: true,
          child: Text(
            _why(context, album),
            style: TextStyle(fontSize: 15, color: tone.ink),
          ),
        ),
        const SizedBox(height: 26),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            _solid(
              key: const ValueKey('discover.hero.play'),
              label: 'Tocar agora',
              back: mtInk,
              ink: _paper,
              onPressed: () => page.play(album.tracks, track.album),
            ),
            if (data.albums.length > 1)
              OutlinedButton(
                key: const ValueKey('discover.hero.draw'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: tone.ink,
                  side: BorderSide(color: tone.ink, width: 2),
                  minimumSize: const Size(0, 50),
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  shape: const StadiumBorder(),
                ),
                onPressed: () => page.draw(),
                child: const UiText('Sortear outro'),
              ),
          ],
        ),
      ],
    );
    final height = 500.0 * _grow(context);
    final card = AnimatedContainer(
      duration: still ? Duration.zero : const Duration(milliseconds: 350),
      height: row ? height : null,
      decoration: BoxDecoration(
        color: tone.paper,
        borderRadius: BorderRadius.circular(40),
      ),
      padding: EdgeInsets.all(row ? 44 : 28),
      child: AnimatedSwitcher(
        duration: still ? Duration.zero : const Duration(milliseconds: 350),
        child: KeyedSubtree(
          key: ValueKey(page.pick),
          child: row
              ? Row(
                  children: [
                    SizedBox(
                      width: math.min(470, (heroWidth - 88) * .52),
                      child: cover,
                    ),
                    const SizedBox(width: 36),
                    Expanded(
                      // Scrolls only if the letters are too big for the card.
                      child: Center(child: SingleChildScrollView(child: info)),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 380),
                      child: cover,
                    ),
                    const SizedBox(height: 24),
                    info,
                  ],
                ),
        ),
      ),
    );
    if (!wide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [card, const SizedBox(height: 20), explored],
      );
    }
    return SizedBox(
      height: height,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: card),
          const SizedBox(width: 20),
          SizedBox(width: 320, child: explored),
        ],
      ),
    );
  }
}

/// How much of the library was heard: a hundred blocks and a big number.
class _Explored extends StatelessWidget {
  const _Explored({required this.data, required this.fill});
  final DiscoverResult data;

  /// Beside the album of the day; otherwise a wide card below it.
  final bool fill;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final paper = dark ? _paper : mtInk, ink = dark ? mtInk : _paper;
    final percent = _percent(data.share);
    final left = data.total - data.heard;
    final title = Text(
      uiFormat(context, 'Sua biblioteca explorada', 'Your library, explored'),
      style: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: ink,
      ),
    );
    final blocks = AspectRatio(
      aspectRatio: 1,
      child: CustomPaint(
        painter: _BlocksPainter(
          percent,
          readableAccent(colors.primary, paper, minimum: 3),
          dark ? const Color(0xffdad4c8) : const Color(0xff3b382f),
        ),
      ),
    );
    final numbers = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$percent%',
          key: const ValueKey('discover.explored'),
          textScaler: TextScaler.noScaling,
          maxLines: 1,
          style: TextStyle(
            fontFamily: MtDesign.headingFont,
            fontWeight: FontWeight.w800,
            fontSize: 96,
            height: .95,
            letterSpacing: -4.8,
            color: ink,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          left == 0
              ? uiFormat(
                  context,
                  'Você já ouviu a biblioteca inteira',
                  'You heard the whole library',
                )
              : left == 1
              ? uiFormat(
                  context,
                  'Falta 1 faixa para ouvir pela primeira vez',
                  '1 track left to hear for the first time',
                )
              : uiFormat(
                  context,
                  'Faltam ${_thousands(left, '.')} faixas para ouvir pela primeira vez',
                  '${_thousands(left, ',')} tracks left to hear for the first time',
                ),
          style: TextStyle(fontSize: 15, color: ink),
        ),
      ],
    );
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: paper,
        borderRadius: BorderRadius.circular(40),
      ),
      child: fill
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                title,
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: blocks,
                    ),
                  ),
                ),
                numbers,
              ],
            )
          : Row(
              children: [
                SizedBox(width: 150, child: blocks),
                const SizedBox(width: 28),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [title, const SizedBox(height: 12), numbers],
                  ),
                ),
              ],
            ),
    );
  }

  static String _thousands(int value, String mark) => '$value'
      .replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]}$mark');
}

class _BlocksPainter extends CustomPainter {
  const _BlocksPainter(this.filled, this.on, this.off);
  final int filled;
  final Color on, off;

  @override
  void paint(Canvas canvas, Size size) {
    final gap = size.width * .022;
    final side = (size.width - gap * 9) / 10;
    final lit = Paint()..color = on, dim = Paint()..color = off;
    for (var i = 0; i < 100; i++) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            (i % 10) * (side + gap),
            (i ~/ 10) * (side + gap),
            side,
            side,
          ),
          Radius.circular(side * .3),
        ),
        i < filled ? lit : dim,
      );
    }
  }

  @override
  bool shouldRepaint(_BlocksPainter old) =>
      old.filled != filled || old.on != on || old.off != off;
}

class _ChanceCard extends StatelessWidget {
  const _ChanceCard({
    super.key,
    required this.tone,
    required this.title,
    required this.detail,
    required this.picture,
    required this.onTap,
  });
  final _Tone tone;
  final String title, detail;
  final Widget picture;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: SizedBox(
      height: 360 * _grow(context),
      child: Material(
        color: tone.paper,
        borderRadius: BorderRadius.circular(36),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ExcludeSemantics(child: picture),
            // Over the picture, so the whole card answers to the pointer.
            Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: onTap,
                hoverColor: Colors.white.withValues(alpha: .08),
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: MtDesign.headingFont,
                          fontWeight: FontWeight.w700,
                          fontSize: 30,
                          height: 1.05,
                          letterSpacing: -.5,
                          color: tone.ink,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        detail,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 15, color: tone.ink),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// A genre in a decade: bigger with more songs, the ring lit by what was
/// heard.
class _Disc extends StatelessWidget {
  const _Disc({
    super.key,
    required this.size,
    required this.cell,
    required this.selected,
    required this.onTap,
  });
  final double size;
  final DiscoverCell cell;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final percent = '${_percent(cell.share)}%';
    final about = uiFormat(
      context,
      '${cell.genre}, ${decadeName(context, cell.decade).toLowerCase()}: ${uiCount(context, cell.total, 'faixa', 'faixas')}, $percent ouvido',
      '${cell.genre}, ${decadeName(context, cell.decade)}: ${uiCount(context, cell.total, 'faixa', 'faixas')}, $percent heard',
    );
    return Tooltip(
      message: about,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        selected: selected,
        label: about,
        excludeSemantics: true,
        child: InkResponse(
          onTap: onTap,
          radius: size / 2,
          containedInkWell: false,
          child: CustomPaint(
            size: Size.square(size),
            painter: _DiscPainter(
              share: cell.share,
              lit: readableAccent(
                colors.primary,
                colors.surfaceContainer,
                minimum: 3,
              ),
              dim: Color.alphaBlend(
                colors.onSurface.withValues(alpha: .20),
                colors.surfaceContainer,
              ),
              center: colors.surface,
              mark: selected ? colors.onSurface : null,
            ),
            child: SizedBox.square(
              dimension: size,
              child: Center(
                child: Text(
                  percent,
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(
                    fontSize: size > 90 ? 19 : 14,
                    fontWeight: FontWeight.w600,
                    color: colors.onSurface,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DiscPainter extends CustomPainter {
  const _DiscPainter({
    required this.share,
    required this.lit,
    required this.dim,
    required this.center,
    required this.mark,
  });
  final double share;
  final Color lit, dim, center;
  final Color? mark;

  @override
  void paint(Canvas canvas, Size size) {
    final middle = size.center(Offset.zero);
    final ring = size.width * .13;
    final radius = size.width / 2 - 5;
    final rect = Rect.fromCircle(center: middle, radius: radius - ring / 2);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = ring;
    canvas.drawCircle(middle, radius - ring, Paint()..color = center);
    canvas.drawArc(rect, 0, math.pi * 2, false, stroke..color = dim);
    if (share > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        math.pi * 2 * share,
        false,
        stroke..color = lit,
      );
    }
    if (mark != null) {
      canvas.drawCircle(
        middle,
        size.width / 2 - 1.5,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = mark!,
      );
    }
  }

  @override
  bool shouldRepaint(_DiscPainter old) =>
      old.share != share ||
      old.lit != lit ||
      old.dim != dim ||
      old.center != center ||
      old.mark != mark;
}

class _ArtistCard extends StatelessWidget {
  const _ArtistCard({
    super.key,
    required this.tone,
    required this.near,
    required this.sample,
    required this.photos,
    required this.onTap,
    required this.onPlay,
  });
  final bool photos;
  final Color tone;
  final NearbyArtist near;
  final Track sample;
  final VoidCallback onTap, onPlay;

  @override
  Widget build(BuildContext context) {
    final artist = near.artist, left = artist.total - artist.heard;
    final fallback = TrackCover(
      track: sample,
      indicators: false,
      rounded: false,
    );
    return Semantics(
      button: true,
      child: SizedBox(
        height: 380 * _grow(context),
        child: Material(
          color: tone,
          borderRadius: BorderRadius.circular(36),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: FutureBuilder<Uint8List?>(
                      future: ArtistPhotos.instance.photo(
                        artist.name,
                        cachedOnly: !photos,
                      ),
                      initialData: ArtistPhotos.instance.peek(
                        artist.name,
                        cachedOnly: !photos,
                      ),
                      builder: (context, photo) => photo.data != null
                          ? BoundedArtwork(
                              photo.data!,
                              errorBuilder: (_, _, _) => fallback,
                            )
                          : photo.connectionState == ConnectionState.done
                          ? fallback
                          : PendingArtwork(fallback: fallback),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FittedTitle(
                          artist.name,
                          maxLines: 2,
                          style: TextStyle(
                            fontFamily: MtDesign.headingFont,
                            fontWeight: FontWeight.w800,
                            fontSize: 28,
                            height: 1.02,
                            letterSpacing: -.6,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          uiFormat(
                            context,
                            'Parecido com ${near.like}',
                            'Similar to ${near.like}',
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          uiFormat(
                            context,
                            '$left ${left == 1 ? 'faixa' : 'faixas'} por ouvir',
                            '$left unheard ${left == 1 ? 'track' : 'tracks'}',
                          ),
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              Material(
                type: MaterialType.transparency,
                child: InkWell(
                  onTap: onTap,
                  hoverColor: Colors.white.withValues(alpha: .08),
                ),
              ),
              Positioned(
                right: 16,
                top: 16,
                child: _PlayDot(
                  tooltip: 'Tocar o que falta',
                  onPressed: onPlay,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlayDot extends StatelessWidget {
  const _PlayDot({required this.tooltip, required this.onPressed});
  final String tooltip;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => IconButton.filled(
    tooltip: ui(context, tooltip),
    style: IconButton.styleFrom(
      backgroundColor: mtInk,
      foregroundColor: _paper,
      minimumSize: const Size.square(48),
    ),
    onPressed: onPressed,
    icon: const MtIcon(Icons.play_arrow, size: 24, color: _paper),
  );
}

class _ForgottenCard extends StatelessWidget {
  const _ForgottenCard({
    super.key,
    required this.tone,
    required this.album,
    required this.track,
    required this.why,
    required this.onTap,
    required this.onPlay,
  });
  final _Tone tone;
  final DiscoverAlbum album;
  final Track track;
  final String why;
  final VoidCallback onTap, onPlay;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: SizedBox(
      height: 320 * _grow(context),
      child: Material(
        color: tone.paper,
        borderRadius: BorderRadius.circular(40),
        clipBehavior: Clip.antiAlias,
        child: LayoutBuilder(
          builder: (context, box) {
            final side = math.min(232.0, box.maxWidth * .42);
            return Stack(
              fit: StackFit.expand,
              children: [
                if ((album.year ?? 0) > 0)
                  Positioned(
                    left: 22,
                    bottom: -18,
                    child: ExcludeSemantics(
                      child: Text(
                        '${album.year}',
                        textScaler: TextScaler.noScaling,
                        style: TextStyle(
                          fontFamily: MtDesign.headingFont,
                          fontWeight: FontWeight.w800,
                          fontSize: 140,
                          height: 1,
                          letterSpacing: -10,
                          color: tone.ghost,
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  right: 32,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: Transform.rotate(
                      angle: 7 * math.pi / 180,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: SizedBox.square(
                          dimension: side,
                          child: TrackCover(
                            track: track,
                            indicators: false,
                            rounded: false,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 32,
                  top: 32,
                  right: side + 60,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FittedTitle(
                        track.album,
                        style: TextStyle(
                          fontFamily: MtDesign.headingFont,
                          fontWeight: FontWeight.w800,
                          fontSize: 32,
                          height: 1.02,
                          letterSpacing: -.7,
                          color: tone.ink,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        why,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 15, color: tone.ink),
                      ),
                    ],
                  ),
                ),
                Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    onTap: onTap,
                    hoverColor: Colors.white.withValues(alpha: .08),
                  ),
                ),
                Positioned(
                  right: 20,
                  bottom: 20,
                  child: _PlayDot(tooltip: 'Tocar agora', onPressed: onPlay),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

class _DiscographyCover extends StatelessWidget {
  const _DiscographyCover({
    required this.side,
    required this.track,
    required this.heard,
    required this.onTap,
  });
  final double side;
  final Track track;
  final bool heard;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: [
      track.album,
      if (track.year != null) '${track.year}',
    ].join(' · '),
    child: Container(
      width: side,
      height: side,
      foregroundDecoration: heard
          ? null
          : BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: _yellow.paper, width: 3),
            ),
      child: Material(
        color: _blue.ghost,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Opacity(
              opacity: heard ? .38 : 1,
              child: TrackCover(
                track: track,
                indicators: false,
                rounded: false,
              ),
            ),
            Positioned(
              left: 10,
              right: 10,
              bottom: 10,
              child: Align(
                alignment: Alignment.bottomLeft,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: _blue.ghost,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    child: UiText(
                      heard ? 'Ouvido' : 'Falta ouvir',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _blue.ink,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: onTap,
                hoverColor: Colors.white.withValues(alpha: .10),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

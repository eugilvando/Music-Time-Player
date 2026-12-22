import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';

import '../domain/track.dart';
import '../library/discover.dart';
import '../library/home_catalog.dart' show isTopMix, monthTopMix;
import '../library/smart_playlist.dart';
import '../persistence/library_store.dart';
import '../settings/app_settings.dart';
import 'artist_portrait.dart';
import 'artwork_placeholder.dart';
import 'auto_playlists.dart';
import 'bounded_artwork.dart';
import 'design_icon.dart';
import 'design_tokens.dart';
import 'home_mix_picker.dart';
import 'now_playing_artwork.dart';
import 'playlists_dialog.dart';
import 'remembered_builder.dart';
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

/// Mixes: one color after the other, so neighbors never repeat.
const _madeTones = [
  _Tone(Color(0xffff5b4a), mtInk, Color(0xffe0402f)),
  _Tone(Color(0xff5b3fc4), Color(0xfff2edff), Color(0xff7a5fe0)),
  _yellow,
  _Tone(Color(0xff1f7a6d), Color(0xffeafbf6), Color(0xff2f9383)),
  _Tone(Color(0xffffb3d1), Color(0xff3d0b24), Color(0xfff08fb8)),
  _Tone(Color(0xff214e9c), Color(0xfff0f5ff), Color(0xff3a6bc2)),
];

/// The years of "This week, in other years", over [mtInk].
const _yearInks = [
  Color(0xffff8b7a),
  Color(0xfff2c14e),
  Color(0xffb7e07a),
  Color(0xffc9b6ff),
];

/// Discographies: each artist of the pile has its color.
const _deckTones = [
  _blue,
  _Tone(Color(0xff8a2f5e), Colors.white, Color(0xff43122c)),
  _Tone(Color(0xff1f6b60), Color(0xffeafbf6), Color(0xff0d3530)),
  _Tone(Color(0xff5b3fc4), Color(0xfff2edff), Color(0xff271865)),
  _Tone(Color(0xff8a4513), Colors.white, Color(0xff3f1d05)),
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
    this.onPlaylist,
    this.settings,
    this.mixes,
    this.topMix,
    this.onArtistRadio,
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
  final ValueChanged<int>? onPlaylist;

  /// For the automatic playlists; without it they are left out.
  final AppSettings? settings;

  /// "Made for you", by name and in the order the person chose for Home.
  /// With `fresh`, new ones are made.
  final Future<Map<String, List<Track>>> Function({bool fresh})? mixes;

  /// The songs of "Your most played", which come from the statistics service.
  final Future<List<Track>> Function(String period)? topMix;
  final void Function(String artist)? onArtistRadio;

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

  /// Discography on top of the pile, and how many times the page was drawn.
  int record = 0, draws = 0;
  (String, int)? selected;
  DiscoverAlbum? blind;
  static const _madeRead = 'discover.made';
  Map<String, List<Track>> made = const {};
  String madeGroup = 'all';
  int madePage = 0;
  int madeRequest = 0;
  bool automatic = false;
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
    final kept = widget.store.remembered
        .peek<(String, Map<String, List<Track>>)>(_madeRead);
    if (kept?.$1 == DiscoverMemory.day(now)) made = kept!.$2;
    unawaited(load());
    unawaited(loadMade());
  }

  @override
  void didUpdateWidget(DiscoverPage old) {
    super.didUpdateWidget(old);
    if (old.revision != widget.revision ||
        old.loading != widget.loading ||
        !identical(old.tracks, widget.tracks)) {
      byId = _index();
      radioCovers.clear();
      unawaited(load());
      unawaited(loadMade());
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
        record = 0;
        if (fresh) draws++;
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

  Future<void> loadMade({bool fresh = false}) async {
    final read = widget.mixes;
    if (read == null || widget.loading || byId.isEmpty) return;
    final ticket = ++madeRequest;
    bool stale() => !mounted || ticket != madeRequest;
    try {
      final all = {...await read(fresh: fresh)};
      if (stale()) return;
      final tops = <String, List<Track>>{};
      void show() {
        final value = {
          for (final MapEntry(:key, value: tracks) in all.entries)
            if (isTopMix(key))
              key: ?tops[key]
            else if (tracks.isNotEmpty ||
                (homeMixType(key) == 'artist_radio' &&
                    widget.onArtistRadio != null))
              key: tracks,
        };
        widget.store.remembered.put(_madeRead, (
          DiscoverMemory.day(now),
          value,
        ));
        setState(() => made = value);
      }

      // What needs the statistics service comes after what is ready.
      final waiting = [for (final name in all.keys) if (isTopMix(name)) name];
      for (final name in waiting) {
        if (made[name] case final known? when !fresh) tops[name] = known;
      }
      show();
      if (widget.topMix case final top?) {
        for (final name in waiting) {
          try {
            final tracks = await top(name == monthTopMix ? '1month' : 'overall');
            if (stale()) return;
            tops.remove(name);
            if (tracks.isNotEmpty) tops[name] = tracks.take(100).toList();
          } catch (_) {
            /* Without the service, this card is left out. */
          }
        }
        if (waiting.isNotEmpty && !stale()) show();
      }
    } catch (_) {
      /* The rest of the page does not depend on it. */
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
          ..._made(width),
          ..._chance(value, width),
          ..._nearby(value, width),
          _selections(width),
          ..._forgotten(value, width),
          ..._almost(value, width),
          ..._discography(value, width),
          ..._sameWeek(value, width),
          ..._map(value, width),
          const SizedBox(height: 40),
          Center(
            child: TextButton.icon(
              key: const ValueKey('discover.renew'),
              onPressed: () {
                unawaited(load(fresh: true));
                unawaited(loadMade(fresh: true));
              },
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

  /// [beside] stays next to the title while there is room for it.
  Widget _heading(
    String text, {
    String? detail,
    Widget? trailing,
    Widget? beside,
  }) => Padding(
    padding: const EdgeInsets.only(top: 56, bottom: 20),
    child: Row(
      children: [
        Expanded(
          child: beside == null
              ? _headingText(text, detail)
              : Wrap(
                  spacing: 24,
                  runSpacing: 14,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [_headingText(text, detail), beside],
                ),
        ),
        if (trailing != null) ...[const SizedBox(width: 16), trailing],
      ],
    ),
  );

  Widget _headingText(String text, String? detail) => Column(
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
      _Carousel(
        key: const ValueKey('discover.nearby'),
        heading: (arrows) =>
            _heading('Perto do que você tem ouvido', trailing: arrows),
        width: width,
        least: 280,
        most: 460,
        height: 380 * _grow(context),
        cards: cards,
      ),
    ];
  }

  /// The radio of an artist is put together when it plays: until then a song
  /// of the artist lends the cover.
  final radioCovers = <String, Track?>{};
  Track? radioCover(String artist) => radioCovers.putIfAbsent(
    artist,
    () => byId.values
        .where((t) => t.hasArtwork && t.artistNames.contains(artist))
        .firstOrNull,
  );

  /// "Made for you": the mixes of the day as big cards, each kind with its
  /// own drawing.
  List<Widget> _made(double width) {
    final groups = {
      'all': 'Todos',
      for (final (id, label) in const [
        ('mixes', 'Mixes'),
        ('radios', 'Rádios'),
        ('smart', 'Inteligentes'),
        ('lastfm', 'Scrobbles'),
      ])
        if (made.keys.any((name) => mixInGroup(name, id))) id: label,
    };
    final group = groups.containsKey(madeGroup) ? madeGroup : 'all';
    final cards = [
      for (final (i, MapEntry(key: name, value: tracks)) in made.entries.indexed)
        if (mixInGroup(name, group))
          _MadeCard(
            key: ValueKey('discover.made.$name'),
            name: name,
            tracks: tracks,
            sample: tracks.isEmpty
                ? radioCover(homeMixReference(name))
                : null,
            // The color belongs to the mix, not to its place in the filter.
            tone: _madeTones[i % _madeTones.length],
            onPlay: () => tracks.isEmpty
                ? widget.onArtistRadio?.call(homeMixReference(name))
                : unawaited(
                    widget.onPlay(tracks, 0, homeMixTitle(context, name)),
                  ),
          ),
    ];
    if (cards.isEmpty) return const [];
    final columns = width >= 1100
        ? 6
        : width >= 680
        ? 4
        : 2;
    final pages = _madePages(cards, columns);
    final page = madePage % pages.length;
    void turn(int by) =>
        setState(() => madePage = (page + by + pages.length) % pages.length);
    return [
      _heading(
        'Feito para você',
        trailing: pages.length < 2
            ? null
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    uiFormat(
                      context,
                      '${page + 1} de ${pages.length}',
                      '${page + 1} of ${pages.length}',
                    ),
                    key: const ValueKey('discover.made.position'),
                    style: TextStyle(
                      fontSize: 15,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 12),
                  _Arrow(
                    key: const ValueKey('discover.made.previous'),
                    forward: false,
                    onPressed: () => turn(-1),
                  ),
                  const SizedBox(width: 8),
                  _Arrow(
                    key: const ValueKey('discover.made.next'),
                    forward: true,
                    onPressed: () => turn(1),
                  ),
                ],
              ),
        beside: groups.length < 3
            ? null
            : MtSegments<String>(
                key: const ValueKey('discover.made.filter'),
                keyPrefix: 'discover.made.filter',
                icons: mixGroupIcons,
                value: group,
                items: groups,
                onChanged: (value) => setState(() {
                  madeGroup = value;
                  // Another filter starts from its first cards.
                  madePage = 0;
                }),
              ),
      ),
      AnimatedSwitcher(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 220),
        child: _Bento(
          key: ValueKey('$group.$page.$columns'),
          width: width,
          columns: columns,
          // The big card changes sides from one set to the next.
          mirrored: page.isOdd,
          cards: pages[page],
        ),
      ),
    ];
  }

  /// Sets of cards that fill two rows, all about the same length.
  List<List<_MadeCard>> _madePages(List<_MadeCard> cards, int columns) {
    final room = switch (columns) {
      6 => 7,
      4 => 4,
      _ => 3,
    };
    final count = (cards.length / room).ceil();
    final pages = <List<_MadeCard>>[];
    var from = 0;
    for (var i = 0; i < count; i++) {
      final length = ((cards.length - from) / (count - i)).ceil();
      pages.add(cards.sublist(from, from + length));
      from += length;
    }
    return pages;
  }

  /// Playlists of the person, others each day, and the ones the app keeps.
  Widget _selections(double width) {
    Widget section(
      List<Map<String, Object?>> lists,
      List<(SmartPlaylist, List<Track>)> autos,
    ) {
      if (lists.isEmpty && autos.isEmpty) return const SizedBox.shrink();
      final auto = lists.isEmpty || (automatic && autos.isNotEmpty);
      return _Carousel(
        key: ValueKey('discover.selections.${auto ? 'auto' : 'own'}'),
        heading: (arrows) => _heading(
          'Suas seleções',
          trailing: arrows,
          beside: lists.isEmpty || autos.isEmpty
              ? null
              : MtSegments<bool>(
                  key: const ValueKey('discover.selections.filter'),
                  keyPrefix: 'discover.selections.auto',
                  icons: const {
                    false: Icons.queue_music,
                    true: Icons.auto_awesome,
                  },
                  value: auto,
                  items: const {
                    false: 'Suas playlists',
                    true: 'Automáticas',
                  },
                  onChanged: (value) => setState(() => automatic = value),
                ),
        ),
        width: width,
        least: 240,
        most: 360,
        // The cover is square; name and count go below it.
        height: null,
        below: 62 * _grow(context),
        cards: [
          if (auto)
            for (final (playlist, tracks) in autos)
              _AutoCard(
                key: ValueKey('discover.auto.${playlist.id}'),
                playlist: playlist,
                count: tracks.length,
                onTap: () => unawaited(
                  widget.onPlay(tracks, 0, ui(context, playlist.name)),
                ),
              )
          else
            for (final list in lists.take(16))
              _SelectionCard(
                key: ValueKey('discover.playlist.${list['id']}'),
                store: widget.store,
                list: list,
                onTap: () => widget.onPlaylist!(list['id'] as int),
              ),
        ],
      );
    }

    return RememberedBuilder<List<Map<String, Object?>>>(
      reads: widget.store.remembered,
      name: 'playlists',
      load: widget.store.playlists,
      builder: (context, all) {
        final day = now;
        final lists = [
          if (widget.onPlaylist != null)
            for (final list in all ?? const <Map<String, Object?>>[])
              if (((list['track_count'] as num?) ?? 0) > 0) list,
        ]..shuffle(
            math.Random(
              day.year * 10000 + day.month * 100 + day.day + draws * 7919,
            ),
          );
        final settings = widget.settings;
        if (settings == null) return section(lists, const []);
        return AutoPlaylistShelf(
          store: widget.store,
          settings: settings,
          tracks: widget.tracks,
          onPlay: (_, _) {},
          builder: (context, items) => section(lists, items),
        );
      },
    );
  }

  List<Widget> _almost(DiscoverResult value, double width) {
    final cards = [
      for (final album in value.almost)
        if (coverOf(album.tracks) case final track?)
          _AlmostCard(
            key: ValueKey('discover.almost.${track.album}'),
            album: album,
            track: track,
            onTap: () => widget.onAlbum(track),
            onPlay: () => play(album.unheard, track.album),
          ),
    ];
    if (cards.isEmpty) return const [];
    return [
      _Carousel(
        key: const ValueKey('discover.almost'),
        heading: (arrows) => _heading(
          'Quase lá',
          detail: 'Álbuns que você ouviu quase inteiros. Falta pouco para fechar.',
          trailing: arrows,
        ),
        width: width,
        least: 360,
        most: 480,
        height: 182 * _grow(context),
        cards: cards,
      ),
    ];
  }

  List<Widget> _sameWeek(DiscoverResult value, double width) {
    final shown = [
      for (final album in value.sameWeek)
        if (coverOf(album.tracks) case final track?) (album, track),
    ].take(4).toList();
    if (shown.isEmpty) return const [];
    const gap = 32.0;
    // Its padding and the line around it.
    final inner = width - 82;
    final fits = ((inner + gap) / (180 + gap)).floor().clamp(1, 4);
    final columns = fits == 3 && shown.length == 4 ? 2 : fits;
    final side = math
        .min(320.0, (inner - gap * (columns - 1)) / columns)
        .floorToDouble();
    return [
      _heading('Nesta semana, em outros anos'),
      Container(
        key: const ValueKey('discover.week'),
        width: double.infinity,
        padding: const EdgeInsets.all(40),
        decoration: BoxDecoration(
          color: mtInk,
          borderRadius: BorderRadius.circular(40),
          // On a dark page the panel needs an edge.
          border: Border.all(
            color: Theme.of(context).brightness == Brightness.dark
                ? Theme.of(context).colorScheme.outlineVariant
                : mtInk,
          ),
        ),
        child: Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final (i, (album, track)) in shown.indexed)
              SizedBox(
                width: side,
                child: _YearCard(
                  key: ValueKey('discover.week.${album.year}'),
                  album: album,
                  track: track,
                  side: side,
                  ink: _yearInks[i % _yearInks.length],
                  onTap: () => widget.onAlbum(track),
                ),
              ),
          ],
        ),
      ),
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
    final piles = [
      for (final (i, item) in value.discographies.indexed)
        if ([
              for (final album in item.albums)
                if (coverOf(album.tracks) != null) album,
            ]
            case final albums when albums.any((album) => !known(album)))
          (
            artist: item.artist,
            albums: albums,
            tone: _deckTones[i % _deckTones.length],
          ),
    ];
    if (piles.isEmpty) return const [];
    final top = record % piles.length;
    void turn(int by) =>
        setState(() => record = (top + by + piles.length) % piles.length);
    final still = MediaQuery.disableAnimationsOf(context);
    // The next ones show under the card, with their names.
    final next = [
      for (var i = 1; i <= math.min(2, piles.length - 1); i++)
        piles[(top + i) % piles.length],
    ];
    final strip = 50.0 * _grow(context);
    final inset = width >= 980 ? 28.0 : 14.0;
    return [
      _heading(
        'Termine a discografia',
        trailing: piles.length < 2
            ? null
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    uiFormat(
                      context,
                      '${top + 1} de ${piles.length}',
                      '${top + 1} of ${piles.length}',
                    ),
                    key: const ValueKey('discover.discography.position'),
                    style: TextStyle(
                      fontSize: 15,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 12),
                  _Arrow(
                    key: const ValueKey('discover.discography.previous'),
                    forward: false,
                    onPressed: () => turn(-1),
                  ),
                  const SizedBox(width: 8),
                  _Arrow(
                    key: const ValueKey('discover.discography.next'),
                    forward: true,
                    onPressed: () => turn(1),
                  ),
                ],
              ),
      ),
      Stack(
        key: const ValueKey('discover.discography'),
        children: [
          for (var i = next.length; i >= 1; i--)
            Positioned(
              left: inset * i,
              right: inset * i,
              // Behind the card on top; only the last part shows.
              top: 60,
              bottom: strip * (next.length - i),
              child: _PileEdge(
                key: ValueKey('discover.discography.under.$i'),
                name: next[i - 1].artist,
                tone: next[i - 1].tone,
                height: strip,
                onTap: () => turn(i),
              ),
            ),
          Padding(
            padding: EdgeInsets.only(bottom: strip * next.length),
            child: AnimatedSize(
              duration: still
                  ? Duration.zero
                  : const Duration(milliseconds: 240),
              curve: Curves.easeOut,
              alignment: Alignment.topCenter,
              child: AnimatedSwitcher(
                duration: still
                    ? Duration.zero
                    : const Duration(milliseconds: 260),
                switchInCurve: Curves.easeOut,
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween(
                      begin: const Offset(0, .08),
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                ),
                layoutBuilder: (current, previous) => Stack(
                  alignment: Alignment.topCenter,
                  children: [
                    for (final old in previous)
                      Positioned(left: 0, right: 0, top: 0, child: old),
                    ?current,
                  ],
                ),
                child: KeyedSubtree(
                  key: ValueKey('$draws.$top'),
                  child: _record(
                    piles[top].artist,
                    piles[top].albums,
                    piles[top].tone,
                    width,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ];
  }

  Widget _record(
    String artist,
    List<DiscoverAlbum> all,
    _Tone tone,
    double width,
  ) {
    final missing = [
      for (final album in all)
        if (!known(album)) album,
    ];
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
            color: tone.ink,
          ),
        ),
        const SizedBox(height: 14),
        Text(
          uiFormat(
            context,
            '${all.length - missing.length} de ${all.length} álbuns ouvidos',
            '${all.length - missing.length} of ${all.length} albums heard',
          ),
          style: TextStyle(fontSize: 16, color: tone.ink),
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
          back: tone.ink,
          ink: tone.ghost,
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
                tone: tone,
                onTap: () => openAlbum(album),
              ),
          ],
        );
      },
    );
    return Container(
        width: double.infinity,
        constraints: BoxConstraints(minHeight: wide ? 420 : 0),
        padding: EdgeInsets.all(wide ? 40 : 28),
        decoration: BoxDecoration(
          color: tone.paper,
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
    );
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

/// One line of cards. The arrows, the wheel over it, or dragging, bring the
/// others; what fits is always whole.
class _Carousel extends StatefulWidget {
  const _Carousel({
    super.key,
    required this.heading,
    required this.width,
    required this.least,
    required this.most,
    required this.height,
    required this.cards,
    this.below = 0,
  });
  final Widget Function(Widget? arrows) heading;
  final double width, least, most;

  /// Null for square cards, with [below] for what is written under them.
  final double? height;
  final double below;
  final List<Widget> cards;

  @override
  State<_Carousel> createState() => _CarouselState();
}

class _CarouselState extends State<_Carousel> {
  final scroll = ScrollController();
  static const gap = 20.0;

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fits = math.max(
      1,
      ((widget.width + gap) / (widget.least + gap)).floor(),
    );
    final columns = math.min(fits, widget.cards.length);
    final each = math
        .min(widget.most, (widget.width - gap * (columns - 1)) / columns)
        .floorToDouble();
    final more = widget.cards.length > columns;
    void move(int direction) {
      if (!scroll.hasClients) return;
      final step = each + gap;
      final here = (scroll.offset / step).round();
      final to = ((here + direction * columns) * step).clamp(
        0.0,
        scroll.position.maxScrollExtent,
      );
      MediaQuery.disableAnimationsOf(context)
          ? scroll.jumpTo(to)
          : scroll.animateTo(
              to,
              duration: const Duration(milliseconds: 320),
              curve: Curves.easeOutCubic,
            );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        widget.heading(
          !more
              ? null
              : ListenableBuilder(
                  listenable: scroll,
                  builder: (context, _) {
                    final ready =
                        scroll.hasClients && scroll.position.hasContentDimensions;
                    final start = !ready || scroll.offset <= 1;
                    final end =
                        ready &&
                        scroll.offset >= scroll.position.maxScrollExtent - 1;
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _Arrow(
                          forward: false,
                          onPressed: start ? null : () => move(-1),
                        ),
                        const SizedBox(width: 8),
                        _Arrow(
                          forward: true,
                          onPressed: end ? null : () => move(1),
                        ),
                      ],
                    );
                  },
                ),
        ),
        SizedBox(
          height: widget.height ?? each + widget.below,
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(context).copyWith(
              dragDevices: PointerDeviceKind.values.toSet(),
              scrollbars: false,
            ),
            child: ListView.separated(
              controller: scroll,
              scrollDirection: Axis.horizontal,
              itemCount: widget.cards.length,
              separatorBuilder: (_, _) => const SizedBox(width: gap),
              itemBuilder: (_, index) =>
                  SizedBox(width: each, child: widget.cards[index]),
            ),
          ),
        ),
      ],
    );
  }
}

class _Arrow extends StatelessWidget {
  const _Arrow({super.key, required this.forward, required this.onPressed});
  final bool forward;
  final VoidCallback? onPressed;
  @override
  Widget build(BuildContext context) => IconButton.outlined(
    tooltip: ui(context, forward ? 'Próxima' : 'Anterior'),
    style: IconButton.styleFrom(
      minimumSize: const Size.square(40),
      side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
    ),
    onPressed: onPressed,
    icon: MtIcon(
      forward ? Icons.chevron_right : Icons.chevron_left,
      size: 20,
    ),
  );
}

/// A discography waiting under the one on top.
class _PileEdge extends StatelessWidget {
  const _PileEdge({
    super.key,
    required this.name,
    required this.tone,
    required this.height,
    required this.onTap,
  });
  final String name;
  final _Tone tone;
  final double height;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: Material(
      color: tone.paper,
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        hoverColor: Colors.white.withValues(alpha: .08),
        child: Align(
          alignment: Alignment.bottomLeft,
          child: SizedBox(
            height: height,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: MtDesign.headingFont,
                        fontWeight: FontWeight.w700,
                        fontSize: 18,
                        color: tone.ink,
                      ),
                    ),
                  ),
                  MtIcon(Icons.expand_less, size: 20, color: tone.ink),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Place of a card in the grid, in cells.
typedef _Cell = ({int x, int y, int w, int h});

/// Two rows of cards of different sizes that always close the rectangle.
class _Bento extends StatelessWidget {
  const _Bento({
    super.key,
    required this.width,
    required this.columns,
    required this.cards,
    this.mirrored = false,
  });
  final double width;
  final int columns;
  final bool mirrored;
  final List<_MadeCard> cards;

  static const _wideCells = {
    1: [(x: 0, y: 0, w: 3, h: 2)],
    2: [(x: 0, y: 0, w: 3, h: 2), (x: 3, y: 0, w: 3, h: 2)],
    3: [
      (x: 0, y: 0, w: 2, h: 2),
      (x: 2, y: 0, w: 2, h: 2),
      (x: 4, y: 0, w: 2, h: 2),
    ],
    4: [
      (x: 0, y: 0, w: 2, h: 2),
      (x: 2, y: 0, w: 2, h: 2),
      (x: 4, y: 0, w: 2, h: 1),
      (x: 4, y: 1, w: 2, h: 1),
    ],
    5: [
      (x: 0, y: 0, w: 2, h: 2),
      (x: 2, y: 0, w: 2, h: 1),
      (x: 4, y: 0, w: 2, h: 1),
      (x: 2, y: 1, w: 2, h: 1),
      (x: 4, y: 1, w: 2, h: 1),
    ],
    6: [
      (x: 0, y: 0, w: 2, h: 2),
      (x: 2, y: 0, w: 2, h: 1),
      (x: 4, y: 0, w: 1, h: 1),
      (x: 5, y: 0, w: 1, h: 1),
      (x: 2, y: 1, w: 2, h: 1),
      (x: 4, y: 1, w: 2, h: 1),
    ],
    7: [
      (x: 0, y: 0, w: 2, h: 2),
      (x: 2, y: 0, w: 2, h: 1),
      (x: 4, y: 0, w: 1, h: 1),
      (x: 5, y: 0, w: 1, h: 1),
      (x: 2, y: 1, w: 1, h: 1),
      (x: 3, y: 1, w: 1, h: 1),
      (x: 4, y: 1, w: 2, h: 1),
    ],
  };
  static const _mediumCells = {
    1: [(x: 0, y: 0, w: 2, h: 2)],
    2: [(x: 0, y: 0, w: 2, h: 2), (x: 2, y: 0, w: 2, h: 2)],
    3: [
      (x: 0, y: 0, w: 2, h: 2),
      (x: 2, y: 0, w: 2, h: 1),
      (x: 2, y: 1, w: 2, h: 1),
    ],
    4: [
      (x: 0, y: 0, w: 2, h: 2),
      (x: 2, y: 0, w: 2, h: 1),
      (x: 2, y: 1, w: 1, h: 1),
      (x: 3, y: 1, w: 1, h: 1),
    ],
  };
  static const _narrowCells = {
    1: [(x: 0, y: 0, w: 2, h: 2)],
    2: [(x: 0, y: 0, w: 2, h: 1), (x: 0, y: 1, w: 2, h: 1)],
    3: [
      (x: 0, y: 0, w: 2, h: 1),
      (x: 0, y: 1, w: 1, h: 1),
      (x: 1, y: 1, w: 1, h: 1),
    ],
  };

  @override
  Widget build(BuildContext context) {
    const gap = 20.0;
    final cells = List<_Cell>.of(
      (switch (columns) {
        6 => _wideCells,
        4 => _mediumCells,
        _ => _narrowCells,
      })[cards.length]!,
    );
    // Rankings and sets of covers need the wide places; a radio or a decade
    // still reads in a small one. Otherwise the order is kept.
    final waiting = List.of(cards);
    _MadeCard take(_Cell cell) {
      final wide = cell.w > 1;
      final index = waiting.indexWhere(
        cell.h > 1
            ? (c) => c.covers(3).length == 3 && !isTopMix(c.name)
            : wide
            ? (c) => c.needsRoom
            : (c) => !c.needsRoom,
      );
      return waiting.removeAt(index < 0 ? 0 : index);
    }

    // The biggest places choose first.
    final order = List.generate(cells.length, (i) => i)
      ..sort((a, b) {
        final size = (cells[b].w * cells[b].h).compareTo(
          cells[a].w * cells[a].h,
        );
        return size != 0 ? size : a.compareTo(b);
      });
    final placed = {for (final i in order) i: take(cells[i])};
    final cell = (width - gap * (columns - 1)) / columns;
    final row = 240.0 * _grow(context);
    return SizedBox(
      height: row * 2 + gap,
      child: Stack(
        children: [
          for (final (i, place) in cells.indexed)
            Positioned(
              key: ValueKey('discover.made.place.$i'),
              left:
                  (mirrored ? columns - place.x - place.w : place.x) *
                  (cell + gap),
              top: place.y * (row + gap),
              width: cell * place.w + gap * (place.w - 1),
              height: row * place.h + gap * (place.h - 1),
              child: placed[i]!,
            ),
        ],
      ),
    );
  }
}

/// A mix of "Made for you". The drawing tells the kind: covers in a fan,
/// waves of a radio, the digits of a decade, a ranking or a grid. It adapts
/// to the place it gets: big, wide or small.
class _MadeCard extends StatelessWidget {
  const _MadeCard({
    super.key,
    required this.name,
    required this.tracks,
    required this.tone,
    required this.onPlay,
    this.sample,
  });
  final String name;
  final List<Track> tracks;

  /// Lends the cover when there are no songs yet.
  final Track? sample;
  final _Tone tone;
  final VoidCallback onPlay;

  /// A ranking or a set of covers, which a small card would not show.
  bool get needsRoom => isTopMix(name) || !isHomeRadio(homeMixType(name));

  String? get decade => homeMixType(name) == 'decade_radio'
      ? RegExp(r'\d{2}(?=s?$)').firstMatch(homeMixReference(name))?.group(0)
      : null;

  List<Track> covers(int count) => <String, Track>{
    for (final track in [...tracks, ?sample])
      if (track.hasArtwork) '${track.artist}|${track.album}': track,
  }.values.take(count).toList();

  Widget cover(Track track, double side, {double radius = 20}) => ClipRRect(
    borderRadius: BorderRadius.circular(radius),
    child: SizedBox.square(
      dimension: side,
      child: TrackCover(track: track, indicators: false, rounded: false),
    ),
  );

  /// Three covers, the first in front, in a box [size] wide.
  Widget fan(double size, List<Track> found) {
    final front = size * .58, back = size * .48;
    return SizedBox(
      width: size,
      height: size * .74,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (final (i, left, angle) in [
            (1, -size * .04, -12.0),
            (2, size * .56, 12.0),
          ])
            Positioned(
              left: left,
              bottom: 0,
              child: Transform.rotate(
                angle: angle * math.pi / 180,
                child: cover(found[i], back, radius: back * .12),
              ),
            ),
          Positioned(
            left: size * .21,
            bottom: size * .1,
            child: cover(found.first, front, radius: front * .12),
          ),
        ],
      ),
    );
  }

  /// Waves around a round cover, in a square [size] wide.
  Widget rings(double size, List<Track> found) => SizedBox.square(
    dimension: size,
    child: CustomPaint(
      painter: _RingsPainter(tone.ghost),
      child: Center(
        child: found.isEmpty
            ? DecoratedBox(
                decoration: BoxDecoration(
                  color: tone.ghost,
                  shape: BoxShape.circle,
                ),
                child: SizedBox.square(
                  dimension: size * .44,
                  child: MtIcon(
                    Icons.auto_awesome,
                    size: size * .16,
                    color: tone.ink,
                  ),
                ),
              )
            : cover(found.first, size * .44, radius: size),
      ),
    ),
  );

  Widget digits(String number, double size) => Text(
    number,
    textScaler: TextScaler.noScaling,
    softWrap: false,
    style: TextStyle(
      fontFamily: MtDesign.headingFont,
      fontWeight: FontWeight.w800,
      fontSize: size,
      height: 1,
      letterSpacing: -size * .07,
      color: tone.ghost,
    ),
  );

  Widget rank({required int count, required double side}) => Column(
    mainAxisSize: MainAxisSize.min,
    spacing: 10,
    children: [
      for (final (i, track) in tracks.take(count).indexed)
        Row(
          children: [
            SizedBox(
              width: side * .55,
              child: Text(
                '${i + 1}',
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  fontFamily: MtDesign.headingFont,
                  fontWeight: FontWeight.w800,
                  fontSize: side * .56,
                  height: 1,
                  color: tone.ink,
                ),
              ),
            ),
            cover(track, side, radius: side * .2),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                track.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: side > 55 ? 16 : 14,
                  height: 1.2,
                  fontWeight: FontWeight.w600,
                  color: tone.ink,
                ),
              ),
            ),
          ],
        ),
    ],
  );

  Widget grid(double width, List<Track> found) {
    final side = ((width - 24) / 3).floorToDouble();
    return SizedBox(
      width: side * 3 + 24,
      child: Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final track in found.take(found.length < 5 ? 3 : 5))
            cover(track, side, radius: side * .17),
        ],
      ),
    );
  }

  bool get fanned => const {
    'favorites',
    'personal',
    'rediscover',
  }.contains(homeMixType(name));

  /// The drawing for a place of [size].
  Widget picture(Size size, bool big, bool wide) {
    final found = covers(5);
    if (big) {
      if (isTopMix(name)) {
        return Positioned(
          left: 34,
          right: 110,
          bottom: 34,
          child: rank(count: 4, side: 62),
        );
      }
      if (decade case final number?) {
        return Positioned(left: 24, bottom: -28, child: digits(number, 300));
      }
      if (found.length < 3 || isHomeRadio(homeMixType(name))) {
        final side = math.min(size.width, 440.0);
        return Positioned(
          left: (size.width - side) / 2,
          bottom: -side * .25,
          child: rings(side, found),
        );
      }
      if (!fanned) {
        return Positioned(
          left: 34,
          bottom: 34,
          child: grid(math.min(size.width - 68, 366), found),
        );
      }
      final side = math.min(size.width, 440.0);
      return Positioned(
        left: (size.width - side) / 2,
        bottom: 6,
        child: fan(side, found),
      );
    }
    if (wide) {
      if (isTopMix(name)) {
        return Positioned(
          right: 22,
          width: size.width * .47,
          top: 0,
          bottom: 0,
          child: Center(child: rank(count: 3, side: 52)),
        );
      }
      if (decade case final number?) {
        return Positioned(right: 14, bottom: -24, child: digits(number, 216));
      }
      if (found.length < 3 || isHomeRadio(homeMixType(name))) {
        return Positioned(
          right: -46,
          bottom: -36,
          child: rings(size.height * 1.28, found),
        );
      }
      return Positioned(
        right: 12,
        bottom: 24,
        child: fan(size.width * .5, found),
      );
    }
    if (decade case final number?) {
      return Positioned(left: 12, bottom: -12, child: digits(number, 132));
    }
    if (isHomeRadio(homeMixType(name)) || found.isEmpty) {
      return Positioned(left: -22, bottom: -28, child: rings(172, found));
    }
    return Positioned(
      left: 22,
      bottom: 20,
      child: Transform.rotate(
        angle: -6 * math.pi / 180,
        child: cover(found.first, 96, radius: 16),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final type = homeMixType(name), reference = homeMixReference(name);
    final parts = homeMixLabel(context, name).split(' · ');
    final title = parts.length > 1 && type == 'genres'
        ? parts.join(' ')
        : parts.first;
    final count = tracks.isEmpty
        ? null
        : uiCount(context, tracks.length, 'faixa', 'faixas');
    final about = reference.isNotEmpty
        ? reference
        : parts.length > 1 && type != 'genres'
        ? parts.skip(1).join(' · ')
        : null;
    return LayoutBuilder(
      builder: (context, box) {
        final size = box.biggest;
        final big = size.height > 380 * _grow(context);
        final wide = !big && size.width >= 300;
        final side = big
            ? 34.0
            : wide
            ? 28.0
            : 20.0;
        final detail = [
          ?about,
          if (!isTopMix(name) && (about == null || big)) ?count,
        ].join(' · ');
        return Semantics(
          button: true,
          child: Material(
            color: tone.paper,
            borderRadius: BorderRadius.circular(big || wide ? 38 : 30),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Positioned.fill(
                  child: ExcludeSemantics(
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [picture(size, big, wide)],
                    ),
                  ),
                ),
                Positioned(
                  left: side,
                  top: side,
                  width: wide ? size.width * .43 : size.width - side * 2,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FittedTitle(
                        title,
                        maxLines: big || !wide ? 2 : 3,
                        minSize: 15,
                        style: TextStyle(
                          fontFamily: MtDesign.headingFont,
                          fontWeight: FontWeight.w800,
                          fontSize: big
                              ? 44
                              : wide
                              ? 28
                              : 22,
                          height: 1.02,
                          letterSpacing: big ? -1.1 : -.5,
                          color: tone.ink,
                        ),
                      ),
                      if (detail.isNotEmpty) ...[
                        SizedBox(height: big ? 10 : 6),
                        Text(
                          detail,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: big
                                ? 16
                                : wide
                                ? 14
                                : 13,
                            color: tone.ink,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    onTap: onPlay,
                    hoverColor: Colors.white.withValues(alpha: .08),
                  ),
                ),
                Positioned(
                  left: wide ? 26 : null,
                  right: wide
                      ? null
                      : big
                      ? 28
                      : 16,
                  bottom: big
                      ? 28
                      : wide
                      ? 24
                      : 16,
                  child: _PlayDot(
                    tooltip: 'Tocar agora',
                    onPressed: onPlay,
                    size: big
                        ? 66
                        : wide
                        ? 50
                        : 44,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _RingsPainter extends CustomPainter {
  const _RingsPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * .044
      ..color = color;
    for (final part in [.29, .385, .48]) {
      canvas.drawCircle(size.center(Offset.zero), size.width * part, line);
    }
  }

  @override
  bool shouldRepaint(_RingsPainter old) => old.color != color;
}

/// An automatic playlist: its name over the color of the cover the app drew.
class _AutoCard extends StatelessWidget {
  const _AutoCard({
    super.key,
    required this.playlist,
    required this.count,
    required this.onTap,
  });
  final SmartPlaylist playlist;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: Material(
      color: AutoPlaylistArt.baseOf(playlist.id),
      borderRadius: BorderRadius.circular(30),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedTitle(
                    ui(context, playlist.name),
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
                    uiCount(context, count, 'faixa', 'faixas'),
                    style: const TextStyle(fontSize: 14, color: Colors.white),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ExcludeSemantics(
                child: IgnorePointer(
                  child: AutoPlaylistArt(seed: playlist.id),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// An album with a few songs left: one mark for each song, lit when heard.
class _AlmostCard extends StatelessWidget {
  const _AlmostCard({
    super.key,
    required this.album,
    required this.track,
    required this.onTap,
    required this.onPlay,
  });
  final DiscoverAlbum album;
  final Track track;
  final VoidCallback onTap, onPlay;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final left = album.unheard.length, missing = album.unheard.toSet();
    return Material(
      color: colors.surfaceContainer,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(32),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: SizedBox.square(
                  dimension: 142,
                  child: TrackCover(
                    track: track,
                    indicators: false,
                    rounded: false,
                  ),
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      track.album,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: MtDesign.headingFont,
                        fontWeight: FontWeight.w700,
                        fontSize: 22,
                        height: 1.15,
                        letterSpacing: -.4,
                        color: colors.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      track.albumArtistNames.join(', '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 12),
                    ExcludeSemantics(
                      child: Row(
                        spacing: 3,
                        children: [
                          for (final id in album.tracks.take(30))
                            Expanded(
                              child: Container(
                                height: 10,
                                decoration: BoxDecoration(
                                  color: missing.contains(id)
                                      ? colors.outlineVariant
                                      : readableAccent(
                                          colors.primary,
                                          colors.surfaceContainer,
                                          minimum: 3,
                                        ),
                                  borderRadius: BorderRadius.circular(5),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            left == 1
                                ? uiFormat(
                                    context,
                                    'Falta 1 faixa',
                                    '1 track left',
                                  )
                                : uiFormat(
                                    context,
                                    'Faltam $left faixas',
                                    '$left tracks left',
                                  ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: colors.onSurface,
                            ),
                          ),
                        ),
                        IconButton.filled(
                          tooltip: ui(context, 'Tocar o que falta'),
                          style: IconButton.styleFrom(
                            backgroundColor: colors.onSurface,
                            foregroundColor: colors.surface,
                            minimumSize: const Size.square(42),
                          ),
                          onPressed: onPlay,
                          icon: MtIcon(
                            Icons.play_arrow,
                            size: 22,
                            color: colors.surface,
                          ),
                        ),
                      ],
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
}

/// The album of this week in an earlier year.
class _YearCard extends StatelessWidget {
  const _YearCard({
    super.key,
    required this.album,
    required this.track,
    required this.side,
    required this.ink,
    required this.onTap,
  });
  final DiscoverAlbum album;
  final Track track;
  final double side;
  final Color ink;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: InkWell(
      onTap: onTap,
      hoverColor: Colors.transparent,
      highlightColor: Colors.transparent,
      splashFactory: NoSplash.splashFactory,
      borderRadius: BorderRadius.circular(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedTitle(
            '${album.year}',
            maxLines: 1,
            style: TextStyle(
              fontFamily: MtDesign.headingFont,
              fontWeight: FontWeight.w800,
              fontSize: 64,
              height: 1,
              letterSpacing: -3,
              color: ink,
            ),
          ),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: SizedBox.square(
              dimension: side,
              child: TrackCover(
                track: track,
                indicators: false,
                rounded: false,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            track.album,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: _paper,
            ),
          ),
          Text(
            uiFormat(
              context,
              '${album.yearPlays} reproduções naquela semana',
              '${album.yearPlays} plays that week',
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              color: _paper.withValues(alpha: .78),
            ),
          ),
        ],
      ),
    ),
  );
}

class _SelectionCard extends StatelessWidget {
  const _SelectionCard({
    super.key,
    required this.store,
    required this.list,
    required this.onTap,
  });
  final LibraryStore store;
  final Map<String, Object?> list;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    hoverColor: Colors.transparent,
    highlightColor: Colors.transparent,
    splashFactory: NoSplash.splashFactory,
    borderRadius: BorderRadius.circular(28),
    onTap: onTap,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AspectRatio(
          aspectRatio: 1,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: PlaylistArtwork(
              store: store,
              id: list['id'] as int,
              hasCover: list['has_cover'] == 1,
              revision: 0,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          list['name'] as String,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        Text(
          uiCount(context, list['track_count'], 'faixa', 'faixas'),
          maxLines: 1,
          style: TextStyle(
            fontSize: 13,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    ),
  );
}

class _PlayDot extends StatelessWidget {
  const _PlayDot({
    required this.tooltip,
    required this.onPressed,
    this.size = 48,
  });
  final double size;
  final String tooltip;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => IconButton.filled(
    tooltip: ui(context, tooltip),
    style: IconButton.styleFrom(
      backgroundColor: mtInk,
      foregroundColor: _paper,
      minimumSize: Size.square(size),
    ),
    onPressed: onPressed,
    icon: MtIcon(Icons.play_arrow, size: size / 2, color: _paper),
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
    required this.tone,
    required this.onTap,
  });
  final double side;
  final Track track;
  final bool heard;
  final _Tone tone;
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
        color: tone.ghost,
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
                    color: tone.ghost,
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
                        color: tone.ink,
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

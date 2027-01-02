import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../domain/track.dart';
import '../library/home_catalog.dart';
import 'design_icon.dart';
import 'design_tokens.dart';
import 'home_mix_picker.dart';
import 'mood_cards.dart';
import 'now_playing_artwork.dart';
import 'page_wait.dart';
import 'ui_language.dart';
import 'vivid.dart';

/// "Made for you", on Home and in Discover: the mixes of the day as cards of
/// different sizes, each kind with its own drawing, in sets with a filter.
class MadeForYou extends StatefulWidget {
  const MadeForYou({
    super.key,
    required this.width,
    required this.mixes,
    required this.onPlay,
    this.prefix = 'discover.made',
    this.sampleOf,
    this.menuOf,
    this.buttons = const [],
    this.headingSize = 30,
    this.headingTop = 24,
    this.waiting = false,
  });

  /// The mixes are still to come: their place is kept.
  final bool waiting;
  final double width;
  final Map<String, List<Track>> mixes;
  final void Function(String name, List<Track> tracks) onPlay;
  final String prefix;

  /// Lends a cover to a mix that is put together when it plays.
  final Track? Function(String name)? sampleOf;
  final Widget? Function(String name, List<Track> tracks)? menuOf;

  /// After the arrows.
  final List<Widget> buttons;
  final double headingSize, headingTop;

  @override
  State<MadeForYou> createState() => _MadeForYouState();
}

class _MadeForYouState extends State<MadeForYou> {
  String group = 'all';
  int page = 0;

  @override
  Widget build(BuildContext context) {
    final groups = {
      'all': 'Todos',
      for (final (id, label) in const [
        ('mixes', 'Mixes'),
        ('moods', 'Humores'),
        ('radios', 'Rádios'),
        ('smart', 'Inteligentes'),
        ('lastfm', 'Scrobbles'),
      ])
        if (widget.mixes.keys.any((name) => mixInGroup(name, id))) id: label,
    };
    final chosen = groups.containsKey(group) ? group : 'all';
    final cards = [
      for (final (i, MapEntry(key: name, value: tracks))
          in widget.mixes.entries.indexed)
        if (mixInGroup(name, chosen))
          MadeCard(
            key: ValueKey('${widget.prefix}.$name'),
            name: name,
            tracks: tracks,
            sample: tracks.isEmpty ? widget.sampleOf?.call(name) : null,
            // The color belongs to the mix, not to its place in the filter.
            tone: toneAt(context, i),
            menu: widget.menuOf?.call(name, tracks),
            onPlay: () => widget.onPlay(name, tracks),
          ),
    ];
    if (cards.isEmpty) {
      return widget.waiting
          ? Padding(
              padding: EdgeInsets.only(top: widget.headingTop),
              child: const PageWait.blocks(height: 560),
            )
          : const SizedBox.shrink();
    }
    final columns = widget.width >= 1100
        ? 6
        : widget.width >= 680
        ? 4
        : 2;
    final pages = madePages(cards, columns);
    final at = page % pages.length;
    void turn(int by) =>
        setState(() => page = (at + by + pages.length) % pages.length);
    final filter = groups.length < 3
        ? null
        : MtSegments<String>(
            key: ValueKey('${widget.prefix}.filter'),
            keyPrefix: '${widget.prefix}.filter',
            icons: mixGroupIcons,
            value: chosen,
            items: groups,
            onChanged: (value) => setState(() {
              group = value;
              // Another filter starts from its first cards.
              page = 0;
            }),
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.only(top: widget.headingTop, bottom: 20),
          child: Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 24,
                  runSpacing: 14,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Semantics(
                      header: true,
                      child: UiText(
                        'Feito para você',
                        style: TextStyle(
                          fontFamily: MtDesign.headingFont,
                          fontWeight: FontWeight.w700,
                          fontSize: widget.headingSize,
                          height: 1.1,
                          letterSpacing: -widget.headingSize * .02,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                    ),
                    ?filter,
                  ],
                ),
              ),
              const SizedBox(width: 16),
              if (pages.length > 1) ...[
                Text(
                  uiFormat(
                    context,
                    '${at + 1} de ${pages.length}',
                    '${at + 1} of ${pages.length}',
                  ),
                  key: ValueKey('${widget.prefix}.position'),
                  style: TextStyle(
                    fontSize: 15,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 12),
                RowArrow(
                  key: ValueKey('${widget.prefix}.previous'),
                  forward: false,
                  onPressed: () => turn(-1),
                ),
                const SizedBox(width: 8),
                RowArrow(
                  key: ValueKey('${widget.prefix}.next'),
                  forward: true,
                  onPressed: () => turn(1),
                ),
              ],
              for (final button in widget.buttons) ...[
                const SizedBox(width: 8),
                button,
              ],
            ],
          ),
        ),
        AnimatedSwitcher(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 220),
          child: MadeBento(
            key: ValueKey('$chosen.$at.$columns'),
            prefix: widget.prefix,
            width: widget.width,
            columns: columns,
            // The big card changes sides from one set to the next.
            mirrored: at.isOdd,
            cards: pages[at],
          ),
        ),
      ],
    );
  }
}

/// Sets of cards that fill two rows, all about the same length.
List<List<MadeCard>> madePages(List<MadeCard> cards, int columns) {
  final room = switch (columns) {
    6 => 7,
    4 => 4,
    _ => 3,
  };
  final count = (cards.length / room).ceil();
  final pages = <List<MadeCard>>[];
  var from = 0;
  for (var i = 0; i < count; i++) {
    final length = ((cards.length - from) / (count - i)).ceil();
    pages.add(cards.sublist(from, from + length));
    from += length;
  }
  return pages;
}

/// Place of a card in the grid, in cells.
typedef MadeCell = ({int x, int y, int w, int h});

/// Two rows of cards of different sizes that always close the rectangle.
class MadeBento extends StatelessWidget {
  const MadeBento({
    super.key,
    required this.width,
    required this.columns,
    required this.cards,
    this.mirrored = false,
    this.prefix = 'discover.made',
  });
  final String prefix;
  final double width;
  final int columns;
  final bool mirrored;
  final List<MadeCard> cards;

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
    final cells = List<MadeCell>.of(
      (switch (columns) {
        6 => _wideCells,
        4 => _mediumCells,
        _ => _narrowCells,
      })[cards.length]!,
    );
    // Rankings and sets of covers need the wide places; a radio or a decade
    // still reads in a small one. Otherwise the order is kept.
    final waiting = List.of(cards);
    MadeCard take(MadeCell cell) {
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
    final row = 240.0 * letterGrowth(context);
    return SizedBox(
      height: row * 2 + gap,
      child: Stack(
        children: [
          for (final (i, place) in cells.indexed)
            Positioned(
              key: ValueKey('$prefix.place.$i'),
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
class MadeCard extends StatelessWidget {
  const MadeCard({
    super.key,
    required this.name,
    required this.tracks,
    required this.tone,
    required this.onPlay,
    this.sample,
    this.menu,
  });

  /// More that can be done with it, in the corner of the card.
  final Widget? menu;
  final String name;
  final List<Track> tracks;

  /// Lends the cover when there are no songs yet.
  final Track? sample;
  final Tone tone;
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
      painter: RingsPainter(tone.ghost),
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
    'moods',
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
    final about = mixMood(name) != null
        ? moodAbout(context, mixMood(name)!)
        : reference.isNotEmpty
        ? reference
        : parts.length > 1 && type != 'genres'
        ? parts.skip(1).join(' · ')
        : null;
    return LayoutBuilder(
      builder: (context, box) {
        final size = box.biggest;
        final big = size.height > 380 * letterGrowth(context);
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
                      children: [
                        // Each mood has a wave of its own, behind the covers.
                        if (mixMood(name) case final mood?)
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: big
                                ? size.height * .2
                                : wide
                                ? 22
                                : 14,
                            height: big ? 150 : 96,
                            child: CustomPaint(
                              painter: MoodWave(mood, tone.ghost),
                            ),
                          ),
                        picture(size, big, wide),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  left: side,
                  top: side,
                  width: wide
                      ? size.width * .43
                      : size.width - side * 2 - (menu == null ? 0 : 20),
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
                          // What a mood is good for does not fit in one.
                          maxLines: mixMood(name) == null ? 1 : 2,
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
                if (menu case final menu?)
                  Positioned(
                    right: big ? 14 : 4,
                    top: big ? 16 : 6,
                    child: IconTheme.merge(
                      data: IconThemeData(color: tone.ink),
                      child: IconButtonTheme(
                        data: IconButtonThemeData(
                          style: IconButton.styleFrom(
                            foregroundColor: tone.ink,
                          ),
                        ),
                        child: menu,
                      ),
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
                  child: PlayDot(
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


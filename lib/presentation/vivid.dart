import 'dart:math' as math;

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';

import '../domain/track.dart';
import 'design_icon.dart';
import 'design_tokens.dart';
import 'palette.dart';
import 'now_playing_artwork.dart';
import 'ui_language.dart';

// The pieces of the vivid design: cards with colors of their own, big numbers,
// covers in a fan and waves around a round picture. The pages only place them.

const mtPaper = Color(0xfff4f0e8);

/// A big card has its own colors, the same in both themes: [paper] behind and
/// [ink] for what is written over it (4.5:1 or more).
class Tone {
  const Tone(this._paper, this._ink, this._ghost);
  final Color _paper, _ink, _ghost;
  Color get paper => Palette.of(_paper, _paper, Shade.paper);
  Color get ink => Palette.of(_ink, _paper, Shade.ink);
  Color get ghost => Palette.of(_ghost, _paper, Shade.ghost);

  /// The same, for a picture that is saved or shared.
  Tone get fixed => FixedTone(_paper, _ink, _ghost);
}

/// A [Tone] that is always itself: the accent, and the pictures made to keep
/// or to share.
class FixedTone extends Tone {
  const FixedTone(super.paper, super.ink, super.ghost);
  @override
  Color get paper => _paper;
  @override
  Color get ink => _ink;
  @override
  Color get ghost => _ghost;
}

int wholePercent(double share) {
  final value = (share * 100).round();
  // "0%" and "100%" only when it is exactly that.
  if (value == 0 && share > 0) return 1;
  if (value == 100 && share < 1) return 99;
  return value;
}

Widget solidButton({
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
double letterGrowth(BuildContext context) =>
    (MediaQuery.textScalerOf(context).scale(20) / 20).clamp(1.0, 1.6);

class BlocksPainter extends CustomPainter {
  const BlocksPainter(
    this.filled,
    this.on,
    this.off, {
    this.columns = 10,
    this.rows = 10,
  });
  final int columns, rows;
  final int filled;
  final Color on, off;

  @override
  void paint(Canvas canvas, Size size) {
    final gap = size.width * .022;
    final side = (size.width - gap * (columns - 1)) / columns;
    final lit = Paint()..color = on, dim = Paint()..color = off;
    for (var i = 0; i < columns * rows; i++) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            (i % columns) * (side + gap),
            (i ~/ columns) * (side + gap),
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
  bool shouldRepaint(BlocksPainter old) =>
      old.filled != filled || old.on != on || old.off != off;
}


/// One line of cards. The arrows, the wheel over it, or dragging, bring the
/// others; what fits is always whole.
class CardCarousel extends StatefulWidget {
  const CardCarousel({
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
  State<CardCarousel> createState() => _CardCarouselState();
}

class _CardCarouselState extends State<CardCarousel> {
  // The place kept is the one of the page around it.
  final scroll = ScrollController(keepScrollOffset: false);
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
                        RowArrow(
                          forward: false,
                          onPressed: start ? null : () => move(-1),
                        ),
                        const SizedBox(width: 8),
                        RowArrow(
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

class RowArrow extends StatelessWidget {
  const RowArrow({super.key, required this.forward, required this.onPressed});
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

class RingsPainter extends CustomPainter {
  const RingsPainter(this.color);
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
  bool shouldRepaint(RingsPainter old) => old.color != color;
}

class PlayDot extends StatelessWidget {
  const PlayDot({
    super.key,
    required this.tooltip,
    required this.onPressed,
    this.size = 48,
    this.icon = Icons.play_arrow,
  });
  final IconData icon;
  final double size;
  final String tooltip;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => IconButton.filled(
    tooltip: ui(context, tooltip),
    style: IconButton.styleFrom(
      backgroundColor: mtInk,
      foregroundColor: mtPaper,
      minimumSize: Size.square(size),
    ),
    onPressed: onPressed,
    icon: MtIcon(icon, size: size / 2, color: mtPaper),
  );
}

const violetTone = Tone(
  Color(0xff5b3fc4),
  Color(0xfff2edff),
  Color(0xff7a60dc),
);
const amberTone = Tone(Color(0xfff2c14e), Color(0xff2e1d02), Color(0xffd99b1e));
const tealTone = Tone(Color(0xff1f7a6d), Color(0xffeafbf6), Color(0xff2f9384));
const roseTone = Tone(Color(0xffffb3d1), Color(0xff3d0b24), Color(0xfff08fb8));
const blueTone = Tone(Color(0xff214e9c), Color(0xfff0f5ff), Color(0xff3a6bc2));
const limeTone = Tone(Color(0xffb7e07a), Color(0xff17300b), Color(0xff9acb55));
const plumTone = Tone(Color(0xff8a2f5e), Colors.white, Color(0xffa9497b));
const clayTone = Tone(Color(0xff7a3e12), Color(0xfffff1e2), Color(0xff9a5a2a));

/// The accent as a card: it follows the cover or the color chosen in Settings.
Tone accentTone(BuildContext context) {
  final color = Theme.of(context).colorScheme.primary;
  final ink = onAccentColor(color);
  return FixedTone(color, ink, Color.lerp(color, ink, .14)!);
}

/// The dark card of numbers. Over a dark page it is a step lighter, so its
/// edge still shows.
Tone nightTone(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? const Tone(Color(0xff263135), mtPaper, Color(0xff3d4b50))
    : const Tone(mtInk, mtPaper, Color(0xff3b382f));

/// One color after the other, the accent first; neighbors never repeat.
Tone toneAt(BuildContext context, int index) {
  const rest = [
    violetTone,
    amberTone,
    tealTone,
    roseTone,
    blueTone,
    limeTone,
    plumTone,
  ];
  final i = index % (rest.length + 1);
  return i == 0 ? accentTone(context) : rest[i - 1];
}

/// The color a name always gets, whatever its place in a list.
Tone toneFor(BuildContext context, String name) {
  var sum = 0;
  for (final unit in name.codeUnits) {
    sum = (sum * 31 + unit) & 0xffff;
  }
  return toneAt(context, sum);
}

TextStyle displayStyle(double size, {Color? color, double height = 1}) =>
    TextStyle(
      fontFamily: MtDesign.headingFont,
      fontWeight: FontWeight.w800,
      fontSize: size,
      height: height,
      letterSpacing: -size * .026,
      color: color,
    );

/// A card of the vivid design. [art] is drawn behind, the whole card answers
/// to a click and [action] stays over it.
class VividCard extends StatelessWidget {
  const VividCard({
    super.key,
    required this.tone,
    this.onTap,
    this.art = const [],
    this.children = const [],
    this.action,
    this.radius = 36,
    this.label,
  });
  final Tone tone;
  final VoidCallback? onTap;

  /// Positioned children: the drawing, then what is written, then buttons.
  final List<Widget> art, children;
  final Widget? action;
  final double radius;

  /// Read aloud in place of the drawing.
  final String? label;

  @override
  Widget build(BuildContext context) => Semantics(
    button: onTap != null,
    label: label,
    child: Material(
      color: tone.paper,
      borderRadius: BorderRadius.circular(radius),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (art.isNotEmpty)
            Positioned.fill(
              child: ExcludeSemantics(
                child: Stack(clipBehavior: Clip.none, children: art),
              ),
            ),
          ...children,
          if (onTap != null)
            Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: onTap,
                hoverColor: tone.ink.withValues(alpha: .06),
              ),
            ),
          ?action,
        ],
      ),
    ),
  );
}

/// Name and detail at the top of a card.
class CardHeading extends StatelessWidget {
  const CardHeading(
    this.title, {
    super.key,
    this.detail,
    required this.tone,
    this.size = 30,
    this.detailSize = 14,
    this.maxLines = 2,
  });
  final String title;
  final String? detail;
  final Tone tone;
  final double size, detailSize;
  final int maxLines;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      FittedTitle(
        title,
        maxLines: maxLines,
        minSize: 14,
        style: displayStyle(size, color: tone.ink, height: 1.03),
      ),
      if (detail case final detail? when detail.isNotEmpty) ...[
        SizedBox(height: size > 32 ? 10 : 6),
        Text(
          detail,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: detailSize, height: 1.3, color: tone.ink),
        ),
      ],
    ],
  );
}

/// A number or a word as part of the drawing of a card.
class GhostText extends StatelessWidget {
  const GhostText(this.text, this.size, this.color, {super.key});
  final String text;
  final double size;
  final Color color;
  @override
  Widget build(BuildContext context) => Text(
    text,
    textScaler: TextScaler.noScaling,
    softWrap: false,
    style: displayStyle(size, color: color).copyWith(letterSpacing: -size * .07),
  );
}

/// A number that is the subject of its card.
class BigNumber extends StatelessWidget {
  const BigNumber(this.text, this.size, this.color, {super.key});
  final String text;
  final double size;
  final Color color;
  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerLeft,
    child: Text(
      text,
      textScaler: TextScaler.noScaling,
      maxLines: 1,
      style: displayStyle(
        size,
        color: color,
      ).copyWith(letterSpacing: -size * .05),
    ),
  );
}

/// A cover with corners in proportion to its size.
class ToneCover extends StatelessWidget {
  const ToneCover(this.track, this.side, {super.key, this.radius});
  final Track? track;
  final double side;
  final double? radius;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(radius ?? side * .13),
    child: SizedBox.square(
      dimension: side,
      child: TrackCover(track: track, indicators: false, rounded: false),
    ),
  );
}

/// One track of each album of [tracks], those with a cover, up to [count].
List<Track> coverSamples(Iterable<Track> tracks, int count) {
  final found = <String, Track>{};
  for (final track in tracks) {
    if (!track.hasArtwork) continue;
    found.putIfAbsent('${track.artist}|${track.album}', () => track);
    if (found.length == count) break;
  }
  return found.values.toList();
}

/// Up to three covers, the first in front, in a box [size] wide.
class CoverFan extends StatelessWidget {
  const CoverFan(this.tracks, this.size, {super.key});
  final List<Track> tracks;
  final double size;
  @override
  Widget build(BuildContext context) {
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
            if (i < tracks.length)
              Positioned(
                left: left,
                bottom: 0,
                child: Transform.rotate(
                  angle: angle * math.pi / 180,
                  child: ToneCover(tracks[i], back),
                ),
              ),
          if (tracks.isNotEmpty)
            Positioned(
              left: size * .21,
              bottom: size * .1,
              child: ToneCover(tracks.first, front),
            ),
        ],
      ),
    );
  }
}

/// Waves around a round picture, in a square [size] wide.
class RingPicture extends StatelessWidget {
  const RingPicture({
    super.key,
    required this.size,
    required this.tone,
    required this.child,
    this.share = .46,
  });
  final double size, share;
  final Tone tone;
  final Widget child;
  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(
      painter: RingsPainter(tone.ghost),
      child: Center(
        child: ClipOval(
          child: SizedBox.square(dimension: size * share, child: child),
        ),
      ),
    ),
  );
}

/// The colored opening of a page: what it is, its name, its numbers and its
/// buttons, with [art] on the right. [aside] stands beside it when there is
/// room, below it otherwise.
class PageHero extends StatelessWidget {
  const PageHero({
    super.key,
    required this.tone,
    required this.kind,
    required this.title,
    required this.about,
    required this.actions,
    this.art,
    this.aside,
    this.titleSize = 88,
    this.artShare = .46,
    this.titleKey,
  });
  final Tone tone;
  final String kind, title;
  final Key? titleKey;

  /// Lines under the name.
  final List<Widget> about;
  final List<Widget> actions;

  /// Builds the drawing for the room it gets.
  final Widget Function(BuildContext context, Size room)? art;
  final Widget? aside;
  final double titleSize, artShare;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final width = box.maxWidth;
      final beside = aside != null && width >= 1000;
      final own = beside ? width - 320 : width;
      final roomy = own >= 700;
      final height = math.max(400.0, 400.0 * letterGrowth(context));
      final words = Column(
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
            title,
            key: titleKey,
            maxLines: 3,
            minSize: 22,
            style: displayStyle(
              !roomy
                  ? math.min(titleSize, 48)
                  : title.length > 44
                  ? titleSize * .5
                  : title.length > 22
                  ? titleSize * .66
                  : titleSize,
              color: tone.ink,
            ),
          ),
          const SizedBox(height: 16),
          DefaultTextStyle.merge(
            style: TextStyle(fontSize: 16, height: 1.45, color: tone.ink),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: about,
            ),
          ),
        ],
      );
      final buttons = Theme(
        data: inkTheme(context, tone),
        child: Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: actions,
        ),
      );
      final card = Material(
        color: tone.paper,
        borderRadius: BorderRadius.circular(40),
        clipBehavior: Clip.antiAlias,
        child: roomy
            ? SizedBox(
                height: height,
                child: Stack(
                  children: [
                    if (art case final art?)
                      Positioned(
                        right: 0,
                        top: 0,
                        bottom: 0,
                        width: own * artShare,
                        child: art(context, Size(own * artShare, height)),
                      ),
                    Positioned(
                      left: 40,
                      top: 40,
                      bottom: 40,
                      width: own * (art == null ? 1 : 1 - artShare) - 56,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Scrolls only if the letters are too big for it.
                          Expanded(child: SingleChildScrollView(child: words)),
                          const SizedBox(height: 16),
                          buttons,
                        ],
                      ),
                    ),
                  ],
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (art case final art?)
                    ClipRect(
                      child: SizedBox(
                        height: 240,
                        child: art(context, Size(own, 240)),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.all(26),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [words, const SizedBox(height: 24), buttons],
                    ),
                  ),
                ],
              ),
      );
      if (aside == null) return card;
      if (!beside) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [card, const SizedBox(height: 20), aside!],
        );
      }
      return SizedBox(
        height: height,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: card),
            const SizedBox(width: 20),
            SizedBox(width: 300, child: aside),
          ],
        ),
      );
    },
  );
}

/// Buttons drawn with the ink of the card they are on.
ThemeData inkTheme(BuildContext context, Tone tone) {
  final theme = Theme.of(context);
  const size = Size.square(50);
  return theme.copyWith(
    colorScheme: theme.colorScheme.copyWith(
      primary: tone.ink,
      onPrimary: tone.paper,
      onSurface: tone.ink,
      onSurfaceVariant: tone.ink,
      outline: tone.ink,
      outlineVariant: tone.ink,
      secondaryContainer: tone.ink,
      onSecondaryContainer: tone.paper,
    ),
    iconTheme: theme.iconTheme.copyWith(color: tone.ink),
    // The menus open over the page, not over the card.
    popupMenuTheme: theme.popupMenuTheme.copyWith(
      labelTextStyle: WidgetStatePropertyAll(
        theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.onSurface),
      ),
    ),
    dividerTheme: DividerThemeData(color: theme.colorScheme.outlineVariant),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: tone.ink,
        foregroundColor: tone.paper,
        minimumSize: const Size(0, 50),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        shape: const StadiumBorder(),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: tone.ink,
        side: BorderSide(color: tone.ink, width: 1.6),
        minimumSize: const Size(0, 50),
        padding: const EdgeInsets.symmetric(horizontal: 22),
        shape: const StadiumBorder(),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: tone.ink,
        minimumSize: const Size(0, 50),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(size),
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? tone.ink
              : Colors.transparent,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? tone.paper : tone.ink,
        ),
        side: WidgetStatePropertyAll(BorderSide(color: tone.ink, width: 1.6)),
        shape: const WidgetStatePropertyAll(CircleBorder()),
      ),
    ),
  );
}

/// How much of something was heard: blocks and a big number, beside a
/// [PageHero] or alone.
class HeardCard extends StatelessWidget {
  const HeardCard({super.key, required this.heard, required this.total});
  final int heard, total;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final paper = dark ? mtPaper : mtInk, ink = dark ? mtInk : mtPaper;
    final percent = wholePercent(total == 0 ? 0 : heard / total);
    final left = total - heard;
    final few = total > 0 && total <= 24;
    final on = readableAccent(
      Theme.of(context).colorScheme.primary,
      paper,
      minimum: 3,
    );
    final off = dark ? const Color(0xffdad4c8) : const Color(0xff3b382f);
    final marks = few
        ? Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 5,
            children: [
              for (var i = 0; i < math.min(total, 12); i++)
                // Thinner when the letters leave less room.
                Flexible(
                  child: Container(
                    height: 9,
                    decoration: BoxDecoration(
                      // The share of a longer album still fits.
                      color: i < (heard * math.min(total, 12) / total).round()
                          ? on
                          : off,
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
                ),
            ],
          )
        : AspectRatio(
            aspectRatio: 8 / 6,
            child: CustomPaint(
              painter: BlocksPainter(
                (percent * 48 / 100).round(),
                on,
                off,
                columns: 8,
                rows: 6,
              ),
            ),
          );
    final note = left <= 0
        ? uiFormat(context, 'Você já ouviu tudo', 'You heard all of it')
        : left == 1
        ? uiFormat(context, 'Falta ouvir 1 faixa', '1 track left to hear')
        : uiFormat(
            context,
            'Faltam ${thousands(context, left)} faixas para ouvir',
            '${thousands(context, left)} tracks left to hear',
          );
    return Container(
      padding: const EdgeInsets.all(30),
      decoration: BoxDecoration(
        color: paper,
        borderRadius: BorderRadius.circular(40),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final title = Text(
            uiFormat(context, 'Quanto você já ouviu', 'How much you heard'),
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: ink,
            ),
          );
          final numbers = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              BigNumber(few ? '$heard/$total' : '$percent%', 80, ink),
              const SizedBox(height: 10),
              Text(note, style: TextStyle(fontSize: 14, color: ink)),
            ],
          );
          if (box.maxHeight.isFinite) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                title,
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    child: Align(alignment: Alignment.centerLeft, child: marks),
                  ),
                ),
                numbers,
              ],
            );
          }
          return Row(
            children: [
              SizedBox(width: 130, child: marks),
              const SizedBox(width: 28),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [title, const SizedBox(height: 12), numbers],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// 30790 as "30.790" in Portuguese and "30,790" in English.
String thousands(BuildContext context, int value) => '$value'.replaceAllMapped(
  RegExp(r'(\d)(?=(\d{3})+$)'),
  (m) => '${m[1]}${uiFormat(context, '.', ',')}',
);

/// Every length of listening or of music is told in minutes: "41.400 min".
/// Rounded down from the whole, so that the same total reads the same on
/// every page.
String minutesOf(BuildContext context, Duration time) =>
    '${thousands(context, time.inMinutes)} min';

/// A plain card for lists and charts between the colored ones.
class PaperPanel extends StatelessWidget {
  const PaperPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(28),
    this.radius = 36,
  });
  final Widget child;
  final EdgeInsets padding;
  final double radius;
  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).cardColor,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
    ),
    child: Padding(padding: padding, child: child),
  );
}

/// Name of a part of a page, with what goes beside it and at the end.
class SectionTitle extends StatelessWidget {
  const SectionTitle(
    this.text, {
    super.key,
    this.beside,
    this.trailing,
    this.top = 48,
    this.bottom = 20,
  });

  /// Already in the language of the app.
  final String text;
  final Widget? beside, trailing;
  final double top, bottom;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: top, bottom: bottom),
    child: Row(
      children: [
        Expanded(
          child: Wrap(
            spacing: 20,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Semantics(
                header: true,
                child: Text(
                  text,
                  style: TextStyle(
                    fontFamily: MtDesign.headingFont,
                    fontWeight: FontWeight.w700,
                    fontSize: 30,
                    height: 1.15,
                    letterSpacing: -.6,
                  ),
                ),
              ),
              ?beside,
            ],
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 16), trailing!],
      ],
    ),
  );
}

/// A place of [VividGrid], in columns and rows.
typedef GridPlace = ({int x, int y, int w, int h});

/// Cards of different sizes in a rectangle of [columns].
class VividGrid extends StatelessWidget {
  const VividGrid({
    super.key,
    required this.columns,
    required this.places,
    required this.children,
    this.row = 224,
    this.gap = 20,
  });
  final int columns;
  final List<GridPlace> places;
  final List<Widget> children;
  final double row, gap;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final height = row * letterGrowth(context);
      final cell = (box.maxWidth - gap * (columns - 1)) / columns;
      final rows = places.fold(0, (most, p) => math.max(most, p.y + p.h));
      return SizedBox(
        height: rows * height + (rows - 1) * gap,
        child: Stack(
          children: [
            for (final (i, place) in places.indexed)
              if (i < children.length)
                Positioned(
                  left: place.x * (cell + gap),
                  top: place.y * (height + gap),
                  width: cell * place.w + gap * (place.w - 1),
                  height: height * place.h + gap * (place.h - 1),
                  child: children[i],
                ),
          ],
        ),
      );
    },
  );
}

/// Places for cards that take [spans] columns each, one row after the other.
List<GridPlace> flowPlaces(int columns, List<int> spans) {
  final places = <GridPlace>[];
  var x = 0, y = 0;
  for (final span in spans) {
    final w = math.min(span, columns);
    if (x + w > columns) {
      x = 0;
      y++;
    }
    places.add((x: x, y: y, w: w, h: 1));
    x += w;
  }
  return places;
}

/// Equal cards in as many columns as fit.
class EvenGrid extends StatelessWidget {
  const EvenGrid({
    super.key,
    required this.children,
    this.least = 280,
    this.row = 224,
    this.gap = 20,
    this.most = 4,
    this.full = false,
  });

  /// The last card takes what is left of its row.
  final bool full;
  final List<Widget> children;
  final double least, row, gap;
  final int most;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final columns = ((box.maxWidth + gap) / (least + gap)).floor().clamp(
        1,
        most,
      );
      return VividGrid(
        columns: columns,
        row: row,
        gap: gap,
        places: flowPlaces(columns, [
          for (var i = 1; i < children.length; i++) 1,
          if (children.isNotEmpty)
            full ? columns - (children.length - 1) % columns : 1,
        ]),
        children: children,
      );
    },
  );
}

/// Position, picture, name and a bar in proportion to [value]: a ranking.
class RankRow extends StatelessWidget {
  const RankRow({
    super.key,
    required this.position,
    required this.picture,
    required this.title,
    this.detail,
    required this.value,
    required this.most,
    required this.ink,
    this.onTap,
    this.trailing,
    this.bar,
    this.compare = true,
  });

  /// Without it there is no bar: when everything ties it says nothing.
  final bool compare;

  /// The color of the bar when it is not the one of the texts.
  final Color? bar;
  final int position, value, most;
  final Widget picture;
  final String title;
  final String? detail;
  final Color ink;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(18),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          SizedBox(
            width: 42,
            child: Text(
              '$position',
              textScaler: TextScaler.noScaling,
              style: displayStyle(position > 9 ? 26 : 32, color: ink),
            ),
          ),
          SizedBox.square(dimension: 52, child: picture),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    text: title,
                    children: [
                      if (detail case final detail? when detail.isNotEmpty)
                        TextSpan(
                          text: '  $detail',
                          style: TextStyle(
                            fontWeight: FontWeight.w400,
                            color: ink.withValues(alpha: .85),
                          ),
                        ),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: ink,
                  ),
                ),
                if (compare) const SizedBox(height: 7),
                if (compare)
                ExcludeSemantics(
                  child: FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: most <= 0
                        ? .02
                        : (value / most).clamp(.02, 1.0),
                    child: Container(
                      height: 7,
                      decoration: BoxDecoration(
                        color: bar ?? ink,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Text(
            thousands(context, value),
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: ink,
            ),
          ),
          ?trailing,
        ],
      ),
    ),
  );
}

/// The name of a page, one line about it and its buttons.
class PageHeading extends StatelessWidget {
  const PageHeading(
    this.title, {
    super.key,
    this.about = '',
    this.controls,
    this.narrow = 760,
    this.titleKey,
    this.translated = false,
  });

  /// [title] is a name of the person, or already in the language of the app.
  final bool translated;

  /// In Portuguese, as in the rest of the app; [about] is already translated.
  final String title;
  final String about;
  final Widget? controls;

  /// Below this width the buttons go under the title; zero for one small
  /// button, always beside it.
  final double narrow;
  final Key? titleKey;

  @override
  Widget build(BuildContext context) {
    final ink = Theme.of(context).colorScheme.onSurface;
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: Text(
            translated ? title : ui(context, title),
            key: titleKey,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: displayStyle(52, color: ink, height: 1.12),
          ),
        ),
        if (about.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            about,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 15, color: ink),
          ),
        ],
      ],
    );
    if (controls == null) return words;
    return LayoutBuilder(
      builder: (context, box) => box.maxWidth < narrow * letterGrowth(context)
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                words,
                const SizedBox(height: 14),
                // At the end of the line, where they stay when more appear.
                Align(alignment: Alignment.centerRight, child: controls),
              ],
            )
          : narrow == 0
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(child: words),
                const SizedBox(width: 20),
                controls!,
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(flex: 2, child: words),
                const SizedBox(width: 20),
                Expanded(
                  flex: 5,
                  child: Align(
                    alignment: Alignment.bottomRight,
                    child: controls,
                  ),
                ),
              ],
            ),
    );
  }
}

/// A round outlined button beside the title of a page.
class RoundButton extends StatelessWidget {
  const RoundButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.selected = false,
    this.size = 44,
    this.badge = false,
  });
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool selected, badge;
  final double size;
  @override
  Widget build(BuildContext context) => IconButton.outlined(
    tooltip: ui(context, tooltip),
    isSelected: selected,
    style: IconButton.styleFrom(
      minimumSize: Size.square(size),
      side: BorderSide(
        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: .22),
      ),
    ),
    onPressed: onPressed,
    icon: Badge(
      isLabelVisible: badge,
      smallSize: 8,
      child: MtIcon(icon, size: 20),
    ),
  );
}

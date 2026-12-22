import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'cover_stack.dart';
import 'design_icon.dart';
import 'design_tokens.dart';
import 'item_action_region.dart';
import 'ui_language.dart';
import 'vivid.dart';
import 'vivid_rows.dart';

// How the sections of Home draw their items.

/// A song, an album, an artist or a playlist of a section of Home.
class HomeEntry {
  const HomeEntry({
    required this.title,
    required this.subtitle,
    required this.picture,
    required this.menu,
    required this.onTap,
    required this.onPlay,
    this.round = false,
    this.value = 0,
    this.trailing = '',
    this.drag,
  });
  final String title, subtitle, trailing;
  final Widget picture;

  /// What some lists don't offer.
  final Widget? menu;
  final VoidCallback onTap;
  final VoidCallback? onPlay;

  /// Portraits.
  final bool round;

  /// Plays, for a ranking.
  final int value;

  /// Wraps the drawing so it can be taken to the queue.
  final Widget Function(Widget child)? drag;
  Widget dragged(Widget child) => drag?.call(child) ?? child;
}

/// The cover or the portrait with the names under it.
class HomeTile extends StatelessWidget {
  const HomeTile(this.entry, {super.key});
  final HomeEntry entry;
  @override
  Widget build(BuildContext context) {
    final align = entry.round ? TextAlign.center : TextAlign.start;
    final stack = CoverStack(
      cover: entry.picture,
      actions: [
        // The same corners of the other pages: the top right one belongs to
        // the heart.
        if (entry.onPlay != null)
          (
            Alignment.topLeft,
            IconButton(
              tooltip: ui(context, 'Reproduzir'),
              onPressed: entry.onPlay,
              icon: const MtIcon(Icons.play_arrow),
            ),
          ),
        if (entry.menu case final menu?) (Alignment.bottomRight, menu),
      ],
    );
    return entry.dragged(
      ItemActionRegion(
        child: InkWell(
          // Cards react to hover on the artwork (CoverStack), not with a box.
          hoverColor: Colors.transparent,
          highlightColor: Colors.transparent,
          splashFactory: NoSplash.splashFactory,
          borderRadius: BorderRadius.circular(24),
          onTap: entry.onTap,
          child: Column(
            crossAxisAlignment: entry.round
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 1,
                child: entry.round
                    ? stack
                    : ClipRRect(
                        borderRadius: BorderRadius.circular(24),
                        child: stack,
                      ),
              ),
              const SizedBox(height: 12),
              Text(
                entry.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: align,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                entry.subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: align,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.45,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Cover and names in one plain line.
class HomeLine extends StatelessWidget {
  const HomeLine(this.entry, {super.key, this.inline = false});
  final HomeEntry entry;

  /// The names side by side, for the shortest list.
  final bool inline;
  @override
  Widget build(BuildContext context) {
    final soft = Theme.of(context).colorScheme.onSurfaceVariant;
    const strong = TextStyle(fontSize: 14, fontWeight: FontWeight.w600);
    return entry.dragged(
      ItemActionRegion(
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: entry.onTap,
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(entry.round ? 30 : 10),
                  child: SizedBox.square(
                    dimension: inline ? 36 : 44,
                    child: entry.picture,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: inline
                      ? Text.rich(
                          TextSpan(
                            text: entry.title,
                            children: [
                              TextSpan(
                                text: '  ${entry.subtitle}',
                                style: TextStyle(
                                  fontWeight: FontWeight.w400,
                                  color: soft,
                                ),
                              ),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: strong,
                        )
                      : Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              entry.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: strong,
                            ),
                            Text(
                              entry.subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 13, color: soft),
                            ),
                          ],
                        ),
                ),
                if (entry.menu case final menu?) HoverReveal(child: menu),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Lines in up to four columns, from top to bottom.
class HomeLines extends StatelessWidget {
  const HomeLines(this.entries, {super.key});
  final List<HomeEntry> entries;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final columns = ((box.maxWidth + 24) / (290 + 24)).floor().clamp(1, 4);
      final rows = (entries.length / columns).ceil();
      final height = 48 * letterGrowth(context);
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var column = 0; column < columns; column++) ...[
            if (column > 0) const SizedBox(width: 24),
            Expanded(
              child: Column(
                children: [
                  for (
                    var i = column * rows;
                    i < math.min(entries.length, (column + 1) * rows);
                    i++
                  )
                    SizedBox(
                      height: height,
                      child: HomeLine(entries[i], inline: true),
                    ),
                ],
              ),
            ),
          ],
        ],
      );
    },
  );
}

/// A colored card with the picture turned a little or inside waves.
class PictureCard extends StatelessWidget {
  const PictureCard(this.entry, {super.key, required this.tone});
  final HomeEntry entry;
  final Tone tone;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final side = math.min(156.0, box.maxWidth * .5);
      return entry.dragged(
        ItemActionRegion(
          child: VividCard(
            tone: tone,
            onTap: entry.onTap,
            art: [
              if (entry.round)
                Positioned(
                  right: -52,
                  bottom: -64,
                  child: RingPicture(
                    size: 280,
                    tone: tone,
                    share: .52,
                    child: entry.picture,
                  ),
                )
              else
                Positioned(
                  right: 16,
                  top: 42,
                  width: side,
                  height: side,
                  child: Transform.rotate(
                    angle: 7 * math.pi / 180,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(21),
                      child: entry.picture,
                    ),
                  ),
                ),
            ],
            action: Stack(
              children: [
                if (entry.menu case final menu?) Positioned(
                  right: 6,
                  top: 6,
                  child: IconTheme.merge(
                    data: IconThemeData(color: tone.ink),
                    child: IconButtonTheme(
                      data: IconButtonThemeData(
                        style: IconButton.styleFrom(foregroundColor: tone.ink),
                      ),
                      child: menu,
                    ),
                  ),
                ),
                if (entry.onPlay case final play?) Positioned(
                  left: 24,
                  bottom: 22,
                  child: PlayDot(
                    tooltip: 'Reproduzir',
                    onPressed: play,
                  ),
                ),
              ],
            ),
            children: [
              Positioned(
                left: 24,
                top: 26,
                width: entry.round
                    ? box.maxWidth - 72
                    : box.maxWidth - side - 54,
                child: CardHeading(
                  entry.title,
                  tone: tone,
                  size: entry.round ? 27 : 25,
                  maxLines: entry.round ? 2 : 3,
                  detail: entry.subtitle,
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// The most played, in a colored card with a bar for each one.
class RankCard extends StatelessWidget {
  const RankCard({
    super.key,
    required this.title,
    required this.entries,
    required this.tone,
    this.end,
    this.columns = 2,
  });
  final String title;
  final List<HomeEntry> entries;
  final Tone tone;
  final Widget? end;
  final int columns;

  @override
  Widget build(BuildContext context) {
    final most = entries.fold(0, (most, e) => math.max(most, e.value));
    return Material(
      color: tone.paper,
      borderRadius: BorderRadius.circular(40),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(32, 28, 32, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: displayStyle(30, color: tone.ink, height: 1.1),
                    ),
                  ),
                ),
                if (end != null)
                  Theme(data: inkTheme(context, tone), child: end!),
              ],
            ),
            const SizedBox(height: 14),
            LayoutBuilder(
              builder: (context, box) {
                final shown = box.maxWidth >= 760 ? columns : 1;
                final rows = (entries.length / shown).ceil();
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var column = 0; column < shown; column++) ...[
                      if (column > 0) const SizedBox(width: 40),
                      Expanded(
                        child: Column(
                          children: [
                            for (
                              var i = column * rows;
                              i < math.min(entries.length, (column + 1) * rows);
                              i++
                            )
                              Material(
                                type: MaterialType.transparency,
                                child: RankRow(
                                  position: i + 1,
                                  picture: ClipRRect(
                                    borderRadius: BorderRadius.circular(
                                      entries[i].round ? 30 : 13,
                                    ),
                                    child: entries[i].picture,
                                  ),
                                  title: entries[i].title,
                                  detail: entries[i].round
                                      ? null
                                      : entries[i].subtitle,
                                  value: entries[i].value,
                                  most: most,
                                  ink: tone.ink,
                                  onTap: entries[i].onTap,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Favorite songs over their own color, in two columns.
class LovedPanel extends StatelessWidget {
  const LovedPanel({
    super.key,
    required this.title,
    required this.entries,
    required this.onPlayAll,
    this.end,
    this.tone = roseTone,
  });
  final String title;
  final List<HomeEntry> entries;
  final VoidCallback onPlayAll;
  final Widget? end;
  final Tone tone;

  @override
  Widget build(BuildContext context) => Material(
    color: tone.paper,
    borderRadius: BorderRadius.circular(40),
    clipBehavior: Clip.antiAlias,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(32, 26, 32, 22),
      child: Theme(
        data: inkTheme(context, tone),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: displayStyle(30, color: tone.ink, height: 1.1),
                    ),
                  ),
                ),
                if (end != null) ...[end!, const SizedBox(width: 8)],
                FilledButton.icon(
                  onPressed: onPlayAll,
                  icon: MtIcon(Icons.play_arrow, size: 18, color: tone.paper),
                  label: UiText(
                    uiFormat(context, 'Tocar todas', 'Play all'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            LayoutBuilder(
              builder: (context, box) {
                final columns = box.maxWidth >= 760 ? 2 : 1;
                final rows = (entries.length / columns).ceil();
                Widget line(HomeEntry entry) => entry.dragged(
                  ItemActionRegion(
                    child: Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        onTap: entry.onTap,
                        borderRadius: BorderRadius.circular(16),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 7),
                          child: Row(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(13),
                                child: SizedBox.square(
                                  dimension: 52,
                                  child: entry.picture,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      entry.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                        color: tone.ink,
                                      ),
                                    ),
                                    Text(
                                      entry.subtitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: tone.ink,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (entry.trailing.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                  child: Text(
                                    entry.trailing,
                                    style: TextStyle(
                                      fontSize: 14,
                                      color: tone.ink,
                                    ),
                                  ),
                                ),
                              if (entry.menu case final menu?)
                                IconButtonTheme(
                                  data: IconButtonThemeData(
                                    style: IconButton.styleFrom(
                                      foregroundColor: tone.ink,
                                    ),
                                  ),
                                  child: menu,
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var column = 0; column < columns; column++) ...[
                      if (column > 0) const SizedBox(width: 40),
                      Expanded(
                        child: Column(
                          children: [
                            for (
                              var i = column * rows;
                              i < math.min(entries.length, (column + 1) * rows);
                              i++
                            )
                              line(entries[i]),
                          ],
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
          ],
        ),
      ),
    ),
  );
}

/// The height of the names under a cover of Home.
double homeTileText(BuildContext context) =>
    14 + 44 * MediaQuery.textScalerOf(context).scale(1);

/// Space between a section title and what it names, in every section.
const homeTitleGap = 20.0;

/// Kept here so the sections of Home share one look of the title.
class HomeTitle extends StatelessWidget {
  const HomeTitle(this.text, {super.key, this.actions = const []});
  final String text;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) => SectionTitle(
    ui(context, text),
    top: 24,
    bottom: homeTitleGap,
    trailing: actions.isEmpty
        ? null
        : Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 8,
            children: actions,
          ),
  );
}

TextStyle homeHeadline(BuildContext context, {required bool narrow}) =>
    TextStyle(
      fontFamily: MtDesign.headingFont,
      fontWeight: FontWeight.w800,
      fontSize: narrow ? 36 : 60,
      height: 1.05,
      letterSpacing: narrow ? -.9 : -1.6,
    );

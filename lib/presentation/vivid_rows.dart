import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../domain/track.dart';
import '../sources/source_health.dart';
import 'album_queue_drag.dart';
import 'design_icon.dart';
import 'design_tokens.dart';
import 'item_action_region.dart';
import 'now_playing_artwork.dart';
import 'ui_language.dart';
import 'vivid.dart';

// Rows and small marks shared by the lists of songs.

/// A name on its own color, such as the genre of a song.
class TonePill extends StatelessWidget {
  const TonePill(this.text, this.tone, {super.key});
  final String text;
  final Tone tone;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: tone.paper,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: tone.ink,
        ),
      ),
    ),
  );
}

/// How many times something was played: a bar in proportion to [most] and the
/// number, or what is still to hear.
class PlaysMark extends StatelessWidget {
  const PlaysMark(this.plays, this.most, {super.key, this.color});
  final int plays, most;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    if (plays == 0) {
      return Align(
        alignment: Alignment.centerLeft,
        child: TonePill(uiFormat(context, 'Falta ouvir', 'To hear'), amberTone),
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // The bar gives way to a long number.
        Flexible(
          child: ExcludeSemantics(
            child: Container(
              width: most <= 0 ? 6 : (88.0 * plays / most).clamp(6.0, 88.0),
              height: 7,
              decoration: BoxDecoration(
                color: color ?? Theme.of(context).colorScheme.primary,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Text(
          thousands(context, plays),
          semanticsLabel: uiCount(context, plays, 'reprodução', 'reproduções'),
          style: TextStyle(
            fontSize: 13,
            color: color ?? Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

String clock(Duration time) => time <= Duration.zero
    ? ''
    : time.inHours > 0
    ? '${time.inHours}:${(time.inMinutes % 60).toString().padLeft(2, '0')}:${(time.inSeconds % 60).toString().padLeft(2, '0')}'
    : '${time.inMinutes}:${(time.inSeconds % 60).toString().padLeft(2, '0')}';

/// "com Lina Vale e Mar": who takes part in the track besides its main
/// artist. Empty when there is nobody else.
String guestLine(BuildContext context, Track track) {
  final names = track.guestNames;
  if (names.isEmpty) return '';
  final all = names.length == 1
      ? names.single
      : '${names.sublist(0, names.length - 1).join(', ')} '
            '${uiFormat(context, 'e', 'and')} ${names.last}';
  return uiFormat(context, 'com $all', 'with $all');
}

/// What a list of songs has room for, from its width.
class SongColumns {
  SongColumns(
    double width, {
    bool album = true,
    bool artist = true,
    bool year = true,
    bool genre = true,
    this.plays = false,
    bool time = true,
  }) : artist = artist && width >= 820,
       album = album && width >= 820,
       year = year && width >= 1000,
       genre = genre && width >= 1120,
       time = time && width >= 460,
       wide = width >= 820;
  final bool artist, album, year, genre, plays, time, wide;
}

/// Names of the columns, over a list of [SongLine].
class SongHeader extends StatelessWidget {
  const SongHeader(this.columns, {super.key, this.when, this.tail = 52});
  final SongColumns columns;

  /// Name of what [SongLine.when] shows.
  final String? when;

  /// Room of the buttons at the end of the rows.
  final double tail;
  @override
  Widget build(BuildContext context) {
    Widget label(String text) => UiText(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
        child: Row(
          children: [
            Expanded(flex: 11, child: label('Título')),
            if (columns.artist) ...[
              const SizedBox(width: 16),
              Expanded(flex: 7, child: label('Artista')),
            ],
            if (columns.album) ...[
              const SizedBox(width: 16),
              Expanded(flex: 7, child: label('Álbum')),
            ],
            if (columns.year) SizedBox(width: 64, child: label('Ano')),
            if (columns.genre) SizedBox(width: 156, child: label('Gênero')),
            if (columns.plays)
              SizedBox(width: 150, child: label('Reproduções')),
            if (columns.wide) const SizedBox(width: 36),
            if (columns.time)
              SizedBox(
                width: 60,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: label('Tempo'),
                ),
              ),
            if (when != null) SizedBox(width: 92, child: label(when!)),
            SizedBox(width: tail),
          ],
        ),
      ),
    );
  }
}

/// One song of a list. The one playing is filled with the accent.
class SongLine extends StatelessWidget {
  const SongLine({
    super.key,
    required this.track,
    required this.columns,
    required this.onTap,
    this.actions,
    this.lead,
    this.number,
    this.cover = true,
    this.onArtist,
    this.onAlbum,
    this.plays = 0,
    this.most = 0,
    this.favorite = false,
    this.selected = false,
    this.playing = false,
    this.dense = false,
    this.last = false,
    this.when,
    this.detail,
  });
  final Track track;
  final SongColumns columns;
  final VoidCallback onTap;
  final VoidCallback? onArtist, onAlbum;
  final Widget? actions;

  /// Before everything, such as a check box.
  final Widget? lead;
  final String? number;
  final int plays, most;
  final bool cover, favorite, selected, playing, dense, last;

  /// At the end of the row, such as the time it was played.
  final String? when;

  /// Under the title in place of the artist and the album.
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final health = SourceHealth.shared;
    if (health == null || sourceKeyOf(track) == null) return line(context);
    return ListenableBuilder(
      listenable: health,
      builder: (context, _) => health.unavailable(track)
          ? Opacity(opacity: .55, child: line(context, waiting: true))
          : line(context),
    );
  }

  /// [waiting]: the source of the song is down and there is no copy here.
  Widget line(BuildContext context, {bool waiting = false}) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tone = accentTone(context);
    final ink = playing ? tone.ink : scheme.onSurface;
    final soft = playing ? tone.ink : scheme.onSurfaceVariant;
    final album = track.album.trim();
    Widget cell(String text, VoidCallback? onTap, {bool strong = false}) {
      final words = Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 14, color: strong ? ink : soft),
      );
      return Align(
        alignment: Alignment.centerLeft,
        child: onTap == null || text.isEmpty
            ? words
            : InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: words,
                ),
              ),
      );
    }

    final under = [
      if (waiting) ui(context, 'Indisponível agora'),
        detail ??
        [
          if (!columns.artist) track.mainArtist,
          if (guestLine(context, track) case final guests
              when guests.isNotEmpty)
            guests,
          if (!columns.album && !columns.wide && album.isNotEmpty) album,
        ].join(' · '),
    ].where((text) => text.isNotEmpty).join(' · ');
    final row = Row(
      children: [
        Expanded(
          flex: 11,
          child: Row(
            children: [
              ?lead,
              if (number != null)
                SizedBox(
                  width: 52,
                  child: Text(
                    number!,
                    textScaler: TextScaler.noScaling,
                    style: displayStyle(dense ? 20 : 26, color: soft),
                  ),
                ),
              if (cover) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(dense ? 8 : 11),
                  child: SizedBox.square(
                    dimension: dense ? 32 : 44,
                    // The row itself shows the heart and what is playing.
                    child: TrackCover(
                      track: track,
                      rounded: false,
                      indicators: false,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
              ],
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: ink,
                      ),
                    ),
                    if (under.isNotEmpty && !dense)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          under,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13, color: soft),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (columns.artist) ...[
          const SizedBox(width: 16),
          Expanded(
            flex: 7,
            child: cell(track.mainArtist, onArtist, strong: true),
          ),
        ],
        if (columns.album) ...[
          const SizedBox(width: 16),
          Expanded(flex: 7, child: cell(album, onAlbum)),
        ],
        if (columns.year)
          SizedBox(
            width: 64,
            child: Text(
              track.year == null || track.year == 0 ? '' : '${track.year}',
              style: TextStyle(fontSize: 14, color: ink),
            ),
          ),
        if (columns.genre)
          SizedBox(
            width: 156,
            child: track.genreNames.isEmpty
                ? null
                : Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: TonePill(
                        track.genreNames.first,
                        toneFor(context, track.genreNames.first),
                      ),
                    ),
                  ),
          ),
        if (columns.plays)
          SizedBox(
            width: columns.wide ? 150 : 116,
            child: PlaysMark(plays, most, color: playing ? tone.ink : null),
          ),
        if (favorite || columns.wide)
          SizedBox(
            width: 36,
            child: favorite
                ? Center(
                    child: MtIcon(
                      Icons.favorite,
                      size: 16,
                      color: playing ? tone.ink : mtAccentText(context),
                    ),
                  )
                : null,
          ),
        if (when != null)
          SizedBox(
            width: 92,
            child: Text(
              when!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, color: soft),
            ),
          ),
        if (columns.time)
          SizedBox(
            width: 60,
            child: Text(
              clock(track.duration),
              textAlign: TextAlign.end,
              maxLines: 1,
              style: TextStyle(fontSize: 14, color: ink),
            ),
          ),
        const SizedBox(width: 4),
        if (actions != null)
          IconTheme.merge(
            data: IconThemeData(color: ink),
            child: IconButtonTheme(
              data: IconButtonThemeData(
                style: IconButton.styleFrom(foregroundColor: ink),
              ),
              child: actions!,
            ),
          ),
      ],
    );
    return ItemActionRegion(
      child: Material(
        type: playing || selected ? MaterialType.canvas : MaterialType.transparency,
        color: playing
            ? tone.paper
            : selected
            ? scheme.secondaryContainer
            : null,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Container(
            constraints: BoxConstraints(
              minHeight: (dense ? 46 : 64) * letterGrowth(context),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: playing || last
                ? null
                : BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: scheme.outlineVariant),
                    ),
                  ),
            alignment: Alignment.center,
            child: row,
          ),
        ),
      ),
    );
  }
}

/// A sliver drawn as a [PaperPanel], still built as it scrolls.
class PanelSliver extends StatelessWidget {
  const PanelSliver({
    super.key,
    required this.sliver,
    this.padding = const EdgeInsets.symmetric(horizontal: 26, vertical: 16),
  });
  final Widget sliver;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => DecoratedSliver(
    decoration: ShapeDecoration(
      color: Theme.of(context).cardColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(36),
        side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      ),
    ),
    sliver: SliverPadding(padding: padding, sliver: sliver),
  );
}

/// Songs in columns inside a panel, numbered from top to bottom.
class SongPanel extends StatelessWidget {
  const SongPanel({
    super.key,
    required this.tracks,
    required this.onPlay,
    required this.actions,
    this.plays,
    this.favorite,
    this.current,
    this.numbered = true,
    this.artist = true,
    this.lead,
    this.selected = const {},
    this.keyPrefix,
    this.most = 2,
  });

  /// Room inside the panel for a third column.
  static const wideEnough = 1240.0;

  /// Columns in a wide window.
  final int most;

  final List<Track> tracks;
  final void Function(int index) onPlay;
  final Widget Function(Track track) actions;

  /// Null leaves the bars out.
  final int Function(Track track)? plays;
  final bool Function(Track track)? favorite;

  /// The song in the player.
  final String? current;
  final bool numbered;

  /// Whether the artist goes under each title.
  final bool artist;
  final Widget Function(Track track)? lead;
  final Set<String> selected;
  final String? keyPrefix;

  @override
  Widget build(BuildContext context) => PaperPanel(
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
    child: LayoutBuilder(
      builder: (context, box) {
        final columns = math.min(
          tracks.length,
          box.maxWidth >= wideEnough && most > 2
              ? 3
              : box.maxWidth >= 860
              ? 2
              : 1,
        ).clamp(1, 3);
        final each = (box.maxWidth - 28 * (columns - 1)) / columns;
        final rows = (tracks.length / columns).ceil();
        final top = plays == null
            ? 0
            : tracks.fold(0, (most, t) => math.max(most, plays!(t)));
        final fields = SongColumns(
          math.min(each, 800),
          plays: plays != null && each >= 440,
        );
        Widget line(int i) {
          final track = tracks[i];
          return AlbumQueueDrag(
            tracks: [track],
            title: track.title,
            child: SongLine(
            key: keyPrefix == null ? null : ValueKey('$keyPrefix.${track.id}'),
            track: track,
            columns: fields,
            number: numbered ? '${i + 1}' : null,
            detail: artist ? track.mainArtist : guestLine(context, track),
            plays: plays?.call(track) ?? 0,
            most: top,
            favorite: favorite?.call(track) ?? false,
            playing: track.id == current,
            selected: selected.contains(track.id),
            lead: lead?.call(track),
            last: true,
            actions: actions(track),
            onTap: () => onPlay(i),
          ),
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var column = 0; column < columns; column++) ...[
              if (column > 0) const SizedBox(width: 28),
              Expanded(
                child: Column(
                  children: [
                    for (
                      var i = column * rows;
                      i < math.min(tracks.length, (column + 1) * rows);
                      i++
                    )
                      line(i),
                  ],
                ),
              ),
            ],
          ],
        );
      },
    ),
  );
}

/// The dark button at the end of a title.
class PlayPill extends StatelessWidget {
  const PlayPill({
    super.key,
    required this.onPressed,
    this.label = 'Tocar',
    this.icon = Icons.play_arrow,
  });
  final VoidCallback? onPressed;
  final String label;
  final IconData icon;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return FilledButton.icon(
      style: FilledButton.styleFrom(
        backgroundColor: scheme.onSurface,
        foregroundColor: scheme.surface,
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        shape: const StadiumBorder(),
      ),
      onPressed: onPressed,
      icon: MtIcon(icon, size: 18, color: scheme.surface),
      label: UiText(label),
    );
  }
}

/// Nothing to show here: waves around an icon, what is missing and a way on.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.text,
    this.detail,
    this.action,
    this.onAction,
    this.tone = violetTone,
  });
  final IconData icon;
  final String text;
  final String? detail, action;
  final VoidCallback? onAction;
  final Tone tone;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: dockPadding(context, const EdgeInsets.all(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(
              child: RingPicture(
                size: 180,
                tone: tone,
                child: ColoredBox(
                  color: tone.paper,
                  child: Center(
                    child: MtIcon(icon, size: 38, color: tone.ink),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
            UiText(
              text,
              textAlign: TextAlign.center,
              style: displayStyle(
                26,
                color: Theme.of(context).colorScheme.onSurface,
                height: 1.15,
              ),
            ),
            if (detail != null) ...[
              const SizedBox(height: 10),
              UiText(
                detail!,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 15, height: 1.45),
              ),
            ],
            if (action != null) ...[
              const SizedBox(height: 24),
              PlayPill(
                label: action!,
                icon: Icons.add,
                onPressed: onAction,
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

/// Buttons that appear under the pointer or with the keyboard, so a list of
/// songs stays quiet.
class HoverReveal extends StatefulWidget {
  const HoverReveal({super.key, required this.child});
  final Widget child;
  @override
  State<HoverReveal> createState() => _HoverRevealState();
}

class _HoverRevealState extends State<HoverReveal> {
  bool shown = false, focused = false;
  @override
  Widget build(BuildContext context) {
    final mouse = WidgetsBinding.instance.mouseTracker.mouseIsConnected;
    return MouseRegion(
      onEnter: (_) => setState(() => shown = true),
      onExit: (_) => setState(() => shown = false),
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: (value) => setState(() => focused = value),
        child: Opacity(
          opacity: shown || focused || !mouse ? 1 : .22,
          alwaysIncludeSemantics: true,
          child: widget.child,
        ),
      ),
    );
  }
}

/// An icon in a circle of the color of what it stands for.
class ToneIcon extends StatelessWidget {
  const ToneIcon(this.icon, this.tone, {super.key, this.size = 42});
  final IconData icon;
  final Tone tone;
  final double size;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: tone.paper, shape: BoxShape.circle),
    child: SizedBox.square(
      dimension: size,
      child: Center(child: MtIcon(icon, size: size * .48, color: tone.ink)),
    ),
  );
}

/// Numbers side by side, each on its color, for the top of a window.
class NumberTiles extends StatelessWidget {
  const NumberTiles(this.numbers, {super.key});

  /// The number, what it counts, already translated, and its color.
  final List<(int, String, Tone)> numbers;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final (i, (number, label, tone)) in numbers.indexed) ...[
        if (i > 0) const SizedBox(width: 12),
        Expanded(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: tone.paper,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  BigNumber(thousands(context, number), 38, tone.ink),
                  const SizedBox(height: 4),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13.5, color: tone.ink),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    ],
  );
}

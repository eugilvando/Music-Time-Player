import 'dart:math';

import 'package:flutter/material.dart';

import '../application/player_controller.dart';
import '../domain/queue_navigation.dart';
import '../domain/track.dart';
import '../library/intelligent_queue.dart';
import '../settings/app_settings.dart';
import '../settings/player_bar_layout.dart';
import 'design_icon.dart';
import 'design_tokens.dart';
import 'now_playing_artwork.dart';
import 'playback_transition_settings.dart';
import 'player_bar_look.dart';
import 'player_bar_organizer.dart';
import 'sleep_timer_control.dart';
import 'ui_language.dart';
import 'vivid_dialog.dart';

export 'player_bar_look.dart';

String playbackTime(Duration value) =>
    '${value.inMinutes}:${(value.inSeconds % 60).toString().padLeft(2, '0')}';

/// What fits in the bar and how much of it goes to the name of the song.
typedef BarPlan = ({
  Set<String> shown,
  bool labels,
  double info,
  double width,
});

/// Where the song is, and the way to another part of it.
class PlayerSlider extends StatelessWidget {
  const PlayerSlider(this.player, {super.key});
  final PlayerController player;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Duration>(
    valueListenable: player.progress,
    builder: (context, _, _) {
      final all = player.duration.inMilliseconds.toDouble();
      return Slider(
        value: player.position.inMilliseconds.toDouble().clamp(
          0.0,
          all > 0 ? all : 1.0,
        ),
        max: all > 0 ? all : 1.0,
        onChanged: all > 0 && !player.opening
            ? (value) => player.seek(Duration(milliseconds: value.toInt()))
            : null,
      );
    },
  );
}

/// Things that leave the bar when there is no room, the first ones first.
/// The names of Lyrics and Queue leave before any of them; the actions stay
/// in the button More.
const _leaving = [
  ['offline'],
  ['scrobblers'],
  ['mini'],
  ['sleep'],
  ['continuous'],
  ['actions'],
  ['volume'],
  ['shuffle', 'repeat'],
  ['times'],
  ['expand'],
  ['lyrics'],
  ['queue'],
  ['favorite'],
  [],
  ['cover'],
  ['line'],
  ['skip'],
];

const _gap = 22.0, _more = 36.0, _islandGap = 10.0, _islandPad = 24.0;

double _textWidth(BuildContext context, String text, double size) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: DefaultTextStyle.of(
        context,
      ).style.merge(TextStyle(fontSize: size, fontWeight: FontWeight.w600)),
    ),
    maxLines: 1,
    textDirection: TextDirection.ltr,
    textScaler: MediaQuery.textScalerOf(context),
  )..layout();
  final width = painter.width.ceilToDouble();
  painter.dispose();
  return width;
}

class PlayerBar extends StatefulWidget {
  const PlayerBar({
    super.key,
    required this.controller,
    required this.settings,
    required this.favorite,
    required this.onFavorite,
    required this.onDetails,
    required this.onQueue,
    this.onQueueEdited,
    required this.onExpand,
    required this.onSave,
    this.onLyrics,
    this.onMiniPlayer,
    this.onFullscreen,
    this.nowPlayingOpen = false,
    this.lyricsActive = false,
    this.queueActive,
    this.scrobbling = false,
    this.scrobblersConnected = true,
    this.scrobblerStatus,
    this.onScrobblers,
    this.onArtist,
    this.onAlbum,
    this.availability,
  }) : style = null;

  /// How the bar looks in [style] with the blocks of the person. Nothing in
  /// it answers.
  const PlayerBar.picture({
    super.key,
    required this.settings,
    required String this.style,
    this.controller,
  }) : favorite = true,
       onFavorite = _nothing,
       onDetails = _nothing,
       onQueue = _nothing,
       onQueueEdited = null,
       onExpand = _nothing,
       onSave = _later,
       onLyrics = _nothing,
       onMiniPlayer = _nothing,
       onFullscreen = null,
       nowPlayingOpen = false,
       lyricsActive = false,
       queueActive = false,
       scrobbling = false,
       scrobblersConnected = true,
       scrobblerStatus = null,
       onScrobblers = null,
       onArtist = null,
       onAlbum = null,
       availability = null;

  static void _nothing() {}
  static Future<void> _later() async {}

  /// The look of the picture; null for the bar that plays.
  final String? style;
  final PlayerController? controller;
  final AppSettings settings;
  final bool favorite;
  final VoidCallback? onQueueEdited;
  final VoidCallback onFavorite, onDetails, onQueue, onExpand;
  final Future<void> Function() onSave;
  final VoidCallback? onLyrics;

  /// On the Now playing page the Now playing button turns into full screen.
  final VoidCallback? onMiniPlayer, onFullscreen;
  final bool nowPlayingOpen;
  final bool lyricsActive;

  /// Null while the queue and the lyrics share one panel.
  final bool? queueActive;
  final bool scrobbling;

  /// Without an account there is nothing to show about them.
  final bool scrobblersConnected;
  final String? scrobblerStatus;
  final VoidCallback? onScrobblers;
  final Widget? availability;
  final VoidCallback? onArtist, onAlbum;

  @override
  State<PlayerBar> createState() => _PlayerBarState();
}

class _PlayerBarState extends State<PlayerBar> {
  final menu = MenuController();
  final anchor = GlobalKey(), moreKey = GlobalKey();

  AppSettings get settings => widget.settings;
  bool get picture => widget.style != null;
  PlayerController? get player => picture ? null : widget.controller;
  Track? get track => widget.controller?.current;

  /// Pictures of the bar have no keys: only the bar that plays is found.
  Key? named(String key) => picture ? null : ValueKey(key);

  static const _picturePlayed = .38;

  double get played {
    final player = this.player;
    if (player == null) return picture ? _picturePlayed : 0;
    final all = player.duration.inMilliseconds;
    return all <= 0
        ? 0
        : (player.position.inMilliseconds / all).clamp(0.0, 1.0);
  }

  /// Rebuilds with the position of the song, and only what is inside.
  Widget followed(Widget Function(BuildContext context) build) =>
      player == null
      ? Builder(builder: build)
      : ValueListenableBuilder<Duration>(
          valueListenable: player!.progress,
          builder: (context, _, _) => build(context),
        );

  bool get canSeek =>
      player != null &&
      player!.duration > Duration.zero &&
      !player!.opening;

  // What fits.

  BarPlan plan(BuildContext context, BarLook look, double width) {
    final blocks = barBlocks(settings);
    final shown = barShown(settings)
      ..removeWhere(
        (id) =>
            id == 'scrobblers' && !widget.scrobblersConnected ||
            id == 'mini' && widget.onMiniPlayer == null ||
            look.coverPlace == BarCover.none && id == 'cover' ||
            look.brief &&
                const {
                  'times',
                  'volume',
                  'sleep',
                  'shuffle',
                  'repeat',
                  'continuous',
                }.contains(id),
      );
    var labels = !look.brief && look.style != 'minimal';
    var info = 110.0;
    bool fits() => _need(context, look, blocks, shown, labels, info) <= width;
    if (labels && !fits()) labels = false;
    for (final group in _leaving) {
      if (fits()) break;
      // Before the last things leave, the name gives some of its room.
      if (group.isEmpty) info = 84;
      shown.removeAll(group);
    }
    if (!fits()) shown.removeAll(['title', 'artist']);
    // What is left goes to the name, and the line keeps a good size.
    final spare = look.inline && shown.contains('line') ? 130 : 0;
    while (info < 230 &&
        _need(context, look, blocks, shown, labels, info + 10) + spare <=
            width) {
      info += 10;
    }
    return (shown: shown, labels: labels, info: info, width: width);
  }

  double _coverSize(BarLook look) => look.coverPlace == BarCover.edge
      ? look.cover
      : look.coverPlace == BarCover.out
      // Beside other blocks it is as big as the bar lets it be.
      ? 60 + barSizeStep(settings)
      : look.cover + barSizeStep(settings);

  /// What the cover at the start of the bar takes from the row.
  double _lead(BuildContext context, BarLook look, Set<String> shown) {
    if (!barLeadingCover(look, settings, shown)) return 0;
    final height = barBodyHeight(context, settings, look);
    return look.coverPlace == BarCover.edge ? height : height + 20 + 16;
  }

  double _blockWidth(
    BuildContext context,
    BarLook look,
    BarBlock block,
    Set<String> shown,
    bool labels,
    double info,
  ) {
    final items = barItemsOf(block, shown);
    if (items.isEmpty) return 0;
    double row(Iterable<double> widths, double gap) =>
        widths.fold(0.0, (sum, w) => sum + w) + gap * (widths.length - 1);
    final times = _textWidth(context, '00:00', 12.5);
    switch (block) {
      case BarBlock.music:
        final marks = items.where(_marks.contains).length;
        final text = items.contains('title') || items.contains('artist');
        final cover =
            items.contains('cover') && !barLeadingCover(look, settings, shown);
        return (cover ? _coverSize(look) + (text ? 12 : 0) : 0) +
            (text ? info : 0) +
            marks * 34 +
            (marks > 0 && (cover || text) ? 6 : 0);
      case BarBlock.controls:
        return row([
          for (final id in items)
            if (id == 'play')
              look.playSize
            else if (id == 'skip') ...[
              36,
              36,
            ] else
              34,
        ], 4);
      case BarBlock.progress:
        if (look.inline) {
          return (items.contains('times') ? times * 2 + 24 : 0) +
              (items.contains('line') ? 110 : 0);
        }
        // Where the line has its own place, the times read as one.
        return _timesApart(look) &&
                !_timesBeside(look) &&
                items.contains('times')
            ? times * 2 + 14
            : 0;
      case BarBlock.sound:
        return row([
          for (final id in items) id == 'volume' ? 34 + 6 + 84.0 : 34,
        ], 4);
      case BarBlock.panels:
        final plain = look.style == 'minimal';
        return row([
          for (final id in items)
            if (labels && _named.contains(id))
              _textWidth(context, ui(context, barItems[id]!.$2), 13) + 56
            else
              plain ? 36 : 42,
        ], plain ? 4 : 1);
    }
  }

  static const _marks = {'favorite', 'offline', 'actions', 'scrobblers'};
  static const _named = {'lyrics', 'queue'};

  /// The times are in the row by themselves.
  bool _timesApart(BarLook look) =>
      look.progress == BarProgress.fill || look.progress == BarProgress.edge;

  /// The times go with the controls, which stay in the middle.
  bool _timesBeside(BarLook look) => look.style == 'line';

  /// What the times take on each side of the controls.
  double _besideWidth(BuildContext context, BarLook look, Set<String> shown) =>
      _timesBeside(look) && shown.contains('times')
      ? _textWidth(context, '00:00', 12.5) * 2 + 14 + 14
      : 0;

  /// The controls, with the times beside them in the look that asks for it.
  /// They are on the side where the person has the progress.
  Widget centre(BuildContext context, BarLook look, BarPlan plan) {
    final controls = block(context, look, plan, BarBlock.controls);
    final beside = _besideWidth(context, look, plan.shown);
    if (beside == 0) return controls;
    final order = barBlocks(settings);
    final before =
        order.indexOf(BarBlock.progress) < order.indexOf(BarBlock.controls);
    final numbers = SizedBox(
      width: beside,
      child: Align(
        alignment: before ? Alignment.centerRight : Alignment.centerLeft,
        child: Padding(
          padding: EdgeInsets.only(left: before ? 0 : 14, right: before ? 14 : 0),
          child: KeyedSubtree(
            key: named('player.item.times'),
            child: times(context, both: true),
          ),
        ),
      ),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (before) numbers else SizedBox(width: beside),
        controls,
        if (before) SizedBox(width: beside) else numbers,
      ],
    );
  }

  double _need(
    BuildContext context,
    BarLook look,
    List<BarBlock> blocks,
    Set<String> shown,
    bool labels,
    double info,
  ) {
    final widths = {
      for (final block in blocks)
        block: _blockWidth(context, look, block, shown, labels, info),
    }..removeWhere((_, width) => width == 0);
    final lead = _lead(context, look, shown);
    if (look.islands) {
      final parts = _islandsOf(blocks, shown);
      return widths.values.fold(0.0, (sum, w) => sum + w) +
          parts.fold(0.0, (sum, p) => sum + (p.length - 1) * 16) +
          parts.length * _islandPad +
          (parts.length - 1) * _islandGap +
          _more +
          4;
    }
    final row = widths.keys.toList();
    if (look.inline) {
      return lead +
          widths.values.fold(0.0, (sum, w) => sum + w) +
          _gap * (row.length - 1) +
          _more +
          10;
    }
    final at = row.indexOf(BarBlock.controls);
    double side(Iterable<BarBlock> part) => part.isEmpty
        ? 0
        : part.fold(0.0, (sum, b) => sum + widths[b]!) +
              _gap * (part.length - 1);
    final start = side(row.take(at)), end = side(row.skip(at + 1));
    final last = end + (end > 0 ? 10 : 0) + _more;
    var middle =
        widths[BarBlock.controls]! + _besideWidth(context, look, shown) * 2;
    if (look.progress == BarProgress.under) middle = max(middle, 240);
    // The names of Lyrics and Queue may not push the controls out of the
    // middle; without them the controls only have to fit.
    final sides = labels ? max(start, last) * 2 : start + last;
    return lead + sides + middle + CenteredBar.gap * 2;
  }

  // The blocks.

  Widget block(BuildContext context, BarLook look, BarPlan plan, BarBlock b) {
    final items = barItemsOf(b, plan.shown);
    return switch (b) {
      BarBlock.music => music(context, look, plan, items),
      BarBlock.controls => Row(
        key: named('player.block.controls'),
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          if (items.contains('shuffle')) shuffle(context),
          if (items.contains('skip')) skip(context, false),
          play(context, look),
          if (items.contains('skip')) skip(context, true),
          if (items.contains('repeat')) repeat(context),
          if (items.contains('continuous')) continuous(context),
        ],
      ),
      BarBlock.progress =>
        look.inline
            ? progressRow(context, items)
            : KeyedSubtree(
                key: named('player.item.times'),
                child: times(context, both: true),
              ),
      BarBlock.sound => Row(
        key: named('player.block.sound'),
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          if (items.contains('volume')) volume(context),
          if (items.contains('sleep'))
            player == null
                ? mark(context, Icons.bedtime_outlined, 'Timer para dormir')
                : SizedBox(
                    width: 34,
                    child: SleepTimerButton(controller: player!),
                  ),
        ],
      ),
      BarBlock.panels => panels(context, look, plan, items),
    };
  }

  Widget mark(
    BuildContext context,
    IconData icon,
    String tooltip, {
    String? id,
    VoidCallback? onPressed,
    bool selected = false,
    double size = 20,
    double side = 34,
    Color? color,
  }) => SizedBox(
    width: side,
    child: IconButton(
      key: id == null ? null : named(id),
      tooltip: picture ? null : tooltip,
      isSelected: selected,
      style: IconButton.styleFrom(
        minimumSize: Size.square(side),
        maximumSize: Size.square(side),
      ),
      onPressed: picture ? () {} : onPressed,
      icon: MtIcon(icon, size: size, color: color),
    ),
  );

  Widget cover(BuildContext context, BarLook look, double size) => Semantics(
    label: ui(context, 'Tocando agora'),
    button: true,
    child: InkWell(
      key: named('player.item.cover'),
      onTap: picture ? null : widget.onExpand,
      child: SizedBox.square(
        dimension: size,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(
            look.coverPlace == BarCover.edge &&
                    size == barBodyHeight(context, settings, look)
                ? 0
                : look.coverRadius,
          ),
          child: TrackCover(track: track, indicators: false, rounded: false),
        ),
      ),
    ),
  );

  Widget music(
    BuildContext context,
    BarLook look,
    BarPlan plan,
    List<String> items,
  ) {
    final own =
        items.contains('cover') && !barLeadingCover(look, settings, plan.shown);
    final title = items.contains('title'), artist = items.contains('artist');
    final marks = items.where(_marks.contains).length;
    final colors = Theme.of(context).colorScheme;
    return Row(
      key: named('player.block.music'),
      mainAxisSize: MainAxisSize.min,
      children: [
        if (own) cover(context, look, _coverSize(look)),
        if (own && (title || artist)) const SizedBox(width: 12),
        // The width does not follow the name: the rest of the bar stays
        // where it is when the song changes. The marks come right after it.
        SizedBox(
          width:
              (title || artist ? plan.info : 0) +
              marks * 34 +
              (marks > 0 && (own || title || artist) ? 6 : 0),
          child: Row(
            children: [
              if (title || artist)
                Flexible(
                  child: Column(
                    key: named('player.item.info'),
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      if (title)
                        InkWell(
                          onTap: picture ? null : widget.onExpand,
                          child: Text(
                            track?.title ??
                                ui(
                                  context,
                                  picture
                                      ? 'Nome da música'
                                      : 'Nenhuma faixa selecionada',
                                ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: settings.primaryFont,
                              fontWeight: FontWeight.w700,
                              fontSize: look.titleSize,
                              height: 1.2,
                              letterSpacing: -.2,
                            ),
                          ),
                        ),
                      if (artist && (track != null || picture))
                        by(context, plan.info),
                    ],
                  ),
                ),
              if (marks > 0 && (own || title || artist))
                const SizedBox(width: 6),
              if (items.contains('favorite'))
                mark(
                  context,
                  widget.favorite ? Icons.favorite : Icons.favorite_border,
                  ui(
                    context,
                    widget.favorite ? 'Remover favorito' : 'Favoritar',
                  ),
                  id: 'player.item.favorite',
                  selected: widget.favorite,
                  color: widget.favorite ? colors.primary : null,
                  onPressed: track == null ? null : widget.onFavorite,
                ),
              if (items.contains('offline'))
                SizedBox(
                  width: 34,
                  child: Center(
                    child:
                        widget.availability ??
                        const MtIcon(Icons.offline_pin, size: 18),
                  ),
                ),
              if (items.contains('actions'))
                mark(
                  context,
                  Icons.music_note,
                  ui(context, 'Ações da faixa'),
                  id: 'player.item.actions',
                  onPressed: track == null ? null : widget.onDetails,
                ),
              if (items.contains('scrobblers'))
                mark(
                  context,
                  Icons.sensors,
                  ui(context, widget.scrobblerStatus ?? 'Status dos scrobblers'),
                  id: 'player.scrobblers',
                  color: widget.scrobbling ? colors.primary : null,
                  onPressed: widget.onScrobblers,
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// The artist and the album, each one a way to its page.
  Widget by(BuildContext context, double width) {
    const style = TextStyle(fontSize: 12.5, height: 1.25);
    Widget name(String text) => Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
    final values = [
      (
        track?.mainArtist ?? (picture ? ui(context, 'Artista') : ''),
        widget.onArtist,
      ),
      (track?.album ?? (picture ? ui(context, 'Álbum') : ''), widget.onAlbum),
    ].where((v) => v.$1.trim().isNotEmpty).toList();
    // A whole name says more than two halves.
    if (width < 140 && values.length > 1) values.removeLast();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, (text, open)) in values.indexed) ...[
          if (i > 0) const Text(' · ', style: style),
          if (i == 0 && values.length > 1)
            // The album gets what the artist leaves.
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: width * .62),
              child: InkWell(onTap: open, child: name(text)),
            )
          else
            Flexible(child: InkWell(onTap: open, child: name(text))),
        ],
      ],
    );
  }

  Widget skip(BuildContext context, bool next) {
    final player = this.player;
    final can = player != null &&
        !player.opening &&
        (next ? player.nextIndex >= 0 : player.canGoPrevious);
    return mark(
      context,
      next ? Icons.skip_next : Icons.skip_previous,
      ui(context, next ? 'Próxima' : 'Anterior'),
      id: 'player.item.${next ? 'next' : 'previous'}',
      size: 26,
      side: 36,
      onPressed: !can
          ? null
          : () async {
              await (next ? player.next() : player.previous());
              await widget.onSave();
            },
    );
  }

  Widget play(BuildContext context, BarLook look) {
    final player = this.player;
    final colors = Theme.of(context).colorScheme;
    final ring = look.progress == BarProgress.ring;
    final size = look.playSize, inside = ring ? size - 10 : size;
    final button = FilledButton(
      key: named('player.item.play'),
      style: FilledButton.styleFrom(
        shape: const CircleBorder(),
        padding: EdgeInsets.zero,
        minimumSize: Size.square(inside),
        maximumSize: Size.square(inside),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        backgroundColor: look.playFilled ? null : Colors.transparent,
        foregroundColor: look.playFilled ? null : colors.onSurface,
        disabledBackgroundColor: look.playFilled ? null : Colors.transparent,
      ),
      onPressed: picture
          ? () {}
          : track == null || player == null || player.opening
          ? null
          : player.toggle,
      child: player?.buffering ?? false
          ? const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : MtIcon(
              picture || (player?.playing ?? false)
                  ? Icons.pause
                  : Icons.play_arrow,
              size: ring ? 24 : size * .58,
            ),
    );
    return Tooltip(
      message: picture ? '' : ui(context, 'Reproduzir / pausar'),
      child: !ring || !barShown(settings).contains('line')
          ? SizedBox.square(dimension: size, child: Center(child: button))
          : SizedBox.square(
              dimension: size,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned.fill(
                    child: ExcludeSemantics(
                      child: followed(
                        (context) => CustomPaint(
                          key: named('player.ring'),
                          painter: BarRingPainter(
                            share: played,
                            on: colors.primary,
                            off: colors.onSurface.withValues(alpha: .2),
                          ),
                        ),
                      ),
                    ),
                  ),
                  button,
                ],
              ),
            ),
    );
  }

  Widget shuffle(BuildContext context) => mark(
    context,
    Icons.shuffle,
    ui(context, 'Aleatório'),
    id: 'player.item.shuffle',
    selected: player?.shuffle ?? false,
    onPressed: toggleShuffle,
  );

  void toggleShuffle() {
    player?.toggleShuffle();
    widget.onSave();
  }

  String repeatState(BuildContext context) => ui(
    context,
    switch (player?.repeat) {
      PlaybackRepeat.queue => 'fila',
      PlaybackRepeat.track => 'faixa',
      _ => 'desligado',
    },
  );

  Widget repeat(BuildContext context) => mark(
    context,
    player?.repeat == PlaybackRepeat.track ? Icons.repeat_one : Icons.repeat,
    '${ui(context, 'Repetir')}: ${repeatState(context)}',
    id: 'player.item.repeat',
    selected: (player?.repeat ?? PlaybackRepeat.off) != PlaybackRepeat.off,
    onPressed: player?.cycleRepeat,
  );

  bool get flows => settings.intelligentQueueEnabled || settings.smartFlowEnabled;

  /// Names the active continuous flows, so the lit icon is not a guess.
  String continuousSummary(BuildContext context) {
    final active = [
      if (settings.intelligentQueueEnabled)
        '${ui(context, 'Fila inteligente')}: ${ui(context, intelligentQueueModes[settings.intelligentQueueMode] ?? '')}',
      if (settings.smartFlowEnabled)
        'Smart Flow: ${ui(context, smartFlowModes[settings.smartFlowMode] ?? '')}',
    ];
    final title = ui(context, 'Play contínuo');
    return active.isEmpty ? title : '$title — ${active.join(' · ')}';
  }

  Widget continuous(BuildContext context) => mark(
    context,
    Icons.all_inclusive,
    continuousSummary(context),
    id: 'player.item.continuous',
    color: flows ? Theme.of(context).colorScheme.primary : null,
    onPressed: openContinuous,
  );

  void openContinuous() => showDialog<void>(
    context: context,
    builder: (context) => MtDialog(
      title: const UiText('Play contínuo'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: ContinuousPlaybackSettings(settings: settings),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const UiText('Fechar'),
        ),
      ],
    ),
  );

  // The progress.

  Widget time(BuildContext context, bool all) => followed(
    (context) => Text(
      picture
          ? (all ? '2:00' : '0:46')
          : playbackTime(
              (all ? player?.duration : player?.position) ?? Duration.zero,
            ),
      maxLines: 1,
      style: const TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        fontFeatures: [FontFeature.tabularFigures()],
      ),
    ),
  );

  Widget times(BuildContext context, {required bool both}) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 4,
    children: [
      time(context, false),
      const Opacity(
        opacity: .6,
        child: Text('/', style: TextStyle(fontSize: 12.5)),
      ),
      time(context, true),
    ],
  );

  Widget slider(BuildContext context, {double height = 6, double thumb = 7}) =>
      SliderTheme(
        data: SliderTheme.of(context).copyWith(
          trackHeight: height,
          padding: EdgeInsets.zero,
          thumbShape: RoundSliderThumbShape(enabledThumbRadius: thumb),
          overlayShape: SliderComponentShape.noOverlay,
        ),
        child: picture
            ? Slider(value: _picturePlayed, onChanged: (_) {})
            : player == null
            ? const Slider(value: 0, onChanged: null)
            : PlayerSlider(player!),
      );

  Widget progressRow(
    BuildContext context,
    List<String> items, {
    double height = 6,
    double thumb = 7,
  }) {
    final line = items.contains('line'), both = items.contains('times');
    if (!line) return times(context, both: true);
    return Row(
      key: named('player.block.progress'),
      spacing: 12,
      children: [
        if (both) time(context, false),
        Expanded(
          child: KeyedSubtree(
            key: named('player.seekbar'),
            child: slider(context, height: height, thumb: thumb),
          ),
        ),
        if (both) time(context, true),
      ],
    );
  }

  /// The bar that fills up, or one of its edges. A click where there is nothing
  /// else goes to that part of the song.
  Widget filled(BuildContext context, BarLook look, bool line) => LayoutBuilder(
    builder: (context, box) {
      void go(double x) {
        if (!canSeek) return;
        player!.seek(player!.duration * (x / box.maxWidth).clamp(0.0, 1.0));
      }

      Duration around(int seconds) {
        final to = player!.position + Duration(seconds: seconds);
        return to < Duration.zero
            ? Duration.zero
            : to > player!.duration
            ? player!.duration
            : to;
      }

      void step(int seconds) {
        if (canSeek) player!.seek(around(seconds));
      }

      if (!line) return const SizedBox.expand();
      return followed(
        (context) => Semantics(
          slider: true,
          label: ui(context, 'Barra de progresso'),
          value: playbackTime(player?.position ?? Duration.zero),
          increasedValue: canSeek ? playbackTime(around(5)) : null,
          decreasedValue: canSeek ? playbackTime(around(-5)) : null,
          onIncrease: canSeek ? () => step(5) : null,
          onDecrease: canSeek ? () => step(-5) : null,
          child: GestureDetector(
            key: named('player.seekbar'),
            behavior: HitTestBehavior.opaque,
            onTapUp: picture ? null : (at) => go(at.localPosition.dx),
            onHorizontalDragUpdate: picture
                ? null
                : (at) => go(at.localPosition.dx),
            child: look.progress == BarProgress.edge
                ? Align(
                    alignment: look.edge,
                    child: SizedBox(
                      height: 4,
                      child: LinearProgressIndicator(
                        value: played,
                        color: Theme.of(context).colorScheme.primary,
                        backgroundColor: Theme.of(
                          context,
                        ).colorScheme.onSurface.withValues(alpha: .2),
                      ),
                    ),
                  )
                : Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: played,
                      heightFactor: 1,
                      child: ColoredBox(color: look.played),
                    ),
                  ),
          ),
        ),
      );
    },
  );

  // The sound.

  Widget volume(BuildContext context) => SizedBox(
    key: named('player.item.volume'),
    width: 34 + 6 + 84,
    child: volumeRow(context),
  );

  Widget volumeRow(BuildContext context) {
    final player = this.player, level = picture ? 80.0 : player?.volume ?? 0;
    return Row(
      children: [
        mark(
          context,
          level == 0 ? Icons.volume_off : Icons.volume_up,
          ui(context, level == 0 ? 'Desativar mudo' : 'Ativar mudo'),
          id: 'player.mute',
          onPressed: () async {
            await player?.toggleMute();
            await widget.onSave();
          },
        ),
        const SizedBox(width: 6),
        Expanded(
          key: named('player.volume-slider'),
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 5,
              padding: EdgeInsets.zero,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              overlayShape: SliderComponentShape.noOverlay,
            ),
            child: Slider(
              value: level,
              max: 100,
              label: '${level.round()}%',
              onChanged: picture ? (_) {} : player?.setVolume,
            ),
          ),
        ),
      ],
    );
  }

  // The panels.

  bool get queueShown =>
      widget.queueActive ??
      settings.visualBool('show_queue', fallback: false) &&
          !widget.lyricsActive;

  Widget panels(
    BuildContext context,
    BarLook look,
    BarPlan plan,
    List<String> items,
  ) {
    final ink = Theme.of(context).colorScheme.onSurface;
    final plain = look.style == 'minimal';
    final parts = [for (final id in items) panel(context, look, plan, id)];
    bool on(String id) =>
        id == 'lyrics' && widget.lyricsActive || id == 'queue' && queueShown;
    if (plain) {
      return Row(
        key: named('player.panelSelector'),
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: parts,
      );
    }
    return DecoratedBox(
      key: named('player.panelSelector'),
      decoration: BoxDecoration(
        color: ink.withValues(alpha: look.islands ? 0 : .08),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, part) in parts.indexed) ...[
            // What is on is a shape by itself: a line beside it would only
            // leave a gap between the two.
            if (i > 0 && !on(items[i - 1]) && !on(items[i]))
              Container(width: 1, height: 18, color: ink.withValues(alpha: .2)),
            part,
          ],
        ],
      ),
    );
  }

  Widget panel(BuildContext context, BarLook look, BarPlan plan, String id) {
    final colors = Theme.of(context).colorScheme;
    final selected = switch (id) {
      'lyrics' => widget.lyricsActive,
      'queue' => queueShown,
      _ => false,
    };
    final fullscreen =
        id == 'expand' && widget.nowPlayingOpen && widget.onFullscreen != null;
    final (icon, tip, open) = switch (id) {
      'lyrics' => (
        Icons.lyrics,
        widget.lyricsActive ? 'Desativar letras' : 'Ativar letras',
        widget.onLyrics,
      ),
      'queue' => (Icons.queue_music, 'Fila', widget.onQueue),
      'mini' => (
        Icons.picture_in_picture_alt,
        'Mini player',
        widget.onMiniPlayer,
      ),
      _ =>
        fullscreen
            ? (Icons.fullscreen, 'Tela cheia', widget.onFullscreen)
            : (Icons.expand_less, 'Tocando agora', widget.onExpand),
    };
    final label = plan.labels && _named.contains(id);
    final wide = look.style == 'minimal' ? 36.0 : 42.0;
    final button = Semantics(
      toggled: _named.contains(id) ? selected : null,
      child: TextButton(
        key: named(fullscreen ? 'player.fullscreen' : 'player.$id'),
        style: TextButton.styleFrom(
          minimumSize: Size(wide, 40),
          maximumSize: const Size(double.infinity, 40),
          padding: EdgeInsets.symmetric(horizontal: label ? 14 : 0),
          backgroundColor: selected ? colors.primary : Colors.transparent,
          foregroundColor: selected ? colors.onPrimary : colors.onSurface,
          disabledForegroundColor: colors.onSurface.withValues(alpha: .4),
          shape: const StadiumBorder(),
          visualDensity: VisualDensity.standard,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          textStyle: DefaultTextStyle.of(
            context,
          ).style.copyWith(fontSize: 13, fontWeight: FontWeight.w600),
        ),
        onPressed: picture ? () {} : open,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            MtIcon(
              icon,
              size: id == 'expand' ? 24 : 20,
              color: selected ? colors.onPrimary : colors.onSurface,
            ),
            if (label) ...[
              const SizedBox(width: 7),
              UiText(barItems[id]!.$2, maxLines: 1),
            ],
          ],
        ),
      ),
    );
    final tipped = picture
        ? button
        : Tooltip(message: ui(context, tip), child: button);
    if (id != 'queue' || player == null) {
      return KeyedSubtree(key: named('player.item.$id'), child: tipped);
    }
    return DragTarget<List<Track>>(
      key: named('player.item.queue'),
      onWillAcceptWithDetails: (_) => !player!.opening,
      onAcceptWithDetails: (details) async {
        await player!.insertTracks(details.data, player!.queue.length);
        widget.onQueueEdited?.call();
      },
      builder: (_, over, _) => DecoratedBox(
        decoration: ShapeDecoration(
          shape: const StadiumBorder(),
          color: over.isEmpty ? Colors.transparent : colors.primaryContainer,
        ),
        child: tipped,
      ),
    );
  }

  // The button More.

  void openMenu([double? x]) {
    if (menu.isOpen) return menu.close();
    final area = anchor.currentContext?.findRenderObject() as RenderBox?;
    final button = moreKey.currentContext?.findRenderObject() as RenderBox?;
    if (area == null) return;
    x ??= button == null
        ? area.size.width
        : button.localToGlobal(Offset.zero, ancestor: area).dx;
    // Inside the bar, whatever the place it was called from.
    menu.open(
      position: Offset(min(x, area.size.width - 296).clamp(0.0, x), 0),
    );
  }

  Widget more(BuildContext context) => SizedBox(
    key: picture ? null : moreKey,
    width: _more,
    child: mark(
      context,
      Icons.more_horiz,
      ui(context, 'Mais opções'),
      id: 'player.more',
      size: 22,
      side: _more,
      onPressed: openMenu,
    ),
  );

  /// The actions that are not in the bar now, taken out by the person or by
  /// the size of the window, and the way to organize it.
  List<Widget> menuItems(BuildContext context, Set<String> shown) {
    final player = this.player;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    Widget entry(
      String id,
      IconData icon,
      String text,
      VoidCallback? onPressed, {
      String state = '',
    }) => MenuItemButton(
      key: ValueKey('player.menu.$id'),
      style: MenuItemButton.styleFrom(
        minimumSize: const Size(270, 46),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      leadingIcon: Padding(
        padding: const EdgeInsets.only(right: 4),
        child: MtIcon(icon, size: 20),
      ),
      trailingIcon: state.isEmpty
          ? null
          : Text(
              ui(context, state),
              style: TextStyle(fontSize: 12.5, color: muted),
            ),
      onPressed: onPressed,
      child: UiText(text),
    );
    bool out(String id) => !shown.contains(id);
    final song = track != null;
    return [
      if (out('favorite'))
        entry(
          'favorite',
          widget.favorite ? Icons.favorite : Icons.favorite_border,
          widget.favorite ? 'Remover favorito' : 'Favoritar',
          song ? widget.onFavorite : null,
        ),
      if (out('actions'))
        entry(
          'actions',
          Icons.music_note,
          'Menu da faixa',
          song ? widget.onDetails : null,
        ),
      if (out('shuffle'))
        entry(
          'shuffle',
          Icons.shuffle,
          'Aleatório',
          toggleShuffle,
          state: player?.shuffle ?? false ? 'Ligado' : 'Desligado',
        ),
      if (out('repeat'))
        entry(
          'repeat',
          Icons.repeat,
          'Repetir',
          player?.cycleRepeat,
          state: repeatState(context),
        ),
      if (out('continuous'))
        entry(
          'continuous',
          Icons.all_inclusive,
          'Play contínuo',
          openContinuous,
          state: flows ? 'Ligado' : 'Desligado',
        ),
      if (out('volume') && player != null)
        ListenableBuilder(
          listenable: player,
          builder: (context, _) => SizedBox(
            key: const ValueKey('player.menu.volume'),
            width: 270,
            height: 46,
            child: Padding(
              padding: const EdgeInsets.only(left: 9, right: 20),
              child: volumeRow(context),
            ),
          ),
        ),
      if (out('sleep') && player != null)
        entry(
          'sleep',
          player.sleeping ? Icons.bedtime : Icons.bedtime_outlined,
          'Timer para dormir',
          () => showSleepTimer(this.context, player),
          state: !player.sleeping
              ? 'Desligado'
              : player.sleepAfterTrack
              ? 'Fim da faixa'
              : '${player.sleepDelay?.inMinutes ?? 0} min',
        ),
      if (out('lyrics') && widget.onLyrics != null)
        entry('lyrics', Icons.lyrics, 'Letra', widget.onLyrics),
      if (out('queue'))
        entry('queue', Icons.queue_music, 'Fila', widget.onQueue),
      if (out('expand'))
        widget.nowPlayingOpen && widget.onFullscreen != null
            ? entry(
                'expand',
                Icons.fullscreen,
                'Tela cheia',
                widget.onFullscreen,
              )
            : entry(
                'expand',
                Icons.expand_less,
                'Tocando agora',
                widget.onExpand,
              ),
      if (out('mini') && widget.onMiniPlayer != null)
        entry(
          'mini',
          Icons.picture_in_picture_alt,
          'Mini player',
          widget.onMiniPlayer,
        ),
      if (out('scrobblers') &&
          widget.scrobblersConnected &&
          widget.onScrobblers != null)
        entry(
          'scrobblers',
          Icons.sensors,
          'Status dos scrobblers',
          widget.onScrobblers,
          state: widget.scrobbling ? 'Enviando' : 'Envio desligado',
        ),
      const Padding(
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: SizedBox(width: 238, child: Divider(height: 1)),
      ),
      entry(
        'organize',
        Icons.tune,
        'Organizar a barra',
        () => showBarOrganizer(this.context, settings, track: track),
      ),
    ];
  }

  // Putting it together.

  Widget joined(List<Widget> parts, {double gap = _gap}) =>
      Row(mainAxisSize: MainAxisSize.min, spacing: gap, children: parts);

  Widget onlyPlay(BuildContext context, BarLook look) => Center(
    key: named('player.single-line'),
    child: FittedBox(fit: BoxFit.scaleDown, child: play(context, look)),
  );

  Widget row(BuildContext context, BarLook look, BarPlan plan) {
    final blocks = [
      for (final b in barBlocks(settings))
        if (_blockWidth(context, look, b, plan.shown, plan.labels, plan.info) >
            0)
          b,
    ];
    // For a moment a panel may leave the bar almost no room.
    if (plan.width < look.playSize + 10 + _more) return onlyPlay(context, look);
    Widget part(BarBlock b) => block(context, look, plan, b);
    final last = blocks.length - 1;
    if (look.inline) {
      final fills =
          blocks.contains(BarBlock.progress) && plan.shown.contains('line');
      return Row(
        key: named('player.single-line'),
        // Without the line the blocks share the room.
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (final (i, b) in blocks.indexed) ...[
            if (fills && i > 0) const SizedBox(width: _gap),
            if (fills && b == BarBlock.progress)
              Expanded(child: part(b))
            else if (!fills && i == last)
              joined([part(b), more(context)], gap: 10)
            else
              part(b),
          ],
          if (fills) ...[const SizedBox(width: 10), more(context)],
        ],
      );
    }
    final at = blocks.indexOf(BarBlock.controls);
    Widget side(String id, List<Widget> parts, {double gap = _gap}) => LayoutId(
      id: id,
      child: KeyedSubtree(
        key: named('player.part.$id'),
        child: joined(parts, gap: gap),
      ),
    );
    final start = [for (final b in blocks.take(at)) part(b)];
    final end = [for (final b in blocks.skip(at + 1)) part(b)];
    final under = look.progress == BarProgress.under;
    final line = barItemsOf(BarBlock.progress, plan.shown);
    if (!under && start.isEmpty) {
      return Row(
        key: named('player.single-line'),
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          centre(context, look, plan),
          for (final (i, w) in end.indexed)
            if (i == end.length - 1) joined([w, more(context)], gap: 10) else w,
          if (end.isEmpty) more(context),
        ],
      );
    }
    double wide(Iterable<BarBlock> part) => part.fold(
      0.0,
      (sum, b) =>
          sum +
          _gap +
          _blockWidth(context, look, b, plan.shown, plan.labels, plan.info),
    );
    final sides = max(
      wide(blocks.take(at)),
      wide(blocks.skip(at + 1)) + _more + 10,
    );
    final room = plan.width;
    return CustomMultiChildLayout(
      key: named('player.single-line'),
      delegate: CenteredBar(),
      children: [
        side('start', start),
        LayoutId(
          id: 'middle',
          child: KeyedSubtree(
            key: named('player.part.middle'),
            child: !under || line.isEmpty
                ? centre(context, look, plan)
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 6,
                    children: [
                      part(BarBlock.controls),
                      SizedBox(
                        width: (room - sides * 2).clamp(240.0, 560.0),
                        height: 20 * _letters(context),
                        child: Center(child: progressRow(context, line)),
                      ),
                    ],
                  ),
          ),
        ),
        side('end', [
          if (end.isNotEmpty) joined(end),
          more(context),
        ], gap: 10),
      ],
    );
  }

  double _letters(BuildContext context) =>
      (MediaQuery.textScalerOf(context).scale(20) / 20).clamp(1.0, 1.8);

  /// The controls and the progress side by side are one island; the others
  /// are one each.
  List<List<BarBlock>> _islandsOf(List<BarBlock> blocks, Set<String> shown) {
    final result = <List<BarBlock>>[];
    for (final b in blocks) {
      if (barItemsOf(b, shown).isEmpty) continue;
      const pair = {BarBlock.controls, BarBlock.progress};
      if (pair.contains(b) &&
          result.isNotEmpty &&
          pair.contains(result.last.first)) {
        result.last.add(b);
      } else {
        result.add([b]);
      }
    }
    return result;
  }

  Widget islands(
    BuildContext context,
    BarLook look,
    BarPlan plan,
    double height,
  ) {
    if (plan.width < look.playSize + _islandPad + 4 + _more) {
      return SizedBox(height: height, child: onlyPlay(context, look));
    }
    final parts = _islandsOf(barBlocks(settings), plan.shown);
    final fills = plan.shown.contains('line');
    Widget island(int i) {
      final blocks = parts[i];
      final wide = fills && blocks.contains(BarBlock.progress);
      return BarSurface(
        key: named('player.island.${blocks.first.name}'),
        look: look,
        glass: !picture,
        child: SizedBox(
          height: height,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              blocks.first == BarBlock.music ? 8 : 12,
              0,
              blocks.first == BarBlock.music ? 16 : 12,
              0,
            ),
            child: Row(
              mainAxisSize: wide ? MainAxisSize.max : MainAxisSize.min,
              children: [
                for (final (n, b) in blocks.indexed) ...[
                  if (n > 0) const SizedBox(width: 16),
                  if (wide && b == BarBlock.progress)
                    Expanded(child: block(context, look, plan, b))
                  else
                    block(context, look, plan, b),
                ],
                if (i == parts.length - 1) ...[
                  const SizedBox(width: 4),
                  more(context),
                ],
              ],
            ),
          ),
        ),
      );
    }

    return Row(
      key: named('player.single-line'),
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (var i = 0; i < parts.length; i++) ...[
          if (i > 0 && fills) const SizedBox(width: _islandGap),
          if (fills && parts[i].contains(BarBlock.progress))
            Expanded(child: island(i))
          else
            island(i),
        ],
      ],
    );
  }

  Widget content(
    BuildContext context,
    BarLook look,
    BarPlan plan,
    double height,
  ) {
    final inner = Padding(
      padding: look.gutter.copyWith(
        left: look.gutter.left + _lead(context, look, plan.shown),
      ),
      child: row(context, look, plan),
    );
    return SizedBox(height: height, child: inner);
  }

  @override
  Widget build(BuildContext context) {
    final page = Theme.of(context);
    final look = BarLook.resolve(
      settings,
      widget.style ?? barStyle(settings),
      page,
    );
    final margin = BarRoom.of(context) && look.margin.right > 0
        ? look.margin.copyWith(right: MtDesign.pageInset)
        : look.margin;
    return Theme(
      data: look.theme ?? page,
      child: DefaultTextStyle.merge(
        style: look.ink == null ? const TextStyle() : TextStyle(color: look.ink),
        child: IconButtonTheme(
          data: IconButtonThemeData(
            style: IconButton.styleFrom(
              minimumSize: const Size(34, 34),
              maximumSize: const Size(34, 34),
              visualDensity: VisualDensity.standard,
              iconSize: 20,
              padding: const EdgeInsets.all(5),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ).copyWith(
              // Over a color, the gray of the buttons would be hard to see.
              foregroundColor:
                  look.progress == BarProgress.fill || look.backdrop
                  ? WidgetStateProperty.resolveWith(
                      (states) => look.ink!.withValues(
                        alpha: states.contains(WidgetState.disabled) ? .5 : 1,
                      ),
                    )
                  : null,
              // Where the ink is the accent, "on" cannot be told by it.
              backgroundColor:
                  look.progress == BarProgress.fill || look.backdrop
                  ? WidgetStateProperty.resolveWith(
                      (states) => states.contains(WidgetState.selected)
                          ? look.ink!.withValues(alpha: .18)
                          : null,
                    )
                  : null,
            ),
          ),
          child: Builder(
            builder: (context) => Padding(
              padding: margin,
              child: Align(
                alignment: Alignment.bottomCenter,
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: look.maxWidth),
                  child: LayoutBuilder(
                    builder: (context, box) =>
                        body(context, look, box.maxWidth),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget body(BuildContext context, BarLook look, double width) {
    final height = barBodyHeight(context, settings, look);
    final room = look.islands ? width : width - look.gutter.horizontal;
    final plan = this.plan(context, look, room);
    final leading = barLeadingCover(look, settings, plan.shown);
    Widget bar = look.islands
        ? islands(context, look, plan, height)
        : BarSurface(
            look: look,
            glass: !picture,
            behind: look.backdrop && track != null
                ? BarBackdrop(track!)
                : look.progress == BarProgress.fill
                ? filled(context, look, plan.shown.contains('line'))
                : look.progress == BarProgress.edge &&
                      plan.shown.contains('line')
                // Taller than what is drawn, so it is easy to reach.
                ? Align(
                    alignment: look.edge,
                    child: SizedBox(
                      height: 12,
                      child: filled(context, look, true),
                    ),
                  )
                : null,
            child: leading && look.coverPlace == BarCover.edge
                ? Stack(
                    children: [
                      Positioned(
                        left: 0,
                        top: 0,
                        child: cover(context, look, height),
                      ),
                      content(context, look, plan, height),
                    ],
                  )
                : content(context, look, plan, height),
          );
    bar = KeyedSubtree(key: named('player.surface'), child: bar);
    if (leading && look.coverPlace == BarCover.out) {
      bar = Stack(
        clipBehavior: Clip.none,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: barCoverOut),
            child: bar,
          ),
          Positioned(
            left: 20,
            bottom: 6,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(look.coverRadius),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x5916140f),
                    blurRadius: 26,
                    offset: Offset(0, 10),
                  ),
                ],
              ),
              child: cover(context, look, height + barCoverOut - 6),
            ),
          ),
        ],
      );
    }
    if (picture) return bar;
    return MenuAnchor(
      key: anchor,
      controller: menu,
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(
          Theme.of(context).cardColor,
        ),
        padding: const WidgetStatePropertyAll(EdgeInsets.all(10)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(26),
            side: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
        ),
      ),
      menuChildren: menuItems(context, plan.shown),
      child: GestureDetector(
        // The same menu from anywhere in the bar.
        onSecondaryTapUp: (at) {
          final area =
              anchor.currentContext?.findRenderObject() as RenderBox?;
          openMenu(area?.globalToLocal(at.globalPosition).dx ?? 0);
        },
        child: bar,
      ),
    );
  }
}

import 'vivid_dialog.dart';
import 'dart:ui' show ImageFilter;
import 'playback_transition_settings.dart';
import '../domain/track.dart';
import 'design_icon.dart';

import 'package:flutter_svg/flutter_svg.dart';

import 'sleep_timer_control.dart';
import 'ui_language.dart';

import 'dart:math';

import 'package:flutter/material.dart';

import '../application/player_controller.dart';
import '../domain/queue_navigation.dart';
import '../library/intelligent_queue.dart';
import '../settings/app_settings.dart';
import '../settings/player_bar_layout.dart';
import '../main.dart' show musicTimeTheme;
import 'design_tokens.dart';
import 'now_playing_artwork.dart';

String playbackTime(Duration value) =>
    '${value.inMinutes}:${(value.inSeconds % 60).toString().padLeft(2, '0')}';

({double infoWidth, double rowHeight, int rows}) barMetrics(
  BuildContext context,
  AppSettings settings,
  double width,
) {
  final visible = playerBarVisible(settings);
  final scale = MediaQuery.textScalerOf(context);
  final height = max(
    barCoverSize(settings),
    1.5 *
        (scale.scale(12) +
            (visible.contains('info')
                ? scale.scale(16)
                : 0)),
  );
  final info = (width * .20).clamp(100.0, 300.0);
  final spacing = settings.visualNumber('bar_icon_spacing', 4).clamp(0.0, 24.0);
  var used = 0.0, rows = 1;
  final ids = playerBarOrder(settings).where(visible.contains).toList();
  for (final id in fittedBarItems(context, settings, width, ids)) {
    final itemWidth = barItemWidth(context, settings, id, info);
    if (used > 0 && used + spacing + itemWidth > width) {
      rows++;
      used = 0;
    }
    used += (used > 0 ? spacing : 0) + itemWidth;
  }
  return (infoWidth: info, rowHeight: height, rows: rows);
}

double barItemWidth(
  BuildContext context,
  AppSettings settings,
  String id,
  double info,
) => switch (id) {
  'info' => info + 10,
  'cover' => barCoverSize(settings) + 10,
  'play' => 48.0,
  'volume' => 128.0,
  'progress' => 160.0,
  'elapsed' || 'duration' => MediaQuery.textScalerOf(context).scale(42.0),
  'lyrics' || 'queue' => 44.0,
  'separator1' || 'separator2' || 'separator3' => 18.0,
  _ => 32.0,
};

/// Items hidden first when the floating bar runs out of room: it keeps one
/// line and drops the less used controls instead of wrapping.
const barDropOrder = [
  'separator1',
  'separator2',
  'separator3',
  'lastfm',
  'offline',
  'mini',
  'sleep',
  'continuous',
  'actions',
  'repeat',
  'volume',
  'shuffle',
  'elapsed',
  'duration',
  'favorite',
  'lyrics',
  'expand',
  'previous',
  'queue',
  'next',
  'info',
];

List<String> fittedBarItems(
  BuildContext context,
  AppSettings settings,
  double width,
  List<String> ids,
) {
  final info = (width * .20).clamp(100.0, 300.0);
  final spacing = settings
      .visualNumber('bar_icon_spacing', 4)
      .clamp(0.0, 24.0)
      .toDouble();
  final kept = List<String>.of(ids);
  double total() => kept.fold<double>(
    0,
    (sum, id) => sum + barItemWidth(context, settings, id, info) + spacing,
  );
  for (final id in barDropOrder) {
    if (total() <= width) break;
    kept.remove(id);
  }
  return kept;
}

/// Cover size in the player bar: Small, Medium (default) or Large.
double barCoverSize(AppSettings settings) =>
    barStyle(settings) == 'compact'
    ? 40.0
    : switch (settings.visualChoice('bar_size', 'medium')) {
      'small' => 44.0,
      'large' => 72.0,
      _ => 56.0,
    };

double playerBarHeight(BuildContext context, AppSettings settings) {
  final layout = barMetrics(
    context,
    settings,
    max(1, MediaQuery.sizeOf(context).width - 32),
  );
  return min(
    layout.rowHeight * layout.rows + (layout.rows - 1) * 8 + 24,
    max(72, min(240, MediaQuery.sizeOf(context).height * .30)),
  );
}

class PlayerBar extends StatelessWidget {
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
    this.lastfmActive = false,
    this.lastfmStatus,
    this.onArtist,
    this.onAlbum,
    this.availability,
  });
  final PlayerController controller;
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
  final bool lastfmActive;
  final String? lastfmStatus;
  final Widget? availability;
  final VoidCallback? onArtist, onAlbum;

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

  Widget progress() => ValueListenableBuilder<Duration>(
    valueListenable: controller.progress,
    builder: (context, _, child) => progressSlider(),
  );

  Widget progressSlider() => Slider(
    value: controller.position.inMilliseconds.toDouble().clamp(
      0.0,
      controller.duration.inMilliseconds > 0
          ? controller.duration.inMilliseconds.toDouble()
          : 1.0,
    ),
    max: controller.duration.inMilliseconds > 0
        ? controller.duration.inMilliseconds.toDouble()
        : 1.0,
    onChanged: controller.duration > Duration.zero && !controller.opening
        ? (value) => controller.seek(Duration(milliseconds: value.toInt()))
        : null,
  );

  Widget item(
    BuildContext context,
    String id,
    double infoWidth,
  ) => switch (id) {
    'cover' => InkWell(
      onTap: onExpand,
      child: SizedBox.square(
        dimension: barCoverSize(settings),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(
            BarLook.of(context, settings).coverRadius,
          ),
          child: TrackCover(
            track: controller.current,
            indicators: false,
            rounded: false,
          ),
        ),
      ),
    ),
    'info' => SizedBox(
      width: infoWidth,
      child: InkWell(
        onTap: onExpand,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              controller.current?.title ??
                  ui(context, 'Nenhuma faixa selecionada'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: settings.primaryFont,
                fontWeight: FontWeight.w700,
                fontSize: 16,
              ),
            ),
            if (controller.current != null) secondaryInfo(context),
          ],
        ),
      ),
    ),
    'previous' => IconButton(
      tooltip: ui(context, 'Anterior'),
      icon: const MtIcon(Icons.skip_previous),
      onPressed: controller.canGoPrevious && !controller.opening
          ? () async {
              await controller.previous();
              await onSave();
            }
          : null,
    ),
    'play' => Tooltip(
      message: ui(context, 'Reproduzir / pausar'),
      child: FilledButton(
        style: FilledButton.styleFrom(
          shape: const CircleBorder(),
          padding: const EdgeInsets.all(12),
          minimumSize: const Size(44, 44),
        ),
        onPressed: controller.current == null || controller.opening
            ? null
            : controller.toggle,
        child: controller.buffering
            ? const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : MtIcon(controller.playing ? Icons.pause : Icons.play_arrow),
      ),
    ),
    'next' => IconButton(
      tooltip: ui(context, 'Próxima'),
      icon: const MtIcon(Icons.skip_next),
      onPressed: controller.nextIndex >= 0 && !controller.opening
          ? () async {
              await controller.next();
              await onSave();
            }
          : null,
    ),
    'shuffle' => IconButton(
      tooltip: ui(context, 'Aleatório'),
      isSelected: controller.shuffle,
      icon: const MtIcon(Icons.shuffle, size: 20),
      onPressed: () {
        controller.toggleShuffle();
        onSave();
      },
    ),
    'repeat' => IconButton(
      tooltip:
          '${ui(context, 'Repetir')}: ${ui(context, switch (controller.repeat) {
            PlaybackRepeat.off => 'desligado',
            PlaybackRepeat.queue => 'fila',
            PlaybackRepeat.track => 'faixa',
          })}',
      isSelected: controller.repeat != PlaybackRepeat.off,
      onPressed: controller.cycleRepeat,
      icon: MtIcon(
        controller.repeat == PlaybackRepeat.track
            ? Icons.repeat_one
            : Icons.repeat,
        size: 20,
      ),
    ),
    'favorite' => IconButton(
      tooltip: ui(context, favorite ? 'Remover favorito' : 'Favoritar'),
      isSelected: favorite,
      onPressed: controller.current == null ? null : onFavorite,
      icon: const MtIcon(Icons.favorite, size: 20),
    ),
    'actions' => IconButton(
      tooltip: ui(context, 'Ações da faixa'),
      onPressed: controller.current == null ? null : onDetails,
      icon: const MtIcon(Icons.more_horiz, size: 20),
    ),
    'lastfm' => lastfmIndicator(context),
    'elapsed' || 'duration' => ValueListenableBuilder<Duration>(
      valueListenable: controller.progress,
      builder: (context, _, child) => Text(
        playbackTime(
          id == 'elapsed' ? controller.position : controller.duration,
        ),
        style: const TextStyle(fontSize: 12),
      ),
    ),
    'progress' => ConstrainedBox(
      key: const ValueKey('player.seekbar'),
      constraints: const BoxConstraints(minWidth: 140),
      child: progress(),
    ),
    'volume' => volume(context),
    'offline' =>
      availability ??
          IconButton(
            tooltip: ui(context, 'Disponibilidade da faixa'),
            icon: const MtIcon(Icons.offline_pin),
            onPressed: null,
          ),
    'separator1' || 'separator2' || 'separator3' => const SizedBox(
      width: 18,
      child: VerticalDivider(indent: 8, endIndent: 8),
    ),
    'continuous' => IconButton(
      padding: const EdgeInsets.all(6),
      iconSize: 20,
      style: IconButton.styleFrom(
        minimumSize: const Size(32, 32),
        maximumSize: const Size(32, 32),
        padding: const EdgeInsets.all(6),
        visualDensity: VisualDensity.standard,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      tooltip: continuousSummary(context),
      icon: MtIcon(
        const IconData(0xf6b5, fontFamily: 'Material Symbols Rounded'),
        size: 20,
        color: settings.intelligentQueueEnabled || settings.smartFlowEnabled
            ? Theme.of(context).colorScheme.primary
            : null,
      ),
      onPressed: () => showDialog<void>(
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
      ),
    ),
    'lyrics' => panelToggle(context, 'lyrics'),
    'queue' => DragTarget<List<Track>>(
      onWillAcceptWithDetails: (_) => !controller.opening,
      onAcceptWithDetails: (details) async {
        await controller.insertTracks(details.data, controller.queue.length);
        onQueueEdited?.call();
      },
      builder: (_, over, _) => ColoredBox(
        color: over.isEmpty
            ? Colors.transparent
            : Theme.of(context).colorScheme.primaryContainer,
        child: panelToggle(context, 'queue'),
      ),
    ),
    'sleep' => SleepTimerButton(controller: controller),
    'mini' => onMiniPlayer == null
        ? const SizedBox.shrink()
        : IconButton(
            key: const ValueKey('player.mini'),
            tooltip: ui(context, 'Mini player'),
            onPressed: onMiniPlayer,
            icon: const MtIcon(Icons.picture_in_picture_alt, size: 20),
          ),
    'expand' => nowPlayingOpen && onFullscreen != null
        ? IconButton(
            key: const ValueKey('player.fullscreen'),
            tooltip: ui(context, 'Tela cheia'),
            onPressed: onFullscreen,
            icon: const MtIcon(Icons.fullscreen),
          )
        : IconButton(
            tooltip: ui(context, 'Tocando agora'),
            onPressed: onExpand,
            icon: const MtIcon(Icons.open_in_full),
          ),
    _ => const SizedBox.shrink(),
  };

  Widget panelToggle(BuildContext context, String id) {
    final lyrics = id == 'lyrics';
    final selected = lyrics
        ? lyricsActive
        : queueActive ??
              settings.visualBool('show_queue', fallback: false) &&
                  !lyricsActive;
    final colors = Theme.of(context).colorScheme;
    return IconButton(
      style: IconButton.styleFrom(
        minimumSize: const Size(40, 32),
        maximumSize: const Size(40, 32),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        backgroundColor: selected ? colors.primary : Colors.transparent,
        foregroundColor: selected ? colors.onPrimary : colors.onSurface,
        shape: const StadiumBorder(),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      tooltip: lyrics
          ? ui(context, lyricsActive ? 'Desativar letras' : 'Ativar letras')
          : ui(context, 'Fila'),
      isSelected: selected,
      onPressed: lyrics ? onLyrics : onQueue,
      icon: MtIcon(lyrics ? Icons.lyrics : Icons.queue_music, size: 16),
    );
  }

  List<Widget> barItems(
    BuildContext context,
    List<String> order,
    double width, {
    bool wrap = false,
    bool spread = false,
  }) {
    Widget keyed(String id) => Padding(
      key: ValueKey('player.item.$id'),
      padding: EdgeInsets.only(right: id == 'cover' || id == 'info' ? 10 : 0),
      child: item(context, id, width),
    );
    final result = <Widget>[];
    for (var i = 0; i < order.length; i++) {
      final id = order[i];
      if (id == 'progress') {
        result.add(
          wrap
              ? SizedBox(width: 160, child: item(context, id, width))
              : Expanded(child: item(context, id, width)),
        );
      } else if (i + 1 < order.length &&
          {'lyrics', 'queue'}.contains(id) &&
          {'lyrics', 'queue'}.contains(order[i + 1])) {
        final colors = Theme.of(context).colorScheme;
        result.add(
          DecoratedBox(
            key: const ValueKey('player.panelSelector'),
            decoration: BoxDecoration(
              color: colors.onSurface.withValues(alpha: .10),
              border: Border.all(color: colors.outline.withValues(alpha: .1)),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Padding(
              padding: const EdgeInsets.all(1),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [keyed(id), keyed(order[++i])],
              ),
            ),
          ),
        );
      } else {
        result.add(keyed(id));
        // Without the progress in the row, the controls go to the far side.
        if (spread && id == 'info') result.add(const Spacer());
      }
    }
    final spacing = settings
        .visualNumber('bar_icon_spacing', 4)
        .clamp(0.0, 24.0)
        .toDouble();
    if (wrap) return result;
    return [
      for (var i = 0; i < result.length; i++) ...[
        if (i > 0) SizedBox(width: spacing),
        result[i],
      ],
    ];
  }

  Widget volume(BuildContext context) => SizedBox(
    width: 128,
    child: Row(
      children: [
        IconButton(
          key: const ValueKey('player.mute'),
          tooltip: ui(
            context,
            controller.volume == 0 ? 'Desativar mudo' : 'Ativar mudo',
          ),
          icon: MtIcon(
            controller.volume == 0 ? Icons.volume_off : Icons.volume_up,
            size: 18,
          ),
          onPressed: () async {
            await controller.toggleMute();
            await onSave();
          },
        ),
        const SizedBox(width: 8),
        Expanded(
          key: const ValueKey('player.volume-slider'),
          child: Slider(
            padding: EdgeInsets.zero,
            value: controller.volume,
            max: 100,
            label: '${controller.volume.round()}%',
            onChanged: controller.setVolume,
          ),
        ),
      ],
    ),
  );

  Widget secondaryInfo(BuildContext context) {
    final track = controller.current!;
    final fields = settings.visualList('bar_fields', ['artist', 'album']);
    final values = <String, String>{
      'artist': track.artistNames.join('; '),
      'album': track.album,
      'year': track.year?.toString() ?? '',
      'format': track.format,
      'source': track.provider,
    };
    final shown = fields.where((id) => (values[id] ?? '').isNotEmpty).toList();
    return Row(
      children: [
        for (var i = 0; i < shown.length; i++) ...[
          if (i > 0) const UiText(' • ', style: TextStyle(fontSize: 12)),
          Flexible(
            child: InkWell(
              onTap: shown[i] == 'artist'
                  ? onArtist
                  : shown[i] == 'album'
                  ? onAlbum
                  : null,
              child: Text(
                values[shown[i]]!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget lastfmIndicator(BuildContext context) => Tooltip(
    message: ui(
      context,
      lastfmStatus ?? (lastfmActive ? 'Last.fm ativo' : 'Last.fm inativo'),
    ),
    child: SizedBox.square(
      key: const ValueKey('player.lastfm'),
      dimension: 32,
      child: Center(
        child: SizedBox.square(
          dimension: 24,
          child: SvgPicture.asset(
            'assets/design/lastfm-${lastfmActive ? 'active' : 'inactive'}.svg',
            semanticsLabel: 'Last.fm',
            // The inactive artwork is too faint on the bar: tint it with a
            // theme color that stays readable in light and dark.
            colorFilter: lastfmActive
                ? null
                : ColorFilter.mode(
                    Theme.of(context).colorScheme.onSurfaceVariant,
                    BlendMode.srcIn,
                  ),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final look = BarLook.of(context, settings);
    return GestureDetector(
      onSecondaryTapDown: controller.current == null
          ? null
          : (_) => onDetails(),
      child: BarSurface(
        look: look,
        child: Theme(
          data: look.theme ?? Theme.of(context),
          child: DefaultTextStyle.merge(
            style: look.ink == null
                ? const TextStyle()
                : TextStyle(color: look.ink),
            child: IconButtonTheme(
              data: IconButtonThemeData(
                style: IconButton.styleFrom(
                  minimumSize: const Size(32, 32),
                  visualDensity: VisualDensity.standard,
                  maximumSize: const Size(32, 32),
                  iconSize: 20,
                  padding: const EdgeInsets.all(6),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ).copyWith(
                  // On the accent, "on" cannot be told by the accent itself.
                  backgroundColor: look.style == 'accent'
                      ? WidgetStateProperty.resolveWith(
                          (states) => states.contains(WidgetState.selected)
                              ? look.ink!.withValues(alpha: .18)
                              : null,
                        )
                      : null,
                ),
              ),
              child: Builder(builder: (context) => _content(context, look)),
            ),
          ),
        ),
      ),
    );
  }

  /// The song at the start, the playback controls in the middle and the rest
  /// at the end. The order chosen by the person holds inside each group.
  Widget centered(BuildContext context, List<String> order, double info) {
    const controls = {
      'favorite',
      'previous',
      'play',
      'next',
      'shuffle',
      'repeat',
      'actions',
    };
    List<String> group(bool Function(String id) test) {
      final ids = order.where(test).toList();
      bool line(String id) => id.startsWith('separator');
      // A line only makes sense between two things.
      while (ids.isNotEmpty && line(ids.first)) {
        ids.removeAt(0);
      }
      while (ids.isNotEmpty && line(ids.last)) {
        ids.removeLast();
      }
      return ids;
    }

    bool song(String id) => id == 'cover' || id == 'info';
    Widget part(String id, List<String> ids) => LayoutId(
      id: id,
      child: Row(
        key: ValueKey('player.part.$id'),
        mainAxisSize: MainAxisSize.min,
        children: barItems(context, ids, info),
      ),
    );
    return CustomMultiChildLayout(
      key: const ValueKey('player.single-line'),
      delegate: _CenteredBar(),
      children: [
        part('start', group(song)),
        part('middle', group(controls.contains)),
        part('end', group((id) => !song(id) && !controls.contains(id))),
      ],
    );
  }

  Widget _content(BuildContext context, BarLook look) => Padding(
    padding: look.padding,
    child: LayoutBuilder(
      builder: (context, constraints) {
        final layout = barMetrics(context, settings, constraints.maxWidth);
        final visible = playerBarVisible(settings);
        var order = playerBarOrder(settings).where(visible.contains).toList();
        order = fittedBarItems(
          context,
          settings,
          // The three groups of this look keep a gap between them.
          constraints.maxWidth - (look.edgeProgress ? _CenteredBar.gap * 2 : 0),
          order,
        );
        if (layout.rows > 1) {
          return SizedBox(
            height: playerBarHeight(context, settings) - 24,
            child: SingleChildScrollView(
              key: const ValueKey('player.controls.scroll'),
              child: Align(
                alignment: Alignment.centerLeft,
                heightFactor: 1,
                child: Wrap(
                  key: const ValueKey('player.wrapped'),
                  spacing: settings
                      .visualNumber('bar_icon_spacing', 4)
                      .clamp(0, 24),
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (final child in barItems(
                      context,
                      order,
                      layout.infoWidth,
                      wrap: true,
                    ))
                      SizedBox(
                        height: layout.rowHeight,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          widthFactor: 1,
                          child: child,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        }
        final edge = look.edgeProgress && order.contains('progress');
        if (edge) order.remove('progress');
        final row = SizedBox(
          height: layout.rowHeight,
          child: look.edgeProgress
              ? centered(context, order, layout.infoWidth)
              : Row(
                  key: const ValueKey('player.single-line'),
                  children: barItems(
                    context,
                    order,
                    layout.infoWidth,
                    spread: !order.contains('progress'),
                  ),
                ),
        );
        if (!edge) return row;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              key: const ValueKey('player.seekbar'),
              height: 16,
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 3,
                  padding: EdgeInsets.zero,
                  thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 5,
                  ),
                  overlayShape: SliderComponentShape.noOverlay,
                ),
                child: progress(),
              ),
            ),
            row,
          ],
        );
      },
    ),
  );
}

/// Ready-made looks of the player bar (Settings → Interface).
const barStyles = {
  'floating': 'Flutuante',
  'full': 'Largura total',
  'compact': 'Compacta',
  'card': 'Cartão',
  'accent': 'Em destaque',
  'minimal': 'Minimalista',
};

/// Look in use.
/// The styles that hold to the sides of the window always take its whole
/// width, and the queue and the lyrics end above them. The others float and
/// share the width with those panels, which go down to the bottom.
bool barAttached(AppSettings settings) =>
    const {'full', 'minimal'}.contains(barStyle(settings));

String barStyle(AppSettings settings) {
  final value = settings.visualChoice('bar_style', 'floating');
  return barStyles.containsKey(value) ? value : 'floating';
}

/// Shape, colors and theme of a player bar look.
class BarLook {
  const BarLook({
    required this.style,
    required this.color,
    required this.padding,
    this.margin = EdgeInsets.zero,
    this.radius = 0,
    this.coverRadius = 999,
    this.maxWidth = double.infinity,
    this.blur = false,
    this.shadow = false,
    this.edgeProgress = false,
    this.border,
    this.theme,
    this.ink,
  });

  final String style;
  final Color color;
  final EdgeInsets padding, margin;
  final double radius, coverRadius, maxWidth;
  final bool blur, shadow, edgeProgress;
  final BoxBorder? border;

  /// Theme and text color when the bar does not follow the page.
  final ThemeData? theme;
  final Color? ink;

  static const _paperInk = Color(0xfff4f0e8);

  static BarLook of(BuildContext context, AppSettings settings) =>
      BarLook.resolve(
        settings,
        barStyle(settings),
        Theme.of(context),
      );

  static BarLook resolve(AppSettings settings, String style, ThemeData page) {
    final blur = settings.visualBool('dock_blur');
    final dark = page.brightness == Brightness.dark;
    final accent = Color(settings.effectiveAccent);
    // Transparent, the page and its covers pass under the bar and it keeps
    // only the body that the accent and the icons need to stay readable.
    // Without it the bar is solid, so the choice can be seen.
    final paper = const Color(
      0xff16140f,
    ).withValues(alpha: !blur ? 1 : (dark ? .72 : .76));
    // Beside the side menu the bar is as wide as what the page shows.
    final beside = settings.visualBool('classic_navigation', fallback: false);
    final side = beside ? 24.0 : 64.0;
    ThemeData night() => musicTimeTheme(Brightness.dark, accent, settings);
    switch (style) {
      case 'full':
        return BarLook(
          style: style,
          color: paper,
          blur: blur,
          coverRadius: 10,
          padding: const EdgeInsets.fromLTRB(24, 10, 24, 10),
          theme: night(),
          ink: _paperInk,
        );
      case 'compact':
        return BarLook(
          style: style,
          color: paper,
          blur: blur,
          shadow: true,
          radius: 40,
          maxWidth: 960,
          margin: EdgeInsets.fromLTRB(side, 0, side, 16),
          padding: const EdgeInsets.fromLTRB(8, 6, 14, 6),
          theme: night(),
          ink: _paperInk,
        );
      case 'card':
        return BarLook(
          style: style,
          color: page.cardColor.withValues(alpha: blur ? .74 : 1),
          blur: blur,
          shadow: true,
          radius: 20,
          coverRadius: 12,
          border: Border.all(color: page.colorScheme.outlineVariant),
          margin: EdgeInsets.fromLTRB(beside ? 24 : 48, 0, beside ? 24 : 48, 14),
          padding: const EdgeInsets.fromLTRB(12, 10, 18, 10),
        );
      case 'accent':
        final ink = onAccentColor(accent);
        final light = ink.computeLuminance() > .5;
        return BarLook(
          style: style,
          color: accent,
          shadow: true,
          radius: 28,
          coverRadius: 14,
          margin: EdgeInsets.fromLTRB(side, 0, side, 12),
          padding: const EdgeInsets.fromLTRB(10, 8, 18, 8),
          // The ink takes the place of the accent: buttons, progress and
          // volume are drawn with it over the accent.
          theme: musicTimeTheme(
            light ? Brightness.dark : Brightness.light,
            ink,
            settings,
          ),
          ink: ink,
        );
      case 'minimal':
        return BarLook(
          style: style,
          color: page.scaffoldBackgroundColor.withValues(
            alpha: blur ? .72 : 1,
          ),
          blur: blur,
          coverRadius: 8,
          edgeProgress: true,
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 10),
        );
      default:
        return BarLook(
          style: style,
          color: paper,
          blur: blur,
          shadow: true,
          radius: 40,
          margin: EdgeInsets.fromLTRB(side, 0, side, 12),
          padding: const EdgeInsets.fromLTRB(10, 8, 18, 8),
          theme: night(),
          ink: _paperInk,
        );
    }
  }
}

/// Out of focus and with stronger colors: glass over a pale page would only
/// look like another shade of the bar.
final barGlass = ImageFilter.compose(
  outer: const ColorFilter.matrix([
    1.394, -.358, -.036, 0, 0, //
    -.106, 1.142, -.036, 0, 0, //
    -.106, -.358, 1.464, 0, 0, //
    0, 0, 0, 1, 0, //
  ]),
  inner: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
);

/// Controls in the middle of the bar, whatever the size of the two sides.
/// They only leave it when a side would be covered.
class _CenteredBar extends MultiChildLayoutDelegate {
  static const gap = 12.0;

  @override
  void performLayout(Size size) {
    final loose = BoxConstraints.loose(size);
    double top(Size child) => (size.height - child.height) / 2;
    final start = layoutChild('start', loose);
    final end = layoutChild('end', loose);
    final middle = layoutChild('middle', loose);
    positionChild('start', Offset(0, top(start)));
    positionChild('end', Offset(size.width - end.width, top(end)));
    final last = size.width - end.width - gap - middle.width;
    final x = min((size.width - middle.width) / 2, last);
    positionChild(
      'middle',
      Offset(max(x, start.width + gap), top(middle)),
    );
  }

  @override
  bool shouldRelayout(_CenteredBar oldDelegate) => false;
}

/// Body of the bar. With the blur on (Settings → Interface → Movement and
/// transparency) what scrolls under it shows out of focus.
/// Whether something is right beside the bar, which then ends close to it
/// instead of keeping its margin to the edge of the window.
class BarRoom extends InheritedWidget {
  const BarRoom({super.key, required this.beside, required super.child});
  final bool beside;
  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<BarRoom>()?.beside ?? false;
  @override
  bool updateShouldNotify(BarRoom old) => beside != old.beside;
}

class BarSurface extends StatelessWidget {
  const BarSurface({super.key, required this.look, required this.child});
  final BarLook look;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(look.radius);
    Widget body = DecoratedBox(
      key: const ValueKey('player.surface'),
      decoration: BoxDecoration(
        color: look.color,
        border: look.border,
        borderRadius: look.radius == 0 ? null : radius,
      ),
      child: child,
    );
    if (look.blur) {
      body = BackdropFilter.grouped(
        filter: barGlass,
        child: body,
      );
    }
    if (look.blur || look.radius > 0) {
      body = ClipRRect(borderRadius: radius, child: body);
    }
    if (look.shadow) {
      body = DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: const [
            BoxShadow(
              color: Color(0x2616140f),
              blurRadius: 36,
              offset: Offset(0, 10),
            ),
          ],
        ),
        child: body,
      );
    }
    if (look.maxWidth.isFinite) {
      body = Align(
        alignment: Alignment.bottomCenter,
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: look.maxWidth),
          child: body,
        ),
      );
    }
    final margin = BarRoom.of(context) && look.margin.right > 0
        ? look.margin.copyWith(right: 0)
        : look.margin;
    return margin == EdgeInsets.zero
        ? body
        : Padding(padding: margin, child: body);
  }
}

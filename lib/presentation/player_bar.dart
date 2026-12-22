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
        (scale.scale(settings.visualNumber('font_secondary', 12)) +
            (visible.contains('info')
                ? scale.scale(settings.visualNumber('font_body', 16))
                : 0)),
  );
  final info = (width * .20).clamp(100.0, 300.0);
  final spacing = settings.visualNumber('bar_icon_spacing', 4).clamp(0.0, 24.0);
  var used = 0.0, rows = 1;
  final floating = !settings.visualBool('classic_navigation', fallback: false);
  final ids = playerBarOrder(settings).where(visible.contains).toList();
  for (final id in floating
      ? fittedBarItems(context, settings, width, ids)
      : ids) {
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
    switch (settings.visualChoice('bar_size', 'medium')) {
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
        child: ClipOval(
          child: TrackCover(track: controller.current, indicators: false),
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
                fontSize: settings.visualNumber('font_body', 16),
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
        style: TextStyle(fontSize: settings.visualNumber('font_secondary', 11)),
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
        builder: (context) => AlertDialog(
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
            icon: const MtIcon(Icons.crop_square, size: 20),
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
        : settings.visualBool('show_queue', fallback: false) && !lyricsActive;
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
                style: TextStyle(
                  fontSize: settings.visualNumber('font_secondary', 12),
                ),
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

  bool get floating => !settings.visualBool('classic_navigation', fallback: false);

  @override
  Widget build(BuildContext context) => Padding(
    padding: floating
        ? const EdgeInsets.fromLTRB(64, 0, 64, 12)
        : EdgeInsets.zero,
    child: GestureDetector(
    onSecondaryTapDown: controller.current == null ? null : (_) => onDetails(),
    child: _frosted(
      floating,
      blur: settings.visualBool('dock_blur'),
      DecoratedBox(
      decoration: floating
          ? BoxDecoration(
              // Light pages and covers pass under the bar: it needs enough body
              // for the accent and the icons to stay readable (WCAG AA).
              color:
                  settings.visualBool('dock_blur') &&
                      Theme.of(context).brightness == Brightness.dark
                  ? const Color(0xcc16140f)
                  : const Color(0xeb16140f),
              borderRadius: BorderRadius.circular(40),
            )
          : BoxDecoration(
              color: Theme.of(
                context,
              ).colorScheme.surface.withValues(alpha: .78),
              border: Border(
                top: BorderSide(color: Theme.of(context).dividerColor),
              ),
            ),
      child: Theme(
        data: floating
            ? _dockTheme(Theme.of(context), settings)
            : Theme.of(context),
        child: DefaultTextStyle.merge(
          style: floating
              ? const TextStyle(color: Color(0xfff4f0e8))
              : const TextStyle(),
          child: IconButtonTheme(
        data: IconButtonThemeData(
          style: IconButton.styleFrom(
            minimumSize: const Size(32, 32),
            visualDensity: VisualDensity.standard,
            maximumSize: const Size(32, 32),
            iconSize: 20,
            padding: const EdgeInsets.all(6),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
        child: Padding(
          padding: floating
              ? const EdgeInsets.fromLTRB(10, 8, 18, 8)
              : const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final layout = barMetrics(
                context,
                settings,
                constraints.maxWidth,
              );
              final visible = playerBarVisible(settings);
              var order = playerBarOrder(settings)
                  .where(visible.contains)
                  .toList();
              if (floating) {
                order = fittedBarItems(
                  context,
                  settings,
                  constraints.maxWidth,
                  order,
                );
              }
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
              return SizedBox(
                height: layout.rowHeight,
                child: Row(
                  key: const ValueKey('player.single-line'),
                  children: barItems(context, order, layout.infoWidth),
                ),
              );
            },
          ),
        ),
      ),
        ),
      ),
    ),
    ),
    ),
  );
}

/// The floating dock of 4.0 is dark paper in both themes.
/// The dock is dark in both themes, so it uses the app's dark theme with
/// the same accent. Dialogs opened from it then stay readable too.
ThemeData _dockTheme(ThemeData base, AppSettings settings) => musicTimeTheme(
  Brightness.dark,
  Color(settings.effectiveAccent),
  settings,
);


/// The floating dock blurs what scrolls under it, like frosted glass. The
/// blur can be turned off (Settings → Interface) for weaker graphics cards.
Widget _frosted(bool floating, Widget child, {bool blur = true}) => floating
    ? Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(40),
          boxShadow: const [
            BoxShadow(
              color: Color(0x2616140f),
              blurRadius: 36,
              offset: Offset(0, 10),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(40),
          child: blur
              ? BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                  child: child,
                )
              : child,
        ),
      )
    : child;

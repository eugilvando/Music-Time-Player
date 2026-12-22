import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../application/player_controller.dart';
import '../settings/app_settings.dart';
import '../lyrics/lyrics.dart';
import '../lyrics/lyrics_view.dart';
import '../domain/track.dart';
import 'now_playing_artwork.dart';
import 'player_bar.dart';
import 'design_icon.dart';
import 'ui_language.dart';
import 'design_tokens.dart';
import 'page_background.dart';

class FullscreenNowPlaying extends StatefulWidget {
  const FullscreenNowPlaying({
    super.key,
    required this.controller,
    required this.settings,
    required this.controls,
    required this.loadLyrics,
    required this.onExit,
    required this.onQueue,
  });
  final PlayerController controller;
  final AppSettings settings;
  final PlayerBar Function(VoidCallback) controls;
  final Future<LyricsDocument?> Function(Track, bool) loadLyrics;
  final VoidCallback onExit, onQueue;
  @override
  State<FullscreenNowPlaying> createState() => _FullscreenNowPlayingState();
}

class _FullscreenNowPlayingState extends State<FullscreenNowPlaying> {
  String get content =>
      widget.settings.visualChoice('now_playing_content', '');

  /// Lyrics alone, without the cover.
  bool get lyrics {
    if (content.isNotEmpty) return content == 'lyrics';
    return widget.settings.visualBool('fullscreen_lyrics', fallback: false) ||
        widget.settings.nowPlayingStyle == 'lyrics_only';
  }

  /// Cover with the lyrics under the title ("Show lyrics" in Customize).
  bool get sideLyrics => content == 'side';

  static const ink = Color(0xffF2F4F3);
  static const muted = Color(0xffB5BBBA);
  static const surface = Color(0xff1A1F20);
  static const line = Color(0xff333B3C);

  String time(Duration value) {
    final s = value.inSeconds;
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([widget.controller, widget.settings]),
    builder: (context, _) {
      final player = widget.controller;
      final track = player.current;
      final bar = widget.controls(() {
        if (mounted) setState(() {});
      });
      final accent = Theme.of(context).colorScheme.primary;
      final onAccent = onAccentColor(accent);
      return CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): widget.onExit,
        },
        child: Focus(
          autofocus: true,
          child: Theme(
            data: ThemeData.dark(useMaterial3: true).copyWith(
              iconTheme: const IconThemeData(color: ink),
              iconButtonTheme: IconButtonThemeData(
                style: ButtonStyle(
                  foregroundColor: WidgetStateProperty.resolveWith(
                    (states) => states.contains(WidgetState.disabled)
                        ? Colors.white38
                        : states.contains(WidgetState.selected)
                        ? accent
                        : ink,
                  ),
                ),
              ),
              brightness: Brightness.dark,
              colorScheme:
                  ColorScheme.fromSeed(
                    seedColor: accent,
                    brightness: Brightness.dark,
                  ).copyWith(primary: accent, onPrimary: onAccent),
              sliderTheme: SliderThemeData(
                trackHeight: 4,
                activeTrackColor: accent,
                inactiveTrackColor: line,
                thumbColor: accent,
                overlayShape: SliderComponentShape.noOverlay,
                thumbShape: const RoundSliderThumbShape(
                  enabledThumbRadius: 6,
                ),
              ),
              textTheme: Theme.of(
                context,
              ).textTheme.apply(bodyColor: ink, displayColor: ink),
            ),
            child: Builder(
              builder: (context) => Material(
                color: const Color(0xff0d1011),
                child: Stack(
                  children: [
                    // 4.0 design: a dark field warmed by the accent colour.
                    Positioned.fill(
                      child: DrawnOnce(
                        content: accent,
                        paint: (canvas, size) => canvas.drawRect(
                          Offset.zero & size,
                          Paint()
                            ..shader = RadialGradient(
                              center: const Alignment(-.4, -.2),
                              radius: 1.0,
                              colors: [
                                Color.alphaBlend(
                                  accent.withValues(alpha: .16),
                                  const Color(0xff0d1011),
                                ),
                                const Color(0xff0d1011),
                              ],
                            ).createShader(Offset.zero & size),
                        ),
                      ),
                    ),
                    SafeArea(
                      child: LayoutBuilder(
                        builder: (context, area) {
                          final narrow = area.maxWidth < 740;
                          final side = narrow
                              ? 16.0
                              : (area.maxWidth * .066).clamp(32.0, 96.0);
                          return Column(
                            children: [
                              topBar(context, area.maxWidth, narrow),
                              Expanded(
                                child: Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: side,
                                  ),
                                  child: lyrics
                                      ? Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              track?.title ??
                                                  ui(
                                                    context,
                                                    'Escolha uma música',
                                                  ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontFamily: MtDesign.headingFont,
                                                fontSize: narrow ? 26 : 36,
                                                fontWeight: FontWeight.w700,
                                                color: ink,
                                              ),
                                            ),
                                            Text(
                                              [
                                                if (track?.artist.isNotEmpty ??
                                                    false)
                                                  track!.artist,
                                                if (track?.album.isNotEmpty ??
                                                    false)
                                                  track!.album,
                                              ].join(' · '),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 16,
                                                color: muted,
                                              ),
                                            ),
                                            const SizedBox(height: 16),
                                            Expanded(
                                              child: LyricsView(
                                                immersive: true,
                                                controller: player,
                                                settings: widget.settings,
                                                loader: widget.loadLyrics,
                                              ),
                                            ),
                                          ],
                                        )
                                      : coverView(context, track, narrow),
                                ),
                              ),
                              controlsBar(
                                context,
                                bar,
                                side,
                                narrow,
                                accent,
                                onAccent,
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget topBar(BuildContext context, double width, bool narrow) {
    final accent = Theme.of(context).colorScheme.primary;
    return SizedBox(
      height: 72,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: narrow ? 16 : 32),
        child: Row(
          children: [
            const Expanded(
              child: Text(
                'Music Time',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: MtDesign.brandFont,
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: ink,
                ),
              ),
            ),
            SegmentedButton<bool>(
              key: const ValueKey('fullscreen.mode'),
              showSelectedIcon: false,
              style: ButtonStyle(
                visualDensity: VisualDensity.compact,
                minimumSize: const WidgetStatePropertyAll(Size(44, 36)),
                side: const WidgetStatePropertyAll(BorderSide(color: line)),
                backgroundColor: WidgetStateProperty.resolveWith(
                  (states) => states.contains(WidgetState.selected)
                      ? accent
                      : surface,
                ),
                foregroundColor: WidgetStateProperty.resolveWith(
                  (states) => states.contains(WidgetState.selected)
                      ? Theme.of(context).colorScheme.onPrimary
                      : muted,
                ),
              ),
              segments: [
                ButtonSegment(
                  value: false,
                  icon: const MtIcon(Icons.photo_library_outlined, size: 20),
                  tooltip: ui(context, 'Capa'),
                ),
                ButtonSegment(
                  value: true,
                  icon: const MtIcon(Icons.lyrics, size: 20),
                  tooltip: ui(context, 'Apenas letras'),
                ),
              ],
              selected: {lyrics},
              onSelectionChanged: (value) {
                widget.settings.updateVisual(
                  'now_playing_content',
                  value.single ? 'lyrics' : 'cover',
                );
              },
            ),
            const SizedBox(width: 12),
            pill(
              key: const ValueKey('fullscreen.exit'),
              icon: Icons.fullscreen_exit,
              label: narrow ? null : 'Sair da tela cheia',
              tooltip: 'Sair da tela cheia',
              onPressed: widget.onExit,
            ),
          ],
        ),
      ),
    );
  }

  Widget pill({
    Key? key,
    required IconData icon,
    String? label,
    required String tooltip,
    required VoidCallback onPressed,
  }) => Tooltip(
    message: ui(context, tooltip),
    child: OutlinedButton(
      key: key,
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(36, 36),
        padding: EdgeInsets.symmetric(horizontal: label == null ? 8 : 16),
        backgroundColor: surface,
        foregroundColor: ink,
        side: const BorderSide(color: line),
        shape: const StadiumBorder(),
        textStyle: TextStyle(
          fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily,
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          MtIcon(icon, size: 18),
          if (label != null) ...[
            const SizedBox(width: 8),
            UiText(label),
          ],
        ],
      ),
    ),
  );

  Widget coverView(BuildContext context, Track? track, bool narrow) =>
      LayoutBuilder(
        builder: (context, space) {
          final coverSize = math.max(
            64.0,
            math.min(
              narrow ? space.maxWidth * .7 : math.min(520.0, space.maxWidth * .42),
              narrow ? space.maxHeight * .55 : space.maxHeight - 24,
            ),
          );
          final artwork = SizedBox.square(
            dimension: coverSize,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: TrackCover(track: track, indicators: false),
            ),
          );
          final titleSize = narrow
              ? 32.0
              : (space.maxWidth * .04).clamp(36.0, 56.0);
          final subtitle = [
            if (track?.artist.isNotEmpty ?? false) track!.artist,
            if (track?.album.isNotEmpty ?? false) track!.album,
          ].join(' · ');
          final info = <Widget>[
            FittedTitle(
              track?.title ?? ui(context, 'Escolha uma música'),
              textAlign: narrow ? TextAlign.center : TextAlign.start,
              maxLines: 2,
              style: TextStyle(
                fontFamily: MtDesign.headingFont,
                fontSize: titleSize,
                height: 60 / 56,
                fontWeight: FontWeight.w700,
                color: ink,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              subtitle,
              textAlign: narrow ? TextAlign.center : TextAlign.start,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: narrow ? 17 : 22, color: muted),
            ),
          ];
          if (narrow) {
            return SingleChildScrollView(
              child: Column(
                children: [
                  const SizedBox(height: 8),
                  artwork,
                  const SizedBox(height: 24),
                  ...info,
                ],
              ),
            );
          }
          return Row(
            children: [
              artwork,
              const SizedBox(width: 64),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ...info,
                    if (sideLyrics) ...[
                      const SizedBox(height: 24),
                      Flexible(
                        child: SizedBox(
                          height: 240,
                          child: LyricsView(
                            key: const ValueKey('fullscreen.sideLyrics'),
                            immersive: true,
                            controller: widget.controller,
                            settings: widget.settings,
                            loader: widget.loadLyrics,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          );
        },
      );

  Widget controlsBar(
    BuildContext context,
    PlayerBar bar,
    double side,
    bool narrow,
    Color accent,
    Color onAccent,
  ) {
    final player = widget.controller;
    const timeStyle = TextStyle(fontSize: 13, color: muted);
    final progress = [
      Text(time(player.position), style: timeStyle),
      const SizedBox(width: 16),
      Expanded(child: bar.progress()),
      const SizedBox(width: 16),
      Text(time(player.duration), style: timeStyle),
    ];
    final buttons = [
      bar.item(context, 'previous', 0),
      const SizedBox(width: 8),
      SizedBox.square(
        dimension: 64,
        child: IconButton.filled(
          key: const ValueKey('fullscreen.play'),
          tooltip: ui(context, player.playing ? 'Pausar' : 'Reproduzir'),
          style: IconButton.styleFrom(
            backgroundColor: accent,
            foregroundColor: onAccent,
          ),
          onPressed: player.current == null ? null : player.toggle,
          icon: MtIcon(
            player.playing ? Icons.pause : Icons.play_arrow,
            size: 28,
          ),
        ),
      ),
      const SizedBox(width: 8),
      bar.item(context, 'next', 0),
      const SizedBox(width: 16),
      pill(
        icon: Icons.queue_music,
        label: narrow ? null : 'Fila de reprodução',
        tooltip: 'Fila de reprodução',
        onPressed: widget.onQueue,
      ),
    ];
    if (narrow) {
      return Padding(
        padding: EdgeInsets.fromLTRB(side, 8, side, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(children: progress),
            const SizedBox(height: 8),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: buttons),
          ],
        ),
      );
    }
    return SizedBox(
      height: 96,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: side),
        child: Row(
          children: [...progress, const SizedBox(width: 24), ...buttons],
        ),
      ),
    );
  }
}

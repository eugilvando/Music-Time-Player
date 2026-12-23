import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../application/player_controller.dart';
import '../settings/app_settings.dart';
import '../lyrics/lyrics.dart';
import '../lyrics/lyrics_view.dart';
import '../domain/track.dart';
import 'player_bar.dart';
import 'design_icon.dart';
import 'ui_language.dart';
import 'design_tokens.dart';
import 'stage.dart';
import 'vivid.dart';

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

  /// The screen takes the color of the cover.
  StageColors get stage => StageColors.deep(
    Color(widget.settings.coverAccent ?? widget.settings.effectiveAccent),
  );
  Color get ink => stage.ink;
  Color get muted => Color.lerp(stage.ink, stage.fill, .12)!;
  Color get line => stage.ink.withValues(alpha: .28);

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
      return CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): widget.onExit,
        },
        child: Focus(
          autofocus: true,
          child: Theme(
            data: stageTheme(context, stage).copyWith(
              brightness: Brightness.dark,
              sliderTheme: SliderThemeData(
                trackHeight: 8,
                activeTrackColor: ink,
                inactiveTrackColor: line,
                thumbColor: ink,
                overlayShape: SliderComponentShape.noOverlay,
                thumbShape: const RoundSliderThumbShape(
                  enabledThumbRadius: 7,
                ),
              ),
            ),
            child: Builder(
              builder: (context) => Material(
                color: stage.fill,
                child: Stack(
                  children: [
                    // Flat colors: a gradient this size would hold video
                    // memory on every frame.
                    Positioned.fill(
                      child: CustomPaint(painter: _CirclePainter(stage.circle)),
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
                                                fontWeight: FontWeight.w800,
                                                color: ink,
                                              ),
                                            ),
                                            Text(
                                              [
                                                if (track?.artist.isNotEmpty ??
                                                    false)
                                                  track!.mainArtist,
                                                if (track?.album.isNotEmpty ??
                                                    false)
                                                  track!.album,
                                              ].join(' · '),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 16,
                                                color: muted,
                                              ),
                                            ),
                                            const SizedBox(height: 16),
                                            Expanded(
                                              child: LyricsView(
                                                large: true,
                            dim: stage.dim,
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
    return SizedBox(
      height: 88,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: narrow ? 16 : 32),
        child: Row(
          children: [
            Expanded(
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
                minimumSize: const WidgetStatePropertyAll(Size(48, 44)),
                side: WidgetStatePropertyAll(BorderSide(color: ink)),
                backgroundColor: WidgetStateProperty.resolveWith(
                  (states) => states.contains(WidgetState.selected)
                      ? ink
                      : Colors.transparent,
                ),
                foregroundColor: WidgetStateProperty.resolveWith(
                  (states) => states.contains(WidgetState.selected)
                      ? stage.fill
                      : ink,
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
        minimumSize: const Size(44, 44),
        padding: EdgeInsets.symmetric(horizontal: label == null ? 10 : 20),
        foregroundColor: ink,
        side: BorderSide(color: ink, width: 1.4),
        shape: const StadiumBorder(),
        textStyle: TextStyle(
          fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily,
          fontSize: 14,
          fontWeight: FontWeight.w600,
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
              narrow ? space.maxWidth * .7 : math.min(620.0, space.maxWidth * .42),
              narrow ? space.maxHeight * .55 : space.maxHeight - 24,
            ),
          );
          // Turned a little, as the covers over the colored cards.
          final picture = coverSize * .93;
          final artwork = SizedBox.square(
            dimension: coverSize,
            child: Center(
              child: Transform.rotate(
                angle: -3 * math.pi / 180,
                child: ToneCover(track, picture, radius: picture * .075),
              ),
            ),
          );
          final titleSize = narrow
              ? 32.0
              : (space.maxWidth * .06).clamp(40.0, 92.0);
          final subtitle = [
            if (track?.artist.isNotEmpty ?? false) track!.mainArtist,
            if (track?.album.isNotEmpty ?? false) track!.album,
          ].join(' · ');
          final info = <Widget>[
            FittedTitle(
              track?.title ?? ui(context, 'Escolha uma música'),
              textAlign: narrow ? TextAlign.center : TextAlign.start,
              maxLines: 3,
              style: displayStyle(titleSize, color: ink, height: 1.02),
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
                    if (sideLyrics)
                      Expanded(
                        child: LyricsView(
                          key: const ValueKey('fullscreen.sideLyrics'),
                          large: true,
                            dim: stage.dim,
                          controller: widget.controller,
                          settings: widget.settings,
                          loader: widget.loadLyrics,
                        ),
                      )
                    else
                      ...info,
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
  ) {
    final player = widget.controller;
    final timeStyle = TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w500,
      color: ink,
    );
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
        dimension: 72,
        child: IconButton.filled(
          key: const ValueKey('fullscreen.play'),
          tooltip: ui(context, player.playing ? 'Pausar' : 'Reproduzir'),
          style: IconButton.styleFrom(
            backgroundColor: mtInk,
            foregroundColor: mtPaper,
          ),
          onPressed: player.current == null ? null : player.toggle,
          icon: MtIcon(
            player.playing ? Icons.pause : Icons.play_arrow,
            size: 32,
            color: mtPaper,
          ),
        ),
      ),
      const SizedBox(width: 8),
      bar.item(context, 'next', 0),
    ];
    final queue = pill(
      icon: Icons.queue_music,
      label: narrow ? null : 'Fila de reprodução',
      tooltip: 'Fila de reprodução',
      onPressed: widget.onQueue,
    );
    if (narrow) {
      return Padding(
        padding: EdgeInsets.fromLTRB(side, 8, side, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(children: progress),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [...buttons, const SizedBox(width: 16), queue],
            ),
          ],
        ),
      );
    }
    final track = player.current;
    return SizedBox(
      height: 120,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: side),
        child: Row(
          children: [
            // The name goes here when the lyrics take its place.
            if (sideLyrics && !lyrics && track != null)
              SizedBox(
                width: 260,
                child: Padding(
                  padding: const EdgeInsets.only(right: 20),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        track.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: displayStyle(28, color: ink, height: 1.2),
                      ),
                      Text(
                        track.mainArtist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 15, color: ink),
                      ),
                    ],
                  ),
                ),
              ),
            ...buttons,
            const SizedBox(width: 24),
            ...progress,
            const SizedBox(width: 24),
            queue,
          ],
        ),
      ),
    );
  }
}

/// The lighter circle behind the lyrics, partly out of the screen.
class _CirclePainter extends CustomPainter {
  const _CirclePainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..clipRect(Offset.zero & size)
      ..drawCircle(
        Offset(size.width * .82, size.height * .18),
        size.width * .335,
        Paint()..color = color,
      );
  }

  @override
  bool shouldRepaint(_CirclePainter old) => old.color != color;
}

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../domain/track.dart';
import '../library/moment_moods.dart';
import 'design_icon.dart';
import 'design_tokens.dart';
import 'now_playing_artwork.dart';
import 'page_wait.dart';
import 'playlist_generate.dart' show moodName;
import 'ui_language.dart';
import 'vivid.dart';

/// Works out the moods: [seed] chooses the songs; with [wider], the services
/// are asked too.
typedef MoodMaker =
    Future<List<MoodPick>> Function({required int seed, bool wider});

/// The name of the queue of a mood, which tells that it is the one playing.
String moodQueue(BuildContext context, String mood) =>
    'Mix ${moodName(context, mood)}';

const _tones = <String, Tone>{
  'calm': tealTone,
  'happy': Tone(Color(0xfff2c14e), Color(0xff3a2503), Color(0xffd99b1e)),
  'aggressive': Tone(Color(0xff8c2a2a), Color(0xffffedea), Color(0xffb04a45)),
  'focus': blueTone,
  'party': Tone(Color(0xff5b3fc4), Color(0xfff2edff), Color(0xff9a80f5)),
  'romantic': roseTone,
  'melancholic': Tone(Color(0xff3c2a78), Color(0xffeafbf6), Color(0xff7a60dc)),
};

const _about = <String, (String, String)>{
  'calm': ('Para relaxar ou dormir', 'To relax or to sleep'),
  'happy': ('Leves e animadas', 'Light and cheerful'),
  'energetic': (
    'Para treinar ou ganhar ânimo',
    'To work out or to get going',
  ),
  'aggressive': ('Pesadas e rápidas', 'Heavy and fast'),
  'focus': (
    'Discretas, para trabalhar ou estudar',
    'Discreet, to work or to study',
  ),
  'party': ('Dançantes, para juntar gente', 'To dance, with people around'),
  'romantic': ('Músicas de amor', 'Songs of love'),
  'melancholic': ('Tristes ou sombrias', 'Sad or dark'),
};

/// "For the moment": a card for each mood with enough songs.
class MoodSection extends StatefulWidget {
  const MoodSection({
    super.key,
    required this.memory,
    required this.songs,
    required this.make,
    required this.find,
    required this.width,
    required this.heading,
    required this.onPlay,
    required this.onOpen,
    required this.now,
    this.draw = 0,
    this.revision = 0,
    this.player,
    this.playing,
    this.onToggle,
  });
  final MomentMemory memory;

  /// How many songs the library shows.
  final int songs;
  final MoodMaker make;
  final List<Track> Function(Iterable<String> ids) find;
  final double width;
  final Widget heading;
  final void Function(List<Track> tracks, String title) onPlay;
  final ValueChanged<String> onOpen;
  final DateTime now;

  /// Changes when the person asks for another page.
  final int draw;
  final int revision;

  /// Tells when what plays may have changed.
  final Listenable? player;

  /// The name of the queue, and whether it is playing now.
  final (String?, bool) Function()? playing;
  final VoidCallback? onToggle;

  @override
  State<MoodSection> createState() => _MoodSectionState();
}

class _MoodSectionState extends State<MoodSection> {
  List<MoodPick>? moods;
  bool failed = false;
  int request = 0;
  Timer? later;

  @override
  void initState() {
    super.initState();
    moods = widget.memory.peek(widget.now, widget.songs);
    unawaited(load());
  }

  @override
  void didUpdateWidget(MoodSection old) {
    super.didUpdateWidget(old);
    if (old.draw != widget.draw) {
      unawaited(load(fresh: true));
    } else if (old.revision != widget.revision ||
        old.songs != widget.songs ||
        old.memory.offline != widget.memory.offline) {
      unawaited(load());
    }
  }

  @override
  void dispose() {
    later?.cancel();
    super.dispose();
  }

  Future<void> load({bool fresh = false}) async {
    if (widget.songs == 0) return;
    later?.cancel();
    final ticket = ++request, memory = widget.memory, songs = widget.songs;
    final day = widget.now;
    bool stale() => !mounted || ticket != request;
    try {
      // Not while the page is being built.
      await Future<void>.value();
      if (stale()) return;
      if (!fresh) {
        final kept = memory.peek(day, songs);
        if (kept != null) {
          if (!identical(kept, moods)) setState(() => moods = kept);
          return;
        }
      }
      final seed = MomentMemory.seed();
      final found = await widget.make(seed: seed);
      if (stale()) return;
      // The app may have prepared them in the meantime.
      if (memory.peek(day, songs) case final kept? when !fresh) {
        setState(() => moods = kept);
        return;
      }
      setState(() => moods = found);
      memory.save(day, songs, found);
      if (stale() || memory.offline) return;
      // What the services know comes when nothing else is going on.
      later = Timer(const Duration(seconds: 4), () async {
        try {
          final more = await widget.make(seed: seed, wider: true);
          if (stale()) return;
          final better = widerMoods(found, more);
          setState(() => moods = better);
          memory.save(day, songs, better);
        } catch (_) {
          // The first ones stay.
        }
      });
    } catch (_) {
      if (!stale()) setState(() => failed = moods == null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final known = moods;
    if (failed || widget.songs == 0) return const SizedBox.shrink();
    final shown = known == null ? null : shownMoods(known);
    if (shown != null && shown.isEmpty) return const SizedBox.shrink();
    final amount = shown?.length ?? 8;
    final most = ((widget.width + 20) / 310).floor().clamp(1, 4);
    // Rows as full as they can be: eight in four or in two columns.
    var columns = math.min(most, amount);
    if (columns == 3 && amount % 3 == 1) columns = 2;
    final each = ((widget.width - 20 * (columns - 1)) / columns)
        .floorToDouble();
    final height = 264 * letterGrowth(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        widget.heading,
        if (shown == null)
          // The place of the cards, so that nothing moves when they come.
          PageWait(
            height:
                (amount / columns).ceil() * (height + 20) - 20,
            shape: Wrap(
              spacing: 20,
              runSpacing: 20,
              children: [
                for (var i = 0; i < amount; i++)
                  WaitBlock(height, width: each, radius: 36),
              ],
            ),
          )
        else
          Wrap(
            spacing: 20,
            runSpacing: 20,
            children: [
              for (final pick in shown)
                SizedBox(
                  width: each,
                  height: height,
                  child: _MoodCard(
                    key: ValueKey('discover.mood.${pick.mood}'),
                    section: widget,
                    pick: pick,
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

class _MoodCard extends StatelessWidget {
  const _MoodCard({super.key, required this.section, required this.pick});
  final MoodSection section;
  final MoodPick pick;

  @override
  Widget build(BuildContext context) {
    final tone = _tones[pick.mood] ?? accentTone(context);
    final name = moodName(context, pick.mood);
    final about = _about[pick.mood];
    final covers = <String, Track>{
      for (final track in section.find(pick.ids))
        if (track.hasArtwork) '${track.artist}|${track.album}': track,
    }.values.take(3).toList();
    return Material(
      color: tone.paper,
      borderRadius: BorderRadius.circular(36),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, box) => Stack(
          fit: StackFit.expand,
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: box.maxHeight * .35,
              height: 108,
              child: ExcludeSemantics(
                child: CustomPaint(painter: MoodWave(pick.mood, tone.ghost)),
              ),
            ),
            Semantics(
              button: true,
              label: uiFormat(
                context,
                'Abrir o humor $name em Gerar playlist',
                'Open the mood $name in Make a playlist',
              ),
              excludeSemantics: true,
              onTap: () => section.onOpen(pick.mood),
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  key: ValueKey('discover.mood.${pick.mood}.open'),
                  onTap: () => section.onOpen(pick.mood),
                  hoverColor: Colors.white.withValues(alpha: .08),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(28, 24, 28, 26),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: MtDesign.headingFont,
                            fontWeight: FontWeight.w800,
                            fontSize: 32,
                            height: 1.1,
                            letterSpacing: -.8,
                            color: tone.ink,
                          ),
                        ),
                        const SizedBox(height: 6),
                        if (about != null)
                          Text(
                            uiFormat(context, about.$1, about.$2),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              height: 1.3,
                              color: tone.ink,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 28,
              right: 24,
              bottom: 24,
              child: _Foot(
                section: section,
                pick: pick,
                tone: tone,
                covers: covers,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Covers, count and the button. Only this follows what is playing.
class _Foot extends StatefulWidget {
  const _Foot({
    required this.section,
    required this.pick,
    required this.tone,
    required this.covers,
  });
  final MoodSection section;
  final MoodPick pick;
  final Tone tone;
  final List<Track> covers;
  @override
  State<_Foot> createState() => _FootState();
}

class _FootState extends State<_Foot> {
  bool mine = false, sounding = false;

  @override
  void initState() {
    super.initState();
    widget.section.player?.addListener(_follow);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _read();
  }

  @override
  void didUpdateWidget(_Foot old) {
    super.didUpdateWidget(old);
    if (old.section.player != widget.section.player) {
      old.section.player?.removeListener(_follow);
      widget.section.player?.addListener(_follow);
    }
    _read();
  }

  @override
  void dispose() {
    widget.section.player?.removeListener(_follow);
    super.dispose();
  }

  bool _read() {
    final (title, playing) = widget.section.playing?.call() ?? (null, false);
    final now = title != null && title == moodQueue(context, widget.pick.mood);
    final changed = now != mine || (now && playing) != sounding;
    mine = now;
    sounding = now && playing;
    return changed;
  }

  void _follow() {
    if (mounted && _read()) setState(() {});
  }

  void _press() {
    final section = widget.section;
    if (mine && section.onToggle != null) return section.onToggle!();
    final tracks = section.find(widget.pick.ids);
    if (tracks.isNotEmpty) {
      section.onPlay(tracks, moodQueue(context, widget.pick.mood));
    }
  }

  @override
  Widget build(BuildContext context) {
    final tone = widget.tone, name = moodName(context, widget.pick.mood);
    final time = section
        .find(widget.pick.ids)
        .fold(Duration.zero, (sum, t) => sum + t.duration)
        .inMinutes;
    final action = sounding
        ? uiFormat(context, 'Pausar $name', 'Pause $name')
        : mine
        ? uiFormat(context, 'Continuar $name', 'Resume $name')
        : uiFormat(
            context,
            'Tocar $time min do humor $name',
            'Play $time min of the mood $name',
          );
    return Row(
      children: [
        Expanded(
          child: IgnorePointer(
            child: Row(
              children: [
                if (widget.covers.isNotEmpty) ...[
                  ExcludeSemantics(
                    child: SizedBox(
                      width: 38 + 25.0 * (widget.covers.length - 1),
                      height: 38,
                      child: Stack(
                        children: [
                          for (final (i, track) in widget.covers.indexed)
                            Positioned(
                              left: i * 25,
                              child: Container(
                                width: 38,
                                height: 38,
                                padding: const EdgeInsets.all(3),
                                decoration: BoxDecoration(
                                  color: tone.paper,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(9),
                                  child: TrackCover(
                                    track: track,
                                    indicators: false,
                                    rounded: false,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 9),
                ],
                Expanded(
                  child: Text(
                    sounding
                        ? uiFormat(context, 'Tocando agora', 'Playing now')
                        : uiFormat(
                            context,
                            '${thousands(context, widget.pick.fits)} músicas',
                            '${thousands(context, widget.pick.fits)} songs',
                          ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: tone.ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        IconButton(
          key: ValueKey('discover.mood.${widget.pick.mood}.play'),
          tooltip: action,
          onPressed: _press,
          style: IconButton.styleFrom(
            backgroundColor: mtInk,
            foregroundColor: mtPaper,
            fixedSize: const Size(56, 56),
            shape: const CircleBorder(),
          ),
          icon: MtIcon(
            sounding ? Icons.pause : Icons.play_arrow,
            size: 27,
          ),
        ),
      ],
    );
  }

  MoodSection get section => widget.section;
}

/// How each mood moves, drawn from side to side of the card.
class MoodWave extends CustomPainter {
  const MoodWave(this.mood, this.color);
  final String mood;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    // Measures of a place 320 wide and 120 high, with the middle at 60.
    Offset at(double x, double y) =>
        Offset(x * size.width / 320, y * size.height / 120);
    final path = Path();
    void curve(double Function(double x) height, [double from = 0, double to = 320]) {
      for (var i = 0; i <= 160; i++) {
        final k = i / 160, x = from + (to - from) * k;
        final p = at(x, 60 + height(k));
        i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      }
    }

    void dot(double x, double y) {
      final p = at(x, y);
      path.addOval(Rect.fromCircle(center: p, radius: 7));
    }

    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = mood == 'aggressive' ? 7 : 8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    const turn = 2 * math.pi;
    switch (mood) {
      case 'calm':
        curve((x) => 20 * math.sin(x * turn * 1.25));
      case 'happy':
        curve((x) => 18 - 34 * math.sin(x * math.pi * 4).abs());
      case 'energetic':
        const heights = [
          60, 60, 28, 92, 20, 100, 44, 72, 14, 108, 30, 88, 50, 70, 24, 96, 60,
        ];
        for (final (i, y) in heights.indexed) {
          final p = at(i * 20, y.toDouble());
          i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
        }
      case 'aggressive':
        const heights = [
          18, 34, 50, 28, 54, 40, 56, 22, 48, 56, 36, 54, 30, //
          56, 44, 52, 26, 56, 38, 50, 56, 32, 46, 54, 24, 40,
        ];
        for (final (i, h) in heights.indexed) {
          final top = at(8 + i * 12, 60.0 - h), foot = at(8 + i * 12, 60.0 + h);
          path
            ..moveTo(top.dx, top.dy)
            ..lineTo(foot.dx, foot.dy);
        }
      case 'focus':
        curve(
          (x) => x < .37 || x > .63
              ? 0
              : -44 *
                    math.sin(math.pi * (x - .37) / .26) *
                    math.cos(6 * math.pi * (x - .37) / .26),
        );
      case 'party':
        pen.style = PaintingStyle.fill;
        for (var i = 0; i < 14; i++) {
          dot(14 + 22.0 * i, 60 + 38 * math.sin(i * 1.9));
          if (i < 13) dot(25 + 22.0 * i, 60 - 34 * math.sin(i * 1.3 + 1));
        }
      case 'romantic':
        curve((x) => 30 * math.sin(x * turn * 1.5));
        curve((x) => -30 * math.sin(x * turn * 1.5));
      default:
        curve(
          (x) => -40 * math.exp(-3.2 * x) * math.cos(x * turn * 3.2) + 26 * x,
        );
    }
    canvas.drawPath(path, pen);
  }

  @override
  bool shouldRepaint(MoodWave old) => old.mood != mood || old.color != color;
}

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../domain/track.dart';
import '../library/smart_playlist.dart';
import '../persistence/library_store.dart';
import '../settings/app_settings.dart';
import 'design_icon.dart';
import 'ui_language.dart';
import 'vivid.dart';

/// Kept with the other collection preferences (see SmartPlaylistsDialog).
const autoPlaylistsKey = 'collections.smart_playlists';

/// Playlists the app keeps by itself until the person edits the list. They
/// are recalculated from the library each time they are shown.
const defaultSmartPlaylists = [
  SmartPlaylist(
    id: 'auto.most_played',
    name: 'Mais tocadas',
    rules: [SmartRule(SmartField.plays, SmartOp.greater, '0')],
    sort: SmartSort.mostPlayed,
    limit: 50,
  ),
  SmartPlaylist(
    id: 'auto.recent',
    name: 'Adicionadas recentemente',
    rules: [SmartRule(SmartField.added, SmartOp.within, '30')],
    sort: SmartSort.recent,
    limit: 100,
  ),
  SmartPlaylist(
    id: 'auto.favorites',
    name: 'Suas favoritas',
    rules: [SmartRule(SmartField.favorite, SmartOp.yes)],
    sort: SmartSort.random,
  ),
  SmartPlaylist(
    id: 'auto.forgotten',
    name: 'Esquecidas',
    rules: [
      SmartRule(SmartField.plays, SmartOp.greater, '2'),
      SmartRule(SmartField.played, SmartOp.notWithin, '180'),
    ],
    sort: SmartSort.random,
    limit: 50,
  ),
  SmartPlaylist(
    id: 'auto.never_played',
    name: 'Nunca tocadas',
    rules: [SmartRule(SmartField.plays, SmartOp.equals, '0')],
    sort: SmartSort.random,
    limit: 100,
  ),
];

/// The saved list, or the default automatic playlists if none was saved yet.
List<SmartPlaylist> loadSmartPlaylists(AppSettings settings) {
  final raw = settings.preferences.getString(autoPlaylistsKey);
  return raw == null ? defaultSmartPlaylists : SmartPlaylist.decode(raw);
}

/// Cover drawn by the app for an automatic playlist: a gradient and one of
/// four motifs, chosen from the playlist's id so it stays the same.
class AutoPlaylistArt extends StatelessWidget {
  const AutoPlaylistArt({super.key, required this.seed});
  final String seed;

  static const palettes = [
    (Color(0xff5b3fd6), Color(0xffa996f2), Color(0xffd7cdfb)),
    (Color(0xff1f5c45), Color(0xff6cc29a), Color(0xffbfecd6)),
    (Color(0xff7a4a12), Color(0xffe0b452), Color(0xfff6dca0)),
    (Color(0xff15495a), Color(0xff57a9c0), Color(0xffbfe6f1)),
    (Color(0xff7a2b26), Color(0xffff7d6e), Color(0xffffcfc8)),
    (Color(0xff6b2350), Color(0xffd56aa6), Color(0xfff4c7e1)),
  ];

  static int _hash(String seed) =>
      seed.runes.fold<int>(0, (n, c) => (n * 31 + c) & 0x7fffffff);

  /// The dark color of the cover: white is readable over it.
  static Color baseOf(String seed) =>
      palettes[_hash(seed) % palettes.length].$1;

  @override
  Widget build(BuildContext context) {
    final hash = _hash(seed);
    final palette = palettes[hash % palettes.length];
    return CustomPaint(
      painter: _ArtPainter(palette, hash ~/ palettes.length % 4),
      child: const SizedBox.expand(),
    );
  }
}

class _ArtPainter extends CustomPainter {
  _ArtPainter(this.palette, this.motif);
  final (Color, Color, Color) palette;
  final int motif;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [palette.$1, palette.$2],
        ).createShader(rect),
    );
    final w = size.width, h = size.height;
    final light = Paint()..color = palette.$3;
    final mid = Paint()..color = palette.$2.withValues(alpha: .9);
    switch (motif) {
      case 0: // rings
        final ring = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * .045;
        for (var i = 0; i < 4; i++) {
          ring.color = (i.isEven ? palette.$3 : palette.$2);
          canvas.drawCircle(Offset(w / 2, h / 2), w * (.4 - i * .09), ring);
        }
      case 1: // bars
        final rnd = math.Random(motif * 7 + palette.$1.toARGB32());
        final bar = w / 11;
        for (var i = 0; i < 8; i++) {
          final height = h * (.25 + rnd.nextDouble() * .55);
          canvas.drawRect(
            Rect.fromLTWH(w * .1 + i * bar * 1.1, h - height, bar * .8, height),
            i.isEven ? light : mid,
          );
        }
      case 2: // waves
        final wave = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = h * .06;
        for (var i = 0; i < 5; i++) {
          final y = h * (.15 + i * .18);
          final path = Path()..moveTo(0, y);
          for (var x = 0.0; x <= w; x += w / 24) {
            path.lineTo(x, y + math.sin(x / w * math.pi * 3) * h * .05);
          }
          wave.color = i.isEven ? palette.$3 : palette.$2;
          canvas.drawPath(path, wave);
        }
      default: // peak and sun
        canvas.drawCircle(Offset(w * .5, h * .55), w * .26, light);
        canvas.drawCircle(
          Offset(w * .5, h * .55),
          w * .11,
          Paint()..color = palette.$1.withValues(alpha: .85),
        );
        canvas.drawRect(
          Rect.fromLTWH(0, h * .72, w, h * .28),
          Paint()..color = palette.$1.withValues(alpha: .45),
        );
    }
  }

  @override
  bool shouldRepaint(covariant _ArtPainter old) =>
      old.palette != palette || old.motif != motif;
}

/// A row of the automatic and smart playlists with their app-made covers.
class AutoPlaylistShelf extends StatefulWidget {
  const AutoPlaylistShelf({
    super.key,
    required this.store,
    required this.settings,
    required this.tracks,
    required this.onPlay,
    this.title = 'Playlists automáticas',
    this.builder,
  });
  final LibraryStore store;
  final AppSettings settings;
  final List<Track> tracks;
  final void Function(String name, List<Track> tracks) onPlay;
  final String title;

  /// Draws the playlists in another way; without it, a shelf of covers.
  final Widget Function(
    BuildContext context,
    List<(SmartPlaylist, List<Track>)> items,
  )?
  builder;
  @override
  State<AutoPlaylistShelf> createState() => _AutoPlaylistShelfState();
}

class _AutoPlaylistShelfState extends State<AutoPlaylistShelf> {
  List<(SmartPlaylist, List<Track>)>? results;
  String signature = '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    calculate();
  }

  @override
  void didUpdateWidget(covariant AutoPlaylistShelf old) {
    super.didUpdateWidget(old);
    if (old.tracks.length != widget.tracks.length) calculate();
  }

  Future<void> calculate() async {
    final playlists = loadSmartPlaylists(widget.settings);
    final now = DateTime.now();
    final next =
        '${widget.tracks.length}|${SmartPlaylist.encode(playlists)}|${widget.store.historyVersion}|${widget.store.favoritesVersion}|${now.year}-${now.month}-${now.day}';
    if (next == signature) return;
    signature = next;
    const name = 'automatic.playlists';
    final known = widget.store.remembered
        .peek<(String, List<(SmartPlaylist, List<Track>)>)>(name);
    if (known != null) {
      results = known.$2;
      if (known.$1 == next) return;
    }
    try {
      final favorites = await widget.store.favoriteIds();
      final stats = await widget.store.listeningStats();
      if (!mounted) return;
      final values = [
          for (final p in playlists)
            (
              p,
              p.evaluate(
                tracks: widget.tracks,
                favorites: favorites,
                stats: stats,
                now: now,
              ),
            ),
        ].where((r) => r.$2.isNotEmpty).toList();
      widget.store.remembered.put(name, (next, values));
      setState(() => results = values);
    } catch (_) {
      if (mounted) setState(() => results = const []);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = results;
    if (widget.builder case final builder?) {
      return builder(context, items ?? const []);
    }
    if (items == null || items.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      key: const ValueKey('playlists.auto'),
      builder: (context, box) => CardCarousel(
        width: box.maxWidth,
        least: 250,
        most: 420,
        height: 240 * letterGrowth(context),
        heading: (arrows) => SectionTitle(
          ui(context, widget.title),
          top: 0,
          trailing: arrows,
        ),
        cards: [
          for (final (i, (playlist, tracks)) in items.indexed)
            AutoPlaylistCard(
              key: ValueKey('playlists.auto.${playlist.id}'),
              playlist: playlist,
              count: tracks.length,
              place: i,
              onPlay: () => widget.onPlay(ui(context, playlist.name), tracks),
            ),
        ],
      ),
    );
  }
}

/// A playlist the app keeps by itself, with a drawing of what it is about.
class AutoPlaylistCard extends StatelessWidget {
  const AutoPlaylistCard({
    super.key,
    required this.playlist,
    required this.count,
    required this.place,
    required this.onPlay,
  });
  final SmartPlaylist playlist;
  final int count, place;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final (tone, icon) = switch (playlist.id) {
      'auto.most_played' => (violetTone, null),
      'auto.recent' => (tealTone, Icons.add),
      'auto.favorites' => (roseTone, Icons.favorite),
      'auto.forgotten' => (blueTone, Icons.history),
      'auto.never_played' => (limeTone, Icons.album),
      _ => (toneAt(context, place), Icons.auto_awesome),
    };
    return VividCard(
      tone: tone,
      onTap: onPlay,
      art: [
        if (icon == null)
          Positioned(
            left: 18,
            bottom: -24,
            child: GhostText('$count', 190, tone.ghost),
          )
        else
          Positioned(
            left: 10,
            bottom: -44,
            child: MtIcon(icon, size: 190, color: tone.ghost),
          ),
      ],
      action: Positioned(
        right: 22,
        bottom: 22,
        child: PlayDot(tooltip: 'Reproduzir', size: 52, onPressed: onPlay),
      ),
      children: [
        Positioned(
          left: 26,
          right: 20,
          top: 24,
          child: CardHeading(
            ui(context, playlist.name),
            tone: tone,
            size: 28,
            detail: uiCount(context, count, 'faixa', 'faixas'),
          ),
        ),
      ],
    );
  }
}

/// A playlist of the person as a colored card, with its cover turned a little.
class PlaylistCard extends StatelessWidget {
  const PlaylistCard({
    super.key,
    required this.tone,
    required this.name,
    required this.detail,
    required this.picture,
    required this.onTap,
    required this.onPlay,
  });
  final Tone tone;
  final String name, detail;
  final Widget picture;
  final VoidCallback onTap, onPlay;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final side = math.min(160.0, box.maxWidth * .5);
      return VividCard(
        tone: tone,
        onTap: onTap,
        art: [
          Positioned(
            right: 16,
            top: 38,
            width: side,
            height: side,
            child: Transform.rotate(
              angle: 7 * math.pi / 180,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: picture,
              ),
            ),
          ),
        ],
        action: Positioned(
          left: 24,
          bottom: 22,
          child: PlayDot(tooltip: 'Reproduzir', onPressed: onPlay),
        ),
        children: [
          Positioned(
            left: 24,
            top: 26,
            width: box.maxWidth - side - 54,
            child: CardHeading(
              name,
              tone: tone,
              size: 25,
              maxLines: 3,
              detail: detail,
            ),
          ),
        ],
      );
    },
  );
}

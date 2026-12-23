import '../library/local_metadata.dart' show albumKey;
import 'media_indicators.dart';
import 'artwork_placeholder.dart';
import 'ui_language.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../domain/track.dart';
import 'cover_scope.dart';
import 'bounded_artwork.dart';

class TrackCover extends StatelessWidget {
  const TrackCover({
    super.key,
    this.track,
    this.circular = false,
    this.rounded = true,
    this.album = false,
    this.indicators = true,
    this.offline = false,
  });
  final Track? track;

  /// Everything in it is kept on this computer.
  final bool offline;
  final bool circular, rounded, album, indicators;
  @override
  Widget build(BuildContext context) {
    final named = track?.album.trim() ?? '';
    final fallback = ArtworkPlaceholder(
      name: named.isEmpty ? track?.title ?? '' : named,
    );
    final scope = context
        .dependOnInheritedWidgetOfExactType<CatalogCoverScope>();
    final image = track?.cover == null
        ? scope != null && track?.hasArtwork == true
              ? LazyCatalogCover(
                  id: track!.id,
                  cache: scope.cache,
                  revision: scope.revision,
                  fallback: fallback,
                )
              : fallback
        : BoundedArtwork(track!.cover!, errorBuilder: (_, __, ___) => fallback);
    final state = indicators ? MediaIndicatorScope.of(context) : null;
    final decorated = MediaBadges(
      favorite:
          state != null &&
          track != null &&
          (album
              ? state.albumFavorite(track!)
              : state.favorites.contains(track!.id)),
      playing:
          state?.playing == true &&
          track != null &&
          (album && state?.currentTrack != null
              ? albumKey(state!.currentTrack!) == albumKey(track!)
              : state?.currentId == track?.id),
      offline: offline,
      child: circular
          ? ClipOval(child: image)
          : LayoutBuilder(
              builder: (context, box) {
                final side = box.biggest.shortestSide;
                return ClipRRect(
                  borderRadius: BorderRadius.circular(
                    !rounded
                        ? 0
                        : side >= 300
                        ? 28
                        : side >= 150
                        ? 16
                        : 8,
                  ),
                  child: image,
                );
              },
            ),
    );
    return decorated;
  }
}

class NowPlayingArtwork extends StatefulWidget {
  const NowPlayingArtwork({
    super.key,
    required this.style,
    this.track,
    this.playing = false,
    this.reduceMotion = false,
    this.coverShape = 'rounded',
    this.open,
    this.toward = Alignment.centerRight,
    this.start = false,
    this.tilt = true,
  });

  /// Classic: the cover is slightly turned. Beside the lyrics it is not.
  final bool tilt;

  /// Vinyl: the record is out of the sleeve. Null follows [playing]; a page
  /// passes the intent to play, so buffering does not close it.
  final bool? open;

  /// Vinyl: side where the texts are; the record comes out to it.
  final Alignment toward;

  /// The small cover of Minimalist lines up with the texts below it.
  final bool start;
  final String style;
  final Track? track;
  final bool playing, reduceMotion;
  final String coverShape;
  @override
  State<NowPlayingArtwork> createState() => _NowPlayingArtworkState();
}

class _NowPlayingArtworkState extends State<NowPlayingArtwork>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  bool foreground = true;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    sync();
  }

  late final AnimationController rotation = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 12),
  );
  void sync() {
    final enabled =
        {'vinyl', 'cassette'}.contains(widget.style) &&
        foreground &&
        widget.playing &&
        !widget.reduceMotion &&
        !MediaQuery.disableAnimationsOf(context);
    if (enabled && !rotation.isAnimating) {
      rotation.repeat();
    } else if (!enabled && rotation.isAnimating) {
      rotation.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    sync();
  }

  @override
  void didUpdateWidget(covariant NowPlayingArtwork oldWidget) {
    super.didUpdateWidget(oldWidget);
    sync();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    rotation.dispose();
    super.dispose();
  }

  Widget disc({required double size, bool label = true}) => SizedBox.square(
    dimension: size,
    child: RepaintBoundary(
      child: RotationTransition(
        turns: rotation,
        child: Stack(
          alignment: Alignment.center,
          children: [
            const Positioned.fill(child: CustomPaint(painter: VinylPainter())),
            if (label)
              SizedBox.square(
                dimension: size * .31,
                child: TrackCover(
                  track: widget.track,
                  circular: true,
                  indicators: false,
                ),
              ),
            Container(
              width: size * .035,
              height: size * .035,
              decoration: const BoxDecoration(
                color: Color(0xff111314),
                shape: BoxShape.circle,
              ),
            ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => switch (widget.style) {
    'minimal' => Align(
      alignment: widget.start ? Alignment.centerLeft : Alignment.center,
      child: AspectRatio(
        aspectRatio: 1,
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: widget.coverShape == 'circle'
                ? BoxShape.circle
                : BoxShape.rectangle,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: .4),
                blurRadius: 80,
                offset: const Offset(0, 34),
              ),
            ],
          ),
          child: TrackCover(
            indicators: false,
            track: widget.track,
            circular: widget.coverShape == 'circle',
            rounded: widget.coverShape != 'square',
          ),
        ),
      ),
    ),
    'focus' => AspectRatio(
      aspectRatio: 1,
      child: Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Theme.of(context).colorScheme.primaryContainer,
              Theme.of(context).colorScheme.surface,
            ],
          ),
          borderRadius: BorderRadius.circular(32),
        ),
        child: TrackCover(track: widget.track, circular: true, indicators: false),
      ),
    ),
    'gallery' => AspectRatio(
      aspectRatio: 1,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainer,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: .25),
              blurRadius: 24,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: TrackCover(
          indicators: false,
          track: widget.track,
          rounded: widget.coverShape != 'square',
        ),
      ),
    ),
    // The sleeve with the record coming out of it, turning, with the cover as
    // its label. Paused, the record goes back in and leaves only its edge.
    'vinyl' => VinylSleeve(
      track: widget.track,
      out: widget.open ?? widget.playing,
      still: widget.reduceMotion || MediaQuery.disableAnimationsOf(context),
      toward: widget.toward,
      turns: rotation,
    ),
    'cassette' => Center(
      child: AspectRatio(
        aspectRatio: 1.55,
        child: LayoutBuilder(
          builder: (context, constraints) => Stack(
            children: [
              const Positioned.fill(
                child: CustomPaint(painter: CassettePainter()),
              ),
              Positioned(
                left: constraints.maxWidth * .12,
                right: constraints.maxWidth * .12,
                top: constraints.maxHeight * .12,
                height: constraints.maxHeight * .23,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: SizedBox(
                    width: constraints.maxWidth * .76,
                    child: Column(
                      children: [
                        Text(
                          widget.track?.title ?? 'Music Time',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xff261914),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          widget.track?.mainArtist ?? 'Sua coleção',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xff39251d),
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: constraints.maxWidth * .22,
                top: constraints.maxHeight * .40,
                child: disc(size: constraints.maxWidth * .19, label: false),
              ),
              Positioned(
                right: constraints.maxWidth * .22,
                top: constraints.maxHeight * .40,
                child: disc(size: constraints.maxWidth * .19, label: false),
              ),
            ],
          ),
        ),
      ),
    ),
    'lyrics' => const AspectRatio(
      aspectRatio: 1.4,
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              UiText(
                'Linhas anteriores',
                maxLines: 1,
                style: TextStyle(color: Colors.grey, fontSize: 11),
              ),
              Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: UiText(
                  'Letra da faixa',
                  maxLines: 1,
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              UiText(
                'Próximas linhas',
                maxLines: 1,
                style: TextStyle(color: Colors.grey, fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    ),
    // Classic: the cover alone, over its shadow and slightly turned.
    _ => AspectRatio(
      aspectRatio: 1,
      child: _turned(DecoratedBox(
        decoration: BoxDecoration(
          shape: widget.coverShape == 'circle'
              ? BoxShape.circle
              : BoxShape.rectangle,
          borderRadius: widget.coverShape == 'circle'
              ? null
              : BorderRadius.circular(widget.coverShape == 'square' ? 0 : 28),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: .4),
              blurRadius: 80,
              offset: const Offset(0, 34),
            ),
          ],
        ),
        child: TrackCover(
          indicators: false,
          track: widget.track,
          circular: widget.coverShape == 'circle',
          rounded: widget.coverShape != 'square',
        ),
      )),
    ),
  };

  /// Turned, the corners reach further: the cover shrinks to keep its place.
  Widget _turned(Widget cover) {
    if (!widget.tilt ||
        widget.style != 'classic' ||
        widget.coverShape == 'circle') {
      return cover;
    }
    const angle = 3 * math.pi / 180;
    return Transform.scale(
      scale: 1 / (math.cos(angle) + math.sin(angle)),
      child: Transform.rotate(
        key: const ValueKey('classic.cover'),
        angle: -angle,
        filterQuality: FilterQuality.medium,
        child: cover,
      ),
    );
  }
}

/// Sleeve and record of the Vinyl style.
class VinylSleeve extends StatelessWidget {
  const VinylSleeve({
    super.key,
    required this.track,
    required this.out,
    required this.still,
    required this.toward,
    required this.turns,
  });
  final Track? track;
  final bool out, still;
  final Alignment toward;
  final Animation<double> turns;

  /// Room of the sleeve and the record, for the page's layout.
  static const aspect = 1.4;
  static const _tilt = -5 * math.pi / 180;

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: aspect,
    child: LayoutBuilder(
      builder: (context, box) {
        // The tilted sleeve is 1.09 of its side; with the record out they
        // take 1.67 of it.
        final side = math.min(box.maxHeight / 1.09, box.maxWidth / 1.67);
        final disc = side * .96;
        final width = side * 1.67;
        final left = (box.maxWidth - width) / 2;
        final sleeve = left + side * .545;
        final record = sleeve + side * .64;
        final mirrored = toward.x < 0;
        // The sleeve keeps its place when paused; above the texts, the two
        // stay centered.
        final closed = toward.x == 0
            ? box.maxWidth / 2 - side * .11
            : sleeve;
        final inside = closed + side * .24;
        double place(double x) => mirrored ? box.maxWidth - x : x;
        Widget at(double center, double size, Widget child) => Positioned(
          left: place(center) - size / 2,
          top: (box.maxHeight - size) / 2,
          width: size,
          height: size,
          child: child,
        );
        return TweenAnimationBuilder<double>(
          tween: Tween(end: out ? 1 : 0),
          duration: still ? Duration.zero : const Duration(milliseconds: 900),
          curve: Curves.easeOutCubic,
          builder: (context, value, _) => Stack(
            clipBehavior: Clip.none,
            children: [
              at(
                inside + (record - inside) * value,
                disc,
                _record(context, disc),
              ),
              at(
                closed + (sleeve - closed) * value,
                side,
                Transform.rotate(
                  key: const ValueKey('vinyl.sleeve'),
                  angle: (mirrored ? -_tilt : _tilt) * value,
                  child: _sleeve(context, side),
                ),
              ),
            ],
          ),
        );
      },
    ),
  );

  Widget _record(BuildContext context, double size) => RepaintBoundary(
    child: Stack(
      key: const ValueKey('vinyl.record'),
      alignment: Alignment.center,
      children: [
        // The grooves and their shine stay still, as light does; only the
        // label turns.
        const Positioned.fill(child: CustomPaint(painter: VinylPainter())),
        SizedBox.square(
          dimension: size * .38,
          child: RepaintBoundary(
            child: RotationTransition(
              turns: Tween<double>(begin: 0, end: 2).animate(turns),
              child: TrackCover(
                track: track,
                circular: true,
                indicators: false,
              ),
            ),
          ),
        ),
        Container(
          key: const ValueKey('vinyl.hole'),
          width: size * .04,
          height: size * .04,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Theme.of(context).scaffoldBackgroundColor,
            border: Border.all(color: const Color(0xff16140f), width: 1),
          ),
        ),
      ],
    ),
  );

  Widget _sleeve(BuildContext context, double side) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(side * .05),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: .35),
          blurRadius: side * .12,
          offset: Offset(0, side * .04),
        ),
      ],
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(side * .05),
      child: TrackCover(track: track, indicators: false, rounded: false),
    ),
  );
}

class VinylPainter extends CustomPainter {
  const VinylPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero), radius = size.shortestSide / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = const SweepGradient(
          colors: [
            Color(0xff101112),
            Color(0xff444649),
            Color(0xff111213),
            Color(0xff292b2d),
            Color(0xff101112),
          ],
          stops: [0, .19, .45, .73, 1],
        ).createShader(rect),
    );
    for (double r = radius * .38; r < radius * .98; r += radius * .035) {
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..color = Colors.black.withValues(alpha: .5)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
    }
    // A thin rim separates the record from a dark page.
    canvas.drawCircle(
      center,
      radius - .75,
      Paint()
        ..color = Colors.white.withValues(alpha: .14)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    canvas.drawCircle(
      center,
      radius * .17,
      Paint()..color = const Color(0xffff5b4a),
    );
  }

  @override
  bool shouldRepaint(VinylPainter oldDelegate) => false;
}

class CassettePainter extends CustomPainter {
  const CassettePainter();
  @override
  void paint(Canvas canvas, Size size) {
    final body = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(14),
    );
    canvas.drawRRect(
      body,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xffa5765b), Color(0xff392820), Color(0xffb17a58)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawRRect(
      body.deflate(5),
      Paint()
        ..color = const Color(0xffd7a989)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          size.width * .08,
          size.height * .07,
          size.width * .84,
          size.height * .28,
        ),
        const Radius.circular(4),
      ),
      Paint()..color = const Color(0xffdfbd99),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          size.width * .13,
          size.height * .38,
          size.width * .74,
          size.height * .36,
        ),
        const Radius.circular(18),
      ),
      Paint()..color = const Color(0xff201b18),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          size.width * .30,
          size.height * .79,
          size.width * .40,
          size.height * .12,
        ),
        const Radius.circular(5),
      ),
      Paint()..color = const Color(0xff30221c),
    );
    for (final x in [.05, .95]) {
      for (final y in [.08, .92]) {
        canvas.drawCircle(
          Offset(size.width * x, size.height * y),
          3,
          Paint()..color = const Color(0xff211a17),
        );
      }
    }
  }

  @override
  bool shouldRepaint(CassettePainter oldDelegate) => false;
}

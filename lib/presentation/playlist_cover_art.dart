import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../domain/track.dart';
import '../library/catalog.dart' show matchKey;
import '../library/playlist_cover.dart';
import 'design_tokens.dart';
import 'vivid.dart';

/// The eight colors of the covers. They do not follow the accent: a cover
/// that was saved stays as it is.
const coverTones = [
  FixedTone(Color(0xff5b3fc4), Color(0xfff2edff), Color(0xff7a60dc)),
  FixedTone(Color(0xffff5b4a), mtInk, Color(0xffe4493a)),
  FixedTone(Color(0xfff2c14e), Color(0xff2e1d02), Color(0xffd99b1e)),
  FixedTone(Color(0xff1f7a6d), Color(0xffeafbf6), Color(0xff2f9384)),
  FixedTone(Color(0xff214e9c), Color(0xfff0f5ff), Color(0xff3a6bc2)),
  FixedTone(Color(0xffffb3d1), Color(0xff3d0b24), Color(0xfff08fb8)),
  FixedTone(Color(0xffb7e07a), Color(0xff17300b), Color(0xff9acb55)),
  FixedTone(mtInk, mtPaper, Color(0xff423d34)),
];

/// What a cover is drawn with. The pictures are let go with [dispose].
class CoverStuff {
  CoverStuff({
    this.count = 0,
    this.lengths = const [],
    this.albums = const [],
    this.photo,
  });
  final int count;

  /// How long each song is.
  final List<Duration> lengths;

  /// Up to three, of the albums with more songs.
  final List<ui.Image> albums;

  /// Of the artist with more songs.
  final ui.Image? photo;

  void dispose() {
    for (final picture in albums) {
      picture.dispose();
    }
    photo?.dispose();
  }

  /// [cover] by the id of a song and [face] by the name of an artist.
  static Future<CoverStuff> of(
    List<Track> tracks, {
    required Future<Uint8List?> Function(String id) cover,
    required Future<Uint8List?> Function(String artist) face,
  }) async {
    final albums = <String, (Track, int)>{}, artists = <String, (String, int)>{};
    for (final track in tracks) {
      final artist = matchKey(track.mainArtist);
      if (artist.isNotEmpty) {
        artists[artist] = (track.mainArtist, (artists[artist]?.$2 ?? 0) + 1);
      }
      if (!track.hasArtwork) continue;
      final album = '$artist\u0000${matchKey(track.album)}';
      final before = albums[album];
      albums[album] = (before?.$1 ?? track, (before?.$2 ?? 0) + 1);
    }
    // Equal ones stay in the order of the playlist.
    final order = albums.values.toList();
    final place = {for (final (i, entry) in order.indexed) entry.$1.id: i};
    order.sort((a, b) {
      final songs = b.$2.compareTo(a.$2);
      return songs != 0 ? songs : place[a.$1.id]! - place[b.$1.id]!;
    });
    final pictures = <ui.Image>[];
    for (final (track, _) in order.take(8)) {
      if (pictures.length == 3) break;
      final picture = await _open(() => cover(track.id));
      if (picture != null) pictures.add(picture);
    }
    (String, int)? most;
    for (final artist in artists.values) {
      if (artist.$2 > (most?.$2 ?? 0)) most = artist;
    }
    return CoverStuff(
      count: tracks.length,
      lengths: [for (final track in tracks) track.duration],
      albums: pictures,
      photo: most == null ? null : await _open(() => face(most!.$1)),
    );
  }

  static Future<ui.Image?> _open(Future<Uint8List?> Function() read) async {
    ui.Codec? codec;
    try {
      final bytes = await read();
      if (bytes == null) return null;
      codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: 600,
        allowUpscaling: false,
      );
      return (await codec.getNextFrame()).image;
    } catch (_) {
      return null;
    } finally {
      codec?.dispose();
    }
  }
}

/// The side a cover is drawn with, whatever the size it is shown in.
const _side = 1080.0;

/// Draws a cover, on the screen and in the file.
class PlaylistCoverPainter extends CustomPainter {
  const PlaylistCoverPainter({
    required this.style,
    required this.name,
    required this.stuff,
    this.songs = '',
  });
  final CoverStyle style;
  final String name;
  final CoverStuff stuff;

  /// "42 músicas", in the language of the app.
  final String songs;

  @override
  bool shouldRepaint(PlaylistCoverPainter old) =>
      old.style != style ||
      old.name != name ||
      old.songs != songs ||
      !identical(old.stuff, stuff);

  /// A model that has nothing to draw gives its place to the name.
  CoverModel get model => switch (style.model) {
    CoverModel.disc when stuff.count > 0 => CoverModel.disc,
    CoverModel.albums when stuff.albums.isNotEmpty => CoverModel.albums,
    CoverModel.mosaic when stuff.albums.isNotEmpty => CoverModel.mosaic,
    CoverModel.artist when stuff.photo != null => CoverModel.artist,
    CoverModel.artist when stuff.count > 0 => CoverModel.disc,
    _ => CoverModel.name,
  };

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.width / _side)
      ..clipRect(const Rect.fromLTWH(0, 0, _side, _side));
    final tone = coverTones[style.color];
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, _side, _side),
      Paint()..color = tone.paper,
    );
    switch (model) {
      case CoverModel.disc:
        _disc(canvas, tone);
      case CoverModel.albums:
        _albums(canvas, tone);
      case CoverModel.name:
        _vinyl(canvas, tone);
      case CoverModel.artist:
        _artist(canvas, tone);
      case CoverModel.mosaic:
        _mosaic(canvas, tone);
    }
    canvas.restore();
  }

  void _picture(Canvas canvas, ui.Image? picture, Rect place, double radius) {
    final shape = RRect.fromRectAndRadius(place, Radius.circular(radius));
    if (picture == null) return;
    final side = math.min(picture.width, picture.height).toDouble();
    canvas
      ..save()
      ..clipRRect(shape)
      ..drawImageRect(
        picture,
        Rect.fromCenter(
          center: Offset(picture.width / 2, picture.height / 2),
          width: side,
          height: side,
        ),
        place,
        Paint()..filterQuality = FilterQuality.medium,
      )
      ..restore();
  }

  void _disc(Canvas canvas, Tone tone) {
    const center = Offset(706, 760);
    canvas.drawCircle(center, 520, Paint()..color = tone.ghost);
    // More than this and the rays would touch each other.
    final count = math.min(120, stuff.lengths.length);
    final lengths = [
      for (var i = 0; i < count; i++)
        stuff.lengths[i * stuff.lengths.length ~/ count].inSeconds,
    ];
    final most = lengths.fold(1, math.max);
    final ray = Paint()
      ..color = tone.ink
      ..strokeCap = StrokeCap.round
      ..strokeWidth = math.min(30, 2 * math.pi * 212 / count * .55);
    for (final (i, length) in lengths.indexed) {
      final angle = i * 2 * math.pi / count - math.pi / 2;
      final way = Offset(math.cos(angle), math.sin(angle));
      canvas.drawLine(
        center + way * 212,
        // A live recording of an hour does not flatten the others.
        center +
            way * (212 + 60 + 190 * math.sqrt(length / most)),
        ray,
      );
    }
    final hole = Rect.fromCircle(center: center, radius: 172);
    canvas.drawOval(hole, Paint()..color = tone.paper);
    _picture(canvas, stuff.albums.firstOrNull, hole, 172);
    _words(canvas, tone, const Offset(64, 56), 952, 190, 340);
  }

  void _albums(Canvas canvas, Tone tone) {
    canvas.drawCircle(const Offset(540, 1130), 660, Paint()..color = tone.ghost);
    void one(ui.Image? picture, Rect place, double degrees) {
      if (picture == null) return;
      canvas
        ..save()
        ..translate(place.center.dx, place.center.dy)
        ..rotate(degrees * math.pi / 180)
        ..translate(-place.center.dx, -place.center.dy)
        ..drawRRect(
          RRect.fromRectAndRadius(
            place.shift(const Offset(0, 30)),
            const Radius.circular(54),
          ),
          Paint()
            ..color = const Color(0x4d000000)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 35),
        );
      _picture(canvas, picture, place, 54);
      canvas.restore();
    }

    one(
      stuff.albums.elementAtOrNull(1),
      const Rect.fromLTWH(-30, 560, 500, 500),
      -11,
    );
    one(
      stuff.albums.elementAtOrNull(2),
      const Rect.fromLTWH(590, 540, 500, 500),
      9,
    );
    one(stuff.albums.first, const Rect.fromLTWH(262, 452, 560, 560), -3);
    _words(canvas, tone, const Offset(64, 56), 952, 196, 370);
  }

  void _vinyl(Canvas canvas, Tone tone) {
    const center = Offset(830, 250);
    // The warm color and the black one have a record of their own color.
    final own = style.color == 2 || style.color == 7 || stuff.count == 0;
    final base = own
        ? Color.lerp(tone.ghost, Colors.black, .06)!
        : const Color(0xff0e0e10);
    canvas.drawCircle(center, 450, Paint()..color = base);
    final groove = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..color = own ? tone.ghost : const Color(0xff1e1e22);
    for (var radius = 11.5; radius < 448; radius += 14) {
      canvas.drawCircle(center, radius, groove);
    }
    final hole = Rect.fromCircle(center: center, radius: 160);
    canvas.drawOval(hole, Paint()..color = tone.paper);
    if (stuff.albums.isEmpty) {
      canvas.drawCircle(center, 14, Paint()..color = base);
    } else {
      _picture(canvas, stuff.albums.first, hole, 160);
    }
    _words(
      canvas,
      tone,
      const Offset(50, 1022),
      980,
      272,
      560,
      bottom: true,
      height: .84,
    );
  }

  void _artist(Canvas canvas, Tone tone) {
    canvas.drawCircle(const Offset(690, 760), 500, Paint()..color = tone.ghost);
    _picture(canvas, stuff.photo, const Rect.fromLTWH(262, 332, 856, 856), 428);
    _words(canvas, tone, const Offset(64, 56), 952, 170, 290);
  }

  void _mosaic(Canvas canvas, Tone tone) {
    const places = [
      Rect.fromLTWH(540, 0, 540, 540),
      Rect.fromLTWH(0, 540, 540, 540),
      Rect.fromLTWH(540, 540, 540, 540),
    ];
    for (final (i, place) in places.indexed) {
      canvas.drawRect(
        place,
        Paint()
          ..color = i.isEven
              ? tone.ghost
              : Color.lerp(tone.ghost, tone.paper, .5)!,
      );
      _picture(canvas, stuff.albums.elementAtOrNull(i), place, 0);
    }
    _words(
      canvas,
      tone,
      const Offset(52, 494),
      446,
      130,
      400,
      bottom: true,
    );
  }

  /// The name as big as it fits, without breaking a word, and the number of
  /// songs under it.
  void _words(
    Canvas canvas,
    Tone tone,
    Offset at,
    double width,
    double most,
    double tall, {
    bool bottom = false,
    double height = .92,
  }) {
    // Each word by itself: the paragraph would break one that does not fit.
    final words = name.trim().split(RegExp(r'\s+'));
    bool whole(double size) => words.every((word) {
      final painter = TextPainter(
        textDirection: TextDirection.ltr,
        maxLines: 1,
        text: TextSpan(
          text: word,
          style: TextStyle(
            fontFamily: MtDesign.headingFont,
            fontWeight: FontWeight.w800,
            fontSize: size,
            letterSpacing: -size * .05,
          ),
        ),
      )..layout();
      final fits = painter.width <= width - 2;
      painter.dispose();
      return fits;
    });
    TextPainter? title;
    if (style.name && name.trim().isNotEmpty) {
      for (var size = most; ; size -= 6) {
        title?.dispose();
        title = TextPainter(
          textDirection: TextDirection.ltr,
          ellipsis: size <= 44 ? '…' : null,
          maxLines: size <= 44 ? (tall / (size * height)).floor() : null,
          text: TextSpan(
            text: name.trim(),
            style: TextStyle(
              fontFamily: MtDesign.headingFont,
              fontWeight: FontWeight.w800,
              fontSize: size,
              height: height,
              letterSpacing: -size * .05,
              color: tone.ink,
            ),
          ),
        )..layout(maxWidth: width);
        if (size <= 44 || title.height <= tall && whole(size)) break;
      }
    }
    TextPainter? number;
    if (style.count && songs.isNotEmpty) {
      number = TextPainter(
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
        text: TextSpan(
          text: songs,
          style: TextStyle(
            fontFamily: MtDesign.bodyFont,
            fontWeight: FontWeight.w600,
            fontSize: 46,
            height: 1,
            color: tone.ink,
          ),
        ),
      )..layout(maxWidth: width);
    }
    final gap = title != null && number != null ? 22.0 : 0.0;
    var y = bottom
        ? at.dy - (title?.height ?? 0) - gap - (number?.height ?? 0)
        : at.dy;
    title?.paint(canvas, Offset(at.dx, y));
    y += (title?.height ?? 0) + gap;
    number?.paint(canvas, Offset(at.dx, y));
    title?.dispose();
    number?.dispose();
  }

  /// The cover as a file.
  Future<Uint8List> png([int side = 600]) async {
    final recorder = ui.PictureRecorder();
    paint(Canvas(recorder), Size.square(side.toDouble()));
    final drawing = recorder.endRecording();
    try {
      final picture = await drawing.toImage(side, side);
      try {
        final bytes = await picture.toByteData(format: ui.ImageByteFormat.png);
        return bytes!.buffer.asUint8List();
      } finally {
        picture.dispose();
      }
    } finally {
      drawing.dispose();
    }
  }
}

/// A cover drawn on the screen.
class PlaylistCoverArt extends StatelessWidget {
  const PlaylistCoverArt({
    super.key,
    required this.style,
    required this.name,
    required this.stuff,
    this.songs = '',
    this.radius = 24,
  });
  final CoverStyle style;
  final String name, songs;
  final CoverStuff stuff;
  final double radius;
  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 1,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: RepaintBoundary(
        child: CustomPaint(
          painter: PlaylistCoverPainter(
            style: style,
            name: name,
            stuff: stuff,
            songs: songs,
          ),
        ),
      ),
    ),
  );
}

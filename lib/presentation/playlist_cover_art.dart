import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../domain/track.dart';
import '../library/catalog.dart' show matchKey;
import '../library/playlist_cover.dart';
import 'design_tokens.dart';
import 'vivid.dart';

/// The colors of the covers and of the pictures of a year or a month. They
/// are never colors of the app, and do not follow the accent: a cover that was
/// saved stays as it is. The place of each one is saved: new ones go last.
const coverTones = [
  FixedTone(Color(0xff5b3fc4), Color(0xfff2edff), Color(0xff7a60dc)),
  FixedTone(Color(0xffff5b4a), mtInk, Color(0xffe4493a)),
  FixedTone(Color(0xfff2c14e), Color(0xff2e1d02), Color(0xffd99b1e)),
  FixedTone(Color(0xff1f7a6d), Color(0xffeafbf6), Color(0xff2f9384)),
  FixedTone(Color(0xff214e9c), Color(0xfff0f5ff), Color(0xff3a6bc2)),
  FixedTone(Color(0xffffb3d1), Color(0xff3d0b24), Color(0xfff08fb8)),
  FixedTone(Color(0xffb7e07a), Color(0xff17300b), Color(0xff9acb55)),
  FixedTone(mtInk, mtPaper, Color(0xff423d34)),
  // 5.1.1
  FixedTone(Color(0xffff8a1f), Color(0xff2a1200), Color(0xffe56f08)),
  FixedTone(Color(0xff7d1f3c), Color(0xffffe9ee), Color(0xffa23a58)),
  FixedTone(Color(0xff2cc8b8), Color(0xff04241f), Color(0xff1aa697)),
  FixedTone(Color(0xff9fd3ff), Color(0xff0b2340), Color(0xff76b6ec)),
  FixedTone(Color(0xffc9b6ff), Color(0xff1d1240), Color(0xffa98ff0)),
  FixedTone(Color(0xff1f4d2e), Color(0xffeaf7e4), Color(0xff34704a)),
  FixedTone(Color(0xff7a3e12), Color(0xfffff1e2), Color(0xff9a5a2a)),
  FixedTone(Color(0xffefe3cc), Color(0xff2b2115), Color(0xffd6c39c)),
];

/// What a cover is drawn with. The pictures are let go with [dispose].
class CoverStuff {
  CoverStuff({
    this.count = 0,
    this.lengths = const [],
    this.albums = const [],
    this.photo,
    this.artists = const [],
  });
  final int count;

  /// Up to six names, who has more songs first.
  final List<String> artists;

  /// How long each song is.
  final List<Duration> lengths;

  /// Up to three, of the albums with more songs.
  final List<ui.Image> albums;

  /// Of the artist with more songs.
  final ui.Image? photo;

  /// Whether [model] has something of its own to show.
  bool has(CoverModel model) => switch (model) {
    CoverModel.artist => photo != null,
    CoverModel.duotone => albums.isNotEmpty,
    CoverModel.poster => artists.isNotEmpty,
    _ => true,
  };

  /// Another drawing, among the ones this playlist has something for.
  CoverStyle another(CoverStyle style, math.Random random) => style.another(
    random,
    photo: photo != null,
    albums: albums.isNotEmpty,
    artists: artists.isNotEmpty,
  );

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
    final ranking = artists.values.toList();
    final first = {for (final (i, a) in ranking.indexed) a.$1: i};
    ranking.sort((a, b) {
      final songs = b.$2.compareTo(a.$2);
      return songs != 0 ? songs : first[a.$1]! - first[b.$1]!;
    });
    final names = [for (final artist in ranking.take(6)) artist.$1];
    return CoverStuff(
      count: tracks.length,
      lengths: [for (final track in tracks) track.duration],
      albums: pictures,
      artists: names,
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
    CoverModel.bars when stuff.count > 0 => CoverModel.bars,
    CoverModel.tape => CoverModel.tape,
    CoverModel.poster when stuff.artists.isNotEmpty => CoverModel.poster,
    CoverModel.letter when name.trim().isNotEmpty => CoverModel.letter,
    CoverModel.duotone when stuff.albums.isNotEmpty => CoverModel.duotone,
    CoverModel.horizon || CoverModel.poster => CoverModel.horizon,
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
      case CoverModel.bars:
        _bars(canvas, tone);
      case CoverModel.tape:
        _tape(canvas, tone);
      case CoverModel.poster:
        _poster(canvas, tone);
      case CoverModel.letter:
        _letter(canvas, tone);
      case CoverModel.duotone:
        _duotone(canvas, tone);
      case CoverModel.horizon:
        _horizon(canvas, tone);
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
    // Dark letters over a black record would not be read: on the light colors,
    // and on the black one, the record has the color of the cover.
    final own =
        tone.ink.computeLuminance() < .2 ||
        style.color == 7 ||
        stuff.count == 0;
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

  /// A bar for each song, as tall as it is long.
  void _bars(Canvas canvas, Tone tone) {
    final count = math.min(24, stuff.lengths.length);
    if (count > 0) {
      final lengths = [
        for (var i = 0; i < count; i++)
          stuff.lengths[i * stuff.lengths.length ~/ count].inSeconds,
      ];
      final most = lengths.fold(1, math.max);
      final wide = _side / math.max(count, 8), left = (_side - wide * count) / 2;
      final gap = wide * .13;
      for (final (i, length) in lengths.indexed) {
        final tall = 120 + 500 * math.sqrt(length / most);
        void bar(double top, Color color) => canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTRB(
              left + i * wide + gap,
              top,
              left + (i + 1) * wide - gap,
              _side + 100,
            ),
            Radius.circular(wide / 2 - gap),
          ),
          Paint()..color = color,
        );
        bar(_side - tall - 90, tone.ghost);
        bar(_side - tall, tone.ink);
      }
    }
    _words(canvas, tone, const Offset(64, 56), 952, 190, 330);
  }

  /// A cassette with the main album on its label.
  void _tape(Canvas canvas, Tone tone) {
    final ink = Paint()..color = tone.ink, ghost = Paint()..color = tone.ghost;
    RRect round(double x, double y, double w, double h, double r) =>
        RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r));
    canvas
      ..drawCircle(const Offset(540, 1130), 660, ghost)
      ..save()
      ..translate(540, 720)
      ..rotate(-6 * math.pi / 180)
      ..translate(-540, -720)
      ..drawRRect(round(90, 430, 900, 570, 56), ink);
    final label = round(150, 486, 780, 340, 30);
    canvas
      ..save()
      ..clipRRect(label)
      ..drawRRect(label, ghost);
    _picture(
      canvas,
      stuff.albums.firstOrNull,
      const Rect.fromLTWH(150, 266, 780, 780),
      0,
    );
    canvas
      ..restore()
      ..drawRRect(round(270, 590, 540, 190, 95), ink);
    for (final x in const [372.0, 708.0]) {
      canvas
        ..drawCircle(Offset(x, 685), 66, Paint()..color = tone.paper)
        ..drawCircle(Offset(x, 685), 26, ink);
      for (var tooth = 0; tooth < 6; tooth++) {
        canvas
          ..save()
          ..translate(x, 685)
          ..rotate(tooth * math.pi / 3)
          ..drawRect(const Rect.fromLTWH(-7, -66, 14, 30), ink)
          ..restore();
      }
    }
    canvas
      ..drawPath(
        Path()
          ..moveTo(300, 1000)
          ..lineTo(346, 888)
          ..lineTo(734, 888)
          ..lineTo(780, 1000)
          ..close(),
        ghost,
      )
      ..drawCircle(const Offset(430, 945), 16, ink)
      ..drawCircle(const Offset(650, 945), 16, ink)
      ..restore();
    _words(canvas, tone, const Offset(64, 56), 952, 180, 320);
  }

  TextPainter _line(String text, double size, Color color) => TextPainter(
    textDirection: TextDirection.ltr,
    maxLines: 1,
    ellipsis: '…',
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontFamily: MtDesign.headingFont,
        fontWeight: FontWeight.w800,
        fontSize: size,
        height: 1,
        letterSpacing: -size * .045,
        color: color,
      ),
    ),
  );

  /// The artists as in the poster of a festival.
  void _poster(Canvas canvas, Tone tone) {
    const sun = Offset(540, 80);
    canvas.drawCircle(sun, 520, Paint()..color = tone.ghost);
    final ray = Paint()
      ..color = tone.ghost
      ..strokeWidth = 16;
    for (var degrees = 0; degrees <= 180; degrees += 15) {
      final angle = degrees * math.pi / 180;
      canvas.drawLine(
        sun,
        sun + Offset(math.cos(angle), math.sin(angle)) * 1500,
        ray,
      );
    }
    canvas
      ..drawRect(
        const Rect.fromLTWH(0, 480, _side, 600),
        Paint()..color = tone.paper,
      )
      ..drawRect(
        const Rect.fromLTWH(64, 480, 952, 10),
        Paint()..color = tone.ink,
      );
    final names = stuff.artists;
    final rows = [
      (names.take(1), 148.0),
      (names.skip(1).take(2), 82.0),
      (names.skip(3).take(3), 56.0),
    ].where((row) => row.$1.isNotEmpty).toList();
    final lines = <TextPainter>[];
    for (final (row, most) in rows) {
      TextPainter? line;
      for (var size = most; ; size -= 4) {
        line?.dispose();
        line = _line(row.join('  ·  '), size, tone.ink)
          ..layout(maxWidth: size <= 36 ? 940 : double.infinity);
        if (size <= 36 || line.width <= 940) break;
      }
      lines.add(line!);
    }
    final tall =
        lines.fold(0.0, (sum, line) => sum + line.height) +
        46 * (lines.length - 1);
    var y = 490 + (590 - tall) / 2;
    for (final line in lines) {
      line.paint(canvas, Offset(540 - line.width / 2, y));
      y += line.height + 46;
      line.dispose();
    }
    _words(canvas, tone, const Offset(64, 56), 952, 170, 300);
  }

  /// The first letter of the name, with the main album inside.
  void _letter(Canvas canvas, Tone tone) {
    canvas.drawCircle(const Offset(760, 420), 560, Paint()..color = tone.ghost);
    final first = name.trim().characters.first.toUpperCase();
    TextPainter? letter;
    for (var size = 1040.0; ; size -= 40) {
      letter?.dispose();
      letter = _line(first, size, tone.ink)..layout();
      if (size <= 400 || letter.width <= 900) break;
    }
    const all = Rect.fromLTWH(0, 0, _side, _side);
    final cover = stuff.albums.firstOrNull;
    canvas.saveLayer(all, Paint());
    // The capitals of the font take about 70% of its height.
    final top = 90 - (letter!.height - letter.height * .7) / 2;
    letter.paint(canvas, Offset(1030 - letter.width, top));
    if (cover != null) {
      canvas.saveLayer(all, Paint()..blendMode = BlendMode.srcIn);
      _picture(canvas, cover, const Rect.fromLTWH(130, -60, 940, 940), 0);
      canvas.restore();
    }
    canvas.restore();
    letter.dispose();
    _words(
      canvas,
      tone,
      const Offset(64, 1016),
      952,
      120,
      210,
      bottom: true,
    );
  }

  /// The main album painted with the two colors of the cover.
  void _duotone(Canvas canvas, Tone tone) {
    final light = tone.paper.computeLuminance() > tone.ink.computeLuminance();
    final low = light ? tone.ink : tone.paper;
    final high = light ? tone.paper : tone.ink;
    List<double> row(double from, double to) => [
      (to - from) * .36,
      (to - from) * .6,
      (to - from) * .12,
      0,
      from * 255,
    ];
    const window = Rect.fromLTWH(0, 0, _side, 690);
    canvas
      ..save()
      ..clipRect(window)
      ..saveLayer(
        window,
        Paint()
          ..colorFilter = ColorFilter.matrix([
            ...row(low.r, high.r),
            ...row(low.g, high.g),
            ...row(low.b, high.b),
            0,
            0,
            0,
            1,
            0,
          ]),
      );
    _picture(
      canvas,
      stuff.albums.first,
      const Rect.fromLTWH(0, -180, _side, _side),
      0,
    );
    canvas
      ..restore()
      ..restore();
    _words(
      canvas,
      tone,
      const Offset(56, 1030),
      968,
      190,
      300,
      bottom: true,
    );
  }

  /// A striped sun; it needs neither covers nor photos.
  void _horizon(Canvas canvas, Tone tone) {
    const center = Offset(540, 760);
    final ghost = Paint()..color = tone.ghost;
    canvas
      ..drawCircle(center, 470, ghost)
      ..save()
      ..clipPath(
        Path()..addOval(Rect.fromCircle(center: center, radius: 400)),
      )
      ..drawRect(
        const Rect.fromLTWH(0, 300, _side, 800),
        Paint()..color = tone.ink,
      );
    for (var i = 0; i < 7; i++) {
      canvas.drawRect(
        Rect.fromLTWH(0, 720 + i * 62, _side, 12 + i * 7),
        ghost,
      );
    }
    canvas
      ..restore()
      ..drawPath(
        Path()
          ..moveTo(0, 1000)
          ..quadraticBezierTo(270, 900, 540, 985)
          ..quadraticBezierTo(810, 1070, _side, 950)
          ..lineTo(_side, _side)
          ..lineTo(0, _side)
          ..close(),
        Paint()..color = tone.paper,
      );
    _words(canvas, tone, const Offset(64, 56), 952, 180, 300);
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

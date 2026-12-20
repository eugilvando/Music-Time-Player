import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_color_utilities/material_color_utilities.dart';

import '../domain/track.dart';
import '../settings/app_settings.dart';

/// Chroma below which a cover counts as colorless (black and white, gray,
/// sepia): the manual accent is used instead.
const coverAccentMinChroma = 24.0;

/// Picks the accent of the album playing. The color is worked out once per
/// album and kept, so tracks of the same album never flicker.
class CoverAccent {
  CoverAccent(this.settings, this.loadCover);

  final AppSettings settings;
  final Future<Uint8List?> Function(String trackId) loadCover;
  final _colors = <String, int?>{};
  String? _album;
  int _ticket = 0;

  static String albumKey(Track track) {
    if (track.albumId.isNotEmpty) return 'id:${track.albumId}';
    if (track.album.trim().isEmpty) return 'track:${track.id}';
    final artist = track.albumArtist.trim().isNotEmpty
        ? track.albumArtist
        : track.artist;
    return 'album:${artist.trim().toLowerCase()}|'
        '${track.album.trim().toLowerCase()}';
  }

  /// Call when the track playing or the settings change. Without a track the
  /// last cover's color stays.
  Future<void> update(Track? track) async {
    if (settings.accentSource != 'cover' || track == null) return;
    final album = albumKey(track);
    if (album == _album) return;
    _album = album;
    final ticket = ++_ticket;
    int? color;
    if (_colors.containsKey(album)) {
      color = _colors[album];
    } else {
      try {
        var bytes = track.cover;
        if (bytes == null && track.hasArtwork) bytes = await loadCover(track.id);
        color = bytes == null ? null : await accentFromImage(bytes);
      } catch (_) {
        color = null;
      }
      _colors.remove(album);
      _colors[album] = color;
      while (_colors.length > 300) {
        _colors.remove(_colors.keys.first);
      }
    }
    if (ticket == _ticket) settings.receiveCoverAccent(color);
  }
}

/// Accent of an encoded image, or null when it has no usable color.
Future<int?> accentFromImage(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(
    bytes,
    targetWidth: 48,
    targetHeight: 48,
  );
  final frame = await codec.getNextFrame();
  codec.dispose();
  final data = await frame.image.toByteData(
    format: ui.ImageByteFormat.rawRgba,
  );
  frame.image.dispose();
  if (data == null) return null;
  final pixels = <int>[];
  for (var i = 0; i + 3 < data.lengthInBytes; i += 4) {
    final alpha = data.getUint8(i + 3);
    if (alpha < 128) continue;
    pixels.add(
      0xff000000 |
          data.getUint8(i) << 16 |
          data.getUint8(i + 1) << 8 |
          data.getUint8(i + 2),
    );
  }
  return accentFromPixels(pixels);
}

/// Accent of ARGB pixels: the best scored hue (Material You), brought to the
/// vividness and lightness of the built-in accents so it reads on the light
/// and dark themes and on the dark player bar.
Future<int?> accentFromPixels(List<int> pixels) async {
  if (pixels.isEmpty) return null;
  final quantized = await QuantizerCelebi().quantize(pixels, 128);
  final ranked = Score.score(
    quantized.colorToCount,
    desired: 1,
    fallbackColorARGB: 0,
  );
  if (ranked.isEmpty || ranked.first == 0) return null;
  final seed = Hct.fromInt(ranked.first);
  if (seed.chroma < coverAccentMinChroma) return null;
  return Hct.from(seed.hue, math.max(seed.chroma, 64), 62).toInt();
}

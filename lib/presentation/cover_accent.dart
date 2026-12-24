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

/// How much of the cover a vivid detail has to take to give the accent when the
/// rest is beige, brown or gray. Less than this is a dot or a small logo.
const coverAccentMinShare = .02;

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
    if (!settings.usesCoverColor || track == null) return;
    final album = albumKey(track);
    if (album == _album) return;
    _album = album;
    final ticket = ++_ticket;
    int? color;
    var read = true;
    if (_colors.containsKey(album)) {
      color = _colors[album];
    } else {
      var bytes = track.cover;
      if (bytes == null && track.hasArtwork) {
        try {
          bytes = await loadCover(track.id);
        } catch (_) {
          // Counts as not read.
        }
      }
      read = bytes != null;
      if (bytes != null) {
        try {
          color = await accentFromImage(bytes);
        } catch (_) {
          // Not an image: asking again would not change it.
        }
      }
      if (read) {
        _colors.remove(album);
        _colors[album] = color;
        while (_colors.length > 300) {
          _colors.remove(_colors.keys.first);
        }
      }
    }
    if (ticket != _ticket) return;
    // A cover that could not be read yet is not a cover without color: the
    // next change of the player or of the settings asks for it again.
    if (!read) _album = null;
    settings.receiveCoverAccent(color);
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
  final first = ranked.isEmpty || ranked.first == 0
      ? null
      : Hct.fromInt(ranked.first);
  final seed = first != null && first.chroma >= coverAccentMinChroma
      ? first
      : _vividDetail(quantized.colorToCount);
  if (seed == null) return null;
  return Hct.from(seed.hue, math.max(seed.chroma, 64), 62).toInt();
}

/// The vivid color with most presence in a cover whose main color is weak.
/// Neighboring hues count together, so a gradient is one color.
Hct? _vividDetail(Map<int, int> counts) {
  var total = 0;
  final vivid = <(Hct, int)>[];
  for (final MapEntry(key: color, value: count) in counts.entries) {
    total += count;
    final hct = Hct.fromInt(color);
    // Close to black or white the hue is not what the eye sees.
    if (hct.chroma >= coverAccentMinChroma && hct.tone >= 18 && hct.tone <= 94) {
      vivid.add((hct, count));
    }
  }
  Hct? best;
  var most = 0.0;
  for (final (hct, _) in vivid) {
    var family = 0;
    for (final (other, count) in vivid) {
      final apart = (hct.hue - other.hue).abs();
      if (math.min(apart, 360 - apart) <= 18) family += count;
    }
    final share = family / total;
    if (share < coverAccentMinShare) continue;
    final weight = share * hct.chroma;
    if (weight > most) {
      most = weight;
      best = hct;
    }
  }
  return best;
}

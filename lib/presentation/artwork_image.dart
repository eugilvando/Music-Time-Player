import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Identity of an encoded image by its content.
typedef ArtworkPrint = (int, int, int);

final _prints = Expando<List<int>>();

/// Two independent 64-bit mixes over the whole file plus its length. Worked
/// out once per byte array.
ArtworkPrint artworkPrint(Uint8List bytes) {
  final known = _prints[bytes];
  if (known != null) return (known[0], known[1], bytes.length);
  var a = 0x4bf29ce484222325, b = 0x1b873593;
  final data = ByteData.sublistView(bytes);
  final words = bytes.length ~/ 4;
  for (var i = 0; i < words; i++) {
    final word = data.getUint32(i * 4, Endian.little);
    a = (a ^ word) * 0x100000001b3;
    b = (b + word) * 0x5851f42d4c957f2d;
    b ^= b >>> 29;
  }
  for (var i = words * 4; i < bytes.length; i++) {
    a = (a ^ bytes[i]) * 0x100000001b3;
    b = (b + bytes[i]) * 0x5851f42d4c957f2d;
  }
  _prints[bytes] = [a, b];
  return (a, b, bytes.length);
}

@immutable
class ArtworkKey {
  const ArtworkKey(this.print, this.edge);
  final ArtworkPrint print;
  final int edge;
  @override
  bool operator ==(Object other) =>
      other is ArtworkKey && other.edge == edge && other.print == print;
  @override
  int get hashCode => Object.hash(print, edge);
}

/// Decodes a cover to at most [edge] pixels, keeping its proportions and
/// never enlarging it. Unlike `ResizeImage(MemoryImage(bytes))`, the image
/// cache keeps only the decoded thumbnail: its key does not hold the encoded
/// file, and equal covers of different tracks share one entry.
class ArtworkImage extends ImageProvider<ArtworkKey> {
  const ArtworkImage(this.bytes, {required this.edge});
  final Uint8List bytes;
  final int edge;

  ArtworkKey get key => ArtworkKey(artworkPrint(bytes), edge);

  @override
  Future<ArtworkKey> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(key);

  @override
  ImageStreamCompleter loadImage(ArtworkKey key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(
        codec: _load(bytes, key.edge, decode),
        scale: 1,
      );

  static Future<ui.Codec> _load(
    Uint8List bytes,
    int edge,
    ImageDecoderCallback decode,
  ) async => decode(
    await ui.ImmutableBuffer.fromUint8List(bytes),
    getTargetSize: (width, height) {
      final scale = math.min(1.0, edge / math.max(width, height));
      return ui.TargetImageSize(
        width: math.max(1, (width * scale).round()),
        height: math.max(1, (height * scale).round()),
      );
    },
  );

  // Rebuilding a card with the same cover must not resolve the image again.
  @override
  bool operator ==(Object other) => other is ArtworkImage && other.key == key;
  @override
  int get hashCode => key.hashCode;
}

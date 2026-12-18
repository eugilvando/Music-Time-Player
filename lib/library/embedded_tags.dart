import 'dart:convert';
import 'dart:typed_data';

import 'artwork.dart';
import 'local_metadata.dart';

/// Fields read from MP4 atoms or Vorbis comments. Empty values mean "absent".
class EmbeddedTags {
  const EmbeddedTags({
    this.title = '',
    this.artists = const [],
    this.album = '',
    this.albumArtists = const [],
    this.genres = const [],
    this.year,
    this.trackNumber,
    this.discNumber,
    this.duration,
    this.cover,
    this.albumId = '',
    this.edition = '',
  });
  final String title, album, albumId, edition;
  final List<String> artists, albumArtists, genres;
  final int? year, trackNumber, discNumber;
  final Duration? duration;
  final Uint8List? cover;
}

int? _year(String? value) {
  final match = RegExp(r'^\s*(\d{4})').firstMatch(value ?? '');
  final year = match == null ? null : int.parse(match[1]!);
  return year != null && year > 0 ? year : null;
}

List<String> _unique(Iterable<String> values) =>
    values.map((v) => v.trim()).where((v) => v.isNotEmpty).toSet().toList();

/// Children of an MP4 container. Sizes that leave the buffer end the walk.
Iterable<(String, Uint8List)> _atoms(Uint8List data) sync* {
  var offset = 0;
  var count = 0;
  while (offset + 8 <= data.length && ++count <= 4096) {
    final view = ByteData.sublistView(data, offset);
    var size = view.getUint32(0);
    var header = 8;
    if (size == 1) {
      if (offset + 16 > data.length) return;
      size = view.getUint64(8);
      header = 16;
    } else if (size == 0) {
      size = data.length - offset;
    }
    if (size < header || size > data.length - offset) return;
    yield (
      latin1.decode(data.sublist(offset + 4, offset + 8)),
      Uint8List.sublistView(data, offset + header, offset + size),
    );
    offset += size;
  }
}

Duration? _movieDuration(Uint8List header) {
  if (header.length < 20) return null;
  final view = ByteData.sublistView(header);
  final long = header[0] == 1;
  if (long && header.length < 32) return null;
  final scale = view.getUint32(long ? 20 : 12);
  final length = long ? view.getUint64(24) : view.getUint32(16);
  if (scale == 0 || length <= 0 || (!long && length == 0xffffffff)) return null;
  final seconds = length / scale;
  if (seconds > const Duration(days: 7).inSeconds) return null;
  return Duration(milliseconds: (seconds * 1000).round());
}

/// Reads the content of a `moov` atom (iTunes-style M4A tags).
EmbeddedTags parseMp4Movie(Uint8List movie) {
  Duration? duration;
  final text = <String, List<String>>{};
  int? track, disc;
  Uint8List? cover;

  void items(Uint8List list) {
    for (final (name, item) in _atoms(list)) {
      for (final (kind, data) in _atoms(item)) {
        if (kind != 'data' || data.length < 8) continue;
        final value = Uint8List.sublistView(data, 8);
        if (name == 'trkn' || name == 'disk') {
          if (value.length < 4) continue;
          final number = ByteData.sublistView(value).getUint16(2);
          if (number == 0) continue;
          if (name == 'trkn') {
            track ??= number;
          } else {
            disc ??= number;
          }
        } else if (name == 'covr') {
          cover ??= validatedArtwork(Uint8List.fromList(value));
        } else if (ByteData.sublistView(data).getUint32(0) == 1) {
          (text[name] ??= []).add(utf8.decode(value, allowMalformed: true));
        }
      }
    }
  }

  void walk(Uint8List data, int depth) {
    if (depth > 4) return;
    for (final (name, body) in _atoms(data)) {
      if (name == 'mvhd') {
        duration = _movieDuration(body);
      } else if (name == 'udta') {
        walk(body, depth + 1);
      } else if (name == 'meta' && body.length > 8) {
        // ISO files prefix four version bytes; QuickTime starts with `hdlr`.
        final plain = latin1.decode(body.sublist(4, 8)) == 'hdlr';
        walk(Uint8List.sublistView(body, plain ? 0 : 4), depth + 1);
      } else if (name == 'ilst') {
        items(body);
      }
    }
  }

  walk(movie, 0);
  List<String> values(String key) => _unique(text[key] ?? const []);
  return EmbeddedTags(
    title: values('©nam').firstOrNull ?? '',
    artists: values('©ART'),
    album: values('©alb').firstOrNull ?? '',
    albumArtists: values('aART'),
    genres: values('©gen'),
    year: _year(values('©day').firstOrNull),
    trackNumber: track,
    discNumber: disc,
    duration: duration,
    cover: cover,
  );
}

/// The cover stored as a base64 FLAC picture block inside Vorbis comments.
Uint8List? _vorbisPicture(String encoded) {
  try {
    final data = base64.decode(base64.normalize(encoded.trim()));
    final view = ByteData.sublistView(data);
    var offset = 4;
    int number() {
      final value = view.getUint32(offset);
      offset += 4;
      return value;
    }

    final mime = number();
    offset += mime;
    final description = number();
    offset += description + 16;
    final length = number();
    if (length < 1 || offset + length > data.length) return null;
    return validatedArtwork(data.sublist(offset, offset + length));
  } on FormatException {
    return null;
  } on RangeError {
    return null;
  }
}

/// Reads the comment packet of an Ogg Vorbis or Opus stream.
EmbeddedTags? parseOggComments(Uint8List packet) {
  bool starts(List<int> magic) {
    if (packet.length < magic.length) return false;
    for (var i = 0; i < magic.length; i++) {
      if (packet[i] != magic[i]) return false;
    }
    return true;
  }

  var offset = starts([3, ...ascii.encode('vorbis')])
      ? 7
      : starts(ascii.encode('OpusTags'))
      ? 8
      : -1;
  if (offset < 0) return null;
  final view = ByteData.sublistView(packet);
  int? number() {
    if (offset + 4 > packet.length) return null;
    final value = view.getUint32(offset, Endian.little);
    offset += 4;
    return value;
  }

  final vendor = number();
  if (vendor == null || offset + vendor > packet.length) return null;
  offset += vendor;
  final count = number();
  if (count == null || count > 4096) return null;
  final fields = <String, List<String>>{};
  for (var i = 0; i < count; i++) {
    final length = number();
    if (length == null || offset + length > packet.length) return null;
    final comment = utf8.decode(
      Uint8List.sublistView(packet, offset, offset + length),
      allowMalformed: true,
    );
    offset += length;
    final split = comment.indexOf('=');
    if (split <= 0) continue;
    (fields[comment.substring(0, split).toUpperCase()] ??= []).add(
      comment.substring(split + 1),
    );
  }
  // Converters such as ffmpeg write ALBUM_ARTIST, TRACK, DISC and YEAR.
  List<String> values(String key) => _unique([
    ...(fields[key] ?? const []),
    if (key == 'ALBUMARTIST') ...[
      ...(fields['ALBUM_ARTIST'] ?? const []),
      ...(fields['ALBUM ARTIST'] ?? const []),
    ],
    if (key == 'TRACKNUMBER') ...(fields['TRACK'] ?? const []),
    if (key == 'DATE') ...(fields['YEAR'] ?? const []),
    if (key == 'DISCNUMBER') ...(fields['DISC'] ?? const []),
  ]);
  Uint8List? cover;
  for (final picture in fields['METADATA_BLOCK_PICTURE'] ?? const <String>[]) {
    cover = _vorbisPicture(picture);
    if (cover != null) break;
  }
  return EmbeddedTags(
    title: values('TITLE').firstOrNull ?? '',
    artists: values('ARTIST'),
    album: values('ALBUM').firstOrNull ?? '',
    albumArtists: values('ALBUMARTIST'),
    genres: values('GENRE'),
    year: _year(values('DATE').firstOrNull),
    trackNumber: metadataPosition(values('TRACKNUMBER').firstOrNull),
    discNumber:
        metadataPosition(values('DISCNUMBER').firstOrNull) ??
        metadataPosition(values('DISC').firstOrNull),
    cover: cover,
    albumId: values('MUSICBRAINZ_ALBUMID').firstOrNull ?? '',
    edition: values('EDITION').firstOrNull ?? '',
  );
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart' show compute;

import 'artwork.dart';
import 'embedded_tags.dart';
import 'local_metadata.dart';
import 'mp3_duration.dart';
import '../lyrics/id3_lyrics.dart';

const maxCloudMetadataBytes = 8 * 1024 * 1024;
const cloudMetadataVersion = 3;

/// The first request of a file. Most tags, covers and duration headers fit.
const cloudPrefetchBytes = 128 * 1024;

/// Formats whose tags can be read through partial requests.
bool cloudTagsReadable(String name) =>
    RegExp(r'\.(mp3|flac|m4a|ogg|opus)$', caseSensitive: false).hasMatch(name);

/// The content server asked for a pause.
class MetadataThrottled implements Exception {
  const MetadataThrottled(this.retryAfter);
  final Duration retryAfter;
}

class CloudTags {
  const CloudTags({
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

/// Only metadata ranges are read. URLs, bearer tokens and music are not saved.
class CloudMetadataReader {
  CloudMetadataReader(this.client, {this.cancelled, this.allowedUri});
  final bool Function(Uri)? allowedUri;
  final http.Client client;
  final bool Function()? cancelled;
  int received = 0;
  int? totalBytes;
  int requests = 0;
  Uint8List? _window;
  int _windowStart = 0;
  int? _fileSize;

  int? get _size => totalBytes ?? _fileSize;

  /// Serves a range from the bytes already read, requesting only what is
  /// missing. `ahead` asks for more than needed to avoid small requests.
  Future<Uint8List> _bytes(
    Uri uri,
    int start,
    int length, {
    int ahead = 4096,
  }) async {
    final window = _window;
    var have = Uint8List(0);
    if (window != null &&
        start >= _windowStart &&
        start < _windowStart + window.length) {
      final from = start - _windowStart;
      if (from + length <= window.length) {
        return window.sublist(from, from + length);
      }
      have = window.sublist(from);
    }
    final next = start + have.length;
    final missing = length - have.length;
    var wanted = missing;
    final size = _size;
    if (size != null && next + missing < size) {
      wanted = max(
        missing,
        min(min(ahead, size - next), maxCloudMetadataBytes - received),
      );
    }
    final more = await _range(uri, next, wanted);
    _window = more;
    _windowStart = next;
    return (BytesBuilder(copy: false)
          ..add(have)
          ..add(Uint8List.sublistView(more, 0, missing)))
        .takeBytes();
  }

  Future<String?> readEmbeddedLyrics(Uri uri) async {
    received = 0;
    final head = await _range(uri, 0, 10);
    if (head[0] != 73 || head[1] != 68 || head[2] != 51) return null;
    final size = syncSafe(head, 6);
    if (size < 1 || size > maxCloudMetadataBytes - 10) return null;
    return compute(
      embeddedId3Lyrics,
      Uint8List.fromList([...head, ...await _range(uri, 10, size)]),
    );
  }

  Future<String> readLyricText(Uri uri) async {
    for (var redirects = 0; redirects < 4; redirects++) {
      if (uri.scheme != 'https' ||
          uri.host.isEmpty ||
          uri.userInfo.isNotEmpty ||
          uri.port != 443) {
        throw const FormatException('Invalid lyrics source');
      }
      final response = await client
          .send(http.Request('GET', uri)..followRedirects = false)
          .timeout(const Duration(seconds: 20));
      if ({301, 302, 303, 307, 308}.contains(response.statusCode)) {
        await response.stream.listen(null).cancel();
        final location = response.headers['location'];
        if (location == null) break;
        uri = uri.resolve(location);
        continue;
      }
      if (response.statusCode != 200 ||
          (response.headers['content-type'] ?? '').toLowerCase().contains(
            'text/html',
          ) ||
          (response.headers['content-type'] ?? '').toLowerCase().contains(
            'application/json',
          ) ||
          (response.contentLength ?? 0) > maxLyricsBytes) {
        await response.stream.listen(null).cancel();
        throw const FormatException('Lyrics unavailable');
      }
      final bytes = BytesBuilder(copy: false);
      final chunks = StreamIterator(
        response.stream.timeout(const Duration(seconds: 20)),
      );
      try {
        while (await chunks.moveNext()) {
          if (bytes.length + chunks.current.length > maxLyricsBytes) {
            throw const FormatException('Lyrics exceed size limit');
          }
          bytes.add(chunks.current);
        }
      } finally {
        await chunks.cancel();
      }
      return decodeLyricsBytes(bytes.takeBytes());
    }
    throw const FormatException('Invalid lyrics redirect');
  }

  Future<Uint8List> _range(
    Uri uri,
    int start,
    int length, {
    bool allowShort = false,
  }) async {
    if (length < 1 ||
        received + length > maxCloudMetadataBytes ||
        cancelled?.call() == true) {
      throw const FormatException('Limite de metadados');
    }
    for (var redirects = 0; redirects < 4; redirects++) {
      if (allowedUri != null
          ? !allowedUri!(uri)
          : (uri.scheme != 'https' ||
                uri.host.isEmpty ||
                uri.port != 443 ||
                uri.userInfo.isNotEmpty)) {
        throw const FormatException('Origem inválida');
      }
      final request = http.Request('GET', uri)..followRedirects = false;
      request.headers['Range'] = 'bytes=$start-${start + length - 1}';
      requests++;
      final response = await client
          .send(request)
          .timeout(const Duration(seconds: 20));
      if ({301, 302, 303, 307, 308}.contains(response.statusCode)) {
        await response.stream.listen(null).cancel();
        final location = response.headers['location'];
        if (location == null) break;
        uri = uri.resolve(location);
        continue;
      }
      if (response.statusCode == 429 || response.statusCode == 503) {
        await response.stream.listen(null).cancel();
        final seconds = int.tryParse(response.headers['retry-after'] ?? '');
        throw MetadataThrottled(Duration(seconds: seconds ?? 5));
      }
      final range = RegExp(r'^bytes (\d+)-(\d+)/(\d+)$')
          .firstMatch(response.headers['content-range'] ?? '');
      final type = (response.headers['content-type'] ?? '').toLowerCase();
      // A file shorter than the first request answers up to its last byte.
      var expected = length;
      if (allowShort && range != null) {
        final total = int.parse(range.group(3)!);
        if (total > start && total - start < expected) expected = total - start;
      }
      if (response.statusCode != 206 ||
          range == null ||
          int.parse(range.group(1)!) != start ||
          int.parse(range.group(2)!) != start + expected - 1 ||
          int.parse(range.group(3)!) <= start + expected - 1 ||
          (response.contentLength != null &&
              response.contentLength != expected) ||
          type.startsWith('text/') ||
          type.contains('json')) {
        await response.stream.listen(null).cancel();
        throw const FormatException('Leitura parcial indisponível');
      }
      final bytes = BytesBuilder(copy: false);
      final chunks = StreamIterator(
        response.stream.timeout(const Duration(seconds: 20)),
      );
      try {
        while (await chunks.moveNext()) {
          if (cancelled?.call() == true ||
              bytes.length + chunks.current.length > expected) {
            throw const FormatException('Leitura interrompida');
          }
          bytes.add(chunks.current);
        }
      } finally {
        await chunks.cancel();
      }
      if (bytes.length != expected) {
        throw const FormatException('Metadados incompletos');
      }
      received += bytes.length;
      totalBytes = int.parse(range.group(3)!);
      return bytes.takeBytes();
    }
    throw const FormatException('Redirecionamento inválido');
  }

  Future<CloudTags?> read(Uri uri, String name, {int? fileSize}) async {
    received = 0;
    requests = 0;
    totalBytes = null;
    _window = null;
    _windowStart = 0;
    _fileSize = fileSize != null && fileSize > 0 ? fileSize : null;
    if (!cloudTagsReadable(name)) return null;
    _window = await _range(
      uri,
      0,
      min(cloudPrefetchBytes, _fileSize ?? cloudPrefetchBytes),
      allowShort: true,
    );
    if (_window!.length < 12) return null;
    final head = await _bytes(uri, 0, 12);
    final magic = ascii.decode(head.sublist(0, 4), allowInvalid: true);
    if (ascii.decode(head.sublist(4, 8), allowInvalid: true) == 'ftyp') {
      return _readMp4(uri);
    }
    if (magic == 'OggS') return _readOgg(uri);
    Uint8List data;
    var mp3 = magic.startsWith('ID3');
    var id3v1 = false;
    Duration? duration;

    if (mp3) {
      if (!{3, 4}.contains(head[3]) ||
          (head[3] == 3 ? head[5] & 0x1f != 0 : head[5] & 0x8f != 0) ||
          head.sublist(6, 10).any((b) => b > 127)) {
        return null;
      }
      final size = (head[6] << 21) | (head[7] << 14) | (head[8] << 7) | head[9];
      if (size == 0) return null;
      if (size + 10 > maxCloudMetadataBytes ~/ 2 && head[5] == 0) {
        final light = await _lightId3(uri, head, size);
        if (light != null) {
          return compute(_parseTagData, (
            data: light,
            mp3: true,
            id3v1: false,
            duration: await _mp3Length(uri, size + 10),
          ));
        }
      }
      if (size + 10 > maxCloudMetadataBytes) return null;
      // The duration header follows the tag: both are read in one request.
      final audio = size + 10 + (head[3] == 4 && head[5] & 0x10 != 0 ? 10 : 0);
      final available = (_size ?? 0) - audio;
      final sample = available < 64 ? 0 : min(available, 256);
      final combined = sample > 0 && audio + sample < maxCloudMetadataBytes - 16;
      final block = await _bytes(
        uri,
        10,
        combined ? audio - 10 + sample : size,
        ahead: 0,
      );
      var body = Uint8List.sublistView(block, 0, size);
      if (combined) {
        duration = mp3FrameDuration(Uint8List.sublistView(block, audio - 10));
      }
      if (head[3] == 3 && head[5] & 0x80 != 0) {
        final restored = BytesBuilder(copy: false);
        for (var i = 0; i < body.length; i++) {
          restored.addByte(body[i]);
          if (body[i] == 255 && i + 1 < body.length && body[i + 1] == 0) i++;
        }
        body = restored.takeBytes();
      }
      if (head[5] & 0x40 != 0) {
        if (body.length < 4) return null;
        final extended = head[3] == 3
            ? ByteData.sublistView(body).getUint32(0) + 4
            : (body[0] << 21) | (body[1] << 14) | (body[2] << 7) | body[3];
        if (extended < 6 || extended > body.length) return null;
        body = Uint8List.sublistView(body, extended);
      }
      // Validate every frame before invoking the existing parser: untrusted
      // declared sizes must never cause an allocation outside the bounded tag.
      // A damaged or unsupported frame ends the walk, but the valid frames
      // before it are kept: one bad frame no longer discards the whole tag.
      var offset = 0, frames = 0;
      while (offset + 10 <= body.length && body[offset] != 0) {
        if (++frames > 4096) break;
        // Compressed or encrypted frames cannot be read.
        final unreadable = head[3] == 4
            ? body[offset + 9] & 0x0c != 0
            : body[offset + 9] & 0xc0 != 0;
        if (unreadable) break;
        final sizes = body.sublist(offset + 4, offset + 8);
        if (head[3] == 4 && sizes.any((b) => b > 127)) break;
        final frameSize = head[3] == 4
            ? (sizes[0] << 21) | (sizes[1] << 14) | (sizes[2] << 7) | sizes[3]
            : ByteData.sublistView(body).getUint32(offset + 4);
        if (frameSize < 1 || offset + 10 + frameSize > body.length) break;
        offset += 10 + frameSize;
      }
      if (offset == 0) return null;
      body = Uint8List.sublistView(body, 0, offset);
      // Existing parser counts its header in its frame offset. Padding keeps
      // the final frame readable without changing any original tag fields.
      final paddedSize = body.length + 10;
      final header = head.sublist(0, 10);
      header[5] = 0;
      for (var i = 0; i < 4; i++) {
        header[9 - i] = (paddedSize >> (7 * i)) & 127;
      }
      data = (BytesBuilder(copy: false)
            ..add(header)
            ..add(body)
            ..add(Uint8List(10)))
          .takeBytes();
    } else if (magic == 'fLaC') {
      final blocks = <Uint8List>[];
      var offset = 4;
      var ended = false;
      for (var count = 0; count < 128; count++) {
        final header = await _bytes(uri, offset, 4);
        final type = header[0] & 127;
        final size = (header[1] << 16) | (header[2] << 8) | header[3];
        if (count == 0 && (type != 0 || size != 34)) return null;
        if ({0, 4, 6}.contains(type) &&
            size > 0 &&
            size + received <= maxCloudMetadataBytes &&
            (type != 6 || size <= maxArtworkBytes + 1024)) {
          final body = await _bytes(uri, offset + 4, size);
          if (!_validFlacBlock(type, body)) return null;
          blocks.add(Uint8List.fromList([type, ...header.sublist(1), ...body]));
        }
        offset += size + 4;
        if (header[0] & 128 != 0) {
          ended = true;
          break;
        }
      }
      if (!ended || blocks.isEmpty) return null;
      blocks.last[0] |= 128;
      final joined = BytesBuilder(copy: false)..add(ascii.encode('fLaC'));
      blocks.forEach(joined.add);
      data = joined.takeBytes();
    } else if (name.toLowerCase().endsWith('.mp3') && (_size ?? 0) >= 128) {
      final size = _size!;
      duration = mp3FrameDuration(await _bytes(uri, 0, min(size, 256)));
      data = await _bytes(uri, size - 128, 128, ahead: 0);
      if (ascii.decode(data.sublist(0, 3), allowInvalid: true) != 'TAG') {
        return duration == null ? null : CloudTags(duration: duration);
      }
      mp3 = id3v1 = true;
    } else {
      return null;
    }
    // Parsing runs outside the interface thread.
    return compute(_parseTagData, (
      data: data,
      mp3: mp3,
      id3v1: id3v1,
      duration: duration,
    ));
  }

  /// The tag of an MP3 without its big frames: a picture beyond the limits of
  /// the app does not take the names along. Null when a frame is damaged.
  Future<Uint8List?> _lightId3(Uri uri, Uint8List head, int size) async {
    final body = BytesBuilder(copy: false);
    final end = 10 + size;
    var at = 10;
    for (var frames = 0; frames < 512 && at + 10 <= end; frames++) {
      final header = await _bytes(uri, at, 10);
      if (header[0] == 0) break;
      final sizes = header.sublist(4, 8);
      if (head[3] == 4 && sizes.any((b) => b > 127)) return null;
      final length = head[3] == 4
          ? syncSafe(header, 4)
          : ByteData.sublistView(header).getUint32(4);
      if (length < 1 || at + 10 + length > end) return null;
      final odd = head[3] == 4
          ? header[9] & 0x0c != 0
          : header[9] & 0xc0 != 0;
      if (!odd && length <= maxArtworkBytes + 1024) {
        body
          ..add(header)
          ..add(await _bytes(uri, at + 10, length));
      }
      at += 10 + length;
    }
    if (body.isEmpty) return null;
    final frames = body.takeBytes();
    final header = Uint8List.fromList(head.sublist(0, 10));
    for (var i = 0; i < 4; i++) {
      header[9 - i] = ((frames.length + 10) >> (7 * i)) & 127;
    }
    return Uint8List.fromList([...header, ...frames, ...Uint8List(10)]);
  }

  Future<Duration?> _mp3Length(Uri uri, int audio) async {
    final left = (_size ?? 0) - audio;
    if (left < 64) return null;
    return mp3FrameDuration(await _bytes(uri, audio, min(left, 256), ahead: 0));
  }

  /// Walks the top level atoms and downloads only `moov`, wherever it is.
  Future<CloudTags?> _readMp4(Uri uri) async {
    final size = _size;
    if (size == null) return null;
    var offset = 0;
    for (var count = 0; count < 64 && offset + 8 <= size; count++) {
      final header = await _bytes(uri, offset, min(16, size - offset));
      final view = ByteData.sublistView(header);
      var length = view.getUint32(0);
      var prefix = 8;
      if (length == 1) {
        if (header.length < 16) return null;
        length = view.getUint64(8);
        prefix = 16;
      } else if (length == 0) {
        length = size - offset;
      }
      if (length < prefix || length > size - offset) return null;
      if (ascii.decode(header.sublist(4, 8), allowInvalid: true) == 'moov') {
        if (length - prefix > maxCloudMetadataBytes - received) return null;
        final movie = await _bytes(
          uri,
          offset + prefix,
          length - prefix,
          ahead: 0,
        );
        return _fromEmbedded(await compute(parseMp4Movie, movie));
      }
      offset += length;
    }
    return null;
  }

  /// Reads the comments of the first stream one by one. A picture too big for
  /// the app is passed over, without taking the names along with it.
  Future<CloudTags?> _readOgg(Uri uri) async {
    final stream = _OggStream(
      (start, length) => _bytes(uri, start, length, ahead: cloudPrefetchBytes),
    );
    if (!await stream.page()) return null;
    final identification = await stream.take(64, all: false);
    if (identification == null || !await stream.nextPacket()) return null;
    final start = await stream.take(8, all: false);
    if (start == null) return null;
    final vorbis = _startsWith(start, 0, '\u0003vorbis');
    if (!vorbis && !_startsWith(start, 0, 'OpusTags')) return null;
    // Vorbis has one letter less in front.
    var ahead = vorbis ? start.sublist(7) : Uint8List(0);
    Future<Uint8List?> take(int length) async {
      if (ahead.isEmpty) return stream.take(length);
      if (length <= ahead.length) {
        final value = ahead.sublist(0, length);
        ahead = ahead.sublist(length);
        return value;
      }
      final rest = await stream.take(length - ahead.length);
      if (rest == null) return null;
      final value = Uint8List.fromList([...ahead, ...rest]);
      ahead = Uint8List(0);
      return value;
    }

    Future<int?> number() async {
      final value = await take(4);
      return value == null
          ? null
          : ByteData.sublistView(value).getUint32(0, Endian.little);
    }

    final vendor = await number();
    if (vendor == null || vendor > 1 << 20 || await take(vendor) == null) {
      return null;
    }
    final count = await number();
    if (count == null || count > 4096) return null;
    final kept = <Uint8List>[];
    var whole = true;
    for (var i = 0; i < count; i++) {
      final length = await number();
      if (length == null) return null;
      if (length <= _maxOggComment && received + length < maxCloudMetadataBytes) {
        final comment = await take(length);
        if (comment == null) return null;
        kept.add(comment);
        continue;
      }
      // Beyond what is left of the file it is not a picture, it is damage.
      if (length > (_size ?? 0)) return null;
      final loose = min(length, ahead.length);
      ahead = ahead.sublist(loose);
      if (!await stream.skip(length - loose)) {
        whole = false;
        break;
      }
    }
    if (kept.isEmpty && !whole) return null;
    final packet = BytesBuilder(copy: false)
      ..add(vorbis ? start.sublist(0, 7) : start)
      ..add(_little(0))
      ..add(_little(kept.length));
    for (final comment in kept) {
      packet
        ..add(_little(comment.length))
        ..add(comment);
    }
    final tags = await compute(parseOggComments, packet.takeBytes());
    if (tags == null) return null;
    return _fromEmbedded(
      tags,
      duration: await _oggDuration(uri, identification, stream.serial),
    );
  }

  /// A picture of [maxArtworkBytes] as text.
  static const _maxOggComment = maxArtworkBytes ~/ 3 * 4 + 4096;

  static Uint8List _little(int value) =>
      Uint8List(4)..buffer.asByteData().setUint32(0, value, Endian.little);

  /// The last page of the stream tells how many samples it holds.
  Future<Duration?> _oggDuration(Uri uri, Uint8List head, int? serial) async {
    final size = _size;
    if (size == null || serial == null || _oggTimeBase(head) == null) {
      return null;
    }
    try {
      // A page is at most 65307 bytes, so the last one starts inside this tail.
      final length = min(size, 65536);
      final tail = await _bytes(uri, size - length, length);
      return oggDuration(head, tail, serial);
    } on MetadataThrottled {
      rethrow;
    } catch (_) {
      return null; // The tags are still useful without a duration.
    }
  }
}

/// The packets of the first stream of an Ogg file, read as they are needed.
class _OggStream {
  _OggStream(this.read);
  final Future<Uint8List> Function(int start, int length) read;
  int? serial;
  int _next = 0, _sequence = 0, _pages = 0;

  /// Pieces of packets in this page: where, how long, and whether the packet
  /// ends there.
  var _pieces = <(int, int, bool)>[];
  int _piece = 0, _used = 0;
  bool _full = false;

  /// All a page can hold.
  static const _most = 255 * 255, _whole = 27 + 255 + _most;

  Future<bool> page() async {
    while (++_pages < 1024) {
      final header = await read(_next, 27);
      if (!_startsWith(header, 0, 'OggS')) return false;
      final view = ByteData.sublistView(header);
      final stream = view.getUint32(14, Endian.little);
      final segments = header[26];
      final table = segments == 0
          ? Uint8List(0)
          : await read(_next + 27, segments);
      var at = _next + 27 + segments;
      final pieces = <(int, int, bool)>[];
      var from = at;
      for (final (i, size) in table.indexed) {
        at += size;
        if (size < 255 || i == table.length - 1) {
          pieces.add((from, at - from, size < 255));
          from = at;
        }
      }
      _next = at;
      if (stream != (serial ??= stream)) continue;
      _sequence = view.getUint32(18, Endian.little);
      _full = segments == 255 && at - from == 0 && table.every((s) => s == 255);
      _pieces = pieces;
      _piece = _used = 0;
      if (pieces.isNotEmpty) return true;
    }
    return false;
  }

  /// Bytes left of the packet in this page, or 0.
  int get _left => _piece < _pieces.length ? _pieces[_piece].$2 - _used : 0;
  bool get _ends => _piece < _pieces.length && _pieces[_piece].$3;

  /// The next [length] bytes of the packet. Null when it ends before, unless
  /// [all] is false: then what there is.
  Future<Uint8List?> take(int length, {bool all = true}) async {
    final result = BytesBuilder(copy: false);
    while (result.length < length) {
      final part = min(_left, length - result.length);
      if (part > 0) {
        result.add(await read(_pieces[_piece].$1 + _used, part));
        _used += part;
      } else if (_ends) {
        return all ? null : result.takeBytes();
      } else if (!await page()) {
        return null;
      }
    }
    return result.takeBytes();
  }

  Future<bool> skip(int length) async {
    while (true) {
      final part = min(_left, length);
      _used += part;
      length -= part;
      if (length == 0) return true;
      if (_ends) return false;
      // The pages in the middle of a big packet are all full: only the last
      // one of them is looked at, and its number tells that it is the one.
      final jump = _full ? length ~/ _most : 0;
      if (jump > 2) {
        final at = _next + jump * _whole;
        final header = await read(at, 27);
        if (!_startsWith(header, 0, 'OggS') ||
            ByteData.sublistView(header).getUint32(14, Endian.little) !=
                serial ||
            ByteData.sublistView(header).getUint32(18, Endian.little) !=
                _sequence + 1 + jump) {
          return false;
        }
        _next = at;
        length -= jump * _most;
      }
      if (!await page()) return false;
    }
  }

  /// Goes to the start of the next packet.
  Future<bool> nextPacket() async {
    while (true) {
      final ends = _ends;
      if (_piece < _pieces.length) {
        _piece++;
        _used = 0;
      }
      if (ends) return _piece < _pieces.length || await page();
      if (_piece >= _pieces.length && !await page()) return false;
    }
  }
}

bool _startsWith(Uint8List data, int offset, String magic) {
  if (offset + magic.length > data.length) return false;
  for (var i = 0; i < magic.length; i++) {
    if (data[offset + i] != magic.codeUnitAt(i)) return false;
  }
  return true;
}

/// Samples per second and samples to discard, from the identification packet.
({int rate, int skip})? _oggTimeBase(Uint8List head) {
  final info = ByteData.sublistView(head);
  if (head.length >= 12 && _startsWith(head, 0, 'OpusHead')) {
    // Opus positions always count 48 kHz samples.
    return (rate: 48000, skip: info.getUint16(10, Endian.little));
  }
  if (head.length >= 16 && _startsWith(head, 1, 'vorbis')) {
    final rate = info.getUint32(12, Endian.little);
    return rate > 0 ? (rate: rate, skip: 0) : null;
  }
  return null;
}

/// Playing time from the identification packet and the last bytes of an Ogg
/// Opus or Vorbis file.
Duration? oggDuration(Uint8List head, Uint8List tail, int serial) {
  final base = _oggTimeBase(head);
  if (base == null) return null;
  final view = ByteData.sublistView(tail);
  for (var i = tail.length - 27; i >= 0; i--) {
    if (!_startsWith(tail, i, 'OggS') ||
        tail[i + 4] != 0 ||
        view.getUint32(i + 14, Endian.little) != serial) {
      continue;
    }
    final samples = view.getInt64(i + 6, Endian.little) - base.skip;
    // A day of audio is far beyond any real track.
    if (samples <= 0 || samples > base.rate * 86400) continue;
    return Duration(milliseconds: samples * 1000 ~/ base.rate);
  }
  return null;
}

CloudTags _fromEmbedded(EmbeddedTags tags, {Duration? duration}) => CloudTags(
  title: tags.title,
  artists: tags.artists,
  album: tags.album,
  albumArtists: tags.albumArtists,
  genres: tags.genres,
  year: tags.year,
  trackNumber: tags.trackNumber,
  discNumber: tags.discNumber,
  duration: duration ?? tags.duration,
  cover: tags.cover,
  albumId: tags.albumId,
  edition: tags.edition,
);

/// An Ogg file read before durations were supported is read once more.
bool cloudDurationMissing(String name, Duration duration) =>
    duration == Duration.zero &&
    RegExp(r'\.(ogg|opus)$', caseSensitive: false).hasMatch(name);

CloudTags _parseTagData(
  ({Uint8List data, bool mp3, bool id3v1, Duration? duration}) input,
) {
  final temporary = Directory.systemTemp.createTempSync('music-time-tags-');
  try {
    final file = File('${temporary.path}/tags')..writeAsBytesSync(input.data);
    final reader = file.openSync();
    try {
      if (input.mp3) {
        final tags = input.id3v1
            ? ID3v1Parser().parse(reader)
            : ID3v2Parser(fetchImage: true).parse(reader);
        return CloudTags(
          title: tags.songName?.trim() ?? '',
          artists: _names([tags.leadPerformer ?? '']),
          album: tags.album?.trim() ?? '',
          albumArtists: _names([tags.bandOrOrchestra ?? '']),
          genres: _names(tags.genres),
          year: _positive(
            tags.year ??
                int.tryParse(
                  (tags.customMetadata['TDRC'] ?? '').split('-').first,
                ),
          ),
          trackNumber: _positive(tags.trackNumber),
          discNumber:
              _positive(tags.discNumber) ?? metadataPosition(tags.partOfSet),
          duration: input.duration ?? tags.duration,
          cover: embeddedArtwork(tags.pictures),
        );
      }
      final tags = FlacParser(fetchImage: true).parse(reader);
      return CloudTags(
        title: tags.title.firstOrNull?.trim() ?? '',
        artists: _names(tags.artist),
        album: tags.album.firstOrNull?.trim() ?? '',
        albumArtists: _names(tags.albumArtist),
        genres: _names(tags.genres),
        year: _positive(tags.date.firstOrNull?.year),
        trackNumber: _positive(tags.trackNumber.firstOrNull),
        discNumber:
            _positive(tags.discNumber) ??
            metadataPosition(tags.unknowns['DISC']),
        duration: tags.duration,
        cover: embeddedArtwork(tags.pictures),
        albumId: tags.unknowns['MUSICBRAINZ_ALBUMID'] ?? '',
        edition: tags.unknowns['EDITION'] ?? '',
      );
    } finally {
      reader.closeSync();
    }
  } finally {
    temporary.deleteSync(recursive: true);
  }
}

List<String> _names(List<String> values) =>
    values.map((v) => v.trim()).where((v) => v.isNotEmpty).toSet().toList();
int? _positive(int? value) => value != null && value > 0 ? value : null;

bool _validFlacBlock(int type, Uint8List body) {
  if (type == 0) return body.length == 34;
  var position = type == 6 ? 4 : 0;
  int number(Endian endian) {
    if (position + 4 > body.length) {
      throw const FormatException('Bloco incompleto');
    }
    final value = ByteData.sublistView(body).getUint32(position, endian);
    position += 4;
    return value;
  }

  void skip(int length) {
    if (position + length > body.length) {
      throw const FormatException('Bloco incompleto');
    }
    position += length;
  }

  try {
    if (type == 4) {
      skip(number(Endian.little));
      final count = number(Endian.little);
      if (count > 4096) return false;
      for (var i = 0; i < count; i++) {
        skip(number(Endian.little));
      }
    } else if (type == 6) {
      skip(number(Endian.big));
      skip(number(Endian.big));
      skip(16);
      final length = number(Endian.big);
      if (length > maxArtworkBytes) return false;
      skip(length);
    }
    return position == body.length;
  } on FormatException {
    return false;
  }
}

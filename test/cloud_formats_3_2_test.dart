import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/library/cloud_metadata.dart';
import 'package:music_time/library/local_metadata.dart';
import 'package:music_time/sources/sync_throttle.dart';

import 'cloud_metadata_test.dart' show number, rangeResponse;

List<int> atom(String name, List<int> body) => [
  ...number(body.length + 8),
  ...latin1.encode(name),
  ...body,
];

List<int> item(String name, List<int> value, [int type = 1]) =>
    atom(name, atom('data', [...number(type), ...number(0), ...value]));

Uint8List m4aFixture(Uint8List image) {
  final movieHeader = Uint8List(100);
  ByteData.sublistView(movieHeader)
    ..setUint32(12, 1000)
    ..setUint32(16, 183000);
  final tags = [
    ...item('©nam', utf8.encode('Canção M4A')),
    ...item('©ART', utf8.encode('Artista')),
    ...item('©alb', utf8.encode('Álbum')),
    ...item('aART', utf8.encode('Grupo')),
    ...item('©day', utf8.encode('2021-05-01')),
    ...item('trkn', [0, 0, 0, 7, 0, 10, 0, 0], 0),
    ...item('disk', [0, 0, 0, 2, 0, 2], 0),
    ...item('covr', image, 14),
  ];
  return Uint8List.fromList([
    ...atom('ftyp', [...ascii.encode('M4A '), ...number(0)]),
    ...atom('mdat', Uint8List(400000)),
    ...atom('moov', [
      ...atom('mvhd', movieHeader),
      ...atom('udta', atom('meta', [...number(0), ...atom('ilst', tags)])),
    ]),
  ]);
}

/// Ogg pages with at most `limit` segments, so large packets span pages.
List<int> oggPages(List<List<int>> packets, {int limit = 100}) {
  final result = <int>[];
  for (final packet in packets) {
    final segments = [
      for (var i = 0; i < packet.length ~/ 255; i++) 255,
      packet.length % 255,
    ];
    var offset = 0;
    for (var start = 0; start < segments.length; start += limit) {
      final table = segments.skip(start).take(limit).toList();
      final size = table.fold<int>(0, (a, b) => a + b);
      result.addAll([
        ...ascii.encode('OggS'),
        ...List.filled(10, 0),
        ...number(7, Endian.little),
        ...List.filled(8, 0),
        table.length,
        ...table,
        ...packet.sublist(offset, offset + size),
      ]);
      offset += size;
    }
  }
  return result;
}

void main() {
  test('Opus duration comes from the last page, without the pre-skip', () {
    final head = Uint8List(19)..setAll(0, ascii.encode('OpusHead'));
    ByteData.sublistView(head).setUint16(10, 312, Endian.little);
    final page = Uint8List(27)..setAll(0, ascii.encode('OggS'));
    ByteData.sublistView(page)
      ..setInt64(6, 48000 * 200 + 312, Endian.little)
      ..setUint32(14, 7, Endian.little);
    final tail = Uint8List.fromList([...List.filled(500, 1), ...page]);
    expect(oggDuration(head, tail, 7), const Duration(seconds: 200));
    expect(oggDuration(head, tail, 8), isNull);
    expect(oggDuration(Uint8List(19), tail, 7), isNull);
    expect(cloudDurationMissing('a.opus', Duration.zero), isTrue);
    expect(cloudDurationMissing('a.mp3', Duration.zero), isFalse);
  });

  Future<CloudTags?> read(
    Uint8List file,
    String name, {
    void Function(CloudMetadataReader)? after,
  }) async {
    final client = MockClient((r) async => rangeResponse(r, file));
    addTearDown(client.close);
    final reader = CloudMetadataReader(client);
    final tags = await reader.read(
      Uri.parse('https://content.test/audio'),
      name,
      fileSize: file.length,
    );
    after?.call(reader);
    return tags;
  }

  test('M4A com moov no final não baixa o áudio', () async {
    final image = await File('assets/branding/icon.png').readAsBytes();
    final file = m4aFixture(image);
    final tags = await read(
      file,
      'song.m4a',
      after: (reader) {
        expect(reader.requests, lessThanOrEqualTo(3));
        expect(reader.received, lessThan(file.length - 200000));
      },
    );
    expect(tags!.title, 'Canção M4A');
    expect(tags.artists, ['Artista']);
    expect(tags.album, 'Álbum');
    expect(tags.albumArtists, ['Grupo']);
    expect(tags.year, 2021);
    expect(tags.trackNumber, 7);
    expect(tags.discNumber, 2);
    expect(tags.duration, const Duration(seconds: 183));
    expect(tags.cover, image);
  });

  for (final codec in ['OpusTags', '\u0003vorbis']) {
    test('Ogg lê comentários e capa em várias páginas: $codec', () async {
      final image = await File('assets/branding/icon.png').readAsBytes();
      final picture = base64.encode([
        ...number(3),
        ...number(9),
        ...ascii.encode('image/png'),
        ...number(0),
        ...List.filled(16, 0),
        ...number(image.length),
        ...image,
      ]);
      final comments = [
        'TITLE=Faixa Ogg',
        'artist=Um',
        'ARTIST=Dois',
        'ALBUM=Disco',
        'DATE=1998',
        'TRACKNUMBER=3/9',
        'METADATA_BLOCK_PICTURE=$picture',
      ];
      final packet = [
        ...latin1.encode(codec),
        ...number(0, Endian.little),
        ...number(comments.length, Endian.little),
        for (final comment in comments) ...[
          ...number(utf8.encode(comment).length, Endian.little),
          ...utf8.encode(comment),
        ],
      ];
      final file = Uint8List.fromList([
        ...oggPages([List.filled(19, 1), packet]),
        ...Uint8List(300000),
      ]);
      final tags = await read(
        file,
        'song.opus',
        after: (reader) => expect(reader.requests, 1),
      );
      expect(tags!.title, 'Faixa Ogg');
      expect(tags.artists, ['Um', 'Dois']);
      expect(tags.album, 'Disco');
      expect(tags.year, 1998);
      expect(tags.trackNumber, 3);
      expect(tags.cover, image);
    });
  }

  test('a picture of 13 MB does not take the tags along', () async {
    // As opusenc writes it: full pages, one after the other, numbered.
    List<int> pages(List<int> packet, int first) {
      final result = BytesBuilder();
      var sequence = first;
      final segments = [
        ...List.filled(packet.length ~/ 255, 255),
        packet.length % 255,
      ];
      var offset = 0;
      for (var start = 0; start < segments.length; start += 255) {
        final table = segments.skip(start).take(255).toList();
        final size = table.fold<int>(0, (a, b) => a + b);
        result
          ..add(ascii.encode('OggS'))
          ..add(List.filled(10, 0))
          ..add(number(7, Endian.little))
          ..add(number(sequence++, Endian.little))
          ..add(number(0))
          ..addByte(table.length)
          ..add(table)
          ..add(Uint8List.sublistView(
            packet as Uint8List,
            offset,
            offset + size,
          ));
        offset += size;
      }
      return result.takeBytes();
    }

    final packet = BytesBuilder()
      ..add(ascii.encode('OpusTags'))
      ..add(number(0, Endian.little))
      ..add(number(4, Endian.little));
    for (final comment in [
      utf8.encode('TITLE=Lembrei'),
      utf8.encode('ARTIST=João'),
      Uint8List.fromList([
        ...ascii.encode('METADATA_BLOCK_PICTURE='),
        ...Uint8List(13500000)..fillRange(0, 13500000, 65),
      ]),
      utf8.encode('genre=Forró'),
    ]) {
      packet
        ..add(number(comment.length, Endian.little))
        ..add(comment);
    }
    final file = Uint8List.fromList([
      ...pages(Uint8List.fromList(List.filled(19, 1)), 0),
      ...pages(packet.takeBytes(), 1),
      ...Uint8List(200000),
    ]);
    final tags = await read(
      file,
      'song.opus',
      after: (reader) => expect(reader.received, lessThan(1000000)),
    );
    expect(tags!.title, 'Lembrei');
    expect(tags.artists, ['João']);
    expect(tags.genres, ['Forró']);
    expect(tags.cover, isNull);
  });

  test('conteúdo inválido não vira metadados', () async {
    expect(await read(Uint8List(4096), 'song.m4a'), isNull);
    expect(await read(Uint8List(4096), 'song.ogg'), isNull);
    expect(await read(Uint8List(4096), 'song.wav'), isNull);
  });

  test('429 do servidor de conteúdo informa a pausa pedida', () async {
    final client = MockClient(
      (_) async => http.Response('', 429, headers: {'retry-after': '12'}),
    );
    addTearDown(client.close);
    await expectLater(
      CloudMetadataReader(client)
          .read(Uri.parse('https://content.test/audio'), 'song.mp3'),
      throwsA(
        isA<MetadataThrottled>().having(
          (e) => e.retryAfter,
          'retryAfter',
          const Duration(seconds: 12),
        ),
      ),
    );
  });

  test('a pausa reduz o paralelismo e ele se recupera', () async {
    final throttle = SyncThrottle();
    expect(throttle.workers, 6);
    throttle.pause(const Duration(milliseconds: 20));
    throttle.pause(const Duration(milliseconds: 20));
    expect(throttle.workers, 4);
    final clock = Stopwatch()..start();
    await throttle.ready();
    expect(clock.elapsedMilliseconds, greaterThanOrEqualTo(15));
    throttle.batchDone();
    expect(throttle.workers, 4);
    throttle.batchDone();
    expect(throttle.workers, 5);
  });

  test('arquivo local sem mudança não é lido novamente', () async {
    final folder = await Directory.systemTemp.createTemp('music-time-same-');
    addTearDown(() => folder.delete(recursive: true));
    final file = await File('${folder.path}/song.mp3').writeAsBytes([1, 2, 3]);
    List<Track> sync(Map<String, Track> previous) => readLocalSyncTracks({
      'paths': [file.path],
      'previous': previous,
    });
    final stat = file.statSync();
    final known = Track(
      id: file.path,
      localPath: file.path,
      title: 'Conhecida',
      artist: 'Banda',
      revision: '${stat.size}:${stat.modified.microsecondsSinceEpoch}',
    );
    expect(sync({file.path: known}).single.title, 'Conhecida');
    await file.writeAsBytes([1, 2, 3, 4]);
    expect(sync({file.path: known}).single.title, isNot(''));
  });
}

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../domain/track.dart';
import '../persistence/library_store.dart';
import 'listening_dates.dart';
import 'play_history.dart' show samePlaySeconds;
import 'scrobble_match.dart';

/// A play of this app, ready for the file. Without a [title] or an [artist]
/// it cannot go.
typedef _Play = ({
  int at,
  String title,
  String artist,
  String album,
  int duration,
});

/// A file inside the zip, already packed.
typedef ZipPart = ({String name, int crc, int size, Uint8List packed});

/// The plays for ListenBrainz and how many there are; [told] are in the
/// account already, and [nameless] have no artist or title.
typedef BrainzExport = ({
  List<ZipPart> parts,
  int plays,
  int told,
  int nameless,
});

/// ListenBrainz takes nothing from before this.
const _oldest = 1033430400;

/// What played in this app, in the format of the files that ListenBrainz
/// itself gives and takes back: a zip with a file for each month, one play a
/// line. With [onlyMissing], without what the account of [user] has.
///
/// Goes year by year, each one away from the interface.
Future<BrainzExport> brainzExport(
  LibraryStore store,
  List<Track> library, {
  required String user,
  required bool onlyMissing,
  DaySpan? days,
}) async {
  final byId = {for (final track in library) track.id: track};
  final edge = (await store.database.rawQuery(
    'SELECT MIN(started_at) AS first,MAX(started_at) AS last FROM history',
  )).single;
  final empty = (parts: <ZipPart>[], plays: 0, told: 0, nameless: 0);
  if (edge['first'] == null) return empty;
  final from = days?.from.toUtc();
  // The last day goes until it ends.
  final until = days == null
      ? null
      : DateTime(days.to.year, days.to.month, days.to.day + 1).toUtc();
  final first = DateTime.parse(edge['first'] as String).toUtc().year;
  final last = DateTime.parse(edge['last'] as String).toUtc().year;
  final parts = <ZipPart>[];
  var plays = 0, told = 0, nameless = 0;
  for (var year = first; year <= last; year++) {
    DateTime later(DateTime a, DateTime? b) => b != null && b.isAfter(a) ? b : a;
    DateTime sooner(DateTime a, DateTime? b) =>
        b != null && b.isBefore(a) ? b : a;
    final start = later(DateTime.utc(year), from);
    final end = sooner(DateTime.utc(year + 1), until);
    if (!start.isBefore(end)) continue;
    final rows = await store.database.rawQuery(
      'SELECT track_id,started_at FROM history WHERE started_at>=? AND started_at<? ORDER BY started_at',
      [start.toIso8601String(), end.toIso8601String()],
    );
    if (rows.isEmpty) continue;
    final mine = <_Play>[
      for (final row in rows)
        if (byId[row['track_id']] case final track)
          (
            at:
                DateTime.parse(
                  row['started_at'] as String,
                ).millisecondsSinceEpoch ~/
                1000,
            title: track?.title.trim() ?? '',
            artist: track?.artist.trim() ?? '',
            album: track?.album.trim() ?? '',
            duration: track?.duration.inMilliseconds ?? 0,
          ),
    ];
    final account = <(int, String, String)>[
      if (onlyMissing)
        for (final row in await store.database.rawQuery(
          "SELECT at,title,mapped_title FROM scrobble_archive WHERE source='listenbrainz' AND user=? AND at>=? AND at<=?",
          [
            user.toLowerCase(),
            start.millisecondsSinceEpoch ~/ 1000 - samePlaySeconds,
            end.millisecondsSinceEpoch ~/ 1000 + samePlaySeconds,
          ],
        ))
          (
            row['at'] as int,
            row['title'] as String,
            row['mapped_title'] as String,
          ),
    ];
    final done = await compute(_pack, (mine, account));
    parts.addAll(done.parts);
    plays += done.plays;
    told += done.told;
    nameless += done.nameless;
  }
  return (parts: parts, plays: plays, told: told, nameless: nameless);
}

/// Whether the plays of the account were ever read, to know what is missing.
Future<bool> brainzKnown(LibraryStore store, String user) async {
  if (user.isEmpty) return false;
  try {
    return (await store.database.rawQuery(
      "SELECT 1 FROM scrobble_archive WHERE source='listenbrainz' AND user=? LIMIT 1",
      [user.toLowerCase()],
    )).isNotEmpty;
  } catch (_) {
    return false; // The table is only there after the first read.
  }
}

BrainzExport _pack((List<_Play>, List<(int, String, String)>) work) {
  final (mine, account) = work;
  final kept = <int, List<(int, String, String)>>{};
  for (final (at, title, mapped) in account) {
    kept.putIfAbsent(at ~/ samePlaySeconds, () => []).add((
      at,
      looseTitle(title).base,
      mapped.isEmpty ? '' : looseTitle(mapped).base,
    ));
  }
  bool known(_Play play) {
    String? base;
    final slot = play.at ~/ samePlaySeconds;
    for (var i = slot - 1; i <= slot + 1; i++) {
      for (final (at, title, mapped) in kept[i] ?? const <(int, String, String)>[]) {
        // What the app itself sent has the very same second.
        if (at == play.at) return true;
        if ((at - play.at).abs() > samePlaySeconds) continue;
        base ??= looseTitle(play.title).base;
        if (base == title || base == mapped) return true;
      }
    }
    return false;
  }

  var told = 0, nameless = 0, plays = 0;
  final months = <(int, int), StringBuffer>{};
  int? before;
  for (final play in mine) {
    if (play.title.isEmpty || play.artist.isEmpty || play.at < _oldest) {
      nameless++;
      continue;
    }
    if (account.isNotEmpty && known(play)) {
      told++;
      continue;
    }
    if (play.at == before) continue; // The same play, written twice.
    before = play.at;
    plays++;
    final day = DateTime.fromMillisecondsSinceEpoch(
      play.at * 1000,
      isUtc: true,
    );
    (months[(day.year, day.month)] ??= StringBuffer()).writeln(
      jsonEncode({
        'listened_at': play.at,
        'track_metadata': {
          'artist_name': play.artist,
          'track_name': play.title,
          if (play.album.isNotEmpty) 'release_name': play.album,
          'additional_info': {
            'submission_client': 'Music Time',
            'media_player': 'Music Time',
            if (play.duration > 0) 'duration_ms': play.duration,
          },
        },
      }),
    );
  }
  return (
    parts: [
      for (final MapEntry(:key, :value) in months.entries)
        zipPart('listens/${key.$1}/${key.$2}.jsonl', utf8.encode('$value')),
    ],
    plays: plays,
    told: told,
    nameless: nameless,
  );
}

final _crcTable = Uint32List.fromList([
  for (var n = 0; n < 256; n++)
    () {
      var c = n;
      for (var k = 0; k < 8; k++) {
        c = c & 1 == 1 ? 0xedb88320 ^ (c >> 1) : c >> 1;
      }
      return c;
    }(),
]);

ZipPart zipPart(String name, List<int> bytes) {
  var crc = 0xffffffff;
  for (final byte in bytes) {
    crc = _crcTable[(crc ^ byte) & 0xff] ^ (crc >> 8);
  }
  return (
    name: name,
    crc: crc ^ 0xffffffff,
    size: bytes.length,
    packed: Uint8List.fromList(ZLibEncoder(raw: true).convert(bytes)),
  );
}

/// The parts in one zip file.
Uint8List zipOf(List<ZipPart> parts, DateTime now) {
  final time = now.hour << 11 | now.minute << 5 | now.second ~/ 2;
  final day =
      (math.max(now.year, 1980) - 1980) << 9 | now.month << 5 | now.day;
  final out = BytesBuilder(copy: false);
  final list = BytesBuilder(copy: false);
  Uint8List head(List<(int, int)> values) {
    final bytes = ByteData(values.fold(0, (sum, v) => sum + v.$2));
    var at = 0;
    for (final (value, size) in values) {
      size == 2
          ? bytes.setUint16(at, value, Endian.little)
          : bytes.setUint32(at, value, Endian.little);
      at += size;
    }
    return bytes.buffer.asUint8List();
  }

  for (final part in parts) {
    final name = utf8.encode(part.name);
    final at = out.length;
    final about = [
      (0x0800, 2), // Names in UTF-8.
      (8, 2),
      (time, 2),
      (day, 2),
      (part.crc, 4),
      (part.packed.length, 4),
      (part.size, 4),
      (name.length, 2),
      (0, 2),
    ];
    out
      ..add(head([(0x04034b50, 4), (20, 2), ...about]))
      ..add(name)
      ..add(part.packed);
    list
      ..add(
        head([
          (0x02014b50, 4),
          (20, 2),
          (20, 2),
          ...about,
          (0, 2),
          (0, 2),
          (0, 2),
          (0, 4),
          (at, 4),
        ]),
      )
      ..add(name);
  }
  final start = out.length, index = list.takeBytes();
  out
    ..add(index)
    ..add(
      head([
        (0x06054b50, 4),
        (0, 2),
        (0, 2),
        (parts.length, 2),
        (parts.length, 2),
        (index.length, 4),
        (start, 4),
        (0, 2),
      ]),
    );
  return out.takeBytes();
}

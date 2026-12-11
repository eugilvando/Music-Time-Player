import '../domain/track.dart';
import 'catalog.dart';
import 'cloud_metadata.dart';

class LibraryHealth {
  const LibraryHealth({
    required this.total,
    required this.untagged,
    required this.noArtwork,
    required this.duplicates,
    required this.unread,
    required this.noDuration,
  });
  final int total;

  /// Tracks without a known title, artist or album.
  final List<Track> untagged;
  final List<Track> noArtwork;

  /// Groups with the same title and artist and nearly the same duration. They
  /// may be different recordings, so they are only listed for review.
  final List<List<Track>> duplicates;

  /// OneDrive files whose tags could not be read in the last synchronization.
  final List<Track> unread;
  final List<Track> noDuration;
}

const _durationTolerance = Duration(seconds: 3);

LibraryHealth libraryHealth(List<Track> catalog) {
  final tracks = catalog
      .where((t) => !t.libraryHidden && t.available)
      .toList();
  final named = <String, List<Track>>{};
  for (final track in tracks.where((t) => t.hasScrobbleMetadata)) {
    final key =
        '${searchKey(track.title.trim())}\n${searchKey(track.artist.trim())}';
    (named[key] ??= []).add(track);
  }
  final duplicates = <List<Track>>[];
  for (final group in named.values.where((g) => g.length > 1)) {
    group.sort((a, b) => a.duration.compareTo(b.duration));
    var cluster = [group.first];
    for (final track in group.skip(1)) {
      if (track.duration - cluster.first.duration <= _durationTolerance) {
        cluster.add(track);
      } else {
        if (cluster.length > 1) duplicates.add(cluster);
        cluster = [track];
      }
    }
    if (cluster.length > 1) duplicates.add(cluster);
  }
  duplicates.sort(
    (a, b) => searchKey(a.first.title).compareTo(searchKey(b.first.title)),
  );
  return LibraryHealth(
    total: tracks.length,
    untagged: tracks
        .where((t) => !t.hasScrobbleMetadata || t.album.trim().isEmpty)
        .toList(),
    noArtwork: tracks.where((t) => !t.hasArtwork).toList(),
    duplicates: duplicates,
    unread: tracks
        .where(
          (t) =>
              t.provider == 'onedrive' &&
              t.cloudTagsVersion == 0 &&
              cloudTagsReadable(t.fileName),
        )
        .toList(),
    noDuration: tracks.where((t) => t.duration == Duration.zero).toList(),
  );
}

/// A cell that spreadsheets read as text, never as a formula.
String _cell(Object? value) {
  var text = '${value ?? ''}';
  if (text.isNotEmpty && '=+-@\t\r'.contains(text[0])) text = "'$text";
  return '"${text.replaceAll('"', '""')}"';
}

/// The catalog as CSV, with a byte order mark so that Excel reads the accents.
String libraryCsv((List<Track>, bool) request) {
  final (tracks, english) = request;
  final header = english
      ? [
          'Title',
          'Artist',
          'Album',
          'Album artist',
          'Genre',
          'Year',
          'Disc',
          'Track',
          'Duration (s)',
          'Format',
          'Source',
          'File',
          'Has artwork',
          'Hidden',
        ]
      : [
          'Título',
          'Artista',
          'Álbum',
          'Artista do álbum',
          'Gênero',
          'Ano',
          'Disco',
          'Faixa',
          'Duração (s)',
          'Formato',
          'Fonte',
          'Arquivo',
          'Tem capa',
          'Oculta',
        ];
  String yes(bool value) => value
      ? (english ? 'yes' : 'sim')
      : (english ? 'no' : 'não');
  final lines = [
    header.map(_cell).join(','),
    for (final t in tracks)
      [
        t.title,
        t.artist,
        t.album,
        t.albumArtist,
        t.genreNames.join('; '),
        t.year,
        t.discNumber,
        t.trackNumber,
        t.duration > Duration.zero ? t.duration.inSeconds : null,
        t.format,
        t.provider,
        t.sourceFilePath,
        yes(t.hasArtwork),
        yes(t.libraryHidden),
      ].map(_cell).join(','),
  ];
  return '﻿${lines.join('\r\n')}\r\n';
}

import 'dart:io';
import 'dart:typed_data';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:path/path.dart' as path;

import '../domain/track.dart';
import 'artwork.dart';
import 'file_availability.dart';

int? metadataPosition(Object? value) {
  if (value is int) return value > 0 ? value : null;
  final match = RegExp(r'^\s*(\d+)\s*(?:/\s*\d+\s*)?$')
      .firstMatch(value?.toString() ?? '');
  final number = match == null ? null : int.tryParse(match[1]!);
  return number != null && number > 0 ? number : null;
}

String _trackAlbumFolder(Track track) =>
    track.localPath != null ? path.dirname(track.localPath!) : track.sourcePath;

int? discFolderNumber(String folder) {
  final name = folder.replaceAll('\\', '/').split('/').last;
  final match = RegExp(
    r'^(?:cd|disc|disk|disco)[ _.\-]*0*([1-9]\d{0,2})$',
    caseSensitive: false,
  ).firstMatch(name);
  return match == null ? null : int.tryParse(match[1]!);
}

int? effectiveDiscNumber(Track track) =>
    metadataPosition(track.discNumber) ??
    discFolderNumber(_trackAlbumFolder(track));

int compareAlbumTracks(Track a, Track b) {
  final disc = (effectiveDiscNumber(a) ?? 0x7fffffff).compareTo(
    effectiveDiscNumber(b) ?? 0x7fffffff,
  );
  if (disc != 0) return disc;
  final number = (metadataPosition(a.trackNumber) ?? 0x7fffffff).compareTo(
    metadataPosition(b.trackNumber) ?? 0x7fffffff,
  );
  if (number != 0) return number;
  final title = a.title.toLowerCase().compareTo(b.title.toLowerCase());
  return title != 0 ? title : a.id.compareTo(b.id);
}

Set<String> albumFavoriteAliases(Track track) => {
  'album:${albumKey(track)}',
  'album:${albumKey(track, combineDiscs: false)}',
  'album:${legacyAlbumKey(track)}',
  if (track.albumId.isNotEmpty) 'album:id:${track.albumId}',
};

Set<String> canonicalAlbumFavorites(
  List<Track> tracks,
  Set<String> favorites,
) {
  final maybe = albumFavoriteGuess(favorites);
  return maybe == null
      ? {}
      : {
          for (final track in tracks)
            if (maybe(track) &&
                albumFavoriteAliases(track).any(favorites.contains))
              'album:${albumKey(track)}',
        };
}

/// A cheap question before the keys of an album, that take long for a whole
/// library: false for the songs that are surely of no favorite album. Null
/// when there is none.
bool Function(Track)? albumFavoriteGuess(Set<String> favorites) {
  // Every key without an id starts with the title.
  final titles = {
    for (final key in favorites)
      if (key.startsWith('album:')) key.substring(6).split('|').first,
  };
  return titles.isEmpty
      ? null
      : (track) =>
            track.albumId.isNotEmpty ||
            track.album.trim().isEmpty ||
            titles.contains(track.album.trim().toLowerCase().split('|').first);
}

Uint8List? folderArtwork(String value) {
  for (final name in [
    'cover.jpg',
    'folder.jpg',
    'front.jpg',
    'cover.png',
    'folder.png',
    'front.png',
  ]) {
    final file = File(path.join(path.dirname(value), name));
    try {
      if (!fileHasLocalData(file) || file.lengthSync() > maxArtworkBytes) {
        continue;
      }
      final bytes = validatedArtwork(file.readAsBytesSync());
      if (bytes != null) return bytes;
    } catch (_) {
      /* Optional artwork must not break metadata indexing. */
    }
  }
  return null;
}

Uint8List? embeddedArtwork(List<Picture> pictures) {
  for (final picture in [
    ...pictures.where((p) => p.pictureType == PictureType.coverFront),
    ...pictures.where((p) => p.pictureType != PictureType.coverFront),
  ]) {
    final bytes = validatedArtwork(picture.bytes);
    if (bytes != null) return bytes;
  }
  return null;
}

List<Track> readLocalSyncTracks(Map<String, Object> arguments) {
  final failed = <String>{};
  final previous = arguments['previous'] as Map<String, Track>;
  final unchanged = <String, Track>{};
  final revisions = <String, String>{};
  final changed = <String>[];
  final paths = arguments['paths'] as List<String>;
  for (final value in paths) {
    final stat = File(value).statSync();
    final revision = '${stat.size}:${stat.modified.microsecondsSinceEpoch}';
    revisions[value] = revision;
    final old = previous[value];
    // Same size and date: the tags are not read again. A file without artwork
    // is read again only when its folder now offers one.
    if (old != null &&
        old.revision == revision &&
        (old.cover != null || folderArtwork(value) == null)) {
      unchanged[value] = old;
    } else {
      changed.add(value);
    }
  }
  final read = {
    for (final t in readLocalTracks(changed, onFailure: failed.add))
      t.id: failed.contains(t.id) && previous.containsKey(t.id)
          ? previous[t.id]!.withCover(t.cover ?? previous[t.id]!.cover)
          : failed.contains(t.id)
          ? t
          : t.withRevision(revisions[t.id]!),
  };
  return [for (final value in paths) unchanged[value] ?? read[value]!];
}

List<Track> readLocalTracks(
  List<String> paths, {
  void Function(String)? onFailure,
}) => paths.map((value) {
  final fallback = path.basenameWithoutExtension(value);
  if (value.toLowerCase().endsWith('.aac')) return readAacTrack(value);
  try {
    final metadata = readMetadata(File(value), getImage: true);
    VorbisMetadata? vorbis;
    Mp3Metadata? mp3;
    try {
      final raw = readAllMetadata(File(value), getImage: false);
      if (raw is VorbisMetadata) vorbis = raw;
      if (raw is Mp3Metadata) mp3 = raw;
    } catch (_) {
      /* Preserve common tags even if advanced parsing fails. */
    }
    final title = metadata.title?.trim();
    final artist = (mp3 == null ? metadata.artist : mp3.leadPerformer)?.trim();
    return Track(
      id: value,
      localPath: value,
      title: title == null || title.isEmpty ? fallback : title,
      artist: artist == null || artist.isEmpty
          ? 'Artista desconhecido'
          : artist,
      album: metadata.album?.trim() ?? '',
      albumArtist: (mp3?.bandOrOrchestra ?? metadata.albumArtist)?.trim() ?? '',
      genre: metadata.genres.join('; '),
      genres: metadata.genres,
      artists: vorbis?.artist ?? const [],
      albumArtists: vorbis?.albumArtist ?? const [],
      albumId: vorbis?.unknowns['MUSICBRAINZ_ALBUMID'] ?? '',
      edition: vorbis?.unknowns['EDITION'] ?? '',
      format: path.extension(value).replaceFirst('.', '').toUpperCase(),
      year: metadata.year != null && metadata.year!.year > 0
          ? metadata.year!.year
          : null,
      trackNumber: metadata.trackNumber,
      discNumber:
          metadataPosition(metadata.discNumber) ??
          metadataPosition(mp3?.partOfSet) ??
          metadataPosition(vorbis?.unknowns['DISC']),
      duration: metadata.duration ?? Duration.zero,
      cover: embeddedArtwork(metadata.pictures) ?? folderArtwork(value),
    );
  } catch (_) {
    onFailure?.call(value);
    return Track(
      id: value,
      localPath: value,
      title: fallback,
      artist: 'Artista desconhecido',
      format: path.extension(value).replaceFirst('.', '').toUpperCase(),
      cover: folderArtwork(value),
    );
  }
}).toList();

/// How long an AAC file without a container is. Nothing in it says so: each
/// frame holds 1024 samples and gives its own size. Null when it is not one.
Duration? aacDuration(Uint8List bytes) {
  const rates = [
    96000, 88200, 64000, 48000, 44100, 32000, 24000, //
    22050, 16000, 12000, 11025, 8000, 7350,
  ];
  var at = 0;
  // Tags in front of the music.
  if (bytes.length > 10 &&
      bytes[0] == 0x49 &&
      bytes[1] == 0x44 &&
      bytes[2] == 0x33) {
    at =
        10 +
        (bytes[6] & 0x7f) * 0x200000 +
        (bytes[7] & 0x7f) * 0x4000 +
        (bytes[8] & 0x7f) * 0x80 +
        (bytes[9] & 0x7f);
  }
  var micros = 0.0, frames = 0;
  while (at + 7 <= bytes.length) {
    if (bytes[at] != 0xff || bytes[at + 1] & 0xf6 != 0xf0) break;
    final rate = (bytes[at + 2] >> 2) & 0xf;
    final size =
        (bytes[at + 3] & 3) << 11 | bytes[at + 4] << 3 | bytes[at + 5] >> 5;
    if (rate >= rates.length || size < 7) break;
    micros += (1 + (bytes[at + 6] & 3)) * 1024e6 / rates[rate];
    frames++;
    at += size;
  }
  return frames < 2 ? null : Duration(microseconds: micros.round());
}

/// An AAC file rarely has tags: the name of the file and of its folder say
/// what it is, such as "03 - Artist - Song".
Track readAacTrack(String value) {
  final name = path.basenameWithoutExtension(value).trim();
  final parts = name.split(RegExp(r'\s+[-–]\s+'));
  final number = parts.length > 1 && RegExp(r'^\d{1,3}$').hasMatch(parts.first)
      ? int.parse(parts.removeAt(0))
      : null;
  Duration? duration;
  try {
    duration = aacDuration(File(value).readAsBytesSync());
  } catch (_) {
    /* The player says it when the song plays. */
  }
  final folder = path.basename(path.dirname(value)).trim();
  return Track(
    id: value,
    localPath: value,
    title: parts.length > 1 ? parts.skip(1).join(' - ') : parts.single,
    artist: parts.length > 1 ? parts.first : 'Artista desconhecido',
    album: folder.length > 1 && !folder.endsWith(':') ? folder : '',
    trackNumber: number,
    format: 'AAC',
    duration: duration ?? Duration.zero,
    cover: folderArtwork(value),
  );
}

String legacyAlbumKey(Track track) {
  if (track.album.trim().isEmpty) {
    return 'sem-album:${path.dirname(track.localPath ?? track.id)}';
  }
  final artist = track.albumArtist.isEmpty ? track.artist : track.albumArtist;
  return '${track.album.trim().toLowerCase()}|${artist.trim().toLowerCase()}|${track.year ?? ''}';
}

String albumKey(Track track, {bool combineDiscs = true}) {
  if (track.albumId.isNotEmpty) {
    return 'id:${track.albumId}${track.edition.isEmpty ? '' : '|edition:${track.edition.trim().toLowerCase()}'}';
  }
  var folder = _trackAlbumFolder(track);
  final disc = discFolderNumber(folder);
  if (combineDiscs &&
      track.album.trim().isNotEmpty &&
      disc != null &&
      disc == effectiveDiscNumber(track)) {
    folder = track.localPath != null
        ? path.dirname(folder)
        : folder.contains('\\')
        ? path.windows.dirname(folder)
        : path.posix.dirname(folder);
  }
  return '${legacyAlbumKey(track)}|${track.edition}|${track.provider}|${track.account}|$folder';
}

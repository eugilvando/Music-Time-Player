import 'dart:typed_data';

class Track {
  const Track({
    required this.id,
    required this.title,
    required this.artist,
    this.album = '',
    this.sourcePath = '',
    this.fileName = '',
    this.cloudTagsVersion = 0,
    this.cloudCoverEmbedded = false,
    this.revision = '',
    this.available = true,
    this.libraryHidden = false,
    this.albumArtist = '',
    this.genre = '',
    this.year,
    this.trackNumber,
    this.discNumber,
    this.cover,
    this.duration = Duration.zero,
    this.localPath,
    this.driveId,
    this.itemId,
    this.artists = const [],
    this.albumArtists = const [],
    this.genres = const [],
    this.albumId = '',
    this.edition = '',
    this.sourceProvider = '',
    this.sourceAccount = '',
    this.format = '',
    this.addedAt,
    this.coverAvailable = false,
  });
  final String id, title, artist, album;
  final Duration duration;
  final String albumArtist, genre, sourcePath, revision, fileName;
  final bool available, libraryHidden;
  final int? year, trackNumber, discNumber;
  final Uint8List? cover;
  final String? localPath, driveId, itemId;
  final List<String> artists, albumArtists, genres;
  final String albumId, edition, sourceProvider, sourceAccount, format;
  final DateTime? addedAt;
  final bool coverAvailable;
  final int cloudTagsVersion;
  final bool cloudCoverEmbedded;
  String get sourceFilePath {
    if (provider == 'local') {
      return localPath ?? sourcePath;
    }
    if (fileName.isEmpty) return sourcePath;
    final folder = sourcePath
        .replaceAll(r'\', '/')
        .replaceFirst(RegExp(r'/+$'), '');
    return '$folder/$fileName';
  }

  bool get hasArtwork => cover != null || coverAvailable;
  Track withRevision(String value) => _copy(cover, coverAvailable, value);
  Track withCover(Uint8List? value) => _copy(value, value != null, revision);
  Track _copy(Uint8List? picture, bool pictured, String version) => Track(
    id: id,
    title: title,
    artist: artist,
    album: album,
    sourcePath: sourcePath,
    fileName: fileName,
    cloudTagsVersion: cloudTagsVersion,
    cloudCoverEmbedded: cloudCoverEmbedded,
    revision: version,
    available: available,
    libraryHidden: libraryHidden,
    albumArtist: albumArtist,
    genre: genre,
    year: year,
    trackNumber: trackNumber,
    discNumber: discNumber,
    cover: picture,
    duration: duration,
    localPath: localPath,
    driveId: driveId,
    itemId: itemId,
    artists: artists,
    albumArtists: albumArtists,
    genres: genres,
    albumId: albumId,
    edition: edition,
    sourceProvider: sourceProvider,
    sourceAccount: sourceAccount,
    format: format,
    addedAt: addedAt,
    coverAvailable: pictured,
  );
  List<String> get artistNames => separateArtistNames(
    artists.isEmpty ? [artist] : artists,
    whole: ownAlbumArtists,
  );

  /// Album artists written in the file; empty when it has none.
  List<String> get ownAlbumArtists {
    final written = albumArtists.where((n) => n.trim().isNotEmpty);
    return written.isEmpty && albumArtist.trim().isEmpty
        ? const []
        : separateAlbumArtists(written.isEmpty ? [albumArtist] : written);
  }

  List<String> get albumArtistNames {
    final own = ownAlbumArtists;
    return own.isEmpty ? artistNames : own;
  }

  /// The artist that stands for this track across the app: the album artist
  /// or, without one, the track's own. In a compilation the track shows who
  /// performs it.
  List<String> get mainArtists {
    final own = ownAlbumArtists;
    return own.isEmpty || isCompilationArtist(own) ? artistNames : own;
  }

  String get mainArtist {
    final own = ownAlbumArtists;
    if (own.isNotEmpty && !isCompilationArtist(own)) return own.join('; ');
    // Without an album artist the text stays as the file has it.
    return artists.isEmpty ? artist : artistNames.join('; ');
  }

  /// Everyone who is credited: the artist of the album and who performs.
  Iterable<String> get creditedArtists => {...mainArtists, ...artistNames};

  /// Who takes part in the track besides its main artist.
  List<String> get guestNames {
    final own = ownAlbumArtists;
    if (own.isEmpty || isCompilationArtist(own)) return const [];
    final known = {
      for (final name in own) ...[
        name.toLowerCase(),
        // The members of a duo are not guests of the duo.
        for (final part in name.split(_duoSeparator)) part.trim().toLowerCase(),
      ],
    };
    return [
      for (final name in artistNames)
        if (name.isNotEmpty && !known.contains(name.toLowerCase())) name,
    ];
  }

  /// Genres separated by comma or semicolon count as separate genres.
  List<String> get genreNames {
    final seen = <String>{};
    return [
      for (final raw in genres.isEmpty ? [genre] : genres)
        for (final part in raw.split(RegExp(r'[;,]')))
          if (part.trim().isNotEmpty && seen.add(part.trim().toLowerCase()))
            part.trim(),
    ];
  }
  String get provider => sourceProvider.isNotEmpty
      ? sourceProvider
      : localPath != null
      ? 'local'
      : 'onedrive';
  String get account =>
      sourceAccount.isNotEmpty ? sourceAccount : driveId ?? 'Este computador';
  bool get hasScrobbleMetadata =>
      title.trim().isNotEmpty &&
      artist.trim().isNotEmpty &&
      !{
        'artista desconhecido',
        'unknown artist',
      }.contains(artist.trim().toLowerCase());
}

/// Names credited to a track. "&" is part of a name ("Sol & Mar" is one
/// artist). Names in [whole] are kept even when they contain a separator:
/// "Earth, Wind & Fire" is not split when the album is credited to it.
List<String> separateArtistNames(
  Iterable<String> values, {
  List<String> whole = const [],
}) {
  final seen = <String>{};
  final result = <String>[];
  void add(String value) {
    final name = value.trim();
    if (name.isNotEmpty && seen.add(name.toLowerCase())) result.add(name);
  }

  for (final value in values) {
    var rest = value;
    for (final name in whole) {
      if (rest.length < name.length ||
          rest.substring(0, name.length).toLowerCase() != name.toLowerCase()) {
        continue;
      }
      final after = rest.substring(name.length);
      final separator = _artistSeparator.matchAsPrefix(after);
      if (after.trim().isNotEmpty && separator == null) continue;
      add(name);
      rest = separator == null ? '' : after.substring(separator.end);
    }
    rest.split(_artistSeparator).forEach(add);
  }
  return result.isEmpty ? [''] : result;
}

/// Album artists: only ";" and "feat." separate them.
List<String> separateAlbumArtists(Iterable<String> values) {
  final seen = <String>{};
  return [
    for (final value in values)
      for (final part in value.split(_albumArtistSeparator))
        if (part.trim().isNotEmpty && seen.add(part.trim().toLowerCase()))
          part.trim(),
  ];
}

const _compilations = {
  'various artists',
  'various',
  'varios artistas',
  'v\u00e1rios artistas',
  'varios',
  'v\u00e1rios',
  'va',
  'v.a.',
  'v/a',
};

/// "Various artists" credits the album, not who performs each song.
bool isCompilationArtist(List<String> names) =>
    names.length == 1 && _compilations.contains(names.single.toLowerCase());

const _featuring = r'\b(?:feat|ft)(?:\.(?=\s|$)|(?=\s|$))';
final _artistSeparator = RegExp(
  '\\s*(?:[;,:]|$_featuring)\\s*',
  caseSensitive: false,
);
final _albumArtistSeparator = RegExp(
  '\\s*(?:;|$_featuring)\\s*',
  caseSensitive: false,
);
final _duoSeparator = RegExp(r'\s*[&,+]\s*|\s+(?:e|and|y)\s+');

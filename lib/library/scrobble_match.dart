import '../domain/track.dart';
import '../infrastructure/lastfm.dart';
import '../persistence/scrobble_archive.dart';
import 'catalog.dart';
import 'library_desk.dart';

final _brackets = RegExp(r'\s*[\(\[\{]([^\)\]\}]*)[\)\]\}]');
final _featuring = RegExp(
  r'\s+(?:feat|ft|featuring)\b\.?.*$|\s+part\.\s*(?=\D).*$|\s+participacao especial\b.*$',
);
final _symbols = RegExp(r'[^\p{L}\p{N}]+', unicode: true);
final _year = RegExp(r'^\d+$');

/// Words that name an edition of the same recording.
const _editions = {
  'remaster', 'remastered', 'remasterizado', 'remasterizada', 'remasterizacao',
  'remasterised', 'deluxe', 'bonus', 'track', 'faixa', 'mono', 'stereo',
  'estereo', 'edit', 'version', 'versao', 'single', 'album', 'original',
  'explicit', 'clean', 'anniversary', 'edition', 'edicao', 'digital', 'audio',
  'official', 'oficial', 'radio', 'expanded', 'hd', 'th', 'aniversario', //
};

/// Words that name another recording of the song.
const _recordings = {
  'live': 'live',
  'vivo': 'live',
  'acoustic': 'acoustic',
  'acustico': 'acoustic',
  'acustica': 'acoustic',
  'unplugged': 'acoustic',
  'remix': 'remix',
  'instrumental': 'instrumental',
  'demo': 'demo',
  'karaoke': 'karaoke',
};

/// A title without editions and guests, and what kind of recording it is.
typedef LooseTitle = ({String base, String kind});

String _words(String value) =>
    value.replaceAll('&', ' and ').replaceAll(_symbols, ' ').trim();

LooseTitle looseTitle(String title) {
  final key = matchKey(title);
  final kinds = <String>{};

  /// Whether the text only describes the recording or the edition.
  bool describes(String text) {
    final plain = _words(text);
    if (plain.isEmpty) return true;
    if (RegExp(r'^(feat|ft|featuring|with|com|part)\b').hasMatch(plain)) {
      return true;
    }
    final words = plain.split(' ');
    final found = {
      for (final word in words)
        if (_recordings[word] case final kind?) kind,
    };
    if (found.isNotEmpty) {
      kinds.addAll(found);
      // "(DJ X Remix)" names one remix among several.
      if (found.contains('remix')) kinds.add(plain);
      return true;
    }
    return words.any(_editions.contains) &&
        words.every((w) => _editions.contains(w) || _year.hasMatch(w));
  }

  var base = key.replaceAllMapped(
    _brackets,
    (m) => describes(m[1]!) ? '' : m[0]!,
  );
  while (true) {
    final dash = base.lastIndexOf(' - ');
    if (dash <= 0 || !describes(base.substring(dash + 3))) break;
    base = base.substring(0, dash);
  }
  base = _words(base.replaceFirst(_featuring, ''));
  if (base.isEmpty) base = _words(key);
  return (base: base, kind: (kinds.toList()..sort()).join('|'));
}

final _artistSeparators = RegExp(
  r'\s*[;/,&+•·]\s*|\s+(?:feat|ft|featuring|with|com|and|e|y|x|vs)\b\.?\s+',
);

/// Every name in an artist field, without articles, spaces and punctuation.
Set<String> artistKeys(Iterable<String> names) {
  String plain(String value) {
    final text = value.trim().replaceFirst(RegExp(r'^the\s+'), '');
    final result = text.replaceAll(_symbols, '');
    // Names made only of symbols keep them.
    return result.isEmpty ? text : result;
  }

  return {
    for (final name in names)
      for (final part in [
        matchKey(name),
        ...matchKey(name).split(_artistSeparators),
      ])
        if (part.trim().length > 1) plain(part),
  }..remove('');
}

/// The matcher of a library, made once for each copy of it.
LibraryMatcher matcherOf(CatalogIndex index) =>
    _matchers[index] ??= LibraryMatcher(index.tracks);
final _matchers = Expando<LibraryMatcher>();

/// Finds plays reported by other players in the library. The exact name wins;
/// after it come titles without edition notes ("Remastered 2011", "feat. X"),
/// artists listed in another way, the names recognized by the service, and
/// finally the same title in the same album. Another recording of the song
/// (live, acoustic, remix) only counts when the album or the duration agrees.
class LibraryMatcher {
  LibraryMatcher(this.tracks);
  final List<Track> tracks;

  static String _exact(String artist, String title) =>
      '${matchKey(artist)}\u0000${matchKey(title)}';

  late final Map<String, List<Track>> _names = () {
    final result = <String, List<Track>>{};
    for (final track in tracks) {
      for (final artist in {...track.artistNames, track.artist}) {
        result.putIfAbsent(_exact(artist, track.title), () => []).add(track);
      }
    }
    return result;
  }();

  late final Map<String, List<(Track, String)>> _titles = () {
    final result = <String, List<(Track, String)>>{};
    for (final track in tracks) {
      final title = looseTitle(track.title);
      result.putIfAbsent(title.base, () => []).add((track, title.kind));
    }
    return result;
  }();

  final _artists = <String, Set<String>>{};
  Set<String> _artistsOf(Track track) => _artists.putIfAbsent(
    track.id,
    () => artistKeys([
      ...track.artistNames,
      ...track.albumArtistNames,
      track.artist,
    ]),
  );

  /// Every recording of a song: the same title, whatever its edition, by one
  /// of [artists].
  List<Track> recordings(String title, Iterable<String> artists) {
    final names = artistKeys(artists);
    return [
      for (final (track, _) in _titles[looseTitle(title).base] ?? const <(Track, String)>[])
        if (_artistsOf(track).any(names.contains)) track,
    ];
  }

  static bool _sameAlbum(Track track, LastFmTrack play) =>
      play.album.trim().isNotEmpty &&
      track.album.trim().isNotEmpty &&
      (matchKey(track.album) == matchKey(play.album) ||
          looseTitle(track.album).base == looseTitle(play.album).base);

  static bool _sameLength(Track track, LastFmTrack play) =>
      play is Scrobble &&
      play.duration > Duration.zero &&
      track.duration > Duration.zero &&
      (track.duration - play.duration).inMilliseconds.abs() <= 2500;

  List<Track> _narrow(List<Track> found, LastFmTrack play) {
    var result = {for (final t in found) t.id: t}.values.toList();
    for (final test in [_sameAlbum, _sameLength]) {
      if (result.length < 2) return result;
      final kept = result.where((t) => test(t, play)).toList();
      if (kept.isNotEmpty) result = kept;
    }
    if (result.length < 2) return result;
    // Copies with the same length are the same recording: use the oldest one.
    final lengths = result.map((t) => t.duration.inMilliseconds).toList()
      ..sort();
    if (lengths.first <= 0 || lengths.last - lengths.first > 2500) {
      return result;
    }
    result.sort((a, b) {
      final year = (a.year ?? 9999).compareTo(b.year ?? 9999);
      return year != 0 ? year : a.id.compareTo(b.id);
    });
    return [result.first];
  }

  List<Track> _loose(String title, String artist, LastFmTrack play) {
    final wanted = looseTitle(title);
    final found = _titles[wanted.base];
    if (found == null) return const [];
    final names = artistKeys([artist]);
    final byArtist = [
      for (final entry in found)
        if (_artistsOf(entry.$1).any(names.contains)) entry,
    ];
    final same = [
      for (final (track, kind) in byArtist)
        if (kind == wanted.kind) track,
    ];
    if (same.isNotEmpty) return _narrow(same, play);
    final near = [
      for (final (track, _) in byArtist)
        if (_sameAlbum(track, play) || _sameLength(track, play)) track,
    ];
    if (near.isNotEmpty) return _narrow(near, play);
    return _narrow([
      for (final (track, kind) in found)
        if (kind == wanted.kind && _sameAlbum(track, play)) track,
    ], play);
  }

  /// Library tracks for a play. More than one means the choice is uncertain.
  List<Track> find(LastFmTrack play) {
    final exact = _names[_exact(play.artist, play.title)];
    if (exact != null) return _narrow(exact, play);
    var found = _loose(play.title, play.artist, play);
    if (found.isNotEmpty) return found;
    // Files without tags are often sent as "Artist - Title".
    final dash = play.title.indexOf(' - ');
    if (dash > 0 &&
        artistKeys([
          play.title.substring(0, dash),
        ]).any(artistKeys([play.artist]).contains)) {
      found = _loose(play.title.substring(dash + 3), play.artist, play);
      if (found.isNotEmpty) return found;
    }
    if (play is Scrobble &&
        (play.mappedTitle.isNotEmpty || play.mappedArtist.isNotEmpty)) {
      final title = play.mappedTitle.isEmpty ? play.title : play.mappedTitle;
      final artist = play.mappedArtist.isEmpty
          ? play.artist
          : play.mappedArtist;
      return _loose(title, artist, play);
    }
    return const [];
  }
}

typedef LibraryName = (String, String, String, String);

String _playKey(LastFmTrack play) =>
    '${play.artist}\u0000${play.title}\u0000${play.album}\u0000${play is Scrobble ? play.duration.inSeconds : 0}';

LibraryName? _libraryName(LibraryMatcher matcher, LastFmTrack play) {
  final found = matcher.find(play);
  if (found.isEmpty) return null;
  final track = found.first;
  final sent = matchKey(play.artist);
  return (
    track.title,
    track.artistNames.firstWhere(
      (name) => matchKey(name) == sent,
      orElse: () => track.artistNames.first,
    ),
    // Copies in several albums: trust the album that was reported.
    found.length > 1 && play.album.trim().isNotEmpty ? play.album : track.album,
    track.mainArtist,
  );
}

List<LibraryName?> _libraryNames(CatalogIndex index, List<LastFmTrack> plays) =>
    [for (final play in plays) _libraryName(matcherOf(index), play)];

List<LastFmTrack> _renamed(
  List<LastFmTrack> plays,
  LibraryName? Function(LastFmTrack play) nameOf,
) => [
  for (final play in plays)
    if (nameOf(play) case (
      final title,
      final artist,
      final album,
      final credit,
    ))
      LastFmTrack(title, artist, album, play.playedAt, credit: credit)
    else
      play,
];

/// Plays under the names used in the library, so variations of a title count
/// as one song. What is not in the library keeps the names it came with.
List<LastFmTrack> playsWithLibraryNames(
  (List<LastFmTrack>, List<Track>) input,
) {
  final matcher = LibraryMatcher(input.$2);
  final known = <String, LibraryName?>{};
  return _renamed(
    input.$1,
    (play) =>
        known.putIfAbsent(_playKey(play), () => _libraryName(matcher, play)),
  );
}

/// The same away from the interface: only one play of each name goes there.
Future<List<LastFmTrack>> namedByLibrary(
  List<LastFmTrack> plays,
  List<Track> library, {
  LibraryDesk? desk,
}) async {
  final wanted = <String, LastFmTrack>{};
  final keys = [for (final play in plays) _playKey(play)];
  for (final (i, key) in keys.indexed) {
    wanted.putIfAbsent(key, () => plays[i]);
  }
  final names = <String, LibraryName?>{};
  final order = wanted.keys.toList(), own = List.of(library);
  const part = 1500;
  for (var i = 0; i < order.length; i += part) {
    final these = order.skip(i).take(part).toList();
    final found = await (desk ?? LibraryDesk.shared).askTracks(
      own,
      _libraryNames,
      [for (final key in these) wanted[key]!],
    );
    for (final (n, key) in these.indexed) {
      names[key] = found[n];
    }
  }
  var at = 0;
  return _renamed(plays, (_) => names[keys[at++]]);
}

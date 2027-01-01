import '../domain/track.dart';
import 'catalog.dart';
import 'scrobble_match.dart';

/// A song asked about: of the library ([id]) or only known by its name.
typedef SongQuestion = ({String? id, String title, List<String> artists});

/// Another recording of a song. [kind] is empty for the studio, null when
/// neither the title nor the album says what it is.
typedef SongVersion = ({String id, String? kind});

/// Names of albums that are, all of them, one kind of recording.
final _albumKinds = <String, RegExp>{
  'live': RegExp(
    r'\b(ao vivo|en vivo|live (at|in|from|on|aus)|in concert|em concerto|bootleg)\b|^live$',
  ),
  'acoustic': RegExp(r'\b(unplugged|acustico|acoustic|mtv acustico)\b'),
  'remix': RegExp(r'\b(remixes|remixed|remix album)\b'),
  'karaoke': RegExp(r'\bkaraoke\b'),
};
final _maybe = RegExp(r'\b(live|vivo|concert|sessions?|tour|festival|demos?|remix)\b');

/// What kind of recording a song is, by its title and then by its album.
/// "acoustic|live" is both.
String? recordingKind(String title, String album) {
  final own = looseTitle(title).kind.split('|').where(_known.contains);
  if (own.isNotEmpty) return own.first;
  final name = matchKey(album);
  for (final MapEntry(:key, :value) in _albumKinds.entries) {
    if (value.hasMatch(name)) return key;
  }
  final said = looseTitle(album).kind.split('|').where(_known.contains);
  if (said.isNotEmpty) return said.first;
  return _maybe.hasMatch(name) ? null : '';
}

const _known = ['acoustic', 'demo', 'instrumental', 'karaoke', 'live', 'remix'];

/// The other recordings of each song, the studio first. Runs away from the
/// interface.
List<List<SongVersion>> versionsOf(
  CatalogIndex index,
  List<SongQuestion> songs,
) {
  final matcher = matcherOf(index);
  return [
    for (final song in songs)
      () {
        final found = [
          for (final track in matcher.recordings(song.title, song.artists))
            if (track.id != song.id && !track.libraryHidden) track,
        ];
        final kinds = {
          for (final t in found) t.id: recordingKind(t.title, t.album),
        };
        int place(Track t) => switch (kinds[t.id]) {
          '' => 0,
          null => 2,
          _ => 1,
        };
        found.sort((a, b) {
          final kind = place(a).compareTo(place(b));
          if (kind != 0) return kind;
          // The first edition before the ones that came after it.
          final year = (a.year ?? 9999).compareTo(
            b.year ?? 9999,
          );
          return year != 0 ? year : a.album.compareTo(b.album);
        });
        return [for (final t in found) (id: t.id, kind: kinds[t.id])];
      }(),
  ];
}

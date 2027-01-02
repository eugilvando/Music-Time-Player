import 'dart:typed_data';

import '../domain/track.dart';
import '../persistence/ready_lists.dart';
import 'catalog.dart';

/// Who is in each song, in places of the library. Separating the names of a
/// whole library takes a while, and the page of an artist needs them: it is
/// done once, away from the interface (5.2.5).
typedef ArtistPlaces = ({
  /// The name as the library writes it, by [artistNameKey].
  Map<String, String> names,

  /// Songs with the name in them or in their album, by [matchKey].
  Map<String, Uint32List> credited,

  /// Songs where the artist performs, by [searchKey].
  Map<String, Uint32List> performed,
});

ArtistPlaces artistPlaces(CatalogIndex index, Object? _) {
  final names = <String, String>{};
  final credited = <String, List<int>>{}, performed = <String, List<int>>{};
  // The same names come many times.
  final keys = <String, (String, String, String)>{};
  for (final (place, track) in index.tracks.indexed) {
    final own = track.artistNames;
    final there = <String>{}, sings = <String>{};
    for (final (i, name) in [...own, ...track.albumArtistNames].indexed) {
      final (plain, match, search) = keys[name] ??= (
        artistNameKey(name),
        matchKey(name),
        searchKey(name),
      );
      names[plain] = name;
      if (there.add(match)) (credited[match] ??= []).add(place);
      if (i < own.length && sings.add(search)) {
        (performed[search] ??= []).add(place);
      }
    }
  }
  return (
    names: names,
    credited: credited.map((k, v) => MapEntry(k, Uint32List.fromList(v))),
    performed: performed.map((k, v) => MapEntry(k, Uint32List.fromList(v))),
  );
}

Map<String, Object?> artistsKept(ArtistPlaces places) {
  Map<String, Object?> songs(Map<String, Uint32List> found) => groupsKept([
    for (final MapEntry(:key, :value) in found.entries) (key, '', value),
  ]);
  return {
    'names': places.names,
    'credited': songs(places.credited),
    'performed': songs(places.performed),
  };
}

ArtistPlaces artistsFrom(Map<String, dynamic> kept) {
  Map<String, Uint32List> songs(Object? found) => {
    for (final (name, _, places) in groupsFrom(found)) name: places,
  };
  return (
    names: (kept['names'] as Map).cast<String, String>(),
    credited: songs(kept['credited']),
    performed: songs(kept['performed']),
  );
}

class ArtistBook {
  ArtistBook(this.tracks, this._places);
  final List<Track> tracks;
  final ArtistPlaces _places;

  /// [name] as the library writes it.
  String written(String name) => _places.names[artistNameKey(name)] ?? name;

  Iterable<Track> credited(String name) => _at(_places.credited[matchKey(name)]);
  Iterable<Track> performed(String name) =>
      _at(_places.performed[searchKey(name)]);

  Iterable<Track> _at(Uint32List? places) => places == null
      ? const []
      : [
          for (final place in places)
            if (place < tracks.length) tracks[place],
        ];
}

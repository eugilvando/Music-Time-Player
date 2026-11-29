import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/library/smart_playlist.dart';
import 'package:music_time/persistence/app_data.dart';

void main() {
  final now = DateTime(2026, 6, 1);
  final tracks = [
    const Track(
      id: 'rock',
      title: 'Um',
      artist: 'Banda',
      genre: 'Rock',
      year: 1994,
    ),
    Track(
      id: 'jazz',
      title: 'Dois',
      artist: 'Trio',
      genre: 'Jazz',
      year: 2020,
      addedAt: DateTime(2026, 5, 30),
    ),
    const Track(
      id: 'hidden',
      title: 'Três',
      artist: 'Banda',
      genre: 'Rock',
      libraryHidden: true,
    ),
  ];
  List<String> ids(SmartPlaylist playlist) => playlist
      .evaluate(
        tracks: tracks,
        favorites: {'jazz'},
        stats: {
          'rock': {'play_count': 5, 'last_played': '2026-05-31T10:00:00'},
        },
        now: now,
      )
      .map((t) => t.id)
      .toList();
  SmartPlaylist list(List<SmartRule> rules, {bool all = true}) =>
      SmartPlaylist(id: '1', name: 'Lista', rules: rules, matchAll: all);

  test('rules combine with and or', () {
    const rock = SmartRule(SmartField.genre, SmartOp.equals, 'rock');
    const recent = SmartRule(SmartField.year, SmartOp.greater, '2000');
    expect(ids(list([rock, recent])), isEmpty);
    expect(ids(list([rock, recent], all: false)), ['rock', 'jazz']);
  });

  test('flags, counts and dates', () {
    expect(ids(list([const SmartRule(SmartField.favorite, SmartOp.yes)])), [
      'jazz',
    ]);
    expect(
      ids(list([const SmartRule(SmartField.plays, SmartOp.greater, '4')])),
      ['rock'],
    );
    expect(
      ids(list([const SmartRule(SmartField.added, SmartOp.within, '7')])),
      ['jazz'],
    );
    expect(
      ids(list([const SmartRule(SmartField.played, SmartOp.notWithin, '7')])),
      ['jazz'],
    );
  });

  test('an unfinished rule never selects the whole library', () {
    expect(
      ids(list([const SmartRule(SmartField.artist, SmartOp.contains)])),
      isEmpty,
    );
  });

  test('saved lists survive a round trip and damaged entries', () {
    final text = SmartPlaylist.encode([
      list([const SmartRule(SmartField.artist, SmartOp.contains, 'ban')]),
    ]);
    expect(ids(SmartPlaylist.decode(text).single), ['rock']);
    expect(
      SmartPlaylist.decode('[{"id":1},${text.substring(1)}').single.name,
      'Lista',
    );
    expect(SmartPlaylist.decode('broken'), isEmpty);
    expect(AppData.preferenceAllowed('collections.smart_playlists'), isTrue);
    expect(
      AppData.validPreferenceType('collections.smart_playlists', text),
      isTrue,
    );
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/library/catalog.dart';
import 'package:music_time/library/discover.dart';
import 'package:music_time/library/home_catalog.dart';
import 'package:music_time/library/library_desk.dart';
import 'package:music_time/library/mix_exclusions.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/presentation/mix_exclusions_panel.dart';

List<Track> songs(int count) => [
  for (var i = 0; i < count; i++)
    Track(
      id: 's$i',
      localPath: 's$i.mp3',
      title: 'Song $i',
      artist: i % 10 == 3 ? 'Artist 3; Artist 4' : 'Artist ${i % 10}',
      artists: i % 10 == 3 ? ['Artist 3', 'Artist 4'] : ['Artist ${i % 10}'],
      albumArtist: 'Artist ${i % 10}',
      album: 'Album ${i % 10}.${i ~/ 50}',
      genre: 'Rock',
      genres: const ['Rock'],
      year: 1990 + i ~/ 50,
    ),
];

void main() {
  late LibraryDesk desk;
  late LibraryStore store;
  late List<Track> library;
  late MixExclusions exclusions;
  setUp(() async {
    desk = LibraryDesk();
    store = await LibraryStore.open(':memory:');
    library = songs(200);
    exclusions = MixExclusions(store, () => library, desk: desk);
  });
  tearDown(() async {
    exclusions.dispose();
    desk.close();
    await store.close();
  });

  test('a song, an album and an artist, and back', () async {
    var told = 0;
    exclusions.addListener(() => told++);
    await exclusions.load();
    expect(exclusions.ids, isEmpty);
    expect(told, 0);
    // Nothing is out: the library was not even copied.
    expect(desk.copies, 0);
    await exclusions.add([MixException.song(library[7])]);
    expect(exclusions.ids, {'s7'});
    await exclusions.add([MixException.album(library[11])]);
    expect(exclusions.ids, {
      's7',
      for (final t in library)
        if (t.album == library[11].album) t.id,
    });
    final album = exclusions.ids;
    await exclusions.add([MixException.artist('artist 4')]);
    expect(exclusions.ids.difference(album), {
      for (final t in library)
        if (t.mainArtists.contains('Artist 4')) t.id,
    });
    // One that only takes part goes on.
    expect(exclusions.out(library[3]), library[3].mainArtists.contains('Artist 4'));
    expect(exclusions.samples[('artist', 'artist 4')]!.mainArtists, contains('Artist 4'));
    expect(told, greaterThanOrEqualTo(3));

    // It is there the next time the app opens.
    final again = MixExclusions(store, () => library, desk: desk);
    addTearDown(again.dispose);
    await again.load();
    expect(again.ids, exclusions.ids);
    expect(again.items, hasLength(3));

    await exclusions.remove(exclusions.items);
    expect(exclusions.ids, isEmpty);
    expect(exclusions.items, isEmpty);
  });

  test('a file that was moved or converted is still out', () async {
    await exclusions.add([MixException.song(library[7])]);
    final old = library[7];
    library = [
      ...library.where((t) => t.id != 's7'),
      Track(
        id: 'other-id',
        localPath: 'elsewhere.flac',
        title: old.title.toUpperCase(),
        artist: old.artist,
        artists: old.artists,
        albumArtist: old.albumArtist,
        album: old.album,
      ),
    ];
    await exclusions.libraryChanged();
    expect(exclusions.ids, {'other-id'});
  });

  test('who asks for an artist that is out gets it', () async {
    await exclusions.add([
      MixException.artist('Artist 5'),
      MixException.song(library[1]),
    ]);
    expect(exclusions.besides(library, 'Artist 5'), {'s1'});
    expect(exclusions.besides(library, 'Artist 6'), exclusions.ids);
  });

  test('mixes, radios and suggestions leave it out; lists do not', () async {
    await exclusions.add([MixException.artist('Artist 5')]);
    final index = CatalogIndex(
      tracks: library,
      favorites: {'s5', 's6'},
      offline: {for (final t in library) t.id},
      stats: {
        for (var i = 0; i < 60; i += 5)
          's$i': {
            'play_count': 90 - i,
            'last_played': DateTime(2026, 1, 1, i).toIso8601String(),
          },
      },
      sources: const {},
      outOfMixes: exclusions.ids,
    );
    final HomeWork work = (
      index: index,
      tracks: library,
      quick: 'all',
      limit: 60,
      lastfm: false,
    );
    for (var round = 0; round < 5; round++) {
      final home = await homeInBackground(
        work,
        homeSectionLabels.keys.toSet(),
        desk: desk,
      );
      for (final MapEntry(:key, :value) in home.mixes.entries) {
        expect(value.where(exclusions.out), isEmpty, reason: key);
      }
      expect(home.mixes['Mix pessoal'], isNotEmpty);
      expect(
        home.collections['discover_artists']!.map((g) => g.name),
        isNot(contains('Artist 5')),
      );
      expect(home.lists['values'], hasLength(library.length));
    }
    final discover = prepareDiscover((
      tracks: library,
      local: const [],
      online: const [],
      favoriteArtists: const {},
      seed: 4,
      now: DateTime(2026, 12, 24),
      weekLocal: const [],
      weekOnline: const [],
    ), out: exclusions.ids);
    expect(discover.total, library.length);
    expect(
      discover.albums.expand((a) => a.tracks).where(exclusions.ids.contains),
      isEmpty,
    );
  });

  testWidgets('the settings list them with the way back', (tester) async {
    final all = exclusions;
    await tester.runAsync(
      () => all.add([
        MixException.song(library[2]),
        MixException.artist('Artist 8'),
      ]),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: MixExclusionsPanel(exclusions: all, artistPhotos: false),
          ),
        ),
      ),
    );
    expect(find.text('Song 2'), findsOneWidget);
    expect(find.text('Artist 8'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byType(OutlinedButton).last);
    for (var i = 0; i < 40 && all.items.length > 1; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
    expect(all.items, hasLength(1));
  });
}

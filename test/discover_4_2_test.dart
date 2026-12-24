import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/library/discover.dart';
import 'package:music_time/library/home_catalog.dart'
    show monthTopMix, overallTopMix;
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/persistence/scrobble_archive.dart';
import 'package:music_time/presentation/discover_page.dart';
import 'package:music_time/settings/app_settings.dart';
import 'package:music_time/settings/sidebar_layout.dart';
import 'package:shared_preferences/shared_preferences.dart';

final now = DateTime(2026, 12, 22, 10);

List<Track> album(
  String name,
  String artist, {
  int year = 1984,
  String genre = 'Rock',
  int songs = 8,
}) => [
  for (var i = 1; i <= songs; i++)
    Track(
      id: '$name:$i',
      title: '$name $i',
      artist: artist,
      albumArtist: artist,
      album: name,
      albumId: name,
      year: year,
      genre: genre,
      trackNumber: i,
      duration: const Duration(minutes: 4),
      localPath: '/music/$name/$i.flac',
      addedAt: DateTime(2024, 3, 1),
    ),
];

PlayedTrack local(String id, {int count = 1, DateTime? at}) => (
  id: id,
  year: (at ?? now).year,
  count: count,
  last: at ?? now.subtract(const Duration(days: 5)),
);

PlayedName online(String title, String artist, String album, int count) => (
  play: Scrobble(title, artist, album, now),
  year: 2026,
  count: count,
  last: now.subtract(const Duration(days: 9)),
);

final library = [
  ...album('Aurora', 'Ana'),
  ...album('Boreal', 'Ana', year: 1991),
  ...album('Calor', 'Ana', year: 1996),
  ...album('Dunas', 'Bento', genre: 'MPB'),
  ...album('Eco', 'Carla', year: 2004, genre: 'MPB'),
  ...album('Farol', 'Davi', year: 2004),
];

DiscoverResult prepared({
  List<PlayedTrack> plays = const [],
  List<PlayedName> scrobbles = const [],
  Set<String> favorites = const {},
  int seed = 7,
  List<PlayedTrack> week = const [],
}) => prepareDiscover((
  tracks: library,
  local: plays,
  online: scrobbles,
  favoriteArtists: favorites,
  seed: seed,
  now: now,
  weekLocal: week,
  weekOnline: const [],
));

void main() {
  test('what other players reported also counts as heard, once', () {
    final data = prepared(
      plays: [local('Aurora:1', count: 3)],
      scrobbles: [
        online('Aurora 1', 'Ana', 'Aurora', 5),
        online('Aurora 2 (Remastered 2011)', 'Ana', 'Aurora', 2),
        online('Outra música', 'Ninguém', '', 9),
      ],
    );
    expect(data.total, 48);
    expect(data.heard, 2);
    expect(data.recentArtists, ['Ana']);
  });

  test('the album of the day was never played and is the same all day', () {
    final plays = [
      for (final track in library.take(24)) local(track.id),
      local('Dunas:1'),
    ];
    final first = prepared(plays: plays), again = prepared(plays: plays);
    expect(first.albums.first.heard, 0);
    expect(first.albums.first.tracks, again.albums.first.tracks);
    // Whole albums, in their order; the heard ones stay out.
    expect(first.albums.first.tracks.map((id) => id.split(':').last), [
      for (var i = 1; i <= 8; i++) '$i',
    ]);
    expect(first.albums, hasLength(3));
    expect(first.fresh.toSet().intersection({for (final p in plays) p.id}), isEmpty);
  });

  test('the map counts each genre and decade', () {
    final data = prepared(plays: [local('Dunas:1'), local('Dunas:2')]);
    final cell = data.cell('MPB', 1980)!;
    expect((cell.total, cell.heard, cell.unheard.length), (8, 2, 6));
    expect(data.decades, [1980, 1990, 2000]);
    expect(data.cell('MPB', 1990), isNull);
  });

  test('loved albums come back after a year without them', () {
    final data = prepared(
      plays: [
        for (var i = 1; i <= 8; i++)
          local('Eco:$i', count: 4, at: DateTime(2024, 5, i)),
        for (var i = 1; i <= 8; i++) local('Farol:$i', count: 9),
      ],
    );
    expect(data.forgotten, hasLength(1));
    expect(data.forgotten.single.tracks.first, 'Eco:1');
    expect((data.forgotten.single.year, data.forgotten.single.yearPlays), (
      2024,
      32,
    ));
  });

  test('a discography is offered when part of it is known', () async {
    final data = prepared(
      plays: [for (var i = 1; i <= 8; i++) local('Aurora:$i')],
      favorites: {'ana'},
    );
    expect(data.discographies.single.artist, 'Ana');
    expect(data.discographies.single.albums.map((a) => a.heard), [8, 0, 0]);
    final near = await nearbyArtists(data, (_) async => ['Eva', 'Bento', 'Ana']);
    expect(near.single.artist.name, 'Bento');
    expect(near.single.like, 'Ana');
  });

  test('albums almost finished and the week in other years', () async {
    final data = prepared(
      plays: [
        for (var i = 1; i <= 6; i++) local('Aurora:$i'),
        for (var i = 1; i <= 8; i++) local('Dunas:$i'),
        local('Eco:1'),
      ],
      week: [
        local('Eco:1', count: 3, at: DateTime(2024, 12, 20)),
        local('Dunas:1', count: 2, at: DateTime(2024, 12, 21)),
        local('Farol:1', count: 5, at: DateTime(2021, 12, 23)),
        local('Boreal:1', at: DateTime(2020, 12, 22)),
      ],
    );
    expect(data.almost.single.tracks.first, 'Aurora:1');
    expect(data.almost.single.unheard, ['Aurora:7', 'Aurora:8']);
    expect(data.sameWeek.map((a) => (a.year, a.tracks.first, a.yearPlays)), [
      (2024, 'Eco:1', 3),
      (2021, 'Farol:1', 5),
    ]);

    final store = await LibraryStore.open(':memory:');
    addTearDown(store.close);
    await store.addTracks(library);
    const minutes = Duration(minutes: 3);
    await store.recordHistory('Eco:1', DateTime(2025, 12, 20, 9), minutes);
    await store.recordHistory('Eco:2', DateTime(2025, 12, 25, 9), minutes);
    await store.recordHistory('Dunas:1', DateTime(2025, 12, 30, 9), minutes);
    await store.recordHistory('Farol:1', now, minutes);
    final (week, _) = await readPlays(store, week: now);
    expect(week.map((p) => p.id).toSet(), {'Eco:1', 'Eco:2'});
  });

  test('the page of the day is kept until the library or the day changes', () async {
    final store = await LibraryStore.open(':memory:');
    addTearDown(store.close);
    await store.addTracks(library);
    await store.recordHistory('Aurora:1', now, const Duration(minutes: 2));
    final data = await loadDiscover(store, library, seed: 1, now: now);
    expect(data.heard, 1);
    final memory = DiscoverMemory(store);
    await memory.save(
      now,
      data.withNearby(await nearbyArtists(data, (_) async => ['Carla'])),
    );
    store.remembered.clear();
    final kept = (await memory.load(now, 48))!;
    expect(kept.toJson(), {
      ...data.toJson(),
      'nearby': kept.toJson()['nearby'],
    });
    expect(kept.nearby.single.artist.name, 'Carla');
    expect(await memory.load(now, 480), isNull);
    expect(await memory.load(now.add(const Duration(days: 1)), 48), isNull);
  });

  test('a menu organized before gets Discover next to the library', () async {
    SharedPreferences.setMockInitialValues({
      'visual.library_3': true,
      'visual.sidebar_items': ['home', 'library'],
    });
    final settings = AppSettings(await SharedPreferences.getInstance());
    addTearDown(settings.dispose);
    await settings.migrateHomeLayout();
    expect(settings.visualList('sidebar_items', sidebarItems), [
      'home',
      'discover',
      'library',
    ]);
    // Hidden by the person, it stays hidden.
    await settings.updateVisual('sidebar_items', ['home']);
    await settings.migrateHomeLayout();
    expect(settings.visualList('sidebar_items', sidebarItems), ['home']);
  });

  testWidgets('the grid of mixes always closes two rows', (tester) async {
    final store = (await tester.runAsync(() => LibraryStore.open(':memory:')))!;
    store.remembered.put('discover', (DiscoverMemory.day(now), prepared()));
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    for (final width in [420.0, 900.0, 1440.0]) {
      for (var amount = 1; amount <= 16; amount++) {
        tester.view.physicalSize = Size(width, 3000);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: DiscoverPage(
                key: ValueKey('$width.$amount'),
                store: store,
                tracks: library,
                revision: 1,
                favoriteArtists: const {},
                similar: (_) async => const [],
                photos: false,
                now: now,
                onPlay: (_, _, _) async {},
                onAlbum: (_) {},
                onArtist: (_) {},
                mixes: ({fresh = false}) async => {
                  for (var i = 0; i < amount; i++)
                    i.isEven ? 'Mix · Genre $i' : 'Rádio da faixa · Song $i':
                        library.take(9).toList(),
                },
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        final next = find.byKey(const ValueKey('discover.made.next'));
        final pages = next.evaluate().isEmpty ? 1 : (amount / 2).ceil();
        for (var page = 0; page < pages; page++) {
          final places = [
            for (var i = 0; i < 7; i++)
              if (find
                      .byKey(ValueKey('discover.made.place.$i'))
                      .evaluate()
                      .isNotEmpty)
                tester.getRect(
                  find.byKey(ValueKey('discover.made.place.$i')),
                ),
          ];
          final all = places.reduce((a, b) => a.expandToInclude(b));
          expect(all.height, closeTo(500, 1), reason: '$width $amount');
          final filled = places.fold(
            0.0,
            (sum, r) => sum + (r.width + 20) * (r.height + 20),
          );
          expect(filled, closeTo((all.width + 20) * (all.height + 20), 5));
          for (final (i, place) in places.indexed) {
            for (final other in places.skip(i + 1)) {
              expect(place.overlaps(other.deflate(1)), isFalse);
            }
          }
          if (pages > 1) {
            await tester.tap(next);
            await tester.pump();
            await tester.pump(const Duration(seconds: 1));
          }
        }
        expect(tester.takeException(), isNull);
      }
    }
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(store.close);
  });

  // Without an album of the day the explored card is alone, and in a wide
  // window it had no height (5.1).
  for (final width in [420.0, 820.0, 1440.0]) {
    for (final (name, songs, plays) in [
      (
        'everything heard',
        library,
        [for (final track in library) local(track.id)],
      ),
      (
        'only loose songs',
        [
          for (var i = 0; i < 6; i++) ...album('Single $i', 'Ana', songs: 1),
        ],
        <PlayedTrack>[],
      ),
    ]) {
      for (final brightness in Brightness.values) {
        testWidgets('Discover opens with $name at $width, ${brightness.name}', (
          tester,
        ) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(width, 1000);
          addTearDown(tester.view.reset);
          final store = (await tester.runAsync(
            () => LibraryStore.open(':memory:'),
          ))!;
          final data = prepareDiscover((
            tracks: songs,
            local: plays,
            online: const [],
            favoriteArtists: const {},
            seed: 7,
            now: now,
            weekLocal: const [],
            weekOnline: const [],
          ));
          expect(data.albums, isEmpty);
          store.remembered.put('discover', (DiscoverMemory.day(now), data));
          await tester.pumpWidget(
            MaterialApp(
              theme: ThemeData(brightness: brightness),
              home: Scaffold(
                body: DiscoverPage(
                  store: store,
                  tracks: songs,
                  revision: 1,
                  favoriteArtists: const {},
                  similar: (_) async => const [],
                  photos: false,
                  now: now,
                  onPlay: (_, _, _) async {},
                  onAlbum: (_) {},
                  onArtist: (_) {},
                  onAction: (_, _) async {},
                  mixes: ({fresh = false}) async => const {},
                  topMix: (_) async => const [],
                  onArtistRadio: (_) {},
                ),
              ),
            ),
          );
          await tester.pump(const Duration(seconds: 1));
          expect(tester.takeException(), isNull);
          final card = find.byKey(const ValueKey('discover.explored'));
          expect(card, findsOneWidget);
          final box = tester.getRect(card);
          expect(box.height, greaterThan(80));
          expect(box.top, lessThan(1000));
          await tester.pumpWidget(const SizedBox());
          await tester.runAsync(store.close);
        });
      }
    }
  }

  for (final width in [420.0, 820.0, 1440.0]) {
    testWidgets('every card of Discover plays or opens something at $width', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 14000);
      addTearDown(tester.view.reset);
      final store = (await tester.runAsync(() => LibraryStore.open(':memory:')))!;
      final data = prepared(
        plays: [
          for (var i = 1; i <= 7; i++) local('Aurora:$i'),
          for (var i = 1; i <= 8; i++)
            local('Eco:$i', count: 4, at: DateTime(2024, 5, i)),
        ],
        week: [local('Farol:1', count: 5, at: DateTime(2021, 12, 23))],
        favorites: {'ana'},
      );
      store.remembered.put('discover', (
        DiscoverMemory.day(now),
        data.withNearby([(artist: data.artists['bento']!, like: 'Ana')]),
      ));
      final played = <(String, int)>[], opened = <String>[];
      final done = <(String, int)>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DiscoverPage(
              store: store,
              tracks: library,
              revision: 1,
              favoriteArtists: const {'ana'},
              similar: (_) async => const [],
              photos: false,
              now: now,
              onPlay: (tracks, index, title) async =>
                  played.add((title, tracks.length)),
              onAlbum: (track) => opened.add(track.album),
              onArtist: (track) => opened.add(track.artist),
              onAction: (action, tracks) async =>
                  done.add((action, tracks.length)),
              mixes: ({fresh = false}) async => {
                'Mix de favoritos': library.take(12).toList(),
                'Rádio da década · 1990s': library.skip(8).take(9).toList(),
                'Artist radio · Ana': const [],
                monthTopMix: const [],
                overallTopMix: const [],
              },
              topMix: (period) async =>
                  period == '1month' ? library.take(3).toList() : const [],
              onArtistRadio: opened.add,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
      Future<void> tap(String key) async {
        // A filter may be scrolled sideways in a narrow window.
        await tester.ensureVisible(find.byKey(ValueKey(key)));
        await tester.pump();
        await tester.tap(find.byKey(ValueKey(key)));
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
        expect(tester.takeException(), isNull);
      }

      expect(find.text('31%'), findsOneWidget);
      // The map closes the page.
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('discover.map'))).dy,
        greaterThan(
          tester
              .getTopLeft(
                find.byKey(const ValueKey('discover.discography.play')),
              )
              .dy,
        ),
      );
      String title() => tester
          .widget<Text>(
            find.descendant(
              of: find.byKey(const ValueKey('discover.hero.title')),
              matching: find.byType(Text),
            ),
          )
          .data!;
      final first = title();
      await tap('discover.hero.play');
      expect(played.single, (first, 8));
      await tap('discover.hero.draw');
      expect(title(), isNot(first));

      await tap('discover.decade');
      expect(played.last.$1, startsWith('Anos'));
      expect(find.text('?'), findsOneWidget);
      await tap('discover.blind');
      expect(played.last, ('Disco às cegas', 8));
      expect(find.text('?'), findsNothing);
      await tap('discover.blind');
      expect(opened, hasLength(1));
      await tap('discover.hour');
      expect(played.last.$1, 'Uma hora inédita');

      await tap('discover.disc.MPB.1980');
      expect(
        find.text('MPB, anos 80: 100% ainda por ouvir'),
        findsOneWidget,
      );
      await tap('discover.map.play');
      expect(played.last, ('MPB · Anos 80', 8));

      await tap('discover.made.Mix de favoritos');
      expect(played.last, ('Mix de favoritos', 12));
      await tap('discover.made.filter.radios');
      expect(
        find.byKey(const ValueKey('discover.made.Mix de favoritos')),
        findsNothing,
      );
      await tap('discover.made.Rádio da década · 1990s');
      expect(played.last, ('Rádio da década · 1990s', 9));
      await tap('discover.made.Artist radio · Ana');
      expect(opened.last, 'Ana');
      await tap('discover.made.filter.lastfm');
      await tap('discover.made.$monthTopMix');
      expect(played.last.$2, 3);
      expect(
        find.byKey(const ValueKey('discover.made.$overallTopMix')),
        findsNothing,
      );
      await tap('discover.almost.Aurora');
      expect(opened.last, 'Aurora');
      await tap('discover.week.2021');
      expect(opened.last, 'Farol');

      await tap('discover.artist.Bento');
      expect(opened.last, 'Bento');
      await tap('discover.forgotten.0');
      expect(opened.last, 'Eco');
      await tap('discover.discography.play');
      expect(played.last, ('Ana', 16));
      // The same songs, without playing them now.
      await tap('discover.discography.queue');
      expect(done.last, ('queue', 16));
      final playing = played.length;
      for (final (card, song) in [
        ('discover.almost.Aurora', 'almost'),
        ('discover.artist.Bento', 'artist'),
        ('discover.forgotten.0', 'album'),
      ]) {
        final target = find.byKey(ValueKey(card));
        await tester.ensureVisible(target);
        await tester.pump();
        await tester.tap(target, buttons: kSecondaryButton);
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        final before = done.length;
        await tester.tap(find.byType(PopupMenuItem<String>).first);
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
        expect(done.length, before + 1, reason: song);
        expect(done.last.$1, 'queue');
      }
      expect(played.length, playing);
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(store.close);
    });
  }
}

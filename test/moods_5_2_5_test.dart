import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/application/mood_mixes.dart';
import 'package:music_time/application/playlist_workshop.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/infrastructure/lastfm.dart';
import 'package:music_time/library/artist_similarity.dart';
import 'package:music_time/library/catalog.dart';
import 'package:music_time/library/insight_artist_templates.dart';
import 'package:music_time/library/library_desk.dart';
import 'package:music_time/library/moment_moods.dart';
import 'package:music_time/library/mood_playlist.dart';
import 'package:music_time/library/playlist_maker.dart' show songKey;
import 'package:music_time/library/song_versions.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/presentation/home_mix_picker.dart';
import 'package:music_time/presentation/made_for_you.dart';
import 'package:music_time/settings/app_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:music_time/presentation/ui_language.dart';

Future<LastFmClient> noApi() async => throw StateError('offline');

Track song(String id, String genre, {String? title, String album = 'A', int? year}) =>
    Track(
      id: id,
      localPath: '$id.mp3',
      title: title ?? 'Song $id',
      artist: 'Artist ${id.hashCode % 9}',
      album: album,
      genres: [genre],
      year: year,
      duration: const Duration(minutes: 3),
    );

void main() {
  final now = DateTime(2027, 1, 1, 12);
  final library = [
    for (var i = 0; i < 40; i++) song('bossa$i', 'Bossa Nova'),
    for (var i = 0; i < 40; i++) song('metal$i', 'Heavy Metal'),
    for (var i = 0; i < 4; i++) song('punk$i', 'Punk'),
  ];

  test('an hour of each mood, others each time the app opens', () async {
    final store = await LibraryStore.open(':memory:');
    final desk = LibraryDesk();
    await store.addTracks(library);
    final workshop = PlaylistWorkshop(
      store: store,
      library: () => library,
      favorites: () => const {},
      templates: InsightArtistTemplates(store, noApi),
      similarity: ArtistSimilarity(store, noApi),
      offline: () => true,
      unusable: () async => {'bossa0'},
      desk: desk,
    );
    const seed = 7;
    final found = await workshop.moments(seed: seed);
    expect(found.map((m) => m.mood), moods.keys);
    final calm = found.first;
    expect(calm.fits, 39);
    expect(calm.ids, hasLength(20));
    expect(calm.ids, isNot(contains('bossa0')));
    expect(calm.ids.every((id) => id.startsWith('bossa')), isTrue);
    // The same seed brings the same songs.
    expect((await workshop.moments(seed: seed)).first.ids, calm.ids);
    // Another opening draws others.
    expect(
      (await workshop.moments(seed: 8)).first.ids,
      isNot(calm.ids),
    );
    final shown = shownMoods(found).map((m) => m.mood);
    expect(shown, containsAll(['calm', 'aggressive']));
    expect(shown, isNot(contains('party')));
    expect(shownMoods([calm]), isEmpty);

    final memory = MomentMemory(store);
    expect(memory.peek(now, library.length), isNull);
    memory.save(now, library.length, found);
    expect(memory.peek(now, library.length)!.first.ids, calm.ids);
    expect(
      memory.peek(now.add(const Duration(days: 1)), library.length),
      isNull,
    );
    expect(memory.peek(now, library.length * 3), isNull);
    desk.close();
    await store.close();
  });

  test('the library is read again only when it changed', () async {
    final store = await LibraryStore.open(':memory:');
    await store.addTracks(library);
    Future<(List<MoodPick>, int)> opened(int seed) async {
      // Another opening of the app: nothing in memory.
      final desk = LibraryDesk();
      final tracks = await store.loadTracks(includeCovers: false);
      final workshop = PlaylistWorkshop(
        store: store,
        library: () => tracks,
        favorites: () => const {},
        templates: InsightArtistTemplates(store, noApi),
        similarity: ArtistSimilarity(store, noApi),
        offline: () => true,
        unusable: () async => const {},
        desk: desk,
      );
      final found = await workshop.moments(seed: seed);
      final copies = desk.copies;
      desk.close();
      return (found, copies);
    }

    final (first, work) = await opened(1);
    expect(work, 1);
    expect(first.first.fits, 40);
    final (second, none) = await opened(2);
    expect(none, 0);
    expect(second.map((m) => m.fits), first.map((m) => m.fits));
    // The songs are others all the same.
    expect(second.first.ids, isNot(first.first.ids));
    expect((await opened(1)).$1.first.ids, first.first.ids);
    // A play changes nothing; a new song does.
    await store.database.rawInsert(
      'INSERT INTO history(track_id,started_at,listened_ms) VALUES(?,?,?)',
      ['bossa1', '2027-01-01T10:00:00Z', 180000],
    );
    expect((await opened(3)).$2, 0);
    await store.addTracks([song('bossa99', 'Bossa Nova')]);
    final (more, again) = await opened(4);
    expect(again, 1);
    expect(more.first.fits, 41);
    expect((await opened(5)).$2, 0);
    await store.close();
  });

  test('the hour is close to sixty minutes, with a few of each artist', () {
    Track of(int i, String artist, Duration time) => Track(
      id: '$i',
      localPath: '$i.mp3',
      title: 'Song $i',
      artist: artist,
      genres: const ['Bossa Nova'],
      duration: time,
    );
    final tracks = [
      for (var i = 0; i < 300; i++)
        of(i, 'Artist ${i % 30}', Duration(seconds: 130 + i * 37 % 250)),
      // A whole concert in one song, and one without a time.
      of(900, 'Concert', const Duration(minutes: 55)),
      of(901, 'Unknown', Duration.zero),
    ];
    CatalogIndex index(List<Track> tracks) => CatalogIndex(
      tracks: tracks,
      favorites: const {},
      offline: const {},
      stats: const {},
      sources: const {},
    );
    MoodPick draw(List<Track> tracks, int seed) => drawMoments(
      tracks,
      moodSongs(index(tracks), (
        tags: [for (final _ in moods.keys) const []],
        artistGenres: const {},
      )),
      seed: seed,
    ).first;
    final byId = {for (final t in tracks) t.id: t};
    final seen = <String>{};
    for (var seed = 0; seed < 150; seed++) {
      final made = draw(tracks, seed);
      expect(made.fits, 302);
      seen.addAll(made.ids);
      expect(made.ids.toSet(), hasLength(made.ids.length));
      expect(made.ids, isNot(contains('900')));
      final minutes = made.ids.fold(0, (sum, id) {
        final time = byId[id]!.duration;
        return sum + (time == Duration.zero ? 240 : time.inSeconds);
      }) / 60;
      expect(minutes, inInclusiveRange(56, 62));
      final artists = <String, int>{};
      for (final id in made.ids) {
        artists.update(byId[id]!.artist, (n) => n + 1, ifAbsent: () => 1);
      }
      expect(artists.values.every((n) => n <= 3), isTrue);
    }
    expect(seen, contains('5'));
    expect(seen.length, greaterThan(250));
    // Few songs: all of them, in a shorter queue.
    expect(draw(tracks.take(6).toList(), 1).ids, hasLength(6));
  });

  test('the cards and the playlist window find the same songs', () {
    final genres = [
      'Bossa Nova', 'Heavy Metal; Jazz', 'Forró/Axé', 'Rock', 'Punk, Dance',
      'Christmas', 'R&B', 'Blues', 'Classical', //
    ];
    final tracks = [
      for (var i = 0; i < 400; i++)
        song(
          's$i',
          genres[i % genres.length],
          title: 'Song ${i % 150}${i.isEven ? ' - Live' : ''}',
        ),
    ];
    final index = CatalogIndex(
      tracks: tracks,
      favorites: const {},
      offline: const {},
      stats: const {},
      sources: const {},
    );
    final tags = <MoodTag>[
      (title: 'Song 3', artist: tracks[3].artist, ofArtist: false),
      (title: '', artist: tracks[7].artist, ofArtist: true),
    ];
    final finer = {
      tracks[12].artist.toLowerCase(): ['ambient', 'shoegaze'],
    };
    final all = drawMoments(
      tracks,
      moodSongs(index, (
        tags: [for (final _ in moods.keys) tags],
        artistGenres: finer,
      )),
      seed: 3,
    );
    for (final pick in all) {
      final made = moodPlaces(index, (
        recipe: PlaylistWorkshop.momentRecipe(
          pick.mood,
        ).copyWith(count: tracks.length),
        tags: tags,
        artistGenres: finer,
        near: const {},
        without: const {},
        kept: const [],
        seed: 3,
      ));
      expect(pick.fits, made.fits, reason: pick.mood);
      expect(pick.ids, isNotEmpty);
      // The same songs, also when the version chosen is another.
      final byId = index.byId;
      final known = {for (final id in made.ids) songKey(byId[id]!)};
      expect(pick.ids.every((id) => known.contains(songKey(byId[id]!))), isTrue);
    }
  });

  test('the moods are mixes, others with each opening', () async {
    final store = await LibraryStore.open(':memory:');
    final seeds = <int>[];
    var tracks = List.of(library), offline = false;
    MoodMixes open() => MoodMixes(
      store: store,
      tracks: () => tracks,
      offline: () => offline,
      clock: () => now,
      make: ({required seed, ahead}) async {
        seeds.add(seed);
        return [
          (mood: 'calm', ids: ['bossa1', 'gone', 'bossa2'], fits: 40),
          (mood: 'focus', ids: ['bossa${seeds.length + 2}'], fits: 40),
          (mood: 'party', ids: ['punk1'], fits: 4),
        ];
      },
    );
    final mixes = open();
    var told = 0;
    mixes.addListener(() => told++);
    final found = await mixes.read();
    expect(found.keys, ['Humor · calm', 'Humor · focus']);
    expect(found['Humor · calm']!.map((t) => t.id), ['bossa1', 'bossa2']);
    expect(mixes.now, same(found));
    // The same while the app is open; asked twice at once, made once.
    await Future.wait([mixes.read(), mixes.read(ahead: true)]);
    expect((seeds.length, told), (1, 1));
    final fresh = await mixes.read(fresh: true);
    expect(fresh['Humor · focus']!.single.id, 'bossa4');
    expect((seeds.length, told), (2, 2));
    // A song that left the library leaves the mix.
    tracks = [for (final t in library) if (t.id != 'bossa1') t];
    expect((await mixes.read())['Humor · calm']!.single.id, 'bossa2');
    offline = true;
    await mixes.read();
    expect(seeds, hasLength(3));
    mixes.dispose();
    await store.close();
  });

  test('a mood has its group and its place among the models', () async {
    SharedPreferences.setMockInitialValues({
      // Chosen before the moods were there.
      'visual.home_mix_types': ['favorites'],
      'visual.home_mix_types_40': true,
    });
    final preferences = await SharedPreferences.getInstance();
    final mixes = {
      'Mix de favoritos': library,
      'Mix · Rock': library,
      'Humor · calm': library,
    };
    expect(
      orderedHomeMixes(mixes, AppSettings(preferences)).keys,
      ['Mix de favoritos', 'Humor · calm'],
    );
    expect(mixInGroup('Humor · calm', 'moods'), isTrue);
    expect(mixInGroup('Humor · calm', 'mixes'), isFalse);
    expect(mixInGroup('Mix · Rock', 'moods'), isFalse);
    // Turned off after that, they stay off.
    await preferences.setBool('visual.home_mix_types_525', true);
    expect(
      orderedHomeMixes(mixes, AppSettings(preferences)).keys,
      ['Mix de favoritos'],
    );
  });

  for (final width in [380.0, 760.0, 1440.0]) {
    for (final brightness in Brightness.values) {
      for (final language in ['pt', 'en']) {
        testWidgets(
          'moods in Made for you at $width, ${brightness.name}, $language',
          (tester) async {
            tester.view
              ..physicalSize = Size(width, 900)
              ..devicePixelRatio = 1;
            addTearDown(tester.view.reset);
            final played = <String>[];
            await tester.pumpWidget(
              MaterialApp(
                locale: Locale(language),
                supportedLocales: const [Locale('pt'), Locale('en')],
                localizationsDelegates: const [
                  UiLanguageDelegate(),
                  ...GlobalMaterialLocalizations.delegates,
                ],
                theme: ThemeData(brightness: brightness),
                home: Scaffold(
                  body: SingleChildScrollView(
                    child: Builder(
                      builder: (context) => MadeForYou(
                        width: width,
                        mixes: {
                          'Mix de favoritos': library,
                          'Descobertas da biblioteca': library,
                          for (final mood in moods.keys)
                            'Humor · $mood': library.take(17).toList(),
                        },
                        onPlay: (name, tracks) => played.add(
                          '${homeMixTitle(context, name)} ${tracks.length}',
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
            // In a narrow window the filter scrolls sideways.
            final filter = find.byKey(
              const ValueKey('discover.made.filter.moods'),
            );
            await tester.ensureVisible(filter);
            await tester.pumpAndSettle();
            await tester.tap(filter);
            await tester.pumpAndSettle();
            final names = <String>{};
            for (var page = 0; page < 3; page++) {
              names.addAll([
                for (final card in tester.widgetList<MadeCard>(
                  find.byType(MadeCard),
                ))
                  card.name,
              ]);
              final next = find.byKey(const ValueKey('discover.made.next'));
              if (next.evaluate().isEmpty) break;
              await tester.tap(next);
              await tester.pumpAndSettle();
            }
            expect(names, {for (final mood in moods.keys) 'Humor · $mood'});
            final card = tester.widget<MadeCard>(find.byType(MadeCard).first);
            card.onPlay();
            expect(
              played.single,
              language == 'pt' ? startsWith('Mix ') : contains(' mix '),
            );
            expect(played.single, isNot(contains('Humor')));
            expect(played.single, endsWith(' 17'));
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  }

  test('the kind of a recording comes from the title or the album', () {
    for (final (title, album, kind) in [
      ('Blue', 'Kind', ''),
      ('Blue (ao vivo)', 'Kind', 'live'),
      ('Blue - Acoustic Version', 'Kind', 'acoustic'),
      ('Blue', 'Live at the Pier', 'live'),
      ('Blue', 'Ao Vivo em Lisboa', 'live'),
      ('Blue', 'MTV Unplugged', 'acoustic'),
      ('Blue', 'Acústico MTV', 'acoustic'),
      ('Blue', 'Late Night Remixes', 'remix'),
      // It may be the name of a studio album.
      ('Blue', 'Live Through This', null),
      ('Blue', 'Tour de Inverno', null),
      ('Blue - 2011 Remaster', 'Kind (Deluxe Edition)', ''),
    ]) {
      expect(recordingKind(title, album), kind, reason: '$title / $album');
    }
  });

  test('other recordings of a song, the studio first', () {
    Track by(String id, String artist, String title, String album, int year) =>
        Track(
          id: id,
          localPath: '$id.mp3',
          title: title,
          artist: artist,
          album: album,
          year: year,
        );
    final index = CatalogIndex(
      tracks: [
        by('live', 'Lina Vale', 'Paper Boats (ao vivo)', 'Festival', 2022),
        by('tour', 'Lina Vale', 'Paper Boats', 'Tour de Inverno', 2010),
        by('again', 'Lina Vale', 'Paper Boats - 2016 Remaster', 'Night', 2026),
        by('first', 'Lina Vale feat. Mar', 'Paper Boats', 'Night', 2016),
        by('sung', 'Os Vizinhos', 'Paper Boats', 'Quintal', 2001),
        by('other', 'Lina Vale', 'Paper Birds', 'Night', 2016),
      ],
      favorites: const {},
      offline: const {},
      stats: const {},
      sources: const {},
    );
    final found = versionsOf(index, [
      (id: 'live', title: 'Paper Boats (ao vivo)', artists: ['Lina Vale']),
      // Of a song that is not in the library.
      (id: null, title: 'Paper Boats (Live)', artists: ['Lina Vale']),
      (id: 'other', title: 'Paper Birds', artists: ['Lina Vale']),
    ]);
    expect(found[0].map((v) => v.id), ['first', 'again', 'tour']);
    expect(found[1].map((v) => v.id), ['first', 'again', 'live', 'tour']);
    expect(found[2], isEmpty);
  });
}

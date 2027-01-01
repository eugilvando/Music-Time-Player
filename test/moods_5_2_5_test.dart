import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/application/playlist_workshop.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/infrastructure/lastfm.dart';
import 'package:music_time/library/artist_similarity.dart';
import 'package:music_time/library/catalog.dart';
import 'package:music_time/library/insight_artist_templates.dart';
import 'package:music_time/library/library_desk.dart';
import 'package:music_time/library/moment_moods.dart';
import 'package:music_time/library/mood_playlist.dart';
import 'package:music_time/library/song_versions.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/presentation/mood_cards.dart';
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

  test('the moods of the day, kept until tomorrow', () async {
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
    final seed = MomentMemory.seed(now);
    final found = await workshop.moments(seed: seed);
    expect(found.map((m) => m.mood), moods.keys);
    final calm = found.first;
    expect(calm.fits, 39);
    expect(calm.ids, hasLength(moodSongs));
    expect(calm.ids, isNot(contains('bossa0')));
    expect(calm.ids.every((id) => id.startsWith('bossa')), isTrue);
    // The same seed brings the same songs.
    expect((await workshop.moments(seed: seed)).first.ids, calm.ids);
    final shown = shownMoods(found).map((m) => m.mood);
    expect(shown, containsAll(['calm', 'aggressive']));
    expect(shown, isNot(contains('party')));
    expect(shownMoods([calm]), isEmpty);

    final memory = MomentMemory(store);
    await memory.save(now, library.length, found);
    store.remembered.clear();
    final kept = (await memory.load(now, library.length))!;
    expect(kept.first.ids, calm.ids);
    expect(kept.first.fits, 39);
    store.remembered.clear();
    expect(
      await memory.load(now.add(const Duration(days: 1)), library.length),
      isNull,
    );
    expect(await memory.load(now, library.length * 3), isNull);
    desk.close();
    await store.close();
  });

  test('what the services know only adds', () {
    const before = [
      (mood: 'calm', ids: ['a'], fits: 20),
      (mood: 'party', ids: ['b'], fits: 3),
    ];
    const after = [
      (mood: 'calm', ids: ['c'], fits: 20),
      (mood: 'party', ids: ['d'], fits: 18),
    ];
    expect(widerMoods(before, after).map((m) => m.ids.single), ['a', 'd']);
  });

  for (final width in [420.0, 760.0, 1440.0]) {
    for (final brightness in Brightness.values) {
      for (final language in ['pt', 'en']) {
        testWidgets('the cards of moods at $width, ${brightness.name}, $language', (
          tester,
        ) async {
          tester.view
            ..physicalSize = Size(width, 2600)
            ..devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final store = (await tester.runAsync(
            () => LibraryStore.open(':memory:'),
          ))!;
          final byId = {for (final t in library) t.id: t};
          final player = ValueNotifier(0);
          (String?, bool) state = (null, false);
          final played = <String>[], opened = <String>[];
          var toggled = 0;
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
                  child: MoodSection(
                    memory: MomentMemory(store, offline: true),
                    songs: library.length,
                    make: ({required seed, wider = false}) async => [
                      for (final mood in moods.keys)
                        (
                          mood: mood,
                          ids: [for (var i = 0; i < 30; i++) 'bossa$i'],
                          fits: mood == 'party' ? 5 : 1180,
                        ),
                    ],
                    find: (ids) => [for (final id in ids) ?byId[id]],
                    width: width,
                    heading: const Text('heading'),
                    onPlay: (tracks, title) {
                      played.add('$title ${tracks.length}');
                      state = (title, true);
                      player.value++;
                    },
                    onOpen: opened.add,
                    now: now,
                    player: player,
                    playing: () => state,
                    onToggle: () {
                      toggled++;
                      state = (state.$1, !state.$2);
                      player.value++;
                    },
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 100));
          expect(tester.takeException(), isNull);
          Finder card(String mood) =>
              find.byKey(ValueKey('discover.mood.$mood'));
          expect(card('calm'), findsOneWidget);
          expect(card('party'), findsNothing);
          expect(tester.getSize(card('calm')).height, greaterThanOrEqualTo(264));
          final button = find.byKey(const ValueKey('discover.mood.focus.play'));
          await tester.tap(button);
          await tester.pump();
          expect(played.single, endsWith(' 30'));
          expect(
            find.text(language == 'pt' ? 'Tocando agora' : 'Playing now'),
            findsOneWidget,
          );
          await tester.tap(button);
          await tester.pump();
          expect(toggled, 1);
          expect(
            find.text(language == 'pt' ? 'Tocando agora' : 'Playing now'),
            findsNothing,
          );
          await tester.tap(
            find.byKey(const ValueKey('discover.mood.calm.open')),
          );
          expect(opened, ['calm']);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
          player.dispose();
          await tester.runAsync(store.close);
        });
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

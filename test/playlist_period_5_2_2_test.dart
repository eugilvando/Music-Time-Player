import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/application/playlist_workshop.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/infrastructure/lastfm.dart';
import 'package:music_time/library/artist_similarity.dart';
import 'package:music_time/library/catalog.dart';
import 'package:music_time/library/insight_artist_templates.dart';
import 'package:music_time/library/library_desk.dart';
import 'package:music_time/library/listening_dates.dart';
import 'package:music_time/library/listening_insights.dart';
import 'package:music_time/library/listening_playlist.dart';
import 'package:music_time/library/playlist_maker.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/persistence/playlist_songs.dart';
import 'package:music_time/presentation/playlist_generate.dart';
import 'package:music_time/presentation/ui_language.dart';

Future<LastFmClient> noApi() async => throw StateError('offline');

final library = [
  for (final artist in ['Ana', 'Bia', 'Caio'])
    for (var i = 0; i < 20; i++)
      Track(
        id: '$artist$i',
        localPath: '$artist$i.mp3',
        title: 'Song $artist $i',
        artist: artist,
        album: '$artist ${i ~/ 5}',
        trackNumber: i % 5 + 1,
        duration: const Duration(minutes: 3),
      ),
  const Track(
    id: 'live',
    localPath: 'live.mp3',
    title: 'Song Ana 0 (Live)',
    artist: 'Ana',
    album: 'Ao vivo',
  ),
];

/// Ana the most, then Bia; before, Caio. One song is not in the library.
ListeningReport report({bool complete = true}) {
  final from = DateTime.utc(2026, 11, 27), until = DateTime.utc(2026, 12, 27);
  LastFmTrack play(String artist, int song, DateTime at) =>
      LastFmTrack('Song $artist $song', artist, '$artist ${song ~/ 5}', at);
  var minute = 0;
  DateTime now() => from.add(Duration(minutes: ++minute * 7));
  DateTime before() => from.subtract(Duration(minutes: ++minute * 7));
  return aggregateListening((
    base: null,
    user: 'demo',
    from: from,
    until: until,
    previousFrom: from.subtract(until.difference(from)),
    events: [
      for (var i = 0; i < 8; i++)
        for (var n = 0; n < 12 - i; n++) play('Ana', i, now()),
      for (var i = 0; i < 4; i++)
        for (var n = 0; n < 4 - i; n++) play('Bia', i, now()),
      for (var n = 0; n < 6; n++) LastFmTrack('Elsewhere', 'Nobody', '', now()),
      for (var n = 0; n < 3; n++) LastFmTrack('Song Ana 0 (Live)', 'Ana', '', now()),
      for (var n = 0; n < 10; n++) play('Ana', 1, before()),
      for (var i = 0; i < 5; i++)
        for (var n = 0; n < 6 - i; n++) play('Caio', i, before()),
    ],
    nextPage: 2,
    totalPages: 1,
    complete: complete,
    invalid: 0,
  ));
}

void main() {
  final index = CatalogIndex(
    tracks: library,
    favorites: const {},
    offline: const {},
    stats: const {},
    sources: const {},
  );
  const base = PlaylistRecipe(from: MadeFrom.period, count: 10);
  PeriodPlaces made(
    PlaylistRecipe recipe, {
    Set<String> without = const {},
    List<(int, String)> kept = const [],
    int? seed,
  }) => periodPlaces(index, (
    recipe: recipe,
    report: report(),
    without: without,
    kept: kept,
    seed: seed,
  ));

  test('the most played of the period, with their plays', () {
    final all = made(base.copyWith(fewOfSimilar: false));
    expect(all.ids.take(3), ['Ana0', 'Ana1', 'Ana2']);
    expect(all.ids, isNot(contains('live')));
    expect(all.notes.first, (why: PeriodWhy.here, number: 12));
    expect(all.missing, [(title: 'Elsewhere', artist: 'Nobody')]);
    // The same as the window of before, but for other recordings.
    final old = prepareListeningPlaylist((
      report: report(),
      catalog: library,
      criterion: 'top',
      limit: 30,
      perArtist: 30,
    )).ids.where((id) => id != 'live').take(10);
    expect(all.ids, old);
    final few = made(base);
    expect(few.ids.where((id) => id.startsWith('Ana')), hasLength(3));
    expect(few.ids.where((id) => id.startsWith('Bia')), hasLength(3));
  });

  test('each choice takes its own songs', () {
    PeriodPlaces of(PeriodPick pick) =>
        made(base.copyWith(pick: pick, fewOfSimilar: false));
    final rising = of(PeriodPick.rising);
    expect(rising.ids.first, 'Ana0');
    expect(rising.notes.first, (why: PeriodWhy.more, number: 12));
    expect(rising.notes[rising.ids.indexOf('Ana1')].number, 1);
    expect(of(PeriodPick.fresh).ids, isNot(contains('Ana1')));
    final gone = of(PeriodPick.forgotten);
    expect(gone.ids, ['Caio0', 'Caio1', 'Caio2', 'Caio3', 'Caio4']);
    expect(gone.notes.first, (why: PeriodWhy.before, number: 6));
    final albums = of(PeriodPick.albums);
    expect(albums.ids.take(5), ['Ana0', 'Ana1', 'Ana2', 'Ana3', 'Ana4']);
    expect(albums.notes.first, (why: PeriodWhy.place, number: 1));
    final other = of(PeriodPick.deepCuts);
    expect(other.ids, isNotEmpty);
    expect(other.ids.toSet().intersection({'Ana0', 'Bia0'}), isEmpty);
  });

  test('one artist, songs out, songs that stay and another draw', () {
    final bia = made(base.copyWith(values: ['Bia']));
    expect(bia.ids, ['Bia0', 'Bia1', 'Bia2', 'Bia3']);
    expect(bia.missing, isEmpty);
    final kept = made(
      base.copyWith(fewOfSimilar: false, count: 5),
      without: {'Ana0'},
      kept: [(2, 'Caio7')],
    );
    expect(kept.ids, hasLength(5));
    expect(kept.ids[2], 'Caio7');
    expect(kept.ids, isNot(contains('Ana0')));
    final again = made(base.copyWith(fewOfSimilar: false, count: 5), seed: 3);
    expect(again.ids, hasLength(5));
    expect(again.ids.toSet(), hasLength(5));
  });

  test('the period goes with the recipe, and 5.2.1 ignores it', () {
    final days = (from: DateTime(2026, 3, 5), to: DateTime(2026, 4, 2));
    final fixed = base
        .copyWith(values: ['Ana'], pick: PeriodPick.fresh, source: 'all', offline: true)
        .during('custom', days);
    final read = PlaylistRecipe.decode(fixed.encode())!;
    expect(read.encode(), fixed.encode());
    expect(read.days, days);
    expect((read.pick, read.source, read.offline), (PeriodPick.fresh, 'all', true));
    expect(PlaylistRecipe.decode(base.encode())!.period, '30');
    expect(base.copyWith(pick: PeriodPick.rising).during('all').pick, PeriodPick.top);
    expect(
      PlaylistRecipe.decode('{"from":"period","period":"someday"}'),
      isNull,
    );
    // What was saved before is read as before.
    final old = PlaylistRecipe.decode(
      '{"from":"artist","values":["Ana"],"radio":true,"by":"mine","count":40}',
    )!;
    expect((old.from, old.offline, old.count), (MadeFrom.artist, false, 40));
  });

  test('a mood keeps the order of the services, few of each artist', () {
    List<String> of(PickBy by, {bool few = true}) => makePlaces(index, (
      recipe: PlaylistRecipe(
        from: MadeFrom.mood,
        values: const ['calm'],
        by: by,
        count: 5,
        fewOfSimilar: few,
      ),
      similar: const ['Ana1', 'Ana2', 'Ana3', 'Ana4', 'Bia1', 'Bia2', 'gone'],
      rankings: const {},
      without: const {'Ana2'},
      kept: const [],
      seed: 1,
    )).ids;
    expect(of(PickBy.popular).toSet(), {'Ana1', 'Ana3', 'Ana4', 'Bia1', 'Bia2'});
    expect(of(PickBy.mine), hasLength(5));
  });

  for (final (language, size) in const [
    ('pt', Size(1440, 900)),
    ('en', Size(1440, 900)),
    ('pt', Size(420, 720)),
  ]) {
    testWidgets('from the statistics in $language, ${size.width}', (tester) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final store = (await tester.runAsync(() => LibraryStore.open(':memory:')))!;
      await tester.runAsync(() => store.addTracks(library));
      final desk = LibraryDesk();
      final asked = <String>[];
      final workshop = PlaylistWorkshop(
        store: store,
        library: () => library,
        favorites: () => const {},
        templates: InsightArtistTemplates(store, noApi),
        similarity: ArtistSimilarity(store, noApi),
        offline: () => true,
        unusable: () async => {},
        here: () async => {for (final t in library) if (t.artist == 'Bia') t.id},
        listening: (recipe) async {
          asked.add(recipe.period);
          return report(complete: recipe.period != '90');
        },
        firstDay: (_) async => DateTime(2024),
        desk: desk,
      );
      late BuildContext context;
      await tester.pumpWidget(
        MaterialApp(
          locale: Locale(language),
          supportedLocales: const [Locale('pt'), Locale('en')],
          localizationsDelegates: const [
            UiLanguageDelegate(),
            DefaultMaterialLocalizations.delegate,
            DefaultWidgetsLocalizations.delegate,
          ],
          home: Scaffold(
            body: Builder(
              builder: (c) {
                context = c;
                return const SizedBox.expand();
              },
            ),
          ),
        ),
      );
      int? saved;
      showGeneratePlaylist(
        context,
        workshop: workshop,
        recipe: base.copyWith(source: 'all'),
        report: report(),
      ).then((id) => saved = id);
      await tester.pump();
      GeneratePlaylistDialogState dialog() =>
          tester.state(find.byType(GeneratePlaylistDialog));
      Future<void> until(bool Function() ready) async {
        for (var i = 0; i < 120 && !ready(); i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(ready(), isTrue);
      }

      Future<void> done() => until(() => !dialog().loading);
      await until(() => !dialog().loading && dialog().tracks.isNotEmpty);
      expect(tester.takeException(), isNull);
      // The report of the page serves: nothing is read again.
      expect(asked, isEmpty);
      final english = language == 'en';
      expect(
        dialog().name.text,
        english ? 'Most played · Last 30 days' : 'Mais ouvidas · Últimos 30 dias',
      );
      expect(dialog().period!.missing, hasLength(1));

      dialog().change(dialog().recipe.copyWith(offline: true));
      await tester.pump();
      await done();
      expect({for (final t in dialog().tracks) t.artist}, {'Bia'});
      dialog().change(dialog().recipe.copyWith(offline: false, pick: PeriodPick.rising));
      await tester.pump();
      await done();
      expect(dialog().alone, isFalse);
      expect(dialog().tracks, isNotEmpty);

      // Without the whole history nothing can be compared.
      dialog().change(dialog().recipe.during('90'));
      await tester.pump();
      await done();
      expect(asked, ['90']);
      expect(dialog().alone, isTrue);
      expect(dialog().tracks, isEmpty);
      dialog().change(dialog().recipe.during('all'));
      await tester.pump();
      await done();
      expect(dialog().recipe.pick, PeriodPick.top);
      expect(dialog().tracks, isNotEmpty);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const ValueKey('generate.save')));
      await until(() => saved != null);
      final recipes = await tester.runAsync(store.playlistRecipes);
      expect(recipes![saved]!.period, 'all');
      desk.close();
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(store.close);
    });
  }
}

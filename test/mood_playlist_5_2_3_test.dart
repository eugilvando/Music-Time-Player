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
import 'package:music_time/library/mood_playlist.dart';
import 'package:music_time/library/playlist_maker.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/presentation/playlist_generate.dart';
import 'package:music_time/presentation/ui_language.dart';

Track song(String id, String artist, String genre, {String? title}) => Track(
  id: id,
  localPath: '$id.mp3',
  title: title ?? 'Song $id',
  artist: artist,
  genre: genre,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final library = [
    song('tagged', 'Rockers', 'Rock', title: 'Quiet Night'),
    song('copy', 'Rockers', 'Rock', title: 'Quiet Night (Remastered)'),
    song('rock', 'Rockers', 'Rock'),
    song('singer1', 'Singer', 'Alternative & Indie'),
    song('singer2', 'Singer', 'Alternative & Indie, Metal'),
    song('bossa', 'Tom', 'Bossa Nova'),
    song('forro', 'Luiz', 'Forró/Axé'),
    song('xmas', 'Choir', 'Holiday, Folk'),
    song('world', 'Nobody', 'World'),
    song('empty', 'Nobody', ''),
    for (var i = 0; i < 6; i++) song('folk$i', 'Folk', 'Folk'),
  ];
  final index = CatalogIndex(
    tracks: library,
    favorites: const {},
    offline: const {},
    stats: const {},
    sources: const {},
  );
  const tags = <MoodTag>[
    (title: 'Quiet Night', artist: 'The Rockers', ofArtist: false),
    (title: 'Not here', artist: 'Singer', ofArtist: true),
  ];
  MoodPlaces of(
    String mood, {
    List<MoodTag> said = tags,
    bool few = false,
    bool near = false,
    bool oneVersion = true,
    int count = 50,
    Map<String, String> like = const {},
    Map<String, List<String>> artistGenres = const {},
    List<(int, String)> kept = const [],
    Set<String> without = const {},
  }) => moodPlaces(index, (
    recipe: PlaylistRecipe(
      from: MadeFrom.mood,
      values: [mood],
      count: count,
      fewOfSimilar: few,
      near: near,
      oneVersion: oneVersion,
    ),
    tags: said,
    artistGenres: artistGenres,
    near: like,
    without: without,
    kept: kept,
    seed: 1,
  ));

  test('songs, artists and genres give a mood to the library', () {
    final made = of('calm');
    final why = {
      for (final (i, id) in made.ids.indexed) id: made.notes[i].why,
    };
    expect(why['tagged'] ?? why['copy'], MoodWhy.song);
    // The same song once, even with two copies here.
    expect(why.containsKey('tagged') && why.containsKey('copy'), isFalse);
    expect(why['singer1'], MoodWhy.artist);
    expect(why['bossa'], MoodWhy.genre);
    expect(made.notes[made.ids.indexOf('bossa')].text, 'Bossa Nova');
    // Metal is never calm, and a song of Christmas is for Christmas.
    for (final id in ['singer2', 'xmas', 'rock', 'world', 'empty', 'forro']) {
      expect(why.containsKey(id), isFalse, reason: id);
    }
    expect(made.fits, 9);
    expect(of('calm', oneVersion: false).ids, containsAll(['tagged', 'copy']));
  });

  test('without the services the genres still work', () {
    expect(of('party', said: const []).ids, ['forro']);
    expect(of('happy', said: const []).ids, ['forro']);
    expect(of('romantic', said: const []).ids, ['bossa']);
    expect(of('aggressive', said: const []).ids, ['singer2']);
  });

  test('finer genres of an artist count, and few of each come first', () {
    final made = of(
      'calm',
      said: const [],
      artistGenres: const {
        'singer': ['rock', 'dream pop'],
      },
    );
    expect(made.ids, contains('singer1'));
    final few = of('calm', count: 5, few: true).ids;
    expect(few.where((id) => id.startsWith('folk')).length, lessThanOrEqualTo(3));
  });

  test('similar artists only complete when asked to', () {
    const like = {'nobody': 'Tom', 'luiz': 'Tom'};
    expect(of('romantic', said: const [], like: like).ids, ['bossa']);
    final made = of('romantic', said: const [], like: like, near: true);
    expect(made.fits, 1);
    expect(made.ids.toSet(), {'bossa', 'world', 'empty', 'forro'});
    expect(
      made.notes.where((n) => n.why == MoodWhy.near).map((n) => n.text).toSet(),
      {'Tom'},
    );
  });

  test('what stays keeps its place, and what is out does not come', () {
    final made = of(
      'calm',
      count: 4,
      kept: const [(0, 'rock')],
      without: const {'bossa'},
    );
    expect(made.ids, hasLength(4));
    expect(made.ids.first, 'rock');
    expect(made.notes.first.why, MoodWhy.none);
    expect(made.ids, isNot(contains('bossa')));
  });

  test('moods of before lead to one of now', () {
    expect(moods, hasLength(8));
    for (final old in [
      'calm', 'happy', 'energetic', 'focus', 'workout', 'melancholic',
      'relax', 'chillout', 'study', 'romantic', 'dreamy', 'uplifting',
      'party', 'dance', 'sleep', 'meditation', 'dark', 'aggressive',
    ]) {
      expect(moods.containsKey(moodOf(old)), isTrue, reason: old);
    }
    expect(moodNamed('nostalgic').words, contains('nostalgic'));
    for (final MapEntry(:key, :value) in moods.entries) {
      expect(value.genres.intersection(value.against), isEmpty, reason: key);
      for (final kind in {...value.genres, ...value.against}) {
        expect(genreKinds(kind), {kind}, reason: '$key: $kind');
      }
    }
    final recipe = PlaylistRecipe.decode(
      const PlaylistRecipe(
        from: MadeFrom.mood,
        values: ['calm'],
        near: true,
      ).encode(),
    );
    expect(recipe?.near, isTrue);
  });

  for (final (language, size) in const [
    ('pt', Size(1440, 900)),
    ('en', Size(420, 800)),
  ]) {
    testWidgets('the window says what is missing in $language', (tester) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final store = (await tester.runAsync(
        () => LibraryStore.open(':memory:'),
      ))!;
      await tester.runAsync(() => store.addTracks(library));
      final desk = LibraryDesk();
      Future<LastFmClient> noApi() async => throw StateError('no key');
      final workshop = PlaylistWorkshop(
        store: store,
        library: () => library,
        favorites: () => const {},
        templates: InsightArtistTemplates(store, noApi),
        similarity: ArtistSimilarity(store, noApi),
        offline: () => true,
        unusable: () async => {},
        desk: desk,
      );
      await tester.pumpWidget(
        MaterialApp(
          locale: Locale(language),
          supportedLocales: const [Locale('pt'), Locale('en')],
          localizationsDelegates: const [
            UiLanguageDelegate(),
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: Material(
            child: GeneratePlaylistDialog(
              workshop: workshop,
              recipe: const PlaylistRecipe(
                from: MadeFrom.mood,
                values: ['romantic'],
                count: 30,
              ),
            ),
          ),
        ),
      );
      final few = find.byKey(const ValueKey('generate.few'));
      for (var i = 0; i < 100 && few.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump(const Duration(milliseconds: 30));
      }
      for (final mood in moods.keys) {
        expect(find.byKey(ValueKey('generate.mood.$mood')), findsOneWidget);
      }
      if (few.evaluate().isEmpty) {
        // In a narrow window it comes after the songs.
        await tester.scrollUntilVisible(
          few,
          200,
          scrollable: find
              .descendant(
                of: find.byType(GeneratePlaylistDialog),
                matching: find.byType(Scrollable),
              )
              .first,
        );
      }
      expect(few, findsOneWidget);
      expect(find.byKey(const ValueKey('generate.near')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      desk.close();
      await tester.runAsync(store.close);
    });
  }
}

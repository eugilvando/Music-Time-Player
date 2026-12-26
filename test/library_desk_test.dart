import 'dart:isolate';

import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/library/catalog.dart';
import 'package:music_time/library/library_desk.dart';

List<Track> songs(int count, [String mark = '']) => [
  for (var i = 0; i < count; i++)
    Track(
      id: 't$i',
      title: 'Song $mark${count - i}',
      artist: 'Artist ${i % 90}',
      album: 'Album ${i ~/ 10}',
      genres: ['Genre ${i % 7}'],
    ),
];

CatalogIndex indexOf(
  List<Track> tracks, {
  Set<String> favorites = const {},
  Map<String, Map<String, Object?>> stats = const {},
}) => CatalogIndex(
  tracks: tracks,
  favorites: favorites,
  offline: const {},
  stats: stats,
  sources: const {},
);

int countSongs(CatalogIndex index, int extra) => index.tracks.length + extra;
int heard(CatalogIndex index, String id) =>
    index.plays(index.tracks.firstWhere((t) => t.id == id));
bool favorite(CatalogIndex index, String id) => index.favorites.contains(id);
int fails(CatalogIndex index, String why) => throw StateError(why);
int leaves(CatalogIndex index, int _) => Isolate.exit();
String where(CatalogIndex index, int _) => Isolate.current.debugName ?? '';

void main() {
  late LibraryDesk desk;
  setUp(() => desk = LibraryDesk());
  tearDown(() => desk.close());

  test('the same lists as the interface would make, with its own songs', () async {
    final tracks = songs(1700), index = indexOf(tracks);
    for (final category in ['songs', 'artists', 'albumArtists', 'albums', 'genres']) {
      final here = prepareCatalog((
        index: index,
        filters: CatalogFilters(),
        text: '',
        sort: 'title',
        descending: false,
        category: category,
      ));
      final there = index.resolve(
        await desk.ask(index, placeCatalog, (
          filters: CatalogFilters(),
          text: '',
          sort: 'title',
          descending: false,
          category: category,
        )),
      );
      expect(there.tracks.map((t) => t.id), here.tracks.map((t) => t.id));
      expect(
        there.groups.map((g) => '${g.id} ${g.name} ${g.tracks.map((t) => t.id)}'),
        here.groups.map((g) => '${g.id} ${g.name} ${g.tracks.map((t) => t.id)}'),
      );
      final own = Set<Track>.identity()..addAll(tracks);
      expect(there.tracks.every(own.contains), isTrue);
    }
    expect(desk.copies, 1);
  });

  test('songs go once, and again only when they change', () async {
    final tracks = songs(1200), index = indexOf(tracks);
    expect(await desk.ask(index, countSongs, 5), 1205);
    // Another list with the same songs, as each page has.
    expect(await desk.ask(indexOf(List.of(tracks)), countSongs, 0), 1200);
    expect(await desk.askTracks(tracks, countSongs, 1), 1201);
    expect(desk.copies, 1);
    expect(await desk.ask(indexOf(songs(300)), countSongs, 0), 300);
    expect(desk.copies, 2);
  });

  test('favorites and plays are always the ones of now', () async {
    final tracks = songs(600);
    final favorites = {'t1'};
    final index = indexOf(
      tracks,
      favorites: favorites,
      stats: {'t2': {'play_count': 3}},
    );
    expect(await desk.ask(index, favorite, 't1'), isTrue);
    expect(await desk.ask(index, heard, 't2'), 3);
    favorites
      ..remove('t1')
      ..add('t9');
    expect(await desk.ask(index, favorite, 't1'), isFalse);
    expect(await desk.ask(index, favorite, 't9'), isTrue);
    expect(
      await desk.ask(indexOf(tracks, stats: {'t2': {'play_count': 8}}), heard, 't2'),
      8,
    );
    expect(await desk.ask(indexOf(tracks), heard, 't2'), 0);
    expect(desk.copies, 1);
  });

  test('questions at the same time are answered in turn', () async {
    final a = indexOf(songs(700)), b = indexOf(songs(40, 'b'));
    expect(
      await Future.wait([
        desk.ask(a, countSongs, 1),
        desk.ask(b, countSongs, 2),
        desk.ask(a, countSongs, 3),
      ]),
      [701, 42, 703],
    );
  });

  test('what is prepared ahead lets everything else go first', () async {
    final index = indexOf(songs(300));
    final order = <String>[];
    Future<void> of(String name, {bool ahead = false}) =>
        desk.ask(index, countSongs, 0, ahead: ahead).then((_) => order.add(name));
    await Future.wait([
      of('ahead 1', ahead: true),
      of('ahead 2', ahead: true),
      of('ahead 3', ahead: true),
      of('page'),
      of('home'),
    ]);
    // Only what had already begun comes before.
    expect(order, ['ahead 1', 'page', 'home', 'ahead 2', 'ahead 3']);
  });

  test('an error is of its question only', () async {
    final index = indexOf(songs(20));
    await expectLater(desk.ask(index, fails, 'no'), throwsA(isA<RemoteError>()));
    expect(await desk.ask(index, countSongs, 0), 20);
    expect(desk.copies, 1);
  });

  test('a worker that ends is replaced', () async {
    final index = indexOf(songs(20));
    await expectLater(desk.ask(index, leaves, 0), throwsStateError);
    expect(await desk.ask(index, countSongs, 0), 20);
    expect(desk.copies, 2);
  });

  test('the copy goes away after some time without questions', () async {
    final brief = LibraryDesk(patience: const Duration(milliseconds: 200));
    addTearDown(brief.close);
    final index = indexOf(songs(20));
    expect(await brief.ask(index, where, 0), 'library');
    expect(brief.awake, isTrue);
    for (var i = 0; i < 50 && brief.awake; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(brief.awake, isFalse);
    expect(await brief.ask(index, countSongs, 0), 20);
    expect(brief.copies, 2);
  });

  test('a large library does not hold the interface', () async {
    final index = indexOf(songs(28000));
    final clock = Stopwatch()..start();
    var done = false, worst = 0;
    final watching = () async {
      while (!done) {
        final before = clock.elapsedMilliseconds;
        await Future<void>.delayed(const Duration(milliseconds: 1));
        final late = clock.elapsedMilliseconds - before;
        if (late > worst) worst = late;
      }
    }();
    expect(await desk.ask(index, countSongs, 0), 28000);
    done = true;
    await watching;
    // ignore: avoid_print
    print('28000 songs in ${clock.elapsedMilliseconds} ms, held $worst ms');
    expect(worst, lessThan(250));
  });
}

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/library/catalog.dart';
import 'package:music_time/library/home_catalog.dart';
import 'package:music_time/library/library_desk.dart';
import 'package:music_time/library/track_changes.dart';
import 'package:music_time/persistence/library_store.dart';

Track song(int i, {String? title, int? year, bool hidden = false}) => Track(
  id: 't$i',
  title: title ?? 'Song $i',
  artist: 'Artist ${i % 30}',
  album: 'Album ${i ~/ 12}',
  albumArtist: 'Artist ${i ~/ 12 % 30}',
  genres: ['Genre ${i % 7}'],
  year: year ?? 1990 + i % 25,
  libraryHidden: hidden,
  localPath: 'C:/music/$i.mp3',
);

CatalogIndex indexOf(
  List<Track> tracks, [
  Map<String, Map<String, Object?>> stats = const {},
]) => CatalogIndex(
  tracks: tracks,
  favorites: const {},
  offline: const {},
  stats: stats,
  sources: const {},
);

String text(CatalogResult r) => [
  r.tracks.map((t) => '${t.id} ${t.title}').join(','),
  for (final g in r.groups)
    '${g.id}|${g.name}|${g.tracks.map((t) => t.id).join(',')}',
].join('\n');

CatalogJob job(String category, [String sort = 'title']) => (
  filters: CatalogFilters(),
  text: '',
  sort: sort,
  descending: false,
  category: category,
);

void main() {
  test('songs that did not change stay the same objects', () {
    final before = [for (var i = 0; i < 50; i++) song(i)];
    final again = [for (var i = 0; i < 50; i++) song(i)];
    expect(keepUnchanged(before, again), same(before));
    again[7] = song(7, title: 'Other');
    final next = keepUnchanged(before, again);
    expect(next[7].title, 'Other');
    expect(next[8], same(before[8]));
    // One left and one entered.
    final moved = keepUnchanged(before, [...again.skip(1), song(90)]);
    expect(moved.length, 50);
    expect(moved.first, same(before[1]));
  });

  test('a song that entered or left asks for a whole reading', () {
    final before = [for (var i = 0; i < 5; i++) song(i)];
    expect(replaceTracks(before, {'t1'}, []), isNull);
    expect(replaceTracks(before, {'t9'}, [song(9)]), isNull);
    final next = replaceTracks(before, {'t1'}, [song(1, hidden: true)])!;
    expect(next[1].libraryHidden, isTrue);
    expect(before[1].libraryHidden, isFalse);
    expect(next[2], same(before[2]));
  });

  test('hundreds of changes sent in parts give the lists of the whole', () async {
    final desk = LibraryDesk();
    addTearDown(desk.close);
    final random = Random(4);
    var tracks = [for (var i = 0; i < 1500; i++) song(i)];
    final stats = <String, Map<String, Object?>>{};
    var next = 1500;
    final index0 = indexOf(tracks, stats);
    await desk.ask(index0, placeCatalog, job('albums'));
    for (var round = 0; round < 60; round++) {
      for (var n = 0; n < 1 + random.nextInt(8); n++) {
        final at = random.nextInt(tracks.length);
        final i = int.parse(tracks[at].id.substring(1));
        switch (random.nextInt(4)) {
          case 0:
            tracks = List.of(tracks)
              ..[at] = song(i, title: 'Edited $round $n', year: 1970 + n);
          case 1:
            tracks = List.of(tracks)..[at] = song(i, hidden: true);
          case 2:
            tracks = List.of(tracks)..removeAt(at);
          case 3:
            tracks = [...tracks, song(next++)];
        }
      }
      // A song ended: only its line changes.
      final id = tracks[random.nextInt(tracks.length)].id;
      final row = <String, Object?>{
        'play_count': 1 + random.nextInt(90),
        'last_played': DateTime.utc(2026, 1, 1 + round).toIso8601String(),
      };
      stats[id] = row;
      desk.played(stats, {id: row});
      final index = indexOf(tracks, stats);
      final category = [
        'albums',
        'albumArtists',
        'genres',
        'years',
        'songs',
      ][round % 5];
      final sort = ['title', 'plays', 'last'][round % 3];
      final (:filters, :text, sort: _, :descending, category: _) = job('');
      final whole = prepareCatalog((
        index: indexOf(tracks, stats),
        filters: filters,
        text: text,
        sort: sort,
        descending: descending,
        category: category,
      ));
      final parts = index.resolve(
        await desk.ask(index, placeCatalog, job(category, sort)),
      );
      expect(_text(parts), _text(whole), reason: '$round $category $sort');
    }
    expect(desk.copies, 1);
    expect(desk.updates, greaterThan(50));
  });

  test('a big change goes whole', () async {
    final desk = LibraryDesk();
    addTearDown(desk.close);
    final tracks = [for (var i = 0; i < 1000; i++) song(i)];
    await desk.ask(indexOf(tracks), placeCatalog, job('albums'));
    final other = [for (var i = 0; i < 1000; i++) song(i, title: 'New $i')];
    final index = indexOf(other);
    final found = index.resolve(
      await desk.ask(index, placeCatalog, job('songs')),
    );
    expect(found.tracks.first.title, startsWith('New'));
    expect(desk.copies, 2);
  });

  test('a hidden song leaves every part of Home', () {
    final data = prepareHome((
      index: indexOf([for (var i = 0; i < 60; i++) song(i)]),
      tracks: [for (var i = 0; i < 60; i++) song(i)],
      quick: '',
      limit: 20,
      lastfm: false,
    ));
    final left = homeWithout(data, {for (var i = 12; i < 60; i++) 't$i'});
    final all = [
      ...left.lists.values.expand((t) => t),
      ...left.mixes.values.expand((t) => t),
      ...left.explore.expand((e) => e.$2.tracks),
      ...left.collections.values.expand((g) => g).expand((g) => g.tracks),
    ];
    expect(all, isNotEmpty);
    expect(all.any((t) => int.parse(t.id.substring(1)) < 12), isFalse);
    expect(left.lists['values'], hasLength(48));
  });

  test('reading some songs gives the same as reading all', () async {
    final store = await LibraryStore.open(':memory:');
    addTearDown(store.close);
    await store.addTracks([for (var i = 0; i < 40; i++) song(i)]);
    await store.setLibraryHidden(['t3'], true);
    await store.setUserMetadata(['t5'], {'title': 'Edited'});
    final all = await store.loadTracks(includeCovers: false);
    final some = await store.tracksOf(['t3', 't5', 't9', 'nothing']);
    expect(some, hasLength(3));
    for (final track in some) {
      expect(
        sameTrack(track, all.singleWhere((t) => t.id == track.id)),
        isTrue,
      );
    }
    expect(some.singleWhere((t) => t.id == 't5').title, 'Edited');
    await store.recordHistory(
      't9',
      DateTime.now(),
      const Duration(seconds: 90),
    );
    final one = await store.statsOf(['t9', 't3']);
    expect(one.keys, ['t9']);
    expect(one['t9'], (await store.listeningStats())['t9']);
  });
}

String _text(CatalogResult r) => text(r);

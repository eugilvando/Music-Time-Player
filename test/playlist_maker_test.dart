import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/library/catalog.dart';
import 'package:music_time/library/library_desk.dart';
import 'package:music_time/library/playlist_maker.dart';

Track song(
  String id,
  String title,
  String artist, {
  List<String> genres = const [],
  int? year,
  String album = 'Album',
  int? number,
}) => Track(
  id: id,
  title: title,
  artist: artist,
  album: album,
  genres: genres,
  year: year,
  trackNumber: number,
);

CatalogIndex indexOf(
  List<Track> tracks, {
  Map<String, int> plays = const {},
  Set<String> favorites = const {},
}) => CatalogIndex(
  tracks: tracks,
  favorites: favorites,
  offline: const {},
  stats: {
    for (final MapEntry(:key, :value) in plays.entries)
      key: {'play_count': value},
  },
  sources: const {},
);

MakerQuestion ask(
  PlaylistRecipe recipe, {
  List<String> similar = const [],
  Map<String, List<String>> rankings = const {},
  Set<String> without = const {},
  List<(int, String)> kept = const [],
  int seed = 1,
}) => (
  recipe: recipe,
  similar: similar,
  rankings: rankings,
  without: without,
  kept: kept,
  seed: seed,
);

void main() {
  final many = [
    for (final artist in ['Ana', 'Bia', 'Caio', 'Duda'])
      for (var i = 0; i < 30; i++)
        song(
          '$artist$i',
          'Song $artist $i',
          artist,
          genres: [i.isEven ? 'Rock' : 'Jazz'],
          year: 1980 + i,
        ),
  ];
  List<String> ids(MadePlaylist made) => [for (final t in made.tracks) t.id];

  test('the ranking of the world comes first, with a light draw', () {
    final index = indexOf(many, plays: {'Ana29': 90});
    final question = ask(
      const PlaylistRecipe(from: MadeFrom.artist, values: ['Ana'], count: 10),
      rankings: {
        'ana': [for (var i = 0; i < 20; i++) 'Song Ana $i'],
      },
    );
    final made = makePlaylist(index, question);
    expect(made.tracks, hasLength(10));
    // Only from the top of the ranking, and its place is told.
    expect(made.reasons.every((r) => r.rank > 0 && r.rank <= 17), isTrue);
    expect(made.reasons.first.rank, lessThan(8));
    // Two in a row are not equal, but have a lot in common.
    final other = makePlaylist(index, (
      recipe: question.recipe,
      similar: question.similar,
      rankings: question.rankings,
      without: question.without,
      kept: question.kept,
      seed: 2,
    ));
    expect(ids(other), isNot(ids(made)));
    expect(ids(other).toSet().intersection(ids(made).toSet()).length, greaterThan(4));
  });

  test('without a ranking: plays, favorites, and the never heard last', () {
    final index = indexOf(
      many,
      plays: {for (var i = 0; i < 6; i++) 'Bia$i': 50 - i},
      favorites: {'Bia20', 'Bia21'},
    );
    final orders = [
      for (var seed = 0; seed < 40; seed++)
        ids(
          makePlaylist(
            index,
            ask(
              const PlaylistRecipe(
                from: MadeFrom.artist,
                values: ['Bia'],
                count: 30,
              ),
              seed: seed,
            ),
          ),
        ),
    ];
    final order = orders.first;
    double mean(Iterable<String> of) =>
        orders.fold(
          0,
          (sum, order) =>
              sum + of.map(order.indexOf).fold(0, (a, b) => a + b),
        ) /
        of.length /
        orders.length;
    final heard = [for (var i = 0; i < 6; i++) 'Bia$i'];
    final never = order.where((id) => !heard.contains(id) && id != 'Bia20' && id != 'Bia21');
    expect(mean(heard), lessThan(mean(['Bia20', 'Bia21'])));
    expect(mean(['Bia20', 'Bia21']), lessThan(mean(never)));
  });

  test('discover brings what was not heard, the famous first', () {
    final index = indexOf(
      many,
      plays: {for (var i = 0; i < 15; i++) 'Ana$i': 10 + i},
    );
    final made = makePlaylist(
      index,
      ask(
        const PlaylistRecipe(
          from: MadeFrom.artist,
          values: ['Ana'],
          count: 8,
          by: PickBy.discover,
        ),
        rankings: {
          'ana': [for (var i = 0; i < 30; i++) 'Song Ana $i'],
        },
      ),
    );
    expect(made.reasons.every((r) => r.plays == 0), isTrue);
    expect(made.reasons.every((r) => r.rank < 30), isTrue);
  });

  test('a radio alternates and has few of each similar artist', () {
    final made = makePlaylist(
      indexOf(many),
      ask(
        const PlaylistRecipe(
          from: MadeFrom.artist,
          values: ['Ana'],
          radio: true,
          count: 20,
        ),
        similar: ['Bia', 'Caio', 'Nobody'],
      ),
    );
    int of(String artist) => made.tracks.where((t) => t.artist == artist).length;
    expect((of('Ana'), of('Bia'), of('Caio'), of('Duda')), (14, 3, 3, 0));
    expect(
      made.tracks.take(3).map((t) => t.artist),
      ['Ana', 'Bia', 'Caio'],
    );
    final free = makePlaylist(
      indexOf(many),
      ask(
        const PlaylistRecipe(
          from: MadeFrom.artist,
          values: ['Ana'],
          radio: true,
          count: 21,
          fewOfSimilar: false,
        ),
        similar: ['Bia', 'Caio'],
      ),
    );
    expect(free.tracks.where((t) => t.artist == 'Bia'), hasLength(7));
  });

  test('one recording of each song, and the studio one', () {
    final tracks = [
      song('live', 'Creep (Live)', 'Radiohead'),
      song('studio', 'Creep', 'Radiohead'),
      song('remaster', 'Creep - Remastered 2011', 'Radiohead'),
      song('other', 'Just', 'Radiohead'),
    ];
    for (var seed = 0; seed < 20; seed++) {
      final made = makePlaylist(
        indexOf(tracks),
        ask(
          const PlaylistRecipe(from: MadeFrom.artist, values: ['radiohead'], count: 10),
          seed: seed,
          rankings: {'radiohead': ['Creep']},
        ),
      );
      expect(made.tracks, hasLength(2));
      expect(ids(made), isNot(contains('live')));
    }
    final all = makePlaylist(
      indexOf(tracks),
      ask(
        const PlaylistRecipe(
          from: MadeFrom.artist,
          values: ['Radiohead'],
          count: 10,
          oneVersion: false,
        ),
      ),
    );
    expect(all.tracks, hasLength(4));
  });

  test('genre, decade, song, favorites and most played', () {
    final index = indexOf(
      many,
      plays: {for (var i = 0; i < 12; i++) 'Caio$i': 20 - i},
      favorites: {'Ana3', 'Bia4', 'Duda5'},
    );
    MadePlaylist make(MadeFrom from, [List<String> values = const []]) =>
        makePlaylist(index, ask(PlaylistRecipe(from: from, values: values, count: 12)));
    final rock = make(MadeFrom.genre, ['rock']);
    expect(rock.tracks, hasLength(12));
    expect(rock.tracks.every((t) => t.genres.contains('Rock')), isTrue);
    expect(rock.tracks.map((t) => t.artist).toSet(), hasLength(4));
    final nineties = make(MadeFrom.decade, ['1990']);
    expect(nineties.tracks.every((t) => t.year! ~/ 10 == 199), isTrue);
    expect(nineties.tracks, hasLength(12));
    final from = make(MadeFrom.song, ['Duda7']);
    expect(from.tracks.first.id, 'Duda7');
    expect(from.tracks, hasLength(12));
    expect(ids(make(MadeFrom.favorites)).toSet(), {'Ana3', 'Bia4', 'Duda5'});
    final top = make(MadeFrom.played);
    expect(top.reasons.every((r) => r.plays > 0), isTrue);
    expect(top.tracks, hasLength(12));
  });

  test('small artists, nothing heard and nobody similar', () {
    final index = indexOf([song('a', 'One', 'Solo')]);
    for (final from in MadeFrom.values) {
      for (final radio in [false, true]) {
        final made = makePlaylist(
          index,
          ask(PlaylistRecipe(from: from, values: const ['Solo'], radio: radio)),
        );
        expect(made.tracks.length, lessThan(2));
        expect(made.reasons, hasLength(made.tracks.length));
      }
    }
    expect(makePlaylist(indexOf([]), ask(const PlaylistRecipe(from: MadeFrom.played))).tracks, isEmpty);
  });

  test('what stays keeps its place, and what is out does not come', () {
    final made = makePlaylist(
      indexOf(many),
      ask(
        const PlaylistRecipe(from: MadeFrom.artist, values: ['Ana'], count: 10),
        kept: [(0, 'Ana12'), (4, 'Bia1'), (99, 'Ana13')],
        without: {for (var i = 0; i < 8; i++) 'Ana$i'},
      ),
    );
    final order = ids(made);
    expect(order, hasLength(10));
    expect(order.first, 'Ana12');
    expect(order[4], 'Bia1');
    expect(order.last, 'Ana13');
    expect(order.toSet(), hasLength(10));
    expect(order.where((id) => RegExp(r'^Ana[0-7]$').hasMatch(id)), isEmpty);
    final question = ask(
      const PlaylistRecipe(from: MadeFrom.artist, values: ['Ana'], count: 10),
    );
    final other = anotherSong(indexOf(many), question, made.tracks, made.tracks[2]);
    expect(other, isNotNull);
    expect(order, isNot(contains(other!.id)));
  });

  test('the desk gives the same', () async {
    final desk = LibraryDesk();
    addTearDown(desk.close);
    final index = indexOf(many, plays: {'Ana1': 3});
    final question = ask(
      const PlaylistRecipe(from: MadeFrom.genre, values: ['Jazz'], count: 20),
    );
    final there = await desk.ask(index, makePlaces, question);
    final here = makePlaylist(index, question);
    expect(there.ids, ids(here));
    expect(there.reasons, here.reasons);
  });

  test('recipes go and come back', () {
    const recipe = PlaylistRecipe(
      from: MadeFrom.decade,
      values: ['1990', '2000'],
      by: PickBy.discover,
      count: 33,
      oneVersion: false,
    );
    expect(PlaylistRecipe.decode(recipe.encode())!.encode(), recipe.encode());
    expect(PlaylistRecipe.decode('{"from":"later"}'), isNull);
    expect(PlaylistRecipe.decode('oops'), isNull);
  });

  test('names that are the same', () {
    for (final (a, b) in [
      ('Rádio de Arcade Fire', 'Rádio Arcade Fire'),
      ('radio arcade fire', 'Rádio Arcade Fire (2)'),
      ('Mix de Björk', 'Mix Bjork (backup)'),
      ('Artist mix · Radiohead', 'Mix Radiohead'),
      ('Verão', 'verao'),
    ]) {
      expect(playlistNameKey(a), playlistNameKey(b), reason: '$a / $b');
    }
    expect(playlistNameKey('Mix Blur'), isNot(playlistNameKey('Rádio Blur')));
    expect(playlistNameKey('Mixtape'), 'mixtape');
    final index = indexOf([...many, song('x', 'Y', 'Beyoncé', genres: ['Bossa Nova'])]);
    PlaylistRecipe? of(String name) => recipeFromName(name, index, count: 40);
    expect(of('Rádio de Beyonce')!.values, ['Beyoncé']);
    expect(of('Rádio de Beyonce')!.radio, isTrue);
    expect(of('Mix Ana (2)')!.radio, isFalse);
    expect(of('Mix de bossa nova')!.from, MadeFrom.genre);
    expect(of('Mix de alguém'), isNull);
    expect(of('Fim de noite'), isNull);
  });

  test('orders, and the same artist not twice in a row', () {
    final random = Random(3);
    for (var round = 0; round < 30; round++) {
      final songs = List.of(many)..shuffle(random);
      final list = songs.take(40).toList();
      final apart = orderPlaylist(
        list,
        PlaylistOrder.apart,
        track: (t) => t,
        plays: (_) => 0,
        random: random,
      );
      expect(apart.toSet(), list.toSet());
      final most = {
        for (final t in list) t.artist: list.where((o) => o.artist == t.artist).length,
      }.values.reduce(max);
      if (most <= 20) {
        for (var i = 1; i < apart.length; i++) {
          expect(apart[i].artist, isNot(apart[i - 1].artist));
        }
      }
    }
    final list = <Track?>[
      song('1', 'B', 'Zé', year: 2001, number: 2),
      null,
      song('2', 'a', 'Ana', year: 2010),
      song('3', 'Á', 'Zé', year: 2001, number: 1),
    ];
    List<String?> by(PlaylistOrder order) => [
      for (final t in orderPlaylist<Track?>(
        list,
        order,
        track: (t) => t,
        plays: (t) => t.id == '1' ? 5 : 0,
      ))
        t?.id,
    ];
    expect(by(PlaylistOrder.artist), ['2', '3', '1', null]);
    expect(by(PlaylistOrder.year), ['3', '1', '2', null]);
    expect(by(PlaylistOrder.played).first, '1');
    expect(by(PlaylistOrder.title).last, null);
  });

  test('5,000 songs are ordered and cleaned at once', () {
    final list = [
      for (var i = 0; i < 5000; i++)
        song('${i % 4000}', 'Song ${i % 4000 % 3900}', 'Artist ${i % 60}'),
    ];
    final clock = Stopwatch()..start();
    for (final order in PlaylistOrder.values) {
      expect(
        orderPlaylist(list, order, track: (t) => t, plays: (_) => 0),
        hasLength(5000),
      );
    }
    final orders = clock.elapsedMilliseconds;
    clock.reset();
    repeatedSongs(list, plays: (_) => 0);
    // ignore: avoid_print
    print('5000 songs: 7 orders $orders ms, repeated ${clock.elapsedMilliseconds} ms');
    expect(orders + clock.elapsedMilliseconds, lessThan(4000));
  });

  test('repeated songs and other recordings', () {
    final a = song('a', 'Blue', 'Ana'), live = song('l', 'Blue (Ao vivo)', 'Ana');
    final songs = [a, song('b', 'Red', 'Bia'), a, null, live];
    int plays(Track t) => t.id == 'l' ? 9 : 1;
    final all = repeatedSongs(songs, plays: plays);
    expect(all.map((r) => (r.stays, r.leave.join(','), r.sameFile)).toSet(), {
      (0, '2', true),
      (4, '0', false),
    });
    expect(repeatedSongs(songs, plays: plays, versions: false), hasLength(1));
  });

  test('joined one after the other or in turn', () {
    expect(joinLists([[1, 2, 3], [9, 2]]), [1, 2, 3, 9, 2]);
    expect(joinLists([[1, 2, 3], [9, 2]], alternate: true), [1, 9, 2, 2, 3]);
    expect(
      joinLists([[1, 2, 3], [9, 2]], alternate: true, once: (n) => n),
      [1, 9, 2, 3],
    );
    final difference = PlaylistDifference(['a', 'b', 'b', 'c'], ['b', 'd', 'c']);
    expect((difference.stay, difference.enter, difference.leave), (2, 1, 2));
  });
}

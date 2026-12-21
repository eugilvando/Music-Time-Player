import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/library/catalog.dart';
import 'package:music_time/library/catalog_query.dart';
import 'package:music_time/persistence/app_data.dart';
import 'package:music_time/persistence/library_store.dart';

Track _t(
  String id,
  String title, {
  String artist = 'Band',
  String album = '',
  int? disc,
  int? number,
  int? year,
  int seconds = 180,
}) => Track(
  id: id,
  title: title,
  artist: artist,
  album: album,
  discNumber: disc,
  trackNumber: number,
  year: year,
  duration: Duration(seconds: seconds),
  localPath: 'C:/Music/$id.mp3',
);

final _tracks = [
  _t('b2', 'Zebra', artist: 'Beta', album: 'Second', number: 2, year: 2010),
  _t('b1', 'Yonder', artist: 'Beta', album: 'Second', number: 1, year: 2010),
  _t('a3', 'Morning', artist: 'Alpha', album: 'First', number: 3, year: 1999),
  _t('a1', 'Under', artist: 'Alpha', album: 'First', number: 1, year: 1999),
  _t('a2', 'Bright', artist: 'Alpha', album: 'Another', number: 1),
  _t('x1', 'Anonymous', artist: '', album: ''),
];

CatalogIndex _index([List<Track>? values]) => CatalogIndex(
  tracks: values ?? _tracks,
  favorites: const {},
  offline: const {},
  stats: const {},
  sources: const {},
);

List<String> _ids(Iterable<Track> values) => values.map((t) => t.id).toList();

void main() {
  group('songs', () {
    test('artist order keeps each album in track order, empty artist last', () {
      final index = _index();
      expect(_ids(index.query(CatalogFilters(), sort: 'artist')), [
        'a2',
        'a1',
        'a3',
        'b1',
        'b2',
        'x1',
      ]);
      expect(
        _ids(index.query(CatalogFilters(), sort: 'artist', descending: true)),
        ['b1', 'b2', 'a2', 'a1', 'a3', 'x1'],
      );
    });

    test('album and year orders', () {
      final index = _index();
      expect(_ids(index.query(CatalogFilters(), sort: 'album')), [
        'a2',
        'a1',
        'a3',
        'b1',
        'b2',
        'x1',
      ]);
      expect(_ids(index.query(CatalogFilters(), sort: 'year')), [
        'a1',
        'a3',
        'b1',
        'b2',
        'a2',
        'x1',
      ]);
      expect(
        _ids(index.query(CatalogFilters(), sort: 'year', descending: true)),
        ['b1', 'b2', 'a1', 'a3', 'a2', 'x1'],
      );
    });

    test('the database pages use the same order', () async {
      final folder = await Directory.systemTemp.createTemp('mt-sort-');
      final store = await LibraryStore.open('${folder.path}/library.db');
      addTearDown(() async {
        await store.close();
        await folder.delete(recursive: true);
      });
      await store.addTracks(_tracks);
      final index = _index();
      for (final sort in ['title', 'artist', 'album', 'year', 'duration']) {
        for (final descending in [false, true]) {
          final page = await store.catalogPage(
            CatalogSqlQuery(
              filters: CatalogFilters(),
              sort: sort,
              descending: descending,
            ),
          );
          expect(
            _ids(page.tracks),
            _ids(
              index.query(
                CatalogFilters(),
                sort: sort,
                descending: descending,
              ),
            ),
            reason: '$sort $descending',
          );
        }
      }
    });
  });

  group('groups', () {
    test('albums by release year, count and artist; missing years last', () {
      final index = _index();
      final albums = index.groups('albums', _tracks);
      List<String> names(String sort, [bool descending = false]) => index
          .sortGroups(albums, sort, descending, category: 'albums')
          .map((g) => g.name)
          .toList();
      expect(names('year').take(2), ['First', 'Second']);
      expect(names('year').last, isNot('First'));
      expect(names('year', true).take(2), ['Second', 'First']);
      expect(names('count', true).take(2), ['First', 'Second']);
      expect(names('artist').first, anyOf('Another', 'First'));
    });

    test('artists by number of albums, years in numeric order', () {
      final index = _index();
      final artists = index.groups('artists', _tracks);
      final byAlbums = index.sortGroups(
        artists,
        'albums',
        true,
        category: 'artists',
      );
      expect(byAlbums.first.name, 'Alpha');
      final years = [
        for (final y in [2010, 999, 1999])
          _t('y$y', 'Song $y', album: 'A$y', year: y),
      ];
      final groups = _index(years).groups('years', years);
      expect(
        _index(years)
            .sortGroups(groups, 'title', false, category: 'years')
            .map((g) => g.name),
        ['999', '1999', '2010'],
      );
    });
  });

  test('sort direction of each list is a valid backup preference', () {
    expect(AppData.validPreferenceType('visual.descending_albums', true), isTrue);
    expect(AppData.validPreferenceType('visual.sort_albums', 'year'), isTrue);
  });
}

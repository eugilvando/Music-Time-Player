import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/library/catalog.dart';
import 'package:music_time/library/catalog_query.dart';
import 'package:music_time/main.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/presentation/settings_dialog.dart';
import 'package:music_time/persistence/app_data.dart';
import 'package:music_time/settings/app_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('settings sections are grouped and ordered as in 4.1', () {
    final pages = SettingsPage.pages;
    expect(pages[SettingsCategory.appearance], [
      'Idioma',
      'Tema e cores',
      'Capas e fundo',
      'Ícones',
      'Tipografia',
      'Movimento e acessibilidade',
    ]);
    expect(pages[SettingsCategory.interface]!.take(4), [
      'Navegação e início',
      'Menu lateral',
      'Organizar barra de reprodução',
      'Informações da barra',
    ]);
    expect(pages[SettingsCategory.playback]!.first, 'Equalizador');
    expect(pages[SettingsCategory.storage], contains('Espaço usado'));
    expect(
      pages[SettingsCategory.system],
      isNot(contains('Manutenção e diagnóstico')),
    );
    final cleanup = SettingsPage.matches('compactar').map((m) => m.$2);
    expect(cleanup, contains('Limpeza'));
    expect(
      SettingsPage.matches('offline').map((m) => m.$2),
      contains('Navegação e início'),
    );
  });

  test('the library database runs in WAL and leaves one file when closed', () async {
    final folder = await Directory.systemTemp.createTemp('mt-wal-');
    addTearDown(() => folder.delete(recursive: true));
    final path = '${folder.path}/music_time.db';
    var store = await LibraryStore.open(path);
    expect(
      (await store.database.rawQuery('PRAGMA journal_mode')).single.values.single,
      'wal',
    );
    expect(
      (await store.database.rawQuery('PRAGMA synchronous')).single.values.single,
      1,
    );
    await store.addTracks([
      const Track(id: 'w', title: 'Wal', artist: 'A', localPath: 'C:/w.mp3'),
    ]);
    await store.close();
    expect(File('$path-wal').existsSync(), isFalse);
    store = await LibraryStore.open(path);
    expect((await store.loadTracks()).single.id, 'w');
    await store.close();
  });

  test('equal theme inputs reuse the built theme', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = AppSettings(await SharedPreferences.getInstance());
    addTearDown(settings.dispose);
    final first = musicTimeTheme(Brightness.dark, Colors.teal, settings);
    expect(
      identical(first, musicTimeTheme(Brightness.dark, Colors.teal, settings)),
      isTrue,
    );
    expect(
      identical(first, musicTimeTheme(Brightness.light, Colors.teal, settings)),
      isFalse,
    );
    await settings.updateVisual('primary_font_family', 'Sora');
    final sora = musicTimeTheme(Brightness.dark, Colors.teal, settings);
    expect(identical(first, sora), isFalse);
    expect(sora.textTheme.headlineLarge!.fontFamily, 'Sora');
  });

  test('play counts follow the history through triggers', () async {
    final folder = await Directory.systemTemp.createTemp('mt-stats-');
    addTearDown(() => folder.delete(recursive: true));
    final path = '${folder.path}/music_time.db';
    var store = await LibraryStore.open(path);
    await store.addTracks([
      const Track(id: 'a', title: 'A', artist: 'X', localPath: 'C:/a.mp3'),
      const Track(id: 'b', title: 'B', artist: 'X', localPath: 'C:/b.mp3'),
    ]);
    final day = DateTime.utc(2026, 12, 1);
    await store.recordHistory('a', day, const Duration(seconds: 60));
    await store.recordHistory('a', day.add(const Duration(days: 2)), Duration.zero);
    await store.recordHistory('a', day, Duration.zero); // duplicate, ignored
    await store.recordHistory('b', day, Duration.zero);
    var stats = await store.listeningStats();
    expect(stats['a']!['play_count'], 2);
    expect(stats['a']!['last_played'], startsWith('2026-12-03'));
    expect(stats['b']!['play_count'], 1);
    await store.database.rawUpdate(
      'UPDATE OR IGNORE history SET track_id=? WHERE track_id=?',
      ['b', 'a'],
    );
    stats = await store.listeningStats();
    expect(stats['b']!['play_count'], 2);
    expect(stats['a']!['play_count'], 1);
    await store.database.delete('history', where: 'track_id=?', whereArgs: ['a']);
    stats = await store.listeningStats();
    expect(stats.containsKey('a'), isFalse);
    // Counts that drift (as from an external edit) are rebuilt on opening.
    await store.database.execute('DELETE FROM track_stats');
    await store.close();
    store = await LibraryStore.open(path);
    expect((await store.listeningStats())['b']!['play_count'], 2);
    final page = await store.catalogPage(
      CatalogSqlQuery(filters: CatalogFilters(), sort: 'plays', descending: true),
    );
    expect(page.tracks.first.id, 'b');
    await store.close();
  });

  test('numbers in names are sorted by value', () async {
    final tracks = [
      for (final n in [10, 2, 1, 21])
        Track(
          id: 't$n',
          title: 'Track $n',
          artist: 'Vol. $n',
          localPath: 'C:/$n.mp3',
        ),
    ];
    final index = CatalogIndex(
      tracks: tracks,
      favorites: const {},
      offline: const {},
      stats: const {},
      sources: const {},
    );
    expect(index.query(CatalogFilters()).map((t) => t.id), [
      't1',
      't2',
      't10',
      't21',
    ]);
    final store = await LibraryStore.open(':memory:');
    addTearDown(store.close);
    await store.addTracks(tracks);
    for (final sort in ['title', 'artist']) {
      final page = await store.catalogPage(
        CatalogSqlQuery(filters: CatalogFilters(), sort: sort),
      );
      expect(page.tracks.map((t) => t.id), ['t1', 't2', 't10', 't21']);
    }
    expect(sortKey('Track 2').compareTo(sortKey('Track 10')), lessThan(0));
  });

  test('the dock blur can be turned off and enters backups', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = AppSettings(await SharedPreferences.getInstance());
    addTearDown(settings.dispose);
    expect(settings.visualBool('dock_blur'), isTrue);
    await settings.updateVisual('dock_blur', false);
    expect(settings.visualBool('dock_blur'), isFalse);
    expect(AppData.validPreferenceType('visual.dock_blur', false), isTrue);
    expect(
      SettingsPage.matches('desfoque').map((m) => m.$2),
      contains('Organizar barra de reprodução'),
    );
    await settings.resetInterface();
    expect(settings.visualBool('dock_blur'), isTrue);
  });
}

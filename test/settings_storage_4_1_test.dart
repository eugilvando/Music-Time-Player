import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/main.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/presentation/settings_dialog.dart';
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
}

import 'support/flutter_sdk.dart';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' show ConflictAlgorithm;
import 'package:music_time/domain/track.dart';
import 'package:music_time/library/local_metadata.dart';

import 'package:package_info_plus/package_info_plus.dart';

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart' hide Track;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:music_time/main.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/presentation/artist_portrait.dart';
import 'package:music_time/presentation/design_preview.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:music_time/presentation/library_screen.dart';
import 'package:music_time/settings/app_settings.dart';

/// Pictures of the README, with the fictional library and covers of the website.
/// Only in the temporary branch, never in main.
const _accents = {
  'coral': 0xFFFF5B4A, 'ambar': 0xFFFF8A1F, 'verde': 0xFF1FC46A,
  'turquesa': 0xFF12C2B0, 'azul': 0xFF2F7BFF, 'violeta': 0xFF8B5CF6,
  'rosa': 0xFFFF4F8B, 'indigo': 0xFF5573FD, //
};

// álbum, artista, ano, gênero, capa. Os primeiros são os mais recentes.
const _albums = [
  ('Golden Hour', 'Northbound', 2018, 'Alternative', 'golden_hour'),
  ('Bedroom Beats', 'Paper Satellites', 2024, 'Electronic', 'bedroom_beats'),
  ('Sol de Verão', 'Sol & Mar', 2025, 'MPB', 'sol_de_verao'),
  ('Still Water', 'Glass Harbor', 2021, 'Alternative', 'still_water'),
  ('Neon Horizon', 'Night Arcade', 2023, 'Electronic', 'neon_horizon'),
  ('Velvet Tide', 'Lina Vale', 2021, 'Pop', 'velvet_tide'),
  ('Pine & Fog', 'Night Garden', 2017, 'Folk', 'pine_and_fog'),
  ('Midnight Brass', 'Os Vizinhos', 2015, 'Jazz', 'midnight_brass'),
  ('Electric Heart', 'Static Bloom', 2022, 'Electronic', 'electric_heart'),
  ('Brisa do Mar', 'Os Vizinhos', 2019, 'MPB', 'brisa_do_mar'),
  ('Plastic Candy', 'Lina Vale', 2023, 'Pop', 'plastic_candy'),
  ('Dream Station', 'Lina Vale', 2025, 'Pop', 'dream_station'),
  ('Cosmic Drift', 'Copper Line', 2020, 'Rock', 'cosmic_drift'),
  ('Future Roots', 'Lina Vale', 2018, 'Hip-Hop', 'future_roots'),
  ('Dust & Strings', 'Amber Lane', 1974, 'Folk', 'dust_and_strings'),
  ('Concrete Pulse', 'Copper Line', 1996, 'Hip-Hop', 'concrete_pulse'),
  ('Echoes of the Fall', 'Glass Harbor', 2011, 'Rock', 'echoes_of_the_fall'),
  ('The Void Beyond', 'Static Bloom', 2009, 'Metal', 'the_void_beyond'),
  ('Static Youth', 'Northbound', 1994, 'Rock', 'static_youth'),
  ('Eclipse of Ash', 'Night Garden', 1988, 'Metal', 'eclipse_of_ash'),
];
const _portraits = {
  'Lina Vale': 'artista_04', 'Northbound': 'banda_01',
  'Paper Satellites': 'banda_09', 'Sol & Mar': 'banda_07',
  'Glass Harbor': 'banda_03', 'Os Vizinhos': 'banda_06',
  'Copper Line': 'artista_10', 'Static Bloom': 'artista_07',
  'Amber Lane': 'artista_01', 'Night Garden': 'artista_02',
  'Night Arcade': 'banda_02', //
};
const _songs = [
  'First Light', 'Moving Lines', 'Somewhere New', 'A Little Closer',
  'Under the Sun', 'Coming Home', 'Slow Morning', 'Last Train',
  'Paper Boats', 'City Lights', 'Blue Paint', 'Winter Road',
  'Low Tide', 'Open Windows', 'Quiet Places', 'Two Rivers',
  'Glass Garden', 'After Midnight', 'Northern Air', 'Small Hours',
  'Wild Orange', 'Hollow Moon', 'Side Streets', 'Kite Weather',
  'Amber Room', 'Long Way Down', 'Salt and Honey', 'Borrowed Time',
  'Dancing Alone', 'Echo Lake', 'Velvet Sky', 'Junebug',
  'Marble Stairs', 'Night Bus', 'Pocket Radio', 'Soft Landing',
  'Tall Grass', 'Early Bird', 'Copper Rain', 'Firefly', //
];
String _title(int album, int n) => _songs[(album * 8 + n + album ~/ 5 * 3) % _songs.length];

Future<void> _fill(LibraryStore store, Directory root, SharedPreferences prefs, bool english) async {
  // Troca a biblioteca de exemplo do app pela do site.
  final sample = await store.loadTracks();
  final base = sample.first;
  final now = DateTime.now();
  final tracks = <Track>[];
  for (final (a, album) in _albums.indexed) {
    final cover = await File('test/site_covers/${album.$5}.webp').readAsBytes();
    for (var n = 0; n < 8; n++) {
      final song = _title(a, n);
      // Um arquivo por música, para a página Pastas ter pastas de verdade.
      final file = File('${root.path}/${english ? 'Music' : 'Músicas'}/${album.$2}/${album.$1}/0${n + 1} $song.${base.localPath!.split('.').last}');
      await file.parent.create(recursive: true);
      await File(base.localPath!).copy(file.path);
      if (n == 0) {
        final lines = english
            ? ['Morning opens every window', 'Gold is drifting on the floor', 'I put the old records in order', 'And one of them asks for more', 'Stay, first light, a little longer', 'There is time for one side more']
            : ['A manhã abre as janelas', 'O chão se enche de cor', 'Eu ponho os discos em ordem', 'E um deles pede mais som', 'Fica, luz, mais um pouquinho', 'Ainda cabe outra canção'];
        await File(file.path.replaceAll(RegExp(r'\.[^.]+$'), '.lrc')).writeAsString([
          for (final (i, line) in lines.indexed) '[00:${(i * 10).toString().padLeft(2, '0')}.00]$line',
        ].join('\n'));
      }
      tracks.add(Track(
        id: 'site:$a:$n', title: song, artist: album.$2, albumArtist: album.$2,
        album: album.$1, year: album.$3, genre: album.$4, trackNumber: n + 1,
        discNumber: 1, localPath: file.path, sourcePath: '${root.path}/${english ? 'Music' : 'Músicas'}',
        format: 'FLAC', cover: cover, duration: Duration(minutes: 3 + n % 2, seconds: 12 + n * 5),
        addedAt: now.subtract(Duration(days: a * 3)),
      ));
    }
  }
  await store.deletePlaylists([for (final row in await store.playlists()) row['id'] as int]);
  await store.database.insert('local_sources', {'id': base.sourcePath!, 'label': 'Exemplo'},
      conflictAlgorithm: ConflictAlgorithm.replace);
  for (final track in sample) {
    await store.database.insert('local_source_tracks', {'source_id': base.sourcePath!, 'track_id': track.id},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }
  await store.removeLocalSource(base.sourcePath!);
  await store.addTracks(tracks);
  final top = '${root.path}/${english ? 'Music' : 'Músicas'}';
  await store.database.insert('local_sources', {'id': top, 'label': english ? 'Music' : 'Músicas'},
      conflictAlgorithm: ConflictAlgorithm.replace);
  await store.database.delete('local_source_tracks');
  for (final track in tracks) {
    await store.database.insert('local_source_tracks', {'source_id': top, 'track_id': track.id},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }
  for (final track in tracks.where((t) => t.trackNumber == 1)) {
    await store.setFavorite(track.id, true);
  }
  for (final track in tracks) {
    final a = int.parse(track.id.split(':')[1]), n = track.trackNumber!;
    if (a % 4 == 3 && n > 3) continue; // discos com faixas inéditas
    if (const {1, 2, 12, 16, 18}.contains(a) && n > 0) continue; // discos nunca tocados
    if (a == 13 && n > 1) continue;
    for (var play = 0; play < 1 + (12 - a).clamp(0, 6) ~/ 2; play++) {
      await store.recordHistory(track.id, now.subtract(Duration(days: play * 4 + n, hours: a)), const Duration(minutes: 3));
    }
  }
  for (final (i, name) in (english
      ? ['Late night', 'Sunday', 'Road trip', 'Workout']
      : ['Fim de noite', 'Domingo', 'Viagem', 'Treino']).indexed) {
    await store.importPlaylist(name, [for (final t in tracks.skip(i * 11).take(24 + i)) t.id]);
  }
  final left = (await store.loadTracks(includeCovers: false)).where((t) => !t.id.startsWith('site:')).length;
  debugPrint('sobraram do exemplo: $left');
  if (left > 0) throw StateError('Exemplos na biblioteca');
  await store.savePlayback([for (final (i, t) in tracks.indexed) if (i % 8 == (i ~/ 8) * 3 % 8) t], 0, const Duration(seconds: 48),
      title: english ? 'Morning selection' : 'Seleção da manhã');
  await prefs.setStringList('collections.favorites', [
    for (final t in tracks.where((t) => t.trackNumber == 1)) 'album:${albumKey(t)}',
    for (final name in _portraits.keys) 'artist:$name',
    for (final row in await store.playlists()) 'playlist:${row['id']}',
  ]);
  await prefs.setBool('visual.artist_photos', true);
  for (final MapEntry(key: name, value: file) in _portraits.entries) {
    final key = sha256.convert(utf8.encode(name.toLowerCase().trim()));
    final out = File('${root.path}/artist-custom/$key.jpg');
    await out.parent.create(recursive: true);
    await File('test/site_covers/$file.webp').copy(out.path);
  }
}

void main() {
  for (final english in [false, true])
  testWidgets(
    'readme ${english ? 'en' : 'pt'}',
    (tester) async {
      await tester.runAsync(() async {
        final stale = File(
          '${Directory.systemTemp.path}/com.alexmercerind.media_kit.NativeReferenceHolder.$pid',
        );
        if (await stale.exists()) await stale.delete();
      });
      debugDisableShadows = false;
      MediaKit.ensureInitialized(
        libmpv: Platform.environment['MUSIC_TIME_LIBMPV'],
      );
      PackageInfo.setMockInitialValues(
        appName: 'Music Time',
        packageName: 'music_time',
        version: '5.2.0',
        buildNumber: '82',
        buildSignature: '',
      );
      SharedPreferences.setMockInitialValues({'theme': 'light', 'news.seen': '5.2'});
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
            (call) async => call.method == 'readAll'
                ? <String, String>{}
                : call.method == 'containsKey'
                ? false
                : null,
          );
      final prefs = await SharedPreferences.getInstance();
      final directory = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('mt-screens-4-'),
      ))!;
      PathProviderPlatform.instance = DesignPreviewPaths(directory.path);
      ArtistPhotos.instance.clearMemory();
      final store = (await tester.runAsync(
        () => LibraryStore.open('${directory.path}/review.db'),
      ))!;
      for (final font in {
        'Material Symbols Rounded': 'MaterialSymbolsRounded',
        'Inter': 'Inter',
        'Bricolage Grotesque': 'BricolageGrotesque',
        // Widgets without a family fall back to the platform font, which
        // flutter_test draws as blocks: show Inter there instead.
        'Roboto': 'Inter',
        'Segoe UI': 'Inter',
      }.entries) {
        await tester.runAsync(() async {
          final bytes = await File(
            'assets/fonts/${font.value}.ttf',
          ).readAsBytes();
          await (FontLoader(
            font.key,
          )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
        });
      }
      await tester.runAsync(
        () => prepareDesignPreview(directory, store, prefs),
      );
      await tester.runAsync(() async {
        final bytes = await File(materialIconFontPath()).readAsBytes();
        await (FontLoader(
          'MaterialIcons',
        )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
      });
      await tester.runAsync(() => _fill(store, directory, prefs, english));
      await prefs.setString('visual.language', english ? 'en' : 'pt');
      final settings = AppSettings(prefs);
      final boundary = GlobalKey();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1440, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundary,
          child: MusicTimeApp(settings: settings, store: store),
        ),
      );
      Future<void> settle() async {
        for (var i = 0; i < 6; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 120)),
          );
          await tester.pump(const Duration(milliseconds: 120));
        }
      }

      Future<void> capture(String name) async {
        await settle();
        final error = tester.takeException();
        if (error != null) debugPrint('ERRO em $name: ${'$error'.split('\n').take(3).join(' ')}');
        await tester.runAsync(() async {
          final render =
              boundary.currentContext!.findRenderObject()
                  as RenderRepaintBoundary;
          final image = await render.toImage(pixelRatio: 1.25);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          final file = File('build/readme/${english ? 'en' : 'pt'}/$name.png');
          await file.parent.create(recursive: true);
          await file.writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }

      Future<void> tapKey(String key) async {
        final target = find.byKey(ValueKey(key));
        if (target.evaluate().isEmpty) {
          debugPrint('SEM $key');
          return;
        }
        await tester.tap(target.first, warnIfMissed: false);
        await settle();
      }

      Future<void> openLibrary(String section) async {
        await tapKey('navigation.library.menu');
        await tapKey('navigation.$section');
      }

      await settle();
      final dynamic state = tester.state(find.byType(LibraryScreen));
      for (var attempt = 0; attempt < 15 && state.loading; attempt++) {
        await settle();
      }
      final dynamic player = state.controller;
      for (var attempt = 0; attempt < 20 && player.current == null; attempt++) {
        await settle();
      }
      debugPrint('tocando: ${player.current?.title}');
      if (player.current == null) throw StateError('Sem música no player');
      player.playing = true;
      player.notifyListeners();
      await settle();
      await capture('home');
      await tapKey('navigation.discover');
      await settle();
      await settle();
      await capture('discover');
      await tapKey('navigation.library');
      await capture('library');
      await openLibrary('songs');
      await capture('songs');
      await openLibrary('albums');
      await capture('albums');
      await openLibrary('artists');
      await capture('artists');
      await tester.tap(find.text('Lina Vale').first, warnIfMissed: false);
      await settle();
      await capture('artist');
      await openLibrary('genres');
      await capture('genres');
      await openLibrary('folders');
      await settle();
      final source = find.byWidgetPredicate((w) => w.key is ValueKey && '${(w.key as ValueKey).value}'.startsWith('folders.source.'));
      debugPrint('fontes: ${source.evaluate().length}');
      if (source.evaluate().isNotEmpty) await tester.tap(source.first, warnIfMissed: false);
      await settle();
      await capture('folders');
      await tapKey('navigation.playlists');
      await capture('playlists');
      await tapKey('navigation.insights');
      await settle();
      await settle();
      await capture('statistics');
      await tapKey('navigation.nowPlaying');
      await settings.updateVisual('style', 'vinyl');
      await settle();
      await capture('now-playing');
      await settings.updateVisual('style', 'classic');
      await settle();
      final lyrics = find.byTooltip(english ? 'Enable lyrics' : 'Ativar letras');
      if (lyrics.evaluate().isEmpty) debugPrint('SEM letras');
      if (lyrics.evaluate().isNotEmpty) await tester.tap(lyrics.first, warnIfMissed: false);
      await settle();
      await settle();
      await capture('lyrics');
      final close = find.byTooltip(english ? 'Disable lyrics' : 'Desativar letras');
      if (close.evaluate().isNotEmpty) await tester.tap(close.first, warnIfMissed: false);
      await tapKey('navigation.home');
      await settings.updateVisual('make_it_pop', false);
      await capture('home-calm');
      await settings.updateVisual('make_it_pop', true);
      await settings.update(theme: ThemeMode.dark);
      await capture('home-dark');
      await tester.pumpWidget(const SizedBox());
      await settle();
      await tester.pump(const Duration(seconds: 6));
      await settle();
      settings.dispose();
      await tester.runAsync(store.close);
      debugDisableShadows = true;
    },
    skip: Platform.environment['MUSIC_TIME_SCREENSHOTS'] != '1',
    tags: ['design-preview'],
  );
}

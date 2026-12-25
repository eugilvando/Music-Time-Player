import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/application/loudness.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/library/catalog.dart';
import 'package:music_time/library/playlist_open.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/platform/incoming_files.dart';
import 'package:music_time/platform/system_start.dart';
import 'package:music_time/presentation/drop_overlay.dart';
import 'package:music_time/presentation/undo.dart';
import 'package:path/path.dart' as p;

Track song(
  String id, {
  String artist = 'Ana',
  String albumArtist = '',
  String album = 'Disco',
}) => Track(
  id: id,
  title: 'Faixa $id',
  artist: artist,
  albumArtist: albumArtist,
  album: album,
  localPath: '/music/$id.opus',
  duration: const Duration(minutes: 3),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('album artist first', () {
    test('it stands for the track and the others are guests', () {
      final track = song('1', artist: 'Ana feat. Bia', albumArtist: 'Ana');
      expect(track.mainArtist, 'Ana');
      expect(track.guestNames, ['Bia']);
      final other = song('2', artist: 'Bia', albumArtist: 'Ana');
      expect(other.mainArtist, 'Ana');
      expect(other.guestNames, ['Bia']);
    });

    test('empty shows the artist of the track', () {
      final track = song('1', artist: 'Bia');
      expect(track.mainArtist, 'Bia');
      expect(track.guestNames, isEmpty);
    });

    test('"&" and "/" are part of a name', () {
      expect(song('1', artist: 'AC/DC').artistNames, ['AC/DC']);
      expect(song('1', artist: 'Sá & Guarabyra').artistNames, [
        'Sá & Guarabyra',
      ]);
      expect(
        song(
          '1',
          artist: 'Earth, Wind & Fire',
          albumArtist: 'Earth, Wind & Fire',
        ).mainArtists,
        ['Earth, Wind & Fire'],
      );
    });

    test('a compilation shows who performs', () {
      final track = song('1', artist: 'Bia', albumArtist: 'Vários artistas');
      expect(track.mainArtist, 'Bia');
      expect(track.guestNames, isEmpty);
    });

    test('the filter finds the artist of the album and the guest', () {
      final tracks = [
        song('1', artist: 'Bia', albumArtist: 'Ana'),
        song('2', artist: 'Caio'),
      ];
      final index = CatalogIndex(
        tracks: tracks,
        favorites: {},
        offline: {},
        stats: {},
        sources: {},
      );
      for (final name in ['Ana', 'Bia']) {
        expect(
          index.query(CatalogFilters()..artist = name).map((t) => t.id),
          ['1'],
          reason: name,
        );
      }
    });

    test('the most played of the year is the artist of the album', () async {
      final store = await LibraryStore.open(':memory:');
      addTearDown(store.close);
      await store.addTracks([
        song('1', artist: 'Bia', albumArtist: 'Ana'),
        song('2', artist: 'Caio', albumArtist: 'Ana'),
        song('3', artist: 'Duda'),
      ]);
      final now = DateTime.now().toUtc();
      for (final (i, id) in ['1', '2', '3'].indexed) {
        await store.recordHistory(
          id,
          now.subtract(Duration(minutes: i)),
          const Duration(minutes: 3),
        );
      }
      final numbers = await store.weekNumbers();
      expect(numbers['top_artist'], 'Ana');
      expect(numbers['top_plays'], 2);
    });
  });

  group('equal volume', () {
    test('loud goes down, quiet goes up without distorting', () {
      expect(levelGain(-9, 0), closeTo(-9, .01));
      expect(levelGain(-24, -10), closeTo(6, .01));
      expect(levelGain(-24, -2), closeTo(2, .01));
    });

    test('the album is measured as one', () {
      final level = albumLevel([
        (lufs: -10, peak: -1, ms: 180000),
        (lufs: -20, peak: -6, ms: 180000),
      ])!;
      expect(level.lufs, closeTo(-12.6, .1));
      expect(level.peak, -1);
    });

    test('measures what plays, once, and keeps it', () async {
      final folder = await Directory.systemTemp.createTemp('music-time-level-');
      addTearDown(() => folder.delete(recursive: true));
      final file = File('${folder.path}/1.opus')..writeAsBytesSync([1]);
      final store = await LibraryStore.open(':memory:');
      addTearDown(store.close);
      final track = song('1');
      await store.addTracks([track]);
      var times = 0;
      final leveling = VolumeLeveling(
        store,
        rest: Duration.zero,
        measure: (_) async {
          times++;
          return (lufs: -8.0, peak: -.5);
        },
      );
      addTearDown(leveling.dispose);
      leveling.playing(track, file.path);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(times, 0, reason: 'nothing is measured while it is off');
      leveling.enabled = true;
      leveling.playing(track, file.path);
      for (var i = 0; i < 100 && times == 0; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      await Future<void>.delayed(const Duration(milliseconds: 80));
      leveling.playing(track, file.path);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(times, 1);
      expect(await leveling.gain(track, 'track'), closeTo(-10, .01));
      expect(await leveling.gain(track, 'album'), closeTo(-10, .01));
      expect(await store.loudnessProgress(), (known: 1, total: 1));
    });
  });

  group('undo', () {
    test('a deleted playlist comes back as it was', () async {
      final store = await LibraryStore.open(':memory:');
      addTearDown(store.close);
      await store.addTracks([song('1'), song('2')]);
      final id = await store.importPlaylist('Domingo', ['2', '1', '2']);
      final copy = await store.copyPlaylists([id]);
      await store.deletePlaylists([id]);
      expect(await store.playlists(), isEmpty);
      await store.restorePlaylists(copy);
      expect((await store.playlists()).single['name'], 'Domingo');
      expect(await store.playlistTrackIds(id), ['2', '1', '2']);
      // Twice is the same as once.
      await store.restorePlaylists(copy);
      expect(await store.playlistTrackIds(id), ['2', '1', '2']);
    });

    test('a removed song goes back to its place', () async {
      final store = await LibraryStore.open(':memory:');
      addTearDown(store.close);
      await store.addTracks([song('1'), song('2')]);
      final id = await store.importPlaylist('Domingo', ['1', '2', '1']);
      final rows = await store.playlistEntries(id);
      final middle = rows[1]['entry_id'] as int;
      final copy = await store.copyPlaylistEntries([middle]);
      await store.removePlaylistEntries([middle]);
      expect(await store.playlistTrackIds(id), ['1', '1']);
      await store.restorePlaylists(copy);
      expect(await store.playlistTrackIds(id), ['1', '2', '1']);
    });

    testWidgets('the notice has a button and leaves after a while', (
      tester,
    ) async {
      var undone = 0;
      late BuildContext page;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                page = context;
                return const SizedBox();
              },
            ),
          ),
        ),
      );
      void offer() => Undo.offer(
        ScaffoldMessenger.of(page),
        'Fila limpa.',
        () async => undone++,
      );
      offer();
      await tester.pumpAndSettle();
      expect(find.text('Fila limpa.'), findsOneWidget);
      expect(Undo.waiting, isTrue);
      await tester.tap(find.text('Desfazer'));
      await tester.pumpAndSettle();
      expect(undone, 1);
      expect(Undo.waiting, isFalse);
      expect(find.text('Fila limpa.'), findsNothing);
      offer();
      await tester.pump();
      await tester.pumpAndSettle();
      expect(Undo.waiting, isTrue);
      // It counts from the moment it is all on screen.
      await tester.pump(const Duration(seconds: 9));
      await tester.pumpAndSettle();
      expect(Undo.waiting, isFalse);
      expect(await Undo.run(), isFalse);
      expect(undone, 1);
    });
  });

  group('files from outside', () {
    test('they play without entering the library', () async {
      final store = await LibraryStore.open(':memory:');
      addTearDown(store.close);
      await store.addTracks([song('1')]);
      final played = await store.addForPlayback([song('9'), song('1')]);
      expect(played.map((t) => t.id), ['9', '1']);
      expect((await store.loadTracks()).map((t) => t.id), ['1']);
      // The queue can keep it for the next time the app opens.
      await store.savePlayback(played, 0, Duration.zero);
      expect((await store.loadPlayback()).queue.map((t) => t.id), ['9', '1']);
    });

    test('a folder brings its songs in order', () async {
      final folder = await Directory.systemTemp.createTemp('music-time-drop-');
      addTearDown(() => folder.delete(recursive: true));
      for (final name in ['b.mp3', 'a.flac', 'capa.jpg']) {
        File('${folder.path}/$name').writeAsBytesSync([1]);
      }
      expect(songsInside([folder.path]).map((path) => path.split(RegExp(r'[\\/]')).last), [
        'a.flac',
        'b.mp3',
      ]);
      expect(DraggedFiles.of([folder.path])!.folder, isTrue);
      expect(DraggedFiles.of(['${folder.path}/capa.jpg']), isNull);
      expect(DraggedFiles.of(['${folder.path}/a.flac'])!.folder, isFalse);
    });

    test('a playlist plays what the library and the computer have', () async {
      final folder = await Directory.systemTemp.createTemp('music-time-list-');
      addTearDown(() => folder.delete(recursive: true));
      final store = await LibraryStore.open(':memory:');
      addTearDown(store.close);
      String at(String name) => p.join(folder.path, name);
      final known = Track(
        id: 'known',
        title: 'Known',
        artist: 'Band',
        localPath: at('known.mp3'),
      );
      await store.addTracks([known]);
      await File(at('loose.wav')).writeAsBytes(wave(seconds: 1));
      // An old list, in Latin-1.
      await File(at('Dias de sol.m3u')).writeAsBytes(
        latin1.encode(
          '#EXTM3U\n#EXTINF:1,Band - Canção\nloose.wav\nknown.mp3\ngone.mp3\n',
        ),
      );
      expect(DraggedFiles.of([at('Dias de sol.m3u')])!.playlist, isTrue);
      final list = await readPlaylistFile(store, at('Dias de sol.m3u'), [
        known,
      ]);
      expect(list.name, 'Dias de sol');
      expect(list.songs.map((t) => p.basename(t.localPath!)), [
        'loose.wav',
        'known.mp3',
      ]);
      expect(list.missing, 1);
      expect((await store.loadTracks()).map((t) => t.id), ['known']);
      expect(await store.playlistNames(), isEmpty);
    });

    test('songs opened before the library is ready wait for it', () {
      final files = IncomingFiles.forTest()..open(['/a.mp3']);
      final opened = <String>[];
      files.onOpen = opened.addAll;
      expect(opened, ['/a.mp3']);
      files.open(['/b.mp3']);
      expect(opened, ['/a.mp3', '/b.mp3']);
    });

    testWidgets('each side of the window does one thing', (tester) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final files = IncomingFiles.forTest()..scale = () => 1;
      final chosen = <DropChoice>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DropOverlay(
              files: files,
              onChoice: (_, choice) => chosen.add(choice),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      );
      Future<void> send(String event, double x) async {
        await files.handle(
          MethodCall(event, {
            'paths': event == 'dragMove' ? <String>[] : ['/tmp/a.mp3'],
            'x': x,
            'y': 300,
          }),
        );
        await tester.pump(const Duration(milliseconds: 200));
      }

      await send('dragEnter', 100);
      expect(find.text('Tocar agora'), findsOneWidget);
      expect(find.text('Pôr na fila'), findsOneWidget);
      await send('dragMove', 1000);
      await send('dragLeave', 0);
      expect(find.byKey(const ValueKey('drop.overlay')), findsNothing);
      await send('dragEnter', 100);
      await send('drop', 100);
      await send('dragEnter', 100);
      await send('drop', 1000);
      expect(chosen, [DropChoice.play, DropChoice.queue]);
      expect(find.byKey(const ValueKey('drop.overlay')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('with the system', () {
    test('Windows: opens with it, in the tray, and stops', () async {
      final calls = <List<String>>[];
      String? value;
      final system = SystemIntegration(
        system: 'windows',
        executable: r'C:\Music Time\music_time.exe',
        run: (program, arguments) async {
          calls.add([program, ...arguments]);
          if (arguments.first == 'query') {
            return ProcessResult(1, value == null ? 1 : 0, value ?? '', '');
          }
          value = arguments.first == 'delete'
              ? null
              : arguments[arguments.indexOf('/d') + 1];
          return ProcessResult(1, 0, '', '');
        },
      );
      expect(await system.read(), (enabled: false, tray: false));
      await system.write((enabled: true, tray: false));
      expect(value, r'"C:\Music Time\music_time.exe"');
      await system.write((enabled: true, tray: true));
      expect(value, r'"C:\Music Time\music_time.exe" --tray');
      expect(await system.read(), (enabled: true, tray: true));
      await system.write((enabled: false, tray: false));
      expect(await system.read(), (enabled: false, tray: false));
      // Only the key of this user is touched.
      expect(
        calls.every((call) => call.any((part) => part.startsWith('HKCU'))),
        isTrue,
      );
    });

    test('Windows: each kind of file has its name and its icon', () async {
      final values = <String, String>{};
      final programs = <String>[];
      final system = SystemIntegration(
        system: 'windows',
        executable: r'C:\Music Time\music_time.exe',
        run: (program, arguments) async {
          programs.add(program);
          if (arguments.first == 'query') return ProcessResult(1, 1, '', '');
          if (arguments.first == 'add') {
            final name = arguments.contains('/v')
                ? arguments[arguments.indexOf('/v') + 1]
                : '';
            values['${arguments[1]}|$name'] =
                arguments[arguments.indexOf('/d') + 1];
          }
          return ProcessResult(1, 0, '', '');
        },
      );
      await system.openMusicFiles({'flac': 'Áudio FLAC'});
      const classes = r'HKCU\Software\Classes';
      const kinds = r'HKCU\Software\Music Time\Capabilities\FileAssociations';
      expect(values['$classes\\MusicTime.FLAC|'], 'Áudio FLAC');
      expect(
        values['$classes\\MusicTime.FLAC\\DefaultIcon|'],
        r'"C:\Music Time\music_time.exe",-202',
      );
      expect(
        values['$classes\\MusicTime.Playlist\\DefaultIcon|'],
        r'"C:\Music Time\music_time.exe",-207',
      );
      for (final extension in ['m3u8', 'm3u']) {
        expect(values['$kinds|.$extension'], 'MusicTime.Playlist');
      }
      expect(values.keys.where((key) => key.startsWith(kinds)), hasLength(9));
      expect(programs.last, 'explorer.exe');
      // The numbers are the ones of the icons inside the program.
      final numbers = File('windows/runner/resource.h').readAsStringSync();
      for (final (i, kind) in SystemIntegration.files.keys.indexed) {
        expect(numbers, contains('IDI_FILE_${kind.toUpperCase()} ${201 + i}'));
        expect(
          File('windows/runner/resources/files/$kind.ico').existsSync(),
          isTrue,
        );
        expect(File('assets/branding/files/$kind.svg').existsSync(), isTrue);
      }
    });

    test('Linux and macOS: a file of the user', () async {
      final home = await Directory.systemTemp.createTemp('music-time-home-');
      addTearDown(() => home.delete(recursive: true));
      for (final (name, program) in [
        ('linux', '/opt/music-time-preview/music_time'),
        ('macos', '/Applications/Music Time.app/Contents/MacOS/music_time'),
      ]) {
        final system = SystemIntegration(
          system: name,
          executable: program,
          environment: {'HOME': home.path},
        );
        expect((await system.read()).enabled, isFalse);
        await system.write((enabled: true, tray: name == 'linux'));
        expect(await system.read(), (enabled: true, tray: name == 'linux'));
        await system.write((enabled: false, tray: false));
        expect((await system.read()).enabled, isFalse);
      }
    });
  });

  test('the wave used by the audio tests is what it says', () {
    final bytes = wave(seconds: 1, amplitude: .5);
    expect(bytes.length, 44 + 48000 * 4);
  });
}

/// A stereo tone of 1 kHz in 48 kHz, 16 bits.
Uint8List wave({
  required int seconds,
  double amplitude = .1,
  double frequency = 1000,
}) {
  const rate = 48000;
  final bytes = Uint8List(44 + rate * 4 * seconds);
  final data = ByteData.sublistView(bytes);
  void text(int at, String value) =>
      bytes.setRange(at, at + value.length, value.codeUnits);
  text(0, 'RIFF');
  data.setUint32(4, bytes.length - 8, Endian.little);
  text(8, 'WAVEfmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little);
  data.setUint16(22, 2, Endian.little);
  data.setUint32(24, rate, Endian.little);
  data.setUint32(28, rate * 4, Endian.little);
  data.setUint16(32, 4, Endian.little);
  data.setUint16(34, 16, Endian.little);
  text(36, 'data');
  data.setUint32(40, bytes.length - 44, Endian.little);
  for (var i = 0; i < rate * seconds; i++) {
    final value =
        (math.sin(2 * math.pi * frequency * i / rate) * amplitude * 32767)
            .round();
    data.setInt16(44 + i * 4, value, Endian.little);
    data.setInt16(46 + i * 4, value, Endian.little);
  }
  return bytes;
}

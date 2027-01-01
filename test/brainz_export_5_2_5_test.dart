import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/library/brainz_export.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/persistence/scrobble_archive.dart';
import 'package:music_time/presentation/export_dialog.dart';
import 'package:music_time/presentation/ui_language.dart';

const library = [
  Track(
    id: 'a',
    localPath: 'a.mp3',
    title: 'Canção "um"',
    artist: 'Lina Vale',
    album: 'Night',
    duration: Duration(minutes: 3),
  ),
  Track(
    id: 'b',
    localPath: 'b.mp3',
    title: 'Blue (Remastered 2011)',
    artist: 'Glass Harbor',
    album: '',
  ),
  Track(id: 'c', localPath: 'c.mp3', title: 'Only a file', artist: '', album: ''),
];

Future<LibraryStore> prepared() async {
  final store = await LibraryStore.open(':memory:');
  await store.addTracks(library);
  Future<void> play(String id, String at) => store.database.insert('history', {
    'track_id': id,
    'started_at': DateTime.parse(at).toIso8601String(),
    'listened_ms': 180000,
  });
  await play('a', '2025-12-30T10:00:00Z');
  await play('b', '2026-01-02T10:00:00Z');
  await play('a', '2026-03-04T10:00:00Z');
  await play('c', '2026-03-04T11:00:00Z');
  await play('a', '2026-12-20T10:00:00Z');
  return store;
}

/// What the account has: one the app sent, and one another player told of
/// with another title and some seconds later.
Future<void> account(LibraryStore store) => ScrobbleArchive(store.database).save(
  'listenbrainz',
  'Gil',
  (from: 0, until: 4102444800),
  [
    Scrobble('Canção "um"', 'Lina Vale', '', DateTime.utc(2025, 12, 30, 10)),
    Scrobble('Blue', 'Glass Harbor', '', DateTime.utc(2026, 1, 2, 10, 0, 40)),
    Scrobble('Another', 'Lina Vale', '', DateTime.utc(2026, 3, 4, 10, 0, 20)),
  ],
);

void main() {
  test('the file is the one ListenBrainz gives and takes back', () async {
    final store = await prepared();
    final all = await brainzExport(
      store,
      library,
      user: 'Gil',
      onlyMissing: false,
    );
    expect((all.plays, all.told, all.nameless), (4, 0, 1));
    expect(all.parts.map((p) => p.name), [
      'listens/2025/12.jsonl',
      'listens/2026/1.jsonl',
      'listens/2026/3.jsonl',
      'listens/2026/12.jsonl',
    ]);
    final text = utf8.decode(
      ZLibDecoder(raw: true).convert(all.parts.first.packed),
    );
    expect(text, endsWith('\n'));
    expect(jsonDecode(text.trim()), {
      'listened_at': DateTime.utc(2025, 12, 30, 10).millisecondsSinceEpoch ~/ 1000,
      'track_metadata': {
        'artist_name': 'Lina Vale',
        'track_name': 'Canção "um"',
        'release_name': 'Night',
        'additional_info': {
          'submission_client': 'Music Time',
          'media_player': 'Music Time',
          'duration_ms': 180000,
        },
      },
    });

    // Read by another program, as the site does.
    final folder = await Directory.systemTemp.createTemp('export');
    final file = File('${folder.path}/listens.zip');
    await file.writeAsBytes(zipOf(all.parts, DateTime(2027, 1, 1, 12, 30)));
    const script =
        'import sys,json,zipfile\n'
        'z=zipfile.ZipFile(sys.argv[1])\n'
        'assert z.testzip() is None\n'
        'print(sum(1 for n in z.namelist() for l in z.open(n) if json.loads(l)["listened_at"]))';
    for (final python in ['python3', 'python']) {
      try {
        final result = await Process.run(python, ['-c', script, file.path]);
        if (result.exitCode == 9009) continue;
        expect(result.exitCode, 0, reason: '${result.stderr}');
        expect('${result.stdout}'.trim(), '4');
        break;
      } on ProcessException {
        continue;
      }
    }
    await folder.delete(recursive: true);
    await store.close();
  });

  test('without what the account has, and only of some days', () async {
    final store = await prepared();
    expect(await brainzKnown(store, 'Gil'), isFalse);
    await account(store);
    expect(await brainzKnown(store, 'gil'), isTrue);
    expect(await brainzKnown(store, 'other'), isFalse);
    final left = await brainzExport(
      store,
      library,
      user: 'Gil',
      onlyMissing: true,
    );
    expect((left.plays, left.told, left.nameless), (2, 2, 1));
    final march = await brainzExport(
      store,
      library,
      user: 'Gil',
      onlyMissing: false,
      days: (from: DateTime(2026, 3), to: DateTime(2026, 3, 31)),
    );
    expect((march.plays, march.nameless), (1, 1));
    await store.close();
  });

  for (final (width, language, brightness) in [
    (1280.0, 'pt', Brightness.light),
    (480.0, 'pt', Brightness.dark),
    (480.0, 'en', Brightness.light),
  ]) {
    testWidgets('the window saves the file, $width $language', (tester) async {
      tester.view
        ..physicalSize = Size(width, 860)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      late LibraryStore store;
      late Directory folder;
      await tester.runAsync(() async {
        store = await prepared();
        await account(store);
        folder = await Directory.systemTemp.createTemp('export');
      });
      var sheets = 0;
      await tester.pumpWidget(
        MaterialApp(
          locale: Locale(language),
          supportedLocales: const [Locale('pt'), Locale('en')],
          localizationsDelegates: const [
            UiLanguageDelegate(),
            ...GlobalMaterialLocalizations.delegates,
          ],
          theme: ThemeData(brightness: brightness),
          home: Scaffold(
            body: ExportDialog(
              store: store,
              library: library,
              user: 'Gil',
              first: () async => DateTime(2025),
              onSheet: () async => sheets++,
              choose: (name) async => '${folder.path}/$name',
              now: DateTime(2027, 1, 1, 12),
            ),
          ),
        ),
      );
      Future<void> until(Finder what) async {
        for (var i = 0; i < 200 && what.evaluate().isEmpty; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(what, findsOneWidget);
      }

      final count = find.byKey(const ValueKey('export.count'));
      await until(count);
      expect(tester.widget<Text>(count).data, startsWith('2 '));
      expect(tester.takeException(), isNull);
      await tester.tap(
        find.text(language == 'pt' ? 'Tudo o que tocou aqui' : 'Everything played here'),
      );
      await tester.pump();
      await until(count);
      expect(tester.widget<Text>(count).data, startsWith('4 '));
      await tester.tap(find.byKey(const ValueKey('export.save')));
      await until(find.byKey(const ValueKey('export.saved')));
      expect(
        File('${folder.path}/Music Time ListenBrainz 2027-01-01.zip').lengthSync(),
        greaterThan(300),
      );
      expect(sheets, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() async {
        await store.close();
        await folder.delete(recursive: true);
      });
    });
  }
}

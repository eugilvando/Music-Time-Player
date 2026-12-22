import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/infrastructure/lastfm.dart';
import 'package:music_time/library/listening_insights.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/presentation/listening_reports.dart';
import 'package:music_time/presentation/playlist_picker.dart';

import 'catalog_widget_test.dart' show drainCatalog, waitForCatalog;

void main() {
  testWidgets('a song goes to a playlist once and to a new one', (
    tester,
  ) async {
    final store = (await tester.runAsync(() => LibraryStore.open(':memory:')))!;
    const song = Track(
      id: 'one',
      title: 'Song',
      artist: 'Artist',
      localPath: 'C:/one.mp3',
    );
    late int road;
    await tester.runAsync(() async {
      await store.addTracks([song]);
      road = await store.createPlaylist('Road');
      final night = await store.createPlaylist('Night');
      await store.appendToPlaylist(night, 'one');
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PlaylistPicker(store: store, tracks: const [song]),
        ),
      ),
    );
    await waitForCatalog(tester, () => find.text('Road').evaluate().isNotEmpty);
    expect(find.text('Já está'), findsOneWidget);
    await tester.tap(find.byKey(ValueKey('playlist.pick.$road')));
    await waitForCatalog(
      tester,
      () => find.text('Já está').evaluate().length == 2,
    );
    // Tapping again does not repeat the song.
    await tester.tap(find.byKey(ValueKey('playlist.pick.$road')));
    await drainCatalog(tester);
    expect(await tester.runAsync(() => store.playlistTrackIds(road)), ['one']);
    await tester.tap(find.byKey(const ValueKey('playlist.pick.new')));
    await tester.pump();
    await tester.enterText(
      find.byKey(const ValueKey('playlist.pick.name')),
      'Sunday',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('playlist.pick.create')));
    await waitForCatalog(
      tester,
      () => find.text('Já está').evaluate().length == 3,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(store.close);
  });

  test('reports compare one month with the one before', () {
    final until = DateTime(2026, 12, 23);
    LastFmTrack play(String artist, String album, DateTime at) =>
        LastFmTrack('Song', artist, album, at.toUtc());
    final report = aggregateListening((
      base: null,
      user: 'me',
      from: DateTime(2026, 11).toUtc(),
      until: until.toUtc(),
      previousFrom: DateTime(2026, 9).toUtc(),
      events: [
        for (var i = 0; i < 9; i++) play('Old', 'Before', DateTime(2026, 11, 3)),
        play('Old', 'Before', DateTime(2026, 12, 2)),
        for (var i = 0; i < 6; i++) play('New', 'Now', DateTime(2026, 12, 5)),
      ],
      nextPage: 2,
      totalPages: 1,
      complete: true,
      invalid: 0,
    ));
    expect(reportPeriods(report, 'month'), [
      (key: '2026-12', plays: 7),
      (key: '2026-11', plays: 9),
    ]);
    expect(reportPeriods(report, 'year').single.plays, 16);
    final changes = reportChanges(report, '2026-12', '2026-11');
    expect(changes.risen, (key: 'new', from: 0, to: 6));
    expect(changes.fallen, (key: 'old', from: 9, to: 1));
    expect(changes.fresh?.plays, 6);
    // It is kept with the report, and old reports still open.
    final again = decodeListening(encodeListening(report));
    expect(again.months['2026-12']!.artists, {'old': 1, 'new': 6});
    final old = report.toJson()..remove('months');
    expect(ListeningReport.fromJson(old).months, isEmpty);
  });
}

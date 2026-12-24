import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/application/playlist_workshop.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/infrastructure/lastfm.dart';
import 'package:music_time/library/alternative_insights.dart';
import 'package:music_time/library/artist_similarity.dart';
import 'package:music_time/library/catalog.dart';
import 'package:music_time/library/insight_artist_templates.dart';
import 'package:music_time/library/library_desk.dart';
import 'package:music_time/library/listening_insights.dart';
import 'package:music_time/library/playlist_cover.dart';
import 'package:music_time/library/year_review.dart';
import 'package:music_time/library/year_reviews.dart';
import 'package:music_time/main.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/persistence/playlist_songs.dart';
import 'package:music_time/presentation/home_month.dart';
import 'package:music_time/presentation/listening_reports.dart';
import 'package:music_time/presentation/playlist_automatic.dart';
import 'package:music_time/presentation/playlist_cover_art.dart';
import 'package:music_time/presentation/playlist_cover_dialog.dart';
import 'package:music_time/presentation/playlist_covers.dart';
import 'package:music_time/presentation/playlist_editor.dart';
import 'package:music_time/presentation/playlist_generate.dart';
import 'package:music_time/presentation/playlist_recover.dart';
import 'package:music_time/presentation/ui_language.dart';
import 'package:music_time/presentation/vivid.dart';
import 'package:music_time/presentation/vivid_rows.dart';
import 'package:music_time/presentation/year_image.dart';
import 'package:music_time/settings/app_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<Uint8List> picture(int n) async {
  const inks = [
    Color(0xff1b1e2b), Color(0xffff7a59), Color(0xffffd166), Color(0xff7fd1c7),
    Color(0xff7d1d2f), Color(0xff214e9c), Color(0xffb7e07a), Color(0xffffb3a8), //
  ];
  final recorder = ui.PictureRecorder(), canvas = Canvas(recorder);
  canvas.drawRect(const Rect.fromLTWH(0, 0, 200, 200), Paint()..color = inks[n % 8]);
  canvas.drawCircle(Offset(60.0 + n * 9, 80), 52, Paint()..color = inks[(n + 3) % 8]);
  canvas.drawCircle(const Offset(140, 130), 40, Paint()..color = inks[(n + 5) % 8]);
  final image = await recorder.endRecording().toImage(200, 200);
  return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer
      .asUint8List();
}

const titles = [
  'Moonwalkers', 'Blue Paint', 'City Lights', 'Winter Road', 'Paper Boats',
  'Low Tide', 'First Light', 'Under the Sun', 'Night Drive', 'Low Sun', //
];
const artists = ['Lina Vale', 'Glass Harbor', 'Northbound', 'Os Vizinhos', 'Sol & Mar'];
const albums = ['Open Windows', 'Blue Horizon', 'After the Rain', 'Winter Road', 'Golden Hour'];

void main() {
  testWidgets('screens', (tester) async {
    SharedPreferences.setMockInitialValues({'visual.artist_photos': false});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => '.',
        );
    for (final font in {
      'Material Symbols Rounded': 'MaterialSymbolsRounded',
      'Inter': 'Inter',
      'Bricolage Grotesque': 'BricolageGrotesque',
      'Roboto': 'Inter',
    }.entries) {
      await tester.runAsync(() async {
        final bytes = await File('assets/fonts/${font.value}.ttf').readAsBytes();
        await (FontLoader(font.key)
              ..addFont(Future.value(ByteData.sublistView(bytes))))
            .load();
      });
    }
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late LibraryStore store;
    late AppSettings settings;
    late List<Track> tracks;
    late List<Uint8List> pictures;
    await tester.runAsync(() async {
      pictures = [for (var i = 0; i < 6; i++) await picture(i)];
      tracks = [
        for (var i = 0; i < 120; i++)
          Track(
            id: 't$i',
            localPath: 't$i.mp3',
            title: titles[i % 10] + (i < 10 ? '' : ' ${i ~/ 10 + 1}'),
            artist: artists[i * i % 5],
            album: albums[i * i % 5],
            year: 1990 + i % 30,
            genres: const ['Folk'],
            cover: pictures[i * i % 5],
            duration: Duration(seconds: 120 + i * 37 % 260),
          ),
      ];
      store = await LibraryStore.open(':memory:');
      await store.addTracks(tracks);
      for (final t in tracks) {
        await store.database.update('tracks', {'cover': t.cover}, where: 'id=?', whereArgs: [t.id]);
      }
      final batch = store.database.batch(), random = Random(3);
      for (var i = 0; i < 1300; i++) {
        batch.rawInsert(
          'INSERT OR IGNORE INTO history(track_id,started_at,listened_ms) VALUES(?,?,?)',
          [
            't${random.nextInt(random.nextInt(60) + 1)}',
            DateTime(2026, 11, 1 + (random.nextInt(4) == 0 ? 13 : random.nextInt(30)), 8 + random.nextInt(14), random.nextInt(60)).toUtc().toIso8601String(),
            230000,
          ],
        );
      }
      await batch.commit(noResult: true);
      settings = AppSettings(await SharedPreferences.getInstance());
    });
    final covers = PlaylistCovers(
      store: store,
      library: () => tracks,
      face: (_) async => pictures[5],
      songs: (n) => '$n músicas',
      random: Random(5),
    );
    final repository = AlternativeInsights(store, () => throw StateError('offline'), source: 'local');
    final now = DateTime(2026, 12, 3);
    final years = YearReviews(repository, now: () => now);
    final boundary = GlobalKey();
    var saved = 0;

    Future<void> settle() async {
      for (var i = 0; i < 14; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
        await tester.pump(const Duration(milliseconds: 60));
      }
    }

    Future<void> shot(String name) async {
      await settle();
      final wrong = tester.takeException();
      if (wrong != null) debugPrint('WRONG $name: $wrong');
      await tester.runAsync(() async {
        final render = boundary.currentContext!.findRenderObject() as RenderRepaintBoundary;
        final image = await render.toImage();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        final file = File('build/shots/${'${saved++}'.padLeft(2, '0')}-$name.png');
        await file.parent.create(recursive: true);
        await file.writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
    }

    late BuildContext context;
    Future<void> page(Size size, Widget child, {bool dark = true}) async {
      tester.view.physicalSize = size;
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundary,
          child: MaterialApp(
            key: UniqueKey(),
            debugShowCheckedModeBanner: false,
            locale: const Locale('pt'),
            supportedLocales: const [Locale('pt'), Locale('en')],
            localizationsDelegates: const [
              UiLanguageDelegate(),
              ...GlobalMaterialLocalizations.delegates,
            ],
            theme: musicTimeTheme(dark ? Brightness.dark : Brightness.light, const Color(0xffff5b4a)),
            home: Scaffold(
              body: Builder(builder: (value) {
                context = value;
                return Padding(padding: const EdgeInsets.all(24), child: child);
              }),
            ),
          ),
        ),
      );
    }

    final stuff = (await tester.runAsync(() => covers.stuffOf(tracks.take(42).toList())))!;
    const samples = [
      ('Fim de noite', CoverModel.disc, 0), ('Domingo', CoverModel.albums, 2),
      ('Viagem', CoverModel.name, 3), ('Rádio de Lina Vale', CoverModel.artist, 1),
      ('Dias de chuva', CoverModel.mosaic, 4), ('Acústico', CoverModel.disc, 6),
      ('Anos 90 BR', CoverModel.albums, 5), ('Clássicos do rock', CoverModel.name, 7),
      ('Café da manhã com a família', CoverModel.artist, 6), ('Estradas intermináveis', CoverModel.mosaic, 2), //
    ];
    await page(
      const Size(1300, 640),
      Wrap(spacing: 14, runSpacing: 14, children: [
        for (final side in [235.0, 80.0, 44.0])
          for (final (name, model, color) in samples)
            SizedBox(
              width: side,
              child: PlaylistCoverArt(
                style: CoverStyle(model: model, color: color, count: name == 'Viagem' || name == 'Anos 90 BR'),
                name: name,
                stuff: stuff,
                songs: '42 músicas',
              ),
            ),
      ]),
    );
    await shot('covers');

    await page(const Size(1280, 800), const SizedBox());
    showDialog<void>(
      context: context,
      builder: (_) => PlaylistCoverDialog(
        covers: covers, name: 'Fim de noite', stuff: stuff,
        style: const CoverStyle(model: CoverModel.disc),
      ),
    );
    await shot('cover-dialog');

    await page(const Size(1280, 800), const SizedBox());
    showNewPlaylist(context, covers: covers, store: store, tracks: tracks.take(24).toList(), name: 'Dias de chuva');
    await shot('new-playlist');

    await page(const Size(1280, 800), const SizedBox());
    showAutomaticPlaylist(context, settings: settings, store: store, tracks: tracks);
    await shot('automatic');

    await page(const Size(1280, 800), const SizedBox());
    await tester.runAsync(() async {
      await store.makePlaylistOf('Fim de noite', [for (final t in tracks.take(42)) t.id]);
      await store.makePlaylistOf('Domingo', ['t1']);
    });
    showRecoverPlaylist(
      context, store: store, at: DateTime(2026, 12, 20, 9, 10), name: 'Fim de noite',
      lists: [
        (name: 'Domingo', places: [(id: 't1', row: null)]),
        (name: 'Fim de noite', places: [for (final t in tracks.skip(6).take(38)) (id: t.id, row: null)]),
        (name: 'Viagem', places: [for (final t in tracks.take(9)) (id: t.id, row: null)]),
      ],
    );
    await shot('recover');

    final month = (await tester.runAsync(() => years.readMonth('me', 2026, 11, tracks)))!;
    final byId = {for (final t in tracks) t.id: t};
    final home = HomeMonth(
      preferences: await SharedPreferences.getInstance(),
      library: () => tracks, revision: () => 0, reviews: () => (years, 'me'),
      onOpen: (_) {}, now: () => now, wait: Duration.zero,
    );
    HomeMonth.shared = home;
    home
      ..shown = month
      ..face = tracks[0];
    await page(
      const Size(1440, 1240),
      SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          HomeMonthCard(library: tracks, photos: false, onPlay: (_, _, _) async {}),
          const SizedBox(height: 16),
          SizedBox(width: 1010, child: HomeMonthCard(library: tracks, photos: false, onPlay: (_, _, _) async {})),
          const SizedBox(height: 16),
          SizedBox(width: 400, child: HomeMonthCard(library: tracks, photos: false, onPlay: (_, _, _) async {})),
        ]),
      ),
    );
    await shot('home-month');

    final report = ListeningReport(
      user: 'me', from: DateTime(2025, 12), until: DateTime(2026, 12, 3), previousFrom: DateTime(2024, 12),
      updatedAt: now, nextPage: 1, totalPages: 1, complete: true, scrobbles: 5000, previousScrobbles: 0,
      tracks: const [],
      artists: [for (final a in artists) ListeningRank(title: a, artist: a, count: 90)],
      albums: [for (final (i, a) in albums.indexed) ListeningRank(title: a, artist: artists[i], count: 60)],
      days: {
        for (final (i, n) in [612, 540, 705, 820, 930, 760, 688, 1010, 884, 1120, 1088].indexed)
          '2026-${'${i + 1}'.padLeft(2, '0')}-02': n,
        '2026-12-02': 214,
      },
      previousTracks: const {},
      months: {
        for (var i = 1; i <= 12; i++)
          '2026-${'$i'.padLeft(2, '0')}': (
            artists: {searchKey(artists[i % 5]): 40},
            albums: {listeningTrackKey(artists[i % 5], albums[i % 5]): 30},
          ),
      },
    );
    for (final open in [null, '2026-11']) {
      await page(
        const Size(1440, 1000),
        SingleChildScrollView(
          child: ListeningReports(
            report: report, group: 'month', onGroup: (_) {},
            picture: (kind, row) => ToneCover(tracks[artists.indexOf(row.artist)], 48),
            onOpen: (_, _) => () {}, onPlay: (_, _) => () {}, onWiden: null, open: open,
            onOpenMonth: (_) {}, monthOf: (key) => month, faceOf: (_) => tracks[0],
            onImage: (_, _) {}, onPlayMonth: (_) {},
          ),
        ),
      );
      await shot('reports-${open ?? 'now'}');
    }

    await page(
      const Size(2300, 2000),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 1080, height: 1920, child: YearPoster(review: month, byId: byId, face: tracks[0], tone: violetTone)),
        const SizedBox(width: 40),
        SizedBox(width: 1080, height: 1080, child: YearPoster(review: month, byId: byId, face: tracks[0], tone: amberTone, tall: false)),
      ]),
    );
    await shot('poster');

    final workshop = PlaylistWorkshop(
      store: store, library: () => tracks, favorites: () => {'t1', 't2'},
      templates: InsightArtistTemplates(store, () async => throw StateError('offline')),
      similarity: ArtistSimilarity(store, () async => throw StateError('offline')),
      offline: () => true, unusable: () async => {}, desk: LibraryDesk.shared,
    );
    await page(const Size(1280, 860), const SizedBox());
    askPlaylistStart(context, canJoin: true);
    await shot('start');
    await page(const Size(1280, 860), const SizedBox());
    showGeneratePlaylist(context, workshop: workshop);
    await shot('generate');

    final id = (await tester.runAsync(() => store.makePlaylistOf('Estrada', [for (final t in tracks.take(20)) t.id])))!;
    final rows = (await tester.runAsync(() => store.playlistOccurrences(id)))!;
    await page(
      const Size(1440, 900),
      PlaylistEditor(
        store: store, id: id, name: 'Estrada', rows: rows, tracks: tracks.take(20).toList(), stats: const {},
        picture: ToneCover(tracks[0], 160), onRedo: () {}, onDone: (_) {},
      ),
    );
    await shot('editor');
    await tester.pumpWidget(const SizedBox());
  }, timeout: const Timeout(Duration(minutes: 8)));
}

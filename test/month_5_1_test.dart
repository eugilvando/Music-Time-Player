import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/library/alternative_insights.dart';
import 'package:music_time/library/catalog.dart';
import 'package:music_time/library/library_desk.dart';
import 'package:music_time/library/listening_insights.dart';
import 'package:music_time/library/year_review.dart';
import 'package:music_time/library/year_reviews.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/presentation/home_month.dart';
import 'package:music_time/presentation/listening_reports.dart';
import 'package:music_time/presentation/ui_language.dart';
import 'package:music_time/presentation/vivid.dart';
import 'package:music_time/presentation/year_image.dart';
import 'package:shared_preferences/shared_preferences.dart';

final library = [
  for (var i = 0; i < 12; i++)
    Track(
      id: 't$i',
      title: i == 0 ? 'A very long title that goes on and on ${'x ' * 30}' : 'Song $i',
      artist: 'Artist ${i % 3}',
      album: 'Album ${i % 3}',
      localPath: 't$i.mp3',
      duration: const Duration(minutes: 4),
    ),
];

final index = CatalogIndex(
  tracks: library,
  favorites: const {},
  offline: const {},
  stats: const {},
  sources: const {},
);

YearPlay play(int i, DateTime at, [int minutes = 4]) => (
  title: library[i].title,
  artist: library[i].artist,
  album: library[i].album,
  at: at,
  listened: Duration(minutes: minutes),
  id: i.isEven ? library[i].id : '',
);

/// Two plays in each day, more on the 14th.
MonthReview? month(int year, int number, {DateTime? now, int each = 2}) =>
    reviewMonth(index, (
      year: year,
      month: number,
      now: now ?? DateTime(2027, 6),
      plays: [
        play(5, DateTime(year, number).subtract(const Duration(minutes: 1))),
        for (var day = 1; day <= DateTime(year, number + 1, 0).day; day++)
          for (var n = 0; n < (day == 14 ? each * 3 : each); n++)
            play((day + n) % 12, DateTime(year, number, day, 23, 50)),
        play(5, DateTime(year, number + 1)),
      ],
    ));

Widget app(Widget child, {String language = 'pt', Brightness? light}) =>
    MaterialApp(
      theme: ThemeData(brightness: light ?? Brightness.dark),
      localizationsDelegates: const [
        UiLanguageDelegate(),
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: const [Locale('pt'), Locale('en')],
      locale: Locale(language),
      home: Scaffold(body: child),
    );

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => '.',
        );
  });

  test('a month counts its own days, whatever its size', () {
    for (final (year, number, days) in [
      (2026, 2, 28),
      (2028, 2, 29),
      (2026, 11, 30),
      (2026, 12, 31),
    ]) {
      final found = month(year, number, now: DateTime(2029))!;
      expect(found.parts, hasLength(days));
      expect(found.days, days);
      expect(found.plays, days * 2 + 4);
      expect(found.listened, Duration(minutes: 4 * (days * 2 + 4)));
      final most = found.parts.reduce((a, b) => a > b ? a : b);
      expect(found.parts.indexOf(most), 13);
      // Known by the id or by the names.
      expect(found.tracks.every((row) => row.id.isNotEmpty), isTrue);
    }
    // The current month goes until today.
    final now = month(2026, 12, now: DateTime(2026, 12, 24, 23, 59))!;
    expect(now.parts, hasLength(24));
    expect(now.plays, 24 * 2 + 4);
  });

  test('Home shows the period that ended, only in its days', () {
    expect(homePeriod(DateTime(2026, 12)), (year: 2026, month: 11));
    expect(homePeriod(DateTime(2026, 12, 7, 23, 59)), (year: 2026, month: 11));
    expect(homePeriod(DateTime(2026, 12, 8)), isNull);
    expect(homePeriod(DateTime(2027)), (year: 2026, month: null));
    expect(homePeriod(DateTime(2027, 1, 15, 23)), (year: 2026, month: null));
    expect(homePeriod(DateTime(2027, 1, 16)), isNull);
    expect(homePeriod(DateTime(2027, 2, 3)), (year: 2027, month: 1));
  });

  testWidgets('the picture of a month fits, in both formats', (tester) async {
    tester.view
      ..physicalSize = const Size(1200, 2000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final review in [
      month(2026, 2)!,
      month(2026, 9, each: 200)!,
      reviewMonth(index, (
        year: 2026,
        month: 5,
        now: DateTime(2027),
        plays: [play(0, DateTime(2026, 5, 9), 3)],
      ))!,
    ]) {
      for (final tall in [true, false]) {
        for (final language in ['pt', 'en']) {
          await tester.pumpWidget(
            app(
              OverflowBox(
                maxWidth: 1080,
                maxHeight: 1920,
                child: YearPoster(
                  review: review,
                  byId: {for (final t in library) t.id: t},
                  face: library.first,
                  tone: violetTone,
                  tall: tall,
                ),
              ),
              language: language,
            ),
          );
          await tester.pump(const Duration(milliseconds: 200));
          expect(tester.takeException(), isNull);
        }
      }
    }
    expect(find.text('1 song played'), findsOneWidget);
  });

  testWidgets('a month opens from its card and from its bar', (tester) async {
    tester.view
      ..physicalSize = const Size(1440, 2400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final report = ListeningReport(
      user: 'me',
      from: DateTime(2025, 12, 1),
      until: DateTime(2026, 12, 20),
      previousFrom: DateTime(2024, 12, 1),
      updatedAt: DateTime(2026, 12, 20),
      nextPage: 1,
      totalPages: 1,
      complete: true,
      scrobbles: 600,
      previousScrobbles: 0,
      tracks: const [],
      artists: const [],
      albums: const [],
      days: const {'2026-12-02': 100, '2026-11-14': 300, '2026-10-03': 200},
      previousTracks: const {},
    );
    String? open;
    final played = <String>[], pictures = <String>[];
    Future<void> show(double width) async {
      tester.view.physicalSize = Size(width, 2400);
      await tester.pumpWidget(
        app(
          StatefulBuilder(
            builder: (context, setState) => SingleChildScrollView(
              child: ListeningReports(
                report: report,
                group: 'month',
                onGroup: (_) {},
                picture: (_, _) => const SizedBox(),
                onOpen: (_, _) => null,
                onPlay: (_, _) => null,
                onWiden: null,
                open: open,
                onOpenMonth: (key) => setState(() => open = key),
                monthOf: (key) => month(
                  int.parse(key.substring(0, 4)),
                  int.parse(key.substring(5)),
                ),
                faceOf: (_) => library.first,
                onImage: (key, _) => pictures.add(key),
                onPlayMonth: played.add,
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull, reason: '$width');
    }

    await show(1440);
    expect(find.text('Meses anteriores'), findsOneWidget);
    await tester.tap(
      find.byKey(const ValueKey('insights.period.card.2026-11')),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(open, '2026-11');
    expect(find.text('Outros meses'), findsOneWidget);
    expect(find.text('64 faixas ouvidas'), findsOneWidget);
    expect(find.text('+50%'), findsOneWidget);
    expect(find.text('em relação a outubro'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('insights.month.play')));
    await tester.tap(find.byKey(const ValueKey('insights.month.image')));
    await tester.tap(
      find.byKey(const ValueKey('insights.month.image.2026-12')),
    );
    expect(played, ['2026-11']);
    expect(pictures, ['2026-11', '2026-12']);
    // The bars go from the oldest to the newest.
    await tester.tap(find.byKey(const ValueKey('insights.bar.2')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(open, '2026-12');
    open = '2026-10';
    for (final width in [900.0, 480.0]) {
      await show(width);
    }
  });

  testWidgets('the month on Home: shown, opened, closed and gone', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    var now = DateTime(2026, 12, 1, 0, 5);
    late LibraryStore store;
    final desk = LibraryDesk.shared;
    await tester.runAsync(() async {
      store = await LibraryStore.open(':memory:');
      await store.addTracks(library);
      final batch = store.database.batch();
      for (var i = 0; i < 90; i++) {
        batch.insert('history', {
          'track_id': 't${i % 12}',
          'started_at': DateTime(2026, 11, 1 + i % 30, 12 + i ~/ 30, i % 60)
              .toUtc()
              .toIso8601String(),
          'listened_ms': 240000,
        });
      }
      await batch.commit(noResult: true);
    });
    final opened = <({int year, int? month})>[];
    final home = HomeMonth(
      preferences: preferences,
      library: () => library,
      revision: () => 0,
      reviews: () => (
        YearReviews(
          AlternativeInsights(
            store,
            () => throw StateError('offline'),
            source: 'local',
          ),
          now: () => now,
        ),
        'Music Time',
      ),
      onOpen: opened.add,
      now: () => now,
      wait: const Duration(milliseconds: 20),
    );
    HomeMonth.shared = home;
    addTearDown(() async {
      home.dispose();
      desk.close();
      await tester.runAsync(store.close);
    });

    Future<void> show(double width, [Brightness light = Brightness.dark]) async {
      tester.view.physicalSize = Size(width, 900);
      await tester.pumpWidget(
        app(
          SingleChildScrollView(
            child: HomeMonthCard(
              library: library,
              photos: false,
              onPlay: (_, _, _) async {},
            ),
          ),
          light: light,
        ),
      );
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await tester.pump(const Duration(milliseconds: 30));
      }
      expect(tester.takeException(), isNull, reason: '$width');
    }

    for (final width in [1440.0, 1100.0, 760.0, 420.0]) {
      await show(width);
      expect(find.text('Seu novembro\nem música'), findsOneWidget);
    }
    await show(1440, Brightness.light);
    expect(find.text('90 faixas ouvidas'), findsOneWidget);
    expect(find.text('360 min'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('home.month.open')));
    expect(opened.single, (year: 2026, month: 11));

    // On the eighth day it leaves by itself.
    now = DateTime(2026, 12, 8);
    await show(1430);
    expect(find.byKey(const ValueKey('home.month.open')), findsNothing);
    now = DateTime(2026, 12, 2);
    await show(1440);
    await tester.tap(find.byKey(const ValueKey('home.month.hide')));
    await tester.pump();
    expect(find.byKey(const ValueKey('home.month.open')), findsNothing);
    await show(1430);
    expect(find.byKey(const ValueKey('home.month.open')), findsNothing);
    expect(preferences.getString(HomeMonth.hiddenKey), '2026-11');
    await tester.pumpWidget(const SizedBox());
  });
}

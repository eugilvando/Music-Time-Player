import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_color_utilities/material_color_utilities.dart';
import 'package:music_time/application/report_info.dart';
import 'package:music_time/application/update_check.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/presentation/about_page.dart';
import 'package:music_time/presentation/cover_accent.dart';
import 'package:music_time/presentation/ui_language.dart';
import 'package:music_time/presentation/whats_new.dart';
import 'package:music_time/settings/app_settings.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

AppRelease release(String version) => AppRelease(
  version,
  Uri.parse('$publicRepository/releases/tag/v$version'),
);

Widget app(Widget child, {String language = 'pt', double scale = 1}) =>
    MaterialApp(
      locale: Locale(language),
      supportedLocales: const [Locale('en'), Locale('pt')],
      localizationsDelegates: const [
        UiLanguageDelegate(),
        ...GlobalMaterialLocalizations.delegates,
      ],
      builder: (context, page) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: page!,
      ),
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );

Future<Uint8List> cover(Color back, [Color? detail, double side = 0]) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    ..drawRect(const Rect.fromLTWH(0, 0, 240, 240), Paint()..color = back);
  if (detail != null) {
    canvas.drawRect(
      Rect.fromLTWH(100, 100, side, side),
      Paint()..color = detail,
    );
  }
  final image = await recorder.endRecording().toImage(240, 240);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('checking by itself', () {
    late DateTime now;
    late int asked;
    late AppRelease? online;
    var broken = false;
    Future<UpdateWatch> watch([Map<String, Object> saved = const {}]) async {
      SharedPreferences.setMockInitialValues(saved);
      final value = UpdateWatch(
        await SharedPreferences.getInstance(),
        platform: 'windows',
        version: () async => '5.1.0',
        search: (_) async {
          asked++;
          if (broken) throw StateError('offline');
          return online;
        },
        now: () => now,
      );
      addTearDown(value.dispose);
      return value;
    }

    setUp(() {
      now = DateTime(2026, 12, 24, 9);
      asked = 0;
      online = null;
      broken = false;
    });

    test('is on, once a week, and each period waits its time', () async {
      final value = await watch();
      expect(value.period, 'week');
      expect(value.due, isTrue);
      await value.automatic();
      expect(asked, 1);
      for (final (period, days) in [('day', 1), ('week', 7), ('month', 30)]) {
        await value.setPeriod(period);
        await value.check();
        final before = asked;
        now = now.add(Duration(days: days) - const Duration(minutes: 1));
        await value.automatic();
        expect(asked, before, reason: '$period: early');
        now = now.add(const Duration(minutes: 1));
        await value.automatic();
        expect(asked, before + 1, reason: '$period: on time');
      }
    });

    test('never asks nothing, nor does the offline mode', () async {
      final value = await watch({UpdateWatch.periodKey: 'never'});
      await value.automatic();
      await value.setPeriod('day');
      await value.automatic(offline: true);
      expect(asked, 0);
      await value.setPeriod('bogus');
      expect(value.period, 'day');
    });

    test('a clock that went back does not stop it', () async {
      final value = await watch({
        UpdateWatch.lastKey: DateTime(2030).millisecondsSinceEpoch,
      });
      expect(value.due, isTrue);
      await value.automatic();
      expect(asked, 1);
      expect(value.due, isFalse);
    });

    test('announces each version once', () async {
      online = release('5.1.1');
      final value = await watch();
      final first = await value.automatic();
      expect(first?.version, '5.1.1');
      expect(UpdateWatch.waiting.value, isTrue);
      await value.told(first!);
      now = now.add(const Duration(days: 8));
      expect(await value.automatic(), isNull);
      expect(UpdateWatch.waiting.value, isTrue);
      online = release('5.2.0');
      now = now.add(const Duration(days: 8));
      expect((await value.automatic())?.version, '5.2.0');
      await value.setPeriod('never');
      expect(UpdateWatch.waiting.value, isFalse);
    });

    test('the same or an older version is no news', () async {
      final value = await watch();
      for (final version in ['5.1.0', '5.0.9']) {
        online = release(version);
        await value.check();
        expect(value.answer, UpdateAnswer.latest);
        expect(value.found, isNull);
      }
      expect(UpdateWatch.waiting.value, isFalse);
    });

    test('a failure is silent and does not count as a check', () async {
      broken = true;
      final value = await watch();
      expect(await value.automatic(), isNull);
      expect(value.answer, UpdateAnswer.failed);
      expect(value.last, isNull);
      expect(value.due, isTrue);
      expect(value.checking, isFalse);
    });

    test('remembers what it found until it is installed', () async {
      final page = '$publicRepository/releases/tag/v5.1.1';
      final value = await watch({UpdateWatch.foundKey: '5.1.1 $page'});
      await value.restore();
      expect(value.found?.version, '5.1.1');
      final updated = await watch({
        UpdateWatch.foundKey: '5.1.0 $publicRepository/releases/tag/v5.1.0',
      });
      await updated.restore();
      expect(updated.found, isNull);
    });

    test('macOS recognizes its package', () {
      Map<String, Object> row(String asset) => {
        'tag_name': 'v5.1.1',
        'draft': false,
        'prerelease': false,
        'html_url': '$publicRepository/releases/tag/v5.1.1',
        'assets': [
          {'name': asset, 'state': 'uploaded'},
        ],
      };
      expect(
        selectRelease([row('MusicTime-5.1.1-macos-preview.zip')], 'macos')
            ?.version,
        '5.1.1',
      );
      expect(
        selectRelease([row('MusicTime-Setup-5.1.1.exe')], 'macos'),
        isNull,
      );
    });
  });

  group('about', () {
    setUp(() {
      PackageInfo.setMockInitialValues(
        appName: 'Music Time',
        packageName: 'music_time',
        version: '5.1.0',
        buildNumber: '89',
        buildSignature: '',
      );
    });

    testWidgets('the period, the found version and the report', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final watch = UpdateWatch(
        await SharedPreferences.getInstance(),
        platform: 'windows',
        version: () async => '5.1.0',
        search: (_) async => release('5.1.1'),
        now: () => DateTime(2026, 12, 24, 9),
      );
      addTearDown(watch.dispose);
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      tester.view
        ..physicalSize = const Size(900, 2400)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        app(
          MusicTimeAbout(updates: watch, report: (v) async => 'Music Time $v'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('about.download')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('about.check')));
      await tester.pumpAndSettle();
      expect(find.text('Nova versão disponível: 5.1.1'), findsOneWidget);
      expect(find.byKey(const ValueKey('about.download')), findsOneWidget);
      await tester.tap(find.text('Nunca'));
      await tester.pumpAndSettle();
      expect(watch.period, 'never');
      await tester.tap(find.byKey(const ValueKey('about.report')));
      await tester.pumpAndSettle();
      expect(copied, 'Music Time 5.1.0+89');
      expect(find.text('Informações copiadas.'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('about.news')));
      await tester.pumpAndSettle();
      expect(find.byType(NewsDialog), findsOneWidget);
    });

    for (final language in ['pt', 'en']) {
      testWidgets('fits a narrow window with big letters in $language', (
        tester,
      ) async {
        SharedPreferences.setMockInitialValues({});
        final watch = UpdateWatch(
          await SharedPreferences.getInstance(),
          platform: 'windows',
          version: () async => '5.1.0',
        );
        addTearDown(watch.dispose);
        tester.view
          ..physicalSize = const Size(420, 800)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          app(
            MusicTimeAbout(updates: watch, report: (_) async => ''),
            language: language,
            scale: 1.8,
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text(language == 'en' ? 'Take the survey' : 'Responder à pesquisa'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      });
    }

    test('one form for each language', () {
      expect(surveyPortuguese, isNot(surveyEnglish));
      for (final address in [surveyPortuguese, surveyEnglish]) {
        expect(Uri.parse(address).host, 'docs.google.com');
      }
    });
  });

  test('the report has numbers and kinds, never names', () {
    for (final english in [false, true]) {
      final text = reportInfo(
        english: english,
        version: '5.1.0+89',
        system: 'windows  "Windows 11 Pro"\n10.0',
        window: (1440, 900, 1.25),
        songs: 28000,
        playlists: 105,
        plays: 9184,
        sources: [
          (kind: 'local', available: true),
          (kind: 'local', available: true),
          (kind: 'webdav', available: false),
          (kind: 'Servidor do Gil', available: true),
        ],
        offline: true,
        theme: 'dark',
        layout: 'top menu',
      );
      expect(text, contains('Music Time 5.1.0+89'));
      expect(text, contains('28000'));
      expect(text, contains('125%'));
      expect(text, contains('WebDAV'));
      expect(text, contains(english ? '1 unavailable' : '1 indisponível'));
      expect(text, contains('× 2'));
      expect(text, isNot(contains('Gil')));
    }
  });

  group("what's new", () {
    test('only for who already used the app, and once', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      expect(await newsPending(prefs, firstUse: true), isFalse);
      expect(await newsPending(prefs, firstUse: false), isFalse);
      SharedPreferences.setMockInitialValues({newsKey: '5.0'});
      final older = await SharedPreferences.getInstance();
      expect(await newsPending(older, firstUse: false), isTrue);
    });

    for (final size in [const Size(1200, 900), const Size(400, 560)]) {
      testWidgets('opens, is noted and closes at ${size.width}', (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        tester.view
          ..physicalSize = size
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          app(
            Builder(
              builder: (context) => TextButton(
                onPressed: () => showNews(
                  context,
                  preferences: prefs,
                  onNotes: () async {},
                ),
                child: const Text('open'),
              ),
            ),
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(find.text('Novo na 5.1'), findsOneWidget);
        expect(prefs.getString(newsKey), newsVersion);
        expect(tester.takeException(), isNull);
        await tester.tap(find.byKey(const ValueKey('news.continue')));
        await tester.pumpAndSettle();
        expect(find.byType(NewsDialog), findsNothing);
      });
    }
  });

  group('color of the cover', () {
    const beige = Color(0xffd9cdb8), dark = Color(0xff1d1c1a);
    test('a vivid detail wins over beige, brown and black', () async {
      for (final back in [beige, dark, const Color(0xff8f8f8f)]) {
        final color = await accentFromImage(
          await cover(back, const Color(0xffd3202a), 60),
        );
        expect(color, isNotNull, reason: '$back');
        final hue = Hct.fromInt(color!).hue;
        expect(hue < 45 || hue > 345, isTrue, reason: '$back: $hue');
      }
    });

    test('a dot of color and covers without it stay on the fallback', () async {
      expect(
        await accentFromImage(await cover(beige, const Color(0xffd3202a), 18)),
        isNull,
      );
      expect(await accentFromImage(await cover(beige)), isNull);
      expect(
        await accentFromImage(await cover(Colors.black, Colors.white, 90)),
        isNull,
      );
    });

    test('a cover that arrives later gives its color', () async {
      SharedPreferences.setMockInitialValues({'visual.accent_source': 'cover'});
      final settings = AppSettings(await SharedPreferences.getInstance());
      addTearDown(settings.dispose);
      Uint8List? bytes;
      var fail = true;
      final accent = CoverAccent(settings, (_) async {
        if (fail) throw StateError('busy');
        return bytes;
      });
      final song = Track(
        id: '1',
        title: 'One',
        artist: 'Northbound',
        album: 'After the Rain',
        duration: const Duration(minutes: 3),
        coverAvailable: true,
      );
      await accent.update(song);
      fail = false;
      await accent.update(song);
      expect(settings.coverAccent, isNull);
      bytes = await cover(const Color(0xff1b8a3a));
      await accent.update(song);
      expect(settings.coverAccent, isNotNull);
    });
  });
}

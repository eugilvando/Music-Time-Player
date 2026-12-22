import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_color_utilities/material_color_utilities.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/main.dart';
import 'package:music_time/persistence/app_data.dart';
import 'package:music_time/presentation/cover_accent.dart';
import 'package:music_time/presentation/design_tokens.dart';
import 'package:music_time/presentation/icon_licenses.dart';
import 'package:music_time/settings/app_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<Uint8List> _png(List<Color> stripes) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  for (var i = 0; i < stripes.length; i++) {
    canvas.drawRect(
      Rect.fromLTWH(i * 120.0 / stripes.length, 0, 120.0 / stripes.length, 120),
      Paint()..color = stripes[i],
    );
  }
  final image = await recorder.endRecording().toImage(120, 120);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}

Track _track(String id, String album, {Uint8List? cover}) => Track(
  id: id,
  title: 'Track $id',
  artist: 'Northbound',
  album: album,
  duration: const Duration(minutes: 3),
  cover: cover,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('fonts', () {
    test('every bundled family is declared with four weights and a licence', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      for (final family in AppSettings.bundledFonts) {
        expect(pubspec, contains('    - family: $family\n'), reason: family);
        expect(bundledFontLicenses.keys, contains(family), reason: family);
        final licence = 'assets/fonts/${bundledFontLicenses[family]}';
        expect(File(licence).existsSync(), isTrue, reason: licence);
        expect(pubspec, contains('    - $licence\n'), reason: licence);
      }
      for (final asset in RegExp(
        r'asset: (assets/fonts/\S+\.ttf)',
      ).allMatches(pubspec)) {
        expect(File(asset.group(1)!).existsSync(), isTrue, reason: asset[1]);
      }
      expect(
        RegExp(r'assets/fonts/extra/Sora-\d+\.ttf').allMatches(pubspec),
        hasLength(4),
      );
    });

    test('display faces stay out of texts and titles follow the primary font', () async {
      SharedPreferences.setMockInitialValues({
        'visual.primary_font_family': 'Unbounded',
        'visual.secondary_font_family': 'Syne',
      });
      final settings = AppSettings(await SharedPreferences.getInstance());
      addTearDown(settings.dispose);
      expect(settings.primaryFont, 'Unbounded');
      expect(settings.secondaryFont, 'Inter');
      expect(AppSettings.textFontFamilies.keys, isNot(contains('Syne')));
      expect(AppSettings.textFontFamilies.keys, contains('Space Grotesk'));
      expect(AppSettings.fontFamilies.keys, contains('Funnel Display'));
      final theme = musicTimeTheme(Brightness.dark, Colors.red, settings);
      expect(theme.textTheme.headlineLarge!.fontFamily, 'Unbounded');
      expect(MtDesign.headingFont, 'Unbounded');
      expect(MtDesign.brandFont, 'Bricolage Grotesque');
      await settings.updateVisual('primary_font_family', 'Sora');
      musicTimeTheme(Brightness.dark, Colors.red, settings);
      expect(MtDesign.headingFont, 'Sora');
    });
  });

  group('cover accent', () {
    test('vivid pixels give an accent, gray ones give none', () async {
      final red = await accentFromPixels([
        for (var i = 0; i < 900; i++) 0xffc62828,
        for (var i = 0; i < 300; i++) 0xff101010,
      ]);
      expect(red, isNotNull);
      final hct = Hct.fromInt(red!);
      expect(hct.tone, closeTo(62, 2));
      expect(hct.chroma, greaterThan(40));
      expect(hct.hue < 45 || hct.hue > 340, isTrue, reason: '${hct.hue}');
      final blue = Hct.fromInt(
        (await accentFromPixels([for (var i = 0; i < 900; i++) 0xff1e3a8a]))!,
      );
      expect(blue.hue, inInclusiveRange(240, 300));
      expect(
        await accentFromPixels([
          for (var i = 0; i < 600; i++) 0xff7a7a7a,
          for (var i = 0; i < 600; i++) 0xfff2f2f2,
          for (var i = 0; i < 600; i++) 0xff111111,
        ]),
        isNull,
      );
      expect(await accentFromPixels(const []), isNull);
    });

    test('encoded covers are read and colorless ones fall back', () async {
      final green = await accentFromImage(
        await _png([const Color(0xff1b8a3a), const Color(0xff2fb14f)]),
      );
      expect(green, isNotNull);
      expect(Hct.fromInt(green!).hue, inInclusiveRange(110, 170));
      expect(
        await accentFromImage(
          await _png([Colors.black, Colors.white, const Color(0xff808080)]),
        ),
        isNull,
      );
    });

    test('source choice, effective accent, backup and reset', () async {
      SharedPreferences.setMockInitialValues({'accent': 0xFF2F7BFF});
      final prefs = await SharedPreferences.getInstance();
      final settings = AppSettings(prefs);
      addTearDown(settings.dispose);
      expect(settings.accentSource, 'manual');
      settings.receiveCoverAccent(0xff00aa55);
      expect(settings.effectiveAccent, 0xFF2F7BFF);
      await settings.setAccentSource('cover');
      expect(settings.accentSource, 'cover');
      expect(settings.visualBool('system_accent', fallback: false), isFalse);
      expect(settings.effectiveAccent, 0xff00aa55);
      settings.receiveCoverAccent(null);
      expect(settings.effectiveAccent, 0xFF2F7BFF);
      await settings.setAccentSource('system');
      expect(settings.accentSource, 'system');
      expect(settings.visualBool('system_accent', fallback: false), isTrue);
      await settings.setAccentSource('cover');
      expect(
        AppData.preferences(prefs)['visual.accent_source'],
        'cover',
      );
      expect(
        AppData.validPreferenceType('visual.accent_source', 'cover'),
        isTrue,
      );
      expect(
        AppData.validPreferenceType('visual.accent_source', 'sunset'),
        isFalse,
      );
      await settings.resetAppearance();
      expect(settings.accentSource, 'manual');
    });

    test('one reading per album and none while the source is manual', () async {
      // Now playing filled with the color of the cover reads it too.
      SharedPreferences.setMockInitialValues({
        'visual.now_playing_fill': false,
      });
      final settings = AppSettings(await SharedPreferences.getInstance());
      addTearDown(settings.dispose);
      final cover = await _png([const Color(0xffd32f2f)]);
      var loads = 0;
      final accent = CoverAccent(settings, (_) async {
        loads++;
        return cover;
      });
      final first = Track(
        id: '1',
        title: 'One',
        artist: 'Northbound',
        album: 'After the Rain',
        duration: const Duration(minutes: 3),
        coverAvailable: true,
      );
      await accent.update(first);
      expect(loads, 0);
      expect(settings.coverAccent, isNull);
      await settings.setAccentSource('cover');
      await accent.update(first);
      expect(loads, 1);
      expect(settings.coverAccent, isNotNull);
      final red = settings.coverAccent;
      await accent.update(
        Track(
          id: '2',
          title: 'Two',
          artist: 'Northbound',
          album: 'After the Rain',
          duration: const Duration(minutes: 3),
          coverAvailable: true,
        ),
      );
      expect(loads, 1);
      await accent.update(_track('3', 'Gray Days', cover: await _png([Colors.grey])));
      expect(settings.coverAccent, isNull);
      expect(settings.effectiveAccent, settings.accent);
      await accent.update(first);
      expect(loads, 1, reason: 'the album color is kept');
      expect(settings.coverAccent, red);
      await accent.update(null);
      expect(settings.coverAccent, red);
    });
  });

  testWidgets('big titles shrink long words instead of breaking them', (
    tester,
  ) async {
    double sizeIn(double width, String text) {
      final finder = find.text(text);
      return tester.widget<Text>(finder).style!.fontSize!;
    }

    await tester.pumpWidget(
      const MaterialApp(
        home: Column(
          children: [
            SizedBox(
              width: 200,
              child: FittedTitle(
                'Daydreaming',
                style: TextStyle(fontSize: 64),
              ),
            ),
            SizedBox(
              width: 900,
              child: FittedTitle('Short words', style: TextStyle(fontSize: 64)),
            ),
          ],
        ),
      ),
    );
    expect(sizeIn(200, 'Daydreaming'), lessThan(64));
    expect(sizeIn(200, 'Daydreaming'), greaterThanOrEqualTo(22));
    expect(sizeIn(900, 'Short words'), 64);
  });
}

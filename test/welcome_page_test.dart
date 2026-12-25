import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/presentation/design_tokens.dart';
import 'package:music_time/presentation/palette.dart';
import 'package:music_time/presentation/playlist_cover_art.dart';
import 'package:music_time/presentation/ui_language.dart';
import 'package:music_time/presentation/vivid.dart';
import 'package:music_time/presentation/welcome_page.dart';
import 'package:music_time/settings/app_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<AppSettings> open(
    WidgetTester tester,
    Map<String, Object> saved, {
    Size size = const Size(1440, 1300),
  }) async {
    SharedPreferences.setMockInitialValues(saved);
    final settings = AppSettings(await SharedPreferences.getInstance());
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ListenableBuilder(
        listenable: settings,
        builder: (context, _) => MaterialApp(
          locale: Locale(settings.language),
          supportedLocales: const [Locale('pt'), Locale('en')],
          localizationsDelegates: const [
            UiLanguageDelegate(),
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: WelcomeGate(
            settings: settings,
            returning: true,
            child: const Text('the app'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return settings;
  }

  Future<void> choose(WidgetTester tester, String key) async {
    final target = find.byKey(ValueKey('welcome.$key'));
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets('welcome asks one thing at a time and only changes the look', (
    tester,
  ) async {
    final settings = await open(tester, {
      'visual.language': 'pt',
      'theme': 'dark',
      'visual.classic_navigation': true,
    });
    expect(find.text('the app'), findsNothing);
    expect(find.text('Idioma'), findsOneWidget);
    expect(find.byKey(const ValueKey('welcome.back')), findsNothing);
    await choose(tester, 'language.en');
    expect(find.text('Language'), findsOneWidget);
    await choose(tester, 'language.pt');
    await choose(tester, 'next');
    await choose(tester, 'theme.light');
    await choose(tester, 'background.cover');
    await choose(tester, 'next');
    await choose(tester, 'accent.ff5573fd');
    expect(settings.accent, 0xFF5573FD);
    await choose(tester, 'accent.cover');
    await choose(tester, 'next');
    expect(find.text('Dar um tchan?'), findsOneWidget);
    await choose(tester, 'pop.off');
    expect(PaletteScope.colorful(settings), isFalse);
    // Going back keeps what was chosen.
    await choose(tester, 'back');
    expect(settings.accentSource, 'cover');
    await choose(tester, 'step.4');
    await choose(tester, 'letters.large');
    await choose(tester, 'navigation.top');
    expect(settings.mode, ThemeMode.light);
    expect(settings.visualChoice('background', ''), 'cover');
    expect(settings.visualNumber('font_body', 0), closeTo(16.1, .01));
    expect(settings.visualBool('classic_navigation'), false);
    expect(settings.accentSource, 'cover');
    await choose(tester, 'done');
    expect(find.text('the app'), findsOneWidget);
    expect(WelcomeGate.pending(settings), false);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    settings.dispose();
  });

  testWidgets('skipping gives everything back, on any step', (tester) async {
    final settings = await open(tester, {
      'visual.language': 'pt',
      'theme': 'dark',
      'accent': 0xFF1FC46A,
      'visual.background': 'blur',
    });
    await choose(tester, 'language.en');
    await choose(tester, 'step.1');
    await choose(tester, 'theme.light');
    await choose(tester, 'background.solid');
    await choose(tester, 'step.2');
    await choose(tester, 'accent.ffff4f8b');
    await choose(tester, 'step.3');
    await choose(tester, 'pop.off');
    await choose(tester, 'step.4');
    await choose(tester, 'letters.small');
    await choose(tester, 'navigation.side');
    await choose(tester, 'skip');
    expect(find.text('the app'), findsOneWidget);
    expect(settings.language, 'pt');
    expect(settings.mode, ThemeMode.dark);
    expect(settings.accent, 0xFF1FC46A);
    expect(settings.visualChoice('background', ''), 'blur');
    expect(PaletteScope.colorful(settings), isTrue);
    expect(settings.preferences.containsKey('visual.font_body'), isFalse);
    expect(settings.visualBool('classic_navigation', fallback: false), false);
    await tester.pumpWidget(const SizedBox());
    settings.dispose();
  });

  testWidgets('it does not return, and every step fits every window', (
    tester,
  ) async {
    final seen = await open(tester, {'design_version': WelcomeGate.design});
    expect(find.text('the app'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    seen.dispose();
    for (final size in const [
      Size(420, 700),
      Size(720, 560),
      Size(1000, 620),
      Size(1440, 900),
    ]) {
      for (final language in ['pt', 'en']) {
        final settings = await open(tester, {
          'visual.language': language,
          'visual.font_title': 22 * 1.15,
          'visual.font_body': 14 * 1.15,
        }, size: size);
        expect(find.text('the app'), findsNothing);
        for (var i = 0; i < 5; i++) {
          await choose(tester, 'step.$i');
          expect(tester.takeException(), isNull, reason: '$size $language $i');
        }
        await tester.pumpWidget(const SizedBox());
        settings.dispose();
      }
    }
  });

  testWidgets('it opens again over the app and leaves without changing', (
    tester,
  ) async {
    final settings = await open(tester, {
      'design_version': WelcomeGate.design,
      'visual.language': 'pt',
    });
    final context = tester.element(find.text('the app'));
    unawaited(WelcomePage.redo(context, settings));
    await tester.pumpAndSettle();
    expect(find.text('Sair sem mudar'), findsOneWidget);
    await choose(tester, 'step.3');
    await choose(tester, 'pop.off');
    await choose(tester, 'skip');
    expect(PaletteScope.colorful(settings), isTrue);
    expect(find.text('the app'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    settings.dispose();
  });

  group('one accent for every card', () {
    tearDown(() => Palette.follow(null));
    const tones = [
      violetTone,
      amberTone,
      tealTone,
      roseTone,
      blueTone,
      limeTone,
      plumTone,
      clayTone,
    ];

    test('on, the colors are the ones of always', () {
      expect(violetTone.paper, const Color(0xff5b3fc4));
      expect(amberTone.ghost, const Color(0xffd99b1e));
      expect(vividColor(const Color(0xffc9b6ff)), const Color(0xffc9b6ff));
    });

    test('off, text stays readable and neighbors apart in every accent', () {
      for (final value in [
        ...AppSettings.accents.keys,
        // From covers: gray, very light and very dark.
        0xff808080,
        0xfff6f1c8,
        0xff14202b,
      ]) {
        final accent = Color(value);
        expect(Palette.follow(accent), isTrue);
        expect(Palette.follow(accent), isFalse);
        for (final tone in tones) {
          expect(
            contrastRatio(tone.paper, tone.ink),
            greaterThanOrEqualTo(4.5),
            reason: '${value.toRadixString(16)} ${tones.indexOf(tone)}',
          );
        }
        final papers = {for (final tone in tones) tone.paper};
        expect(papers, hasLength(tones.length));
        // A picture to share keeps its own color.
        expect(violetTone.fixed.paper, const Color(0xff5b3fc4));
        expect(coverTones.first.paper, const Color(0xff5b3fc4));
      }
    });

    test('the accents follow the rule of the text over them', () {
      for (final value in AppSettings.accents.keys) {
        expect(
          contrastRatio(Color(value), onAccentColor(Color(value))),
          greaterThanOrEqualTo(4.3),
          reason: value.toRadixString(16),
        );
        expect(WelcomePage.accents, contains(value));
      }
      const indigo = Color(0xff5573fd);
      expect(
        contrastRatio(indigo, onAccentColor(indigo)),
        greaterThanOrEqualTo(4.5),
      );
    });

    testWidgets('changing it draws again what is on the screen', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({'accent': 0xFF2F7BFF});
      final settings = AppSettings(await SharedPreferences.getInstance());
      await tester.pumpWidget(
        PaletteScope(settings: settings, child: const _Card()),
      );
      Color shown() => tester.widget<ColoredBox>(find.byType(ColoredBox)).color;
      expect(shown(), const Color(0xff5b3fc4));
      await settings.updateVisual(PaletteScope.preference, false);
      await tester.pump();
      final blue = shown();
      expect(blue, isNot(const Color(0xff5b3fc4)));
      await settings.update(color: 0xFFFF5B4A);
      await tester.pump();
      expect(shown(), isNot(blue));
      await settings.updateVisual(PaletteScope.preference, true);
      await tester.pump();
      expect(shown(), const Color(0xff5b3fc4));
      await tester.pumpWidget(const SizedBox());
      settings.dispose();
    });
  });
}

class _Card extends StatelessWidget {
  const _Card();
  @override
  Widget build(BuildContext context) => ColoredBox(color: violetTone.paper);
}

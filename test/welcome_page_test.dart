import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/presentation/ui_language.dart';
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
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets('welcome is required once and only changes the look', (
    tester,
  ) async {
    final settings = await open(tester, {
      'visual.language': 'pt',
      'theme': 'dark',
      'visual.classic_navigation': true,
    });
    expect(find.text('the app'), findsNothing);
    expect(find.text('De cara nova'), findsOneWidget);
    await choose(tester, 'theme.light');
    await choose(tester, 'background.cover');
    await choose(tester, 'letters.large');
    await choose(tester, 'navigation.top');
    await choose(tester, 'accent.ff8b5cf6');
    await choose(tester, 'accent.cover');
    expect(settings.mode, ThemeMode.light);
    expect(settings.visualChoice('background', ''), 'cover');
    expect(settings.visualNumber('font_body', 0), closeTo(16.1, .01));
    expect(settings.visualBool('classic_navigation'), false);
    expect(settings.accent, 0xFF8B5CF6);
    expect(settings.accentSource, 'cover');
    await choose(tester, 'language.en');
    expect(find.text('A new look'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('welcome.done')));
    await tester.pumpAndSettle();
    expect(find.text('the app'), findsOneWidget);
    expect(WelcomeGate.pending(settings), false);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    settings.dispose();
  });

  testWidgets('welcome does not return and fits a small window', (
    tester,
  ) async {
    final seen = await open(tester, {'design_version': WelcomeGate.design});
    expect(find.text('the app'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    seen.dispose();
    final settings = await open(tester, {}, size: const Size(720, 560));
    expect(find.text('the app'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    settings.dispose();
  });
}

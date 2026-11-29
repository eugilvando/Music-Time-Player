import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/presentation/first_run_guide.dart';
import 'package:music_time/settings/app_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('guide changes language and theme and opens sources', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'visual.language': 'pt'});
    final settings = AppSettings(await SharedPreferences.getInstance());
    var added = 0;
    await tester.binding.setSurfaceSize(const Size(480, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FirstRunGuide(settings: settings, onAddSource: () => added++),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('guide.add')));
    expect(added, 1);
    await tester.ensureVisible(find.text('English'));
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(settings.language, 'en');
    final light = find.descendant(
      of: find.byKey(const ValueKey('guide.theme')),
      matching: find.byType(Text),
    );
    await tester.ensureVisible(light.at(1));
    await tester.tap(light.at(1));
    await tester.pumpAndSettle();
    expect(settings.mode, ThemeMode.light);
    expect(tester.takeException(), isNull);
  });
}

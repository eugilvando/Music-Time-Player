import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/library/listening_dates.dart';
import 'package:music_time/presentation/period_picker.dart';
import 'package:music_time/presentation/ui_language.dart';

void main() {
  final today = DateTime(2026, 12, 26);
  String pt(DaySpan span) => spanName(span, english: false);
  String en(DaySpan span) => spanName(span, english: true);
  DaySpan days(DateTime from, DateTime to) => (from: from, to: to);

  test('a period is said in the fewest words, with the year', () {
    expect(pt(monthSpan(2026, 3)), 'Março de 2026');
    expect(en(monthSpan(2026, 3)), 'March 2026');
    expect(pt(monthSpan(2024, 2)), 'Fevereiro de 2024');
    expect(pt(yearSpan(2025)), 'Ano de 2025');
    expect(en(yearSpan(2025)), 'Year 2025');
    final spring = days(DateTime(2026, 3, 5), DateTime(2026, 4, 2));
    expect(pt(spring), '5 mar. a 2 abr. 2026');
    expect(en(spring), 'Mar 5 – Apr 2, 2026');
    expect(
      pt(days(DateTime(2025, 12, 30), DateTime(2026, 1, 2))),
      '30 dez. 2025 a 2 jan. 2026',
    );
    expect(pt(days(DateTime(2026, 3, 5), DateTime(2026, 3, 9))), '5 a 9 mar. 2026');
    expect(pt(days(DateTime(2026, 3, 5), DateTime(2026, 3, 5))), '5 mar. 2026');
    expect(en(days(DateTime(2026, 3, 5), DateTime(2026, 3, 5))), 'Mar 5, 2026');
  });

  test('the named periods have the days of the calendar', () {
    expect(spanOf('month', today), monthSpan(2026, 12));
    expect(spanOf('last_month', DateTime(2026, 1, 5)), monthSpan(2025, 12));
    expect(spanOf('last_year', today), yearSpan(2025));
    expect(spanOf('30', today), days(DateTime(2026, 11, 27), today));
    expect(daysIn(spanOf('30', today)!), 30);
    expect(daysIn(monthSpan(2024, 2)), 29);
    expect(daysIn(yearSpan(2024)), 366);
    expect(spanOf('all', today), isNull);
  });

  test('typed days follow the language and have to exist', () {
    expect(readDay('05/03/2026', english: false), DateTime(2026, 3, 5));
    expect(readDay('05/03/2026', english: true), DateTime(2026, 5, 3));
    expect(readDay('30/02/2026', english: false), isNull);
    expect(readDay('5/3/26', english: false), isNull);
    expect(typedDay(DateTime(2026, 3, 5), english: false), '05/03/2026');
  });

  for (final (language, width) in [('pt', 1200.0), ('en', 1200.0), ('pt', 460.0)]) {
    testWidgets('the panel at $width in $language', (tester) async {
      tester.view.physicalSize = Size(width, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var value = (id: '30', days: null) as PeriodChoice;
      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, update) => MaterialApp(
            locale: Locale(language),
            supportedLocales: const [Locale('pt'), Locale('en')],
            localizationsDelegates: const [
              UiLanguageDelegate(),
              ...GlobalMaterialLocalizations.delegates,
            ],
            home: Scaffold(
              body: Align(
                alignment: Alignment.topRight,
                child: PeriodButton(
                  value: value,
                  now: today,
                  first: () async => DateTime(2024, 2, 14),
                  onChanged: (next) => update(() => value = next),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final english = language == 'en';
      expect(
        find.text(english ? 'Last 30 days' : 'Últimos 30 dias'),
        findsOneWidget,
      );
      Future<void> open() async {
        await tester.tap(find.byType(PeriodButton));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('period.panel')), findsOneWidget);
      }

      Future<void> tap(String key) async {
        final target = find.byKey(ValueKey(key));
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      // A ready period applies at once.
      await open();
      await tap('period.ready.last_month');
      expect(value.id, 'last_month');
      expect(find.byKey(const ValueKey('period.panel')), findsNothing);
      expect(find.text(english ? 'Last month' : 'Mês passado'), findsOneWidget);

      // Days only count after Apply, and in any order.
      await open();
      await tap('period.day.2026-11-20');
      final apply = find.byKey(const ValueKey('period.apply'));
      expect(tester.widget<FilledButton>(apply).onPressed, isNull);
      await tap('period.day.2026-11-5');
      expect(value.id, 'last_month');
      await tap('period.apply');
      expect(value, (
        id: 'custom',
        days: (from: DateTime(2026, 11, 5), to: DateTime(2026, 11, 20)),
      ));
      expect(
        find.text(english ? 'Nov 5 – 20, 2026' : '5 a 20 nov. 2026'),
        findsOneWidget,
      );

      // A whole month, from the name of the one shown.
      await open();
      await tap('period.month.2026-11');
      await tap('period.year.2024');
      await tap('period.pick.2024-3');
      await tap('period.apply');
      expect(value.days, monthSpan(2024, 3));
      expect(
        find.text(english ? 'March 2024' : 'Março de 2024'),
        findsOneWidget,
      );

      // Typed; nothing before the first play and nothing after today.
      await open();
      final to = find.byKey(const ValueKey('period.to'));
      await tester.enterText(to, english ? '12/30/2026' : '30/12/2026');
      await tester.pump();
      expect(tester.widget<FilledButton>(apply).onPressed, isNull);
      await tester.enterText(to, english ? '04/02/2024' : '02/04/2024');
      await tester.pump();
      await tap('period.cancel');
      expect(value.days, monthSpan(2024, 3));

      await open();
      await tap('period.month.2024-3');
      await tap('period.whole_year');
      await tap('period.apply');
      expect(value.days, (
        from: DateTime(2024, 2, 14),
        to: DateTime(2024, 12, 31),
      ));
      expect(tester.takeException(), isNull);
    });
  }
}

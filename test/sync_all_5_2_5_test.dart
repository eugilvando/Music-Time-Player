import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/application/sync_all.dart';
import 'package:music_time/presentation/settings_dialog.dart';
import 'package:music_time/presentation/sync_all_panel.dart';
import 'package:music_time/presentation/ui_language.dart';

void main() {
  final order = <String>[];
  SyncTask task(
    String name, {
    Future<void> Function()? run,
    String? Function()? error,
    void Function()? cancel,
    Listenable? follow,
    int Function()? done,
  }) => (
    name: name,
    run: () async {
      order.add(name);
      await run?.call();
    },
    cancel: cancel ?? () {},
    error: error ?? () => null,
    done: done ?? () => 0,
    follow: follow ?? ValueNotifier(0),
  );

  setUp(order.clear);

  test('every source in turn, and one that fails does not hold the others', () async {
    var version = 1, songs = 10, reloads = 0, finished = 0;
    var all = [
      task('Folder', error: () => 'Pasta indisponível'),
      task('Server', run: () async => throw StateError('x')),
      task(
        'Drive',
        run: () async => version++,
      ),
    ];
    final sync = SyncAll(
      tasks: () async => all,
      version: () async => version,
      songs: () => songs,
      reload: () async {
        reloads++;
        songs += 3;
      },
      onFinished: () async => finished++,
    );
    final first = sync.start();
    // Pressed twice.
    await sync.start();
    await first;
    expect(order, ['Folder', 'Server', 'Drive']);
    expect(sync.end, SyncEnd.news);
    expect(sync.added, 3);
    expect(sync.failed.map((f) => (f.name, f.error)), [
      ('Folder', 'Pasta indisponível'),
      ('Server', SyncAll.unknown),
    ]);
    expect((reloads, finished), (1, 0));
    // Nothing new: the library is not read again.
    all = [task('Drive')];
    await sync.start();
    expect(sync.end, SyncEnd.nothing);
    expect(sync.failed, isEmpty);
    expect((reloads, finished), (1, 1));
    all = [];
    await sync.start();
    expect(sync.end, SyncEnd.empty);
    sync.dispose();
  });

  test('canceling stops the source of now and the ones after it', () async {
    final gate = Completer<void>();
    final sync = SyncAll(
      tasks: () async => [
        task(
          'One',
          run: () => gate.future,
          cancel: () => gate.completeError(StateError('stopped')),
        ),
        task('Two'),
      ],
      version: () async => 1,
      songs: () => 0,
      reload: () async {},
    );
    final running = sync.start();
    await Future<void>.delayed(Duration.zero);
    while (sync.current == null) {
      await Future<void>.delayed(Duration.zero);
    }
    sync.cancel();
    await running;
    expect(order, ['One']);
    expect(sync.end, SyncEnd.cancelled);
    expect(sync.failed, isEmpty);
    sync.dispose();
  });

  test('found by the search of Settings', () {
    for (final text in ['sincronizar tudo', 'sync all', 'todas as fontes', 'automática', 'auto sync']) {
      expect(
        SettingsPage.matches(text),
        contains((SettingsCategory.library, 'Sincronização')),
        reason: text,
      );
    }
  });

  for (final width in [380.0, 1000.0]) {
    for (final language in ['pt', 'en']) {
      testWidgets('the button and what it says at $width, $language', (
        tester,
      ) async {
        tester.view
          ..physicalSize = Size(width, 500)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final gate = Completer<void>(), read = ValueNotifier(0);
        final sync = SyncAll(
          tasks: () async => [
            task(
              'OneDrive - Internacionais com um nome bem comprido',
              run: () => gate.future,
              done: () => read.value,
              follow: read,
              error: () => 'Pasta indisponível',
            ),
          ],
          version: () async => 1,
          songs: () => 0,
          reload: () async {},
        );
        await tester.pumpWidget(
          MaterialApp(
            locale: Locale(language),
            supportedLocales: const [Locale('pt'), Locale('en')],
            localizationsDelegates: const [
              UiLanguageDelegate(),
              ...GlobalMaterialLocalizations.delegates,
            ],
            home: Scaffold(
              body: SyncAllPanel(
                sync: sync,
                canStart: () => true,
                last: () => DateTime(2027, 1, 2, 9, 5),
              ),
            ),
          ),
        );
        String state() => tester
            .widget<Text>(find.byKey(const ValueKey('sync.all.state')))
            .data!;
        expect(state(), contains('02/01/2027 09:05'));
        await tester.tap(find.byKey(const ValueKey('sync.all.start')));
        await tester.pump();
        await tester.pump();
        read.value = 120;
        await tester.pump();
        expect(state(), contains(language == 'pt' ? 'Fonte 1 de 1' : 'Source 1 of 1'));
        expect(state(), contains('120'));
        expect(find.byKey(const ValueKey('sync.all.cancel')), findsOneWidget);
        gate.complete();
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('sync.all.start')), findsOneWidget);
        expect(find.textContaining('OneDrive - Internacionais'), findsOneWidget);
        expect(tester.takeException(), isNull);
        sync.dispose();
      });
    }
  }
}

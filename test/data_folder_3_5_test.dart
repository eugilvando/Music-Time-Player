import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/presentation/data_folder_settings.dart';
import 'package:music_time/presentation/ui_language.dart';

void main() {
  testWidgets('shows the data folder and offers to open and copy it', (
    tester,
  ) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final folder = Directory('/tmp/music-time-data');
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [UiLanguageDelegate()],
        home: Scaffold(
          body: DataFolderSettings(directory: () async => folder),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('data.folder.path')), findsOneWidget);
    expect(find.text(folder.path), findsOneWidget);
    expect(find.byKey(const ValueKey('data.folder.open')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('data.folder.copy')));
    await tester.pumpAndSettle();
    expect(
      find.text('Caminho copiado.').evaluate().length +
          find.text('Path copied.').evaluate().length,
      1,
    );
  });
}

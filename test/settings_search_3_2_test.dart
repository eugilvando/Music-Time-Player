import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/presentation/settings_dialog.dart';

void main() {
  test('settings search finds playback sections by common words', () {
    Iterable<String> pages(String query) =>
        SettingsPage.matches(query).map((match) => match.$2);
    for (final query in ['smart', 'flow', 'fluxo', 'inteligente']) {
      expect(pages(query), contains('Play contínuo'), reason: query);
    }
    for (final query in ['crossfade', 'transição']) {
      expect(
        pages(query),
        contains('Passagem entre faixas'),
        reason: query,
      );
    }
    expect(pages('fila'), contains('Play contínuo'));
    expect(pages('fila'), contains('Cache e pré-carregamento'));
  });

  test('every settings section can be found by its name', () {
    for (final entry in SettingsPage.pages.entries) {
      for (final page in entry.value) {
        expect(
          SettingsPage.matches(page),
          contains((entry.key, page)),
          reason: page,
        );
      }
    }
  });
}

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/presentation/ui_language.dart';

/// Words that read the same in Portuguese and English.
const _sameInBoth = {
  'Backup',
  'Downloads',
  'Last.fm',
  'Manual',
  'Offline',
  'Playlists',
  'Scrobbling',
  'total',
};

String _unescape(String body) => body.replaceAllMapped(
  RegExp(r'\\(.)'),
  (match) => match[1] == 'n' ? '\n' : match[1]!,
);

void main() {
  test('every fixed interface text has a translation', () {
    final known = {...englishLabels.keys, ...englishLabels.values};
    final call = RegExp(
      r"(?:\bUiText\(|\bui\(\s*context,|\btoggle\(\s*'[\w.]+',)\s*((?:'(?:\\.|[^'\\\n])*'\s*)+)[,)]",
    );
    final literal = RegExp(r"'((?:\\.|[^'\\\n])*)'");
    final missing = <String>{};
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      if (file.path.endsWith('ui_language.dart')) continue;
      for (final match in call.allMatches(file.readAsStringSync())) {
        final raw = literal.allMatches(match[1]!).map((m) => m[1]!).join();
        // Interpolated texts are covered by uiFormat or message templates.
        if (RegExp(r'(?<!\\)\$').hasMatch(raw)) continue;
        final text = _unescape(raw);
        if (text.length < 2 || !RegExp(r'[A-Za-zÀ-ÿ]').hasMatch(text)) {
          continue;
        }
        if (!known.contains(text) && !_sameInBoth.contains(text)) {
          missing.add('${file.path}: $text');
        }
      }
    }
    expect(missing, isEmpty);
  });

  test('messages with variable parts translate in both directions', () {
    for (final (portuguese, english) in messageTemplates) {
      var count = 0;
      final inPortuguese = portuguese.replaceAllMapped(
        '{}',
        (_) => '${++count}7',
      );
      count = 0;
      final inEnglish = english.replaceAllMapped('{}', (_) => '${++count}7');
      expect(englishLabel(inPortuguese), inEnglish);
      expect(portugueseLabel(inEnglish), inPortuguese);
    }
  });

  testWidgets('counts use the singular noun for one item', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(
      Builder(
        builder: (value) {
          context = value;
          return const SizedBox();
        },
      ),
    );
    expect(uiCount(context, 1, 'faixa', 'faixas'), '1 faixa');
    expect(uiCount(context, 0, 'faixa', 'faixas'), '0 faixas');
    expect(uiCount(context, 2, 'música', 'músicas'), '2 músicas');
    for (final noun in ['faixa', 'faixas', 'música', 'músicas', 'álbum', 'álbuns']) {
      expect(englishLabels[noun], isNotNull, reason: noun);
    }
  });
}

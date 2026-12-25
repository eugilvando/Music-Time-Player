import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the release notes of this version are in CHANGELOG.md', () {
    final version = RegExp(
      r'^version: ([\d.]+)',
      multiLine: true,
    ).firstMatch(File('pubspec.yaml').readAsStringSync())!.group(1)!;
    final all = File('CHANGELOG.md').readAsStringSync();
    expect(
      all,
      contains('\n## $version\n'),
      reason: 'Run: python3 scripts/changelog.py',
    );
    expect(all, contains('[$version](#${version.replaceAll('.', '')})'));
  });
}

// Round 11: the app version constant matches pubspec.yaml.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:cyberbully_guard/app_version.dart';

void main() {
  test('kAppVersion matches pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsLinesSync();
    final line = pubspec.firstWhere((l) => l.startsWith('version:'));
    expect(kAppVersion, line.substring('version:'.length).trim(),
        reason: 'update lib/app_version.dart when the pubspec version changes');
  });

  test('version label', () {
    expect(appVersionLabel('1.2.3+45'), '1.2.3 (build 45)');
    expect(appVersionLabel('2.0.0'), '2.0.0');
  });
}

// Round 13: Android level from the phone's heartbeat in the device views.
import 'package:flutter_test/flutter_test.dart';

import 'package:cyberbully_guard/models/family.dart';

void main() {
  test('android labels', () {
    expect(androidVersionLabel(34), 'Android 14');
    expect(androidVersionLabel(32), 'Android 12L');
    expect(androidVersionLabel(99), 'Android (API 99)');
    expect(androidVersionLabel(null), isNull);
    expect(androidVersionLabel(0), isNull);
  });

  test('device parses android_sdk and tolerates odd values', () {
    final d = ChildDevice.fromJson({
      'id': 'd1',
      'child_id': 'c1',
      'name': 'Pixel',
      'android_sdk': 35,
      'app_version': '1.0.0',
    });
    expect(d.androidSdk, 35);
    expect(d.androidLabel, 'Android 15');
    final old = ChildDevice.fromJson({'id': 'd2', 'android_sdk': 'x', 'app_version': 7});
    expect(old.androidSdk, isNull);
    expect(old.appVersion, isNull);
  });
}

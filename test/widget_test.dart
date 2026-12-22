// Smoke test for CyberBully Guard.
// The real app needs Firebase and a server at startup, so this test only checks
// that the root widget can be constructed. The backend has its own test suite.
import 'package:flutter_test/flutter_test.dart';

import 'package:cyberbully_guard/main.dart';

void main() {
  test('root widget can be created', () {
    const app = CyberBullyGuardApp();
    expect(app, isNotNull);
  });
}

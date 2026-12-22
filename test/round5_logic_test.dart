// Round 5 pure logic: the queued-help retry rules (same as HelpRetry.kt),
// the per-app quick toggles, push routing for protection pushes, and the
// session-refresh guard.
import 'package:flutter_test/flutter_test.dart';

import 'package:cyberbully_guard/services/help_retry.dart';
import 'package:cyberbully_guard/services/push_routes.dart';

void main() {
  group('help retry (mirrors HelpRetry.kt)', () {
    const fresh = Duration(minutes: 1);

    test('decisions', () {
      expect(HelpRetry.decide(201, fresh), HelpAction.done);
      expect(HelpRetry.decide(200, fresh), HelpAction.done);
      expect(HelpRetry.decide(null, fresh), HelpAction.retry); // offline / timeout
      for (final c in [408, 429, 500, 502, 503]) {
        expect(HelpRetry.decide(c, fresh), HelpAction.retry, reason: '$c');
      }
      for (final c in [400, 401, 403, 404, 422]) {
        expect(HelpRetry.decide(c, fresh), HelpAction.giveUp, reason: '$c');
      }
      expect(HelpRetry.decide(null, const Duration(hours: 49)), HelpAction.giveUp);
      expect(HelpRetry.decide(201, const Duration(hours: 49)), HelpAction.giveUp);
      expect(HelpRetry.decide(null, const Duration(hours: 47)), HelpAction.retry);
    });

    test('backoff 15 s doubling, capped at 15 min', () {
      expect(HelpRetry.delay(0), const Duration(seconds: 15));
      expect(HelpRetry.delay(1), const Duration(seconds: 30));
      expect(HelpRetry.delay(2), const Duration(minutes: 1));
      expect(HelpRetry.delay(5), const Duration(minutes: 8));
      expect(HelpRetry.delay(6), const Duration(minutes: 15));
      expect(HelpRetry.delay(60), const Duration(minutes: 15));
      expect(HelpRetry.delay(-3), const Duration(seconds: 15));
    });
  });

  test('protection push -> child id', () {
    expect(protectionChildFromPush({'type': 'protection', 'child_id': 'c1', 'state': 'off'}), 'c1');
    expect(protectionChildFromPush({'type': 'alert', 'child_id': 'c1'}), isNull);
    expect(protectionChildFromPush({'type': 'protection'}), isNull);
    expect(alertIdFromPush({'type': 'protection', 'child_id': 'c1'}), isNull);
  });
}

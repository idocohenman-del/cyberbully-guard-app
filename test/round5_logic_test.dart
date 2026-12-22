// Round 5 pure logic: the queued-help retry rules (same as HelpRetry.kt),
// the per-app quick toggles, push routing for protection pushes, and the
// session-refresh guard.
import 'package:flutter_test/flutter_test.dart';

import 'package:cyberbully_guard/services/app_toggles.dart';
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
      for (final c in [400, 404, 422]) {
        expect(HelpRetry.decide(c, fresh), HelpAction.giveUp, reason: '$c');
      }
      for (final c in [401, 403]) {
        expect(HelpRetry.decide(c, fresh), HelpAction.needsApp, reason: '$c');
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

  group('per-app quick toggles', () {
    const all = ['WhatsApp', 'Instagram', 'TikTok'];

    test('empty list means every app', () {
      expect(isAppOn(const [], 'TikTok'), isTrue);
      expect(isAppOn(const ['whatsapp'], 'WhatsApp'), isTrue);
      expect(isAppOn(const ['WhatsApp'], 'TikTok'), isFalse);
      expect(appsSummary(const [], all), 'All 3 apps are checked');
      expect(appsSummary(const ['WhatsApp'], all), '1 of 3 apps are checked');
    });

    test('switching off from "all" lists the others', () {
      expect(toggleApp(monitored: const [], all: all, app: 'TikTok', on: false),
          ['WhatsApp', 'Instagram']);
    });

    test('switching the last missing app back on returns to "all"', () {
      expect(toggleApp(monitored: const ['WhatsApp', 'Instagram'], all: all, app: 'tiktok', on: true),
          isEmpty);
      expect(toggleApp(monitored: const ['WhatsApp'], all: all, app: 'TikTok', on: true),
          ['WhatsApp', 'TikTok']);
    });

    test('the last app cannot be switched off', () {
      expect(toggleApp(monitored: const ['WhatsApp'], all: all, app: 'WhatsApp', on: false), isNull);
    });

    test('no duplicates', () {
      expect(toggleApp(monitored: const ['WhatsApp'], all: all, app: 'whatsapp', on: true),
          ['WhatsApp']);
    });
  });
}

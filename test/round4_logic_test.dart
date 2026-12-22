// Round 4 pure logic: opening an alert from a push, "what's new" once per
// update, the data-export summary, and the child's offline/help/listener
// status as the Test protection screen reports it.
import 'package:flutter_test/flutter_test.dart';

import 'package:cyberbully_guard/models/export_summary.dart';
import 'package:cyberbully_guard/services/protection_channel.dart';
import 'package:cyberbully_guard/services/protection_test.dart';
import 'package:cyberbully_guard/services/push_routes.dart';
import 'package:cyberbully_guard/services/whats_new.dart';

void main() {
  test('push data -> alert id', () {
    expect(alertIdFromPush({'type': 'alert', 'alert_id': 'abc'}), 'abc');
    expect(alertIdFromPush({'alert_id': ' abc '}), 'abc'); // no type: older payload shape
    expect(alertIdFromPush({'type': 'digest', 'alert_id': 'abc'}), isNull);
    expect(alertIdFromPush({'type': 'alert'}), isNull);
    expect(alertIdFromPush({'type': 'alert', 'alert_id': ''}), isNull);
    expect(alertIdFromPush(const {}), isNull);
  });

  test('what\'s new: after an update only, once per version', () {
    expect(WhatsNew.shouldShow(seen: null, signedIn: true), isTrue); // updated app
    expect(WhatsNew.shouldShow(seen: null, signedIn: false), isFalse); // fresh install
    expect(WhatsNew.shouldShow(seen: WhatsNew.version - 1, signedIn: true), isTrue);
    expect(WhatsNew.shouldShow(seen: WhatsNew.version, signedIn: true), isFalse);
    expect(WhatsNew.itemsFor(guardian: true), isNotEmpty);
    expect(WhatsNew.itemsFor(guardian: false).map((i) => i.title), contains('Test protection'));
  });

  test('export summary', () {
    final j = <String, dynamic>{
      'account': {'role': 'guardian', 'email': 'g@example.com'},
      'sessions': [{}, {}],
      'devices': [],
      'family': {
        'children': [
          {'id': 'c1'},
        ],
        'guardians': [{}, {}],
      },
      'alerts': [
        {'id': 'a', 'message_text': 'mean words'},
        {'id': 'b', 'message_text': ''},
      ],
      'checkins': [{}],
    };
    final s = ExportSummary.of(j);
    expect(s.role, 'guardian');
    expect(s.alerts, 2);
    expect(s.checkins, 1);
    expect(s.sessions, 2);
    expect(s.children, 1);
    expect(s.guardians, 2);
    expect(s.containsMessages, isTrue);
    expect(s.shareable, isTrue);
    expect(s.sizeLabel, endsWith('B'));
    expect(ExportSummary.fileName(DateTime(2026, 1, 5)), 'cyberbully-guard-export-2026-01-05.json');
    expect(ExportSummary.of(const {}).alerts, 0);
    expect(ExportSummary.of(const {}).role, 'unknown');
  });

  group('child status from the native side', () {
    final now = DateTime(2026, 12, 22, 12);
    ProtectionStatus st(Map<String, Object?> extra) => ProtectionStatus.fromMap({
          'notificationAccess': true,
          'listenerConnected': true,
          'batteryExempt': true,
          'configured': true,
          'authExpired': false,
          'notLinked': false,
          'queued': 0,
          ...extra,
        });
    CheckState stateOf(List<ProtectionCheck> l, String id) => l.firstWhere((c) => c.id == id).state;

    test('new fields parse', () {
      final s = st({
        'listenerConnected': false,
        'listenerLostAt': now.subtract(const Duration(hours: 3)).millisecondsSinceEpoch,
        'helpPending': true,
        'helpQueuedAt': now.millisecondsSinceEpoch,
      });
      expect(s.listenerDown, isTrue);
      expect(s.listenerLostAt, isNotNull);
      expect(s.helpPending, isTrue);
      expect(s.helpQueuedAt, now);
      expect(st(const {}).listenerLostAt, isNull);
      expect(st(const {}).helpPending, isFalse);
    });

    test('listener lost, help waiting and last contact show on Test protection', () {
      final l = ProtectionTest.local(
          st({
            'listenerConnected': false,
            'listenerLostAt': now.subtract(const Duration(hours: 3)).millisecondsSinceEpoch,
            'helpPending': true,
            'lastHeartbeatAt': now.subtract(const Duration(hours: 20)).millisecondsSinceEpoch,
          }),
          now: now);
      expect(stateOf(l, 'listener'), CheckState.warn);
      expect(l.firstWhere((c) => c.id == 'listener').detail, contains('3 h ago'));
      expect(stateOf(l, 'help'), CheckState.warn);
      expect(stateOf(l, 'contact'), CheckState.warn);
      expect(l.firstWhere((c) => c.id == 'contact').detail, contains('20 h ago'));

      final ok = ProtectionTest.local(
          st({'lastHeartbeatAt': now.subtract(const Duration(hours: 2)).millisecondsSinceEpoch}),
          now: now);
      expect(stateOf(ok, 'contact'), CheckState.ok);
      expect(ok.any((c) => c.id == 'help'), isFalse);
      expect(ProtectionTest.overall(ok), CheckState.ok);

      final never = ProtectionTest.local(st(const {}), now: now);
      expect(stateOf(never, 'contact'), CheckState.skipped);
    });
  });

  test('help result value', () {
    const r = HelpResult(true, 2);
    expect(r.sent, isTrue);
    expect(r.notified, 2);
  });
}

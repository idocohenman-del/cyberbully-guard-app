import 'package:flutter_test/flutter_test.dart';

import 'package:cyberbully_guard/models/alert.dart';
import 'package:cyberbully_guard/models/test_alert.dart';
import 'package:cyberbully_guard/screens/guardian/alerts_controller.dart';
import 'package:cyberbully_guard/services/protection_channel.dart';
import 'package:cyberbully_guard/services/protection_test.dart';

ProtectionStatus status({
  bool access = true,
  bool listener = true,
  bool battery = true,
  bool configured = true,
  bool expired = false,
  int queued = 0,
}) =>
    ProtectionStatus(
      notificationAccess: access,
      listenerConnected: listener,
      batteryExempt: battery,
      configured: configured,
      authExpired: expired,
      notLinked: false,
      queued: queued,
    );

CheckState stateOf(List<ProtectionCheck> list, String id) =>
    list.firstWhere((c) => c.id == id).state;

void main() {
  test('all good locally', () {
    final l = ProtectionTest.local(status());
    expect(ProtectionTest.overall(l), CheckState.ok);
    expect(l.any((c) => c.id == 'queue'), isFalse);
  });

  test('no notification access fails and skips the listener check', () {
    final l = ProtectionTest.local(status(access: false, listener: false));
    expect(stateOf(l, 'access'), CheckState.fail);
    expect(stateOf(l, 'listener'), CheckState.skipped);
    expect(ProtectionTest.overall(l), CheckState.fail);
  });

  test('battery and queue are warnings, expired sign-in is a failure', () {
    final l = ProtectionTest.local(status(battery: false, queued: 3));
    expect(ProtectionTest.overall(l), CheckState.warn);
    expect(stateOf(l, 'queue'), CheckState.warn);
    expect(stateOf(ProtectionTest.local(status(expired: true)), 'signin'), CheckState.fail);
    expect(stateOf(ProtectionTest.local(status(configured: false)), 'signin'), CheckState.fail);
  });

  test('server results', () {
    final ok = TestAlertResult.fromJson(
        {'status': 'sent', 'notified_guardians': 2, 'model_ok': true, 'model_flagged': true},
        viaDeviceToken: true);
    expect(ok.viaDeviceToken, isTrue);
    expect(ProtectionTest.overall(ProtectionTest.server(ok)), CheckState.ok);
    expect(ProtectionTest.server(ok).last.detail, contains('2 guardians'));

    final noPush = TestAlertResult.fromJson(
        {'status': 'sent', 'notified_guardians': 0, 'model_ok': false, 'model_flagged': false});
    final s = ProtectionTest.server(noPush);
    expect(stateOf(s, 'guardian'), CheckState.warn);
    expect(stateOf(s, 'model'), CheckState.warn);
    expect(ProtectionTest.overall(s), CheckState.warn);

    expect(stateOf(ProtectionTest.server(TestAlertResult.fromJson(const {})), 'server'),
        CheckState.fail);
  });

  Map<String, dynamic> alertJson(String id, {bool test = false, DateTime? at}) => {
        'id': id,
        'child_id': 'c1',
        'child_first_name': 'Kid',
        'message_text': 'x',
        'source_app': test ? 'CyberBully Guard test' : 'WhatsApp',
        'prob_bully': 0.9,
        'categories': [test ? 'test' : 'insult'],
        'severity': test ? 1 : 2,
        'timestamp': (at ?? DateTime.now()).toUtc().toIso8601String(),
        'is_read': false,
        if (test) 'is_test': true,
      };

  test('test alerts are parsed and left out of weekly stats', () {
    final real = Alert.fromJson(alertJson('a'));
    final fake = Alert.fromJson(alertJson('b', test: true));
    expect(real.isTest, isFalse);
    expect(fake.isTest, isTrue);
    expect(categoryName('test'), 'Test alert');
    final stats = WeeklyStats.from([real, fake]);
    expect(stats.thisWeek, 1);
    expect(stats.unread, 2); // still shown as something to look at
    expect(stats.byCategory.map((e) => e.key), ['insult']);
  });
}

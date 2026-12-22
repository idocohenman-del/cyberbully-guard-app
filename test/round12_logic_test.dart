// Round 12: diagnostics never contain personal data; model status labels.
import 'package:flutter_test/flutter_test.dart';

import 'package:cyberbully_guard/models/test_alert.dart';
import 'package:cyberbully_guard/services/diagnostics.dart';
import 'package:cyberbully_guard/services/protection_channel.dart';
import 'package:cyberbully_guard/services/protection_test.dart';

void main() {
  final now = DateTime(2026, 12, 22, 12);

  test('child diagnostics: flags and times only', () {
    final status = ProtectionStatus.fromMap({
      'notificationAccess': true,
      'listenerConnected': false,
      'listenerLostAt': now.subtract(const Duration(hours: 2)).millisecondsSinceEpoch,
      'batteryExempt': false,
      'configured': true,
      'authExpired': false,
      'notLinked': false,
      'queued': 3,
      'lastHeartbeatAt': now.subtract(const Duration(minutes: 30)).millisecondsSinceEpoch,
      'helpPending': true,
      'helpNeedsApp': true,
      'androidSdk': 34,
    });
    final d = buildDiagnostics(
      appVersion: '1.0.0 (build 1)',
      serverVersion: '0.5.0',
      modelStatus: 'Ready',
      role: 'child',
      status: status,
      linked: true,
      now: now,
    );
    expect(d, contains('App: 1.0.0 (build 1)'));
    expect(d, contains('Server: 0.5.0'));
    expect(d, contains('Android API: 34'));
    expect(d, contains('Listener running: no (stopped 2 h ago)'));
    expect(d, contains('Waiting to send: 3'));
    expect(d, contains('Last check-in: 30 min ago'));
    expect(d, contains('Last sent: never'));
    expect(d, contains('Help request waiting: yes (needs the app)'));
    for (final bad in ['token', 'email', '@', 'Bearer', 'note', 'invite']) {
      expect(d.toLowerCase(), isNot(contains(bad.toLowerCase())), reason: bad);
    }
  });

  test('guardian diagnostics have no phone flags', () {
    final d = buildDiagnostics(
      appVersion: '1.0.0',
      role: 'guardian',
      status: ProtectionStatus.fromMap(const {}),
      now: now,
    );
    expect(d, contains('Role: guardian'));
    expect(d, contains('Server: unknown'));
    expect(d, isNot(contains('Notification access')));
  });

  test('model status labels', () {
    expect(modelStatusLabel(checked: false), 'Checking...');
    expect(modelStatusLabel(checked: true), 'Can\'t reach the server');
    expect(modelStatusLabel(checked: true, ready: true), 'Ready');
    expect(modelStatusLabel(checked: true, ready: false), 'Starting up');
  });

  test('test protection shows server version and model status', () {
    const r = TestAlertResult(sent: true, notifiedGuardians: 1, modelOk: true, modelFlagged: true);
    final checks = ProtectionTest.server(r, serverVersion: '0.5.0');
    expect(checks.firstWhere((c) => c.id == 'server').detail, contains('Server version 0.5.0.'));
    expect(checks.firstWhere((c) => c.id == 'model').detail, startsWith('Model status: ready.'));
    const slow = TestAlertResult(sent: true, notifiedGuardians: 1, modelOk: false, modelFlagged: false);
    expect(ProtectionTest.server(slow, serverVersion: '0.5.0')
        .firstWhere((c) => c.id == 'model').detail, startsWith('Model status: starting up.'));
  });
}

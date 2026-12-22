// Round 3 pure logic, end to end where it can be without a server: offline
// copy round trip (and that it never holds message text), protection history,
// follow-up reminders, the next quiet/school-hours change, network messages.
import 'package:flutter_test/flutter_test.dart';

import 'package:cyberbully_guard/models/alert.dart';
import 'package:cyberbully_guard/models/family.dart';
import 'package:cyberbully_guard/services/family_snapshot.dart';
import 'package:cyberbully_guard/services/guardian_reminders.dart';
import 'package:cyberbully_guard/services/network_errors.dart';
import 'package:cyberbully_guard/services/offline_cache.dart';
import 'package:cyberbully_guard/services/protection_history.dart';
import 'package:cyberbully_guard/services/schedule_status.dart';

Alert alert(String id, {bool read = false, String status = 'new', bool test = false}) =>
    Alert.fromJson({
      'id': id,
      'child_id': 'c1',
      'child_first_name': 'Noa',
      'message_text': 'SECRET hurtful words $id',
      'source_app': 'WhatsApp',
      'sender': 'Dan',
      'prob_bully': 0.91,
      'categories': ['insult', 'threat'],
      'severity': 3,
      'repeated': true,
      'timestamp': '2026-12-21T18:30:00Z',
      'is_read': read,
      'status': status,
      'guardian_note': 'private note',
      'scores': {'insult': 0.9},
      if (test) 'is_test': true,
    });

CheckIn checkin({
  required String id,
  bool fromChild = false,
  String? response,
  DateTime? at,
  bool ack = false,
  String? note,
}) =>
    CheckIn.fromJson({
      'id': id,
      'child_id': 'c1',
      'child_first_name': 'Noa',
      'initiator': fromChild ? 'child' : 'guardian',
      'message': 'How are you?',
      'response': response,
      'note': note,
      'created_at': at?.toUtc().toIso8601String(),
      'responded_at': response == null ? null : at?.toUtc().toIso8601String(),
      'acknowledged': ack,
    });

void main() {
  group('offline copy', () {
    test('round trip keeps lists working and drops message text, scores and notes', () {
      final saved = DateTime(2026, 12, 22, 9, 0);
      final raw = OfflineCache.encodeAlerts(
          [alert('a'), alert('b', read: true, status: 'resolved'), alert('t', test: true)], saved);
      expect(raw.contains('SECRET'), isFalse);
      expect(raw.contains('private note'), isFalse);
      expect(raw.contains('0.9}'), isFalse);

      final back = OfflineCache.decodeAlerts(raw)!;
      expect(back.savedAt, saved);
      expect(back.alerts.map((a) => a.id), ['a', 'b', 't']);
      final a = back.alerts.first;
      expect(a.cached, isTrue);
      expect(a.messageText, Alert.offlineText);
      expect(a.severity.level, 3);
      expect(a.categories, ['insult', 'threat']);
      expect(a.repeated, isTrue);
      expect(a.isRead, isFalse);
      expect(a.status, AlertStatus.open);
      expect(back.alerts[1].status, AlertStatus.resolved);
      expect(back.alerts[1].isRead, isTrue);
      expect(back.alerts[2].isTest, isTrue);
      expect(a.timestamp.toUtc(), DateTime.utc(2026, 12, 21, 18, 30));
    });

    test('broken copies are ignored', () {
      expect(OfflineCache.decodeAlerts(null), isNull);
      expect(OfflineCache.decodeAlerts('not json'), isNull);
      expect(OfflineCache.decodeAlerts('{"items": []}'), isNull);
      expect(OfflineCache.decodeAlerts('{"saved_at": "2026-12-22T09:00:00Z", "items": [{"x": 1}]}'),
          isNull);
    });

    test('at most maxAlerts are kept', () {
      final many = [for (var i = 0; i < OfflineCache.maxAlerts + 30; i++) alert('$i')];
      final back = OfflineCache.decodeAlerts(OfflineCache.encodeAlerts(many, DateTime.now()))!;
      expect(back.alerts.length, OfflineCache.maxAlerts);
    });

    test('family snapshot round trip', () {
      const snap = FamilySnapshot(
        inviteCode: 'AB12CD34',
        children: [
          {'id': 'c1', 'first_name': 'Noa', 'protection': 'on'},
        ],
        registered: [
          {'id': 'r1', 'first_name': 'Noa', 'linked': true},
        ],
      );
      final back = FamilySnapshot.fromJson(snap.toJson(), cachedAt: DateTime(2026, 12, 22));
      expect(back.fromCache, isTrue);
      expect(back.inviteCode, 'AB12CD34');
      expect(back.children.single['first_name'], 'Noa');
      expect(back.registered.single['linked'], isTrue);
      expect(FamilySnapshot.fromJson(const {}).children, isEmpty);
    });

    test('saved-ago text', () {
      final now = DateTime(2026, 12, 22, 12);
      expect(savedAgo(now, now: now), 'just now');
      expect(savedAgo(now.subtract(const Duration(minutes: 5)), now: now), '5 min ago');
      expect(savedAgo(now.subtract(const Duration(hours: 3)), now: now), '3 h ago');
      expect(savedAgo(now.subtract(const Duration(days: 1, hours: 1)), now: now), 'yesterday');
    });
  });

  group('protection history', () {
    final t0 = DateTime(2026, 12, 20, 10);

    test('only changes are recorded; unknown never overwrites a known state', () {
      var h = ProtectionHistory.record(const [], {'c1': 'on', 'c2': 'unknown'}, t0);
      expect(h.length, 2);
      h = ProtectionHistory.record(h, {'c1': 'on', 'c2': 'unknown'}, t0.add(const Duration(hours: 1)));
      expect(h.length, 2);
      h = ProtectionHistory.record(h, {'c1': 'off', 'c2': 'on'}, t0.add(const Duration(hours: 2)));
      h = ProtectionHistory.record(h, {'c1': 'unknown'}, t0.add(const Duration(hours: 3)));
      expect(ProtectionHistory.forChild(h, 'c1').map((e) => e.state), ['off', 'on']);
      expect(ProtectionHistory.since(h, 'c1', t0.add(const Duration(hours: 5))),
          const Duration(hours: 3));
      expect(ProtectionHistory.since(h, 'nobody', t0), isNull);
    });

    test('old entries expire and each child is capped', () {
      var h = <ProtectionEvent>[];
      for (var i = 0; i < ProtectionHistory.maxPerChild + 10; i++) {
        h = ProtectionHistory.record(h, {'c1': i.isEven ? 'on' : 'off'}, t0.add(Duration(hours: i)));
      }
      expect(h.length, ProtectionHistory.maxPerChild);
      final later = t0.add(ProtectionHistory.keep + const Duration(days: 5));
      h = ProtectionHistory.record(h, {'c1': 'silent'}, later);
      expect(h.length, 1);
      expect(h.single.state, 'silent');
    });

    test('encode/decode', () {
      final h = ProtectionHistory.record(const [], {'c1': 'on'}, t0);
      final back = ProtectionHistory.decode(ProtectionHistory.encode(h));
      expect(back.single.childId, 'c1');
      expect(back.single.at, t0);
      expect(ProtectionHistory.decode('[{"c": 1}]'), isEmpty);
      expect(ProtectionHistory.decode('oops'), isEmpty);
    });
  });

  group('follow-up reminders', () {
    final now = DateTime(2026, 12, 22, 20);

    test('help first, then replies wanted, then unanswered; OK and old ones are quiet', () {
      final list = GuardianReminders.sorted(GuardianReminders.fromCheckins([
        checkin(id: '1', at: now.subtract(const Duration(hours: 8))), // unanswered
        checkin(id: '2', at: now.subtract(const Duration(hours: 9))), // same child: once
        checkin(id: '3', at: now.subtract(const Duration(hours: 1))), // too fresh
        checkin(id: '4', response: 'talk', at: now.subtract(const Duration(hours: 2))),
        checkin(id: '5', fromChild: true, response: 'help', note: 'scared',
            at: now.subtract(const Duration(minutes: 30))),
        checkin(id: '6', fromChild: true, response: 'ok', at: now.subtract(const Duration(hours: 1))),
        checkin(id: '7', fromChild: true, response: 'help', ack: true, at: now),
        checkin(id: '8', at: now.subtract(const Duration(days: 4))), // forgotten
      ], now));
      expect(list.map((r) => r.kind), [
        ReminderKind.helpRequest,
        ReminderKind.needsReply,
        ReminderKind.unanswered,
      ]);
      expect(list.first.body, contains('scared'));
      expect(list[1].title, contains('would like to talk'));
      expect(list[2].body, contains('8 h ago'));
    });

    test('phones with protection off or silent', () {
      final r = GuardianReminders.fromProtection([
        ('c1', 'Noa', const Protection('off', false, ['Notification access is off.'])),
        ('c2', 'Ido', const Protection('on', true, [])),
        ('c3', 'Tal', const Protection('silent', null, [])),
      ], {
        'c1': const Duration(hours: 5),
      });
      expect(r.length, 2);
      expect(r.first.title, 'Protection is off on Noa\'s phone for 5 h');
      expect(r.first.body, 'Notification access is off.');
      expect(r.last.title, contains('Tal'));
      expect(r.last.body, contains('Test protection'));
    });
  });

  group('next quiet / school hours change', () {
    const quiet = {'enabled': true, 'start': '22:00', 'end': '07:00'};
    const school = {
      'enabled': true,
      'days': [0, 1, 2, 3, 6],
      'start': '08:00',
      'end': '14:00',
    };

    test('quiet hours start tonight, end tomorrow morning', () {
      final evening = DateTime(2026, 12, 21, 20, 0); // Monday
      final n = nextScheduleChange(quietHours: quiet, schoolHours: const {}, now: evening)!;
      expect(n.edge, ScheduleEdge.quietStarts);
      expect(n.label(evening), 'Quiet hours start at 22:00');
      final night = DateTime(2026, 12, 21, 23, 0);
      final m = nextScheduleChange(quietHours: quiet, schoolHours: const {}, now: night)!;
      expect(m.edge, ScheduleEdge.quietEnds);
      expect(m.label(night), 'Quiet hours end tomorrow at 07:00');
    });

    test('school hours skip Friday and Saturday', () {
      final friday = DateTime(2026, 12, 25, 12, 0);
      final n = nextScheduleChange(quietHours: const {}, schoolHours: school, now: friday)!;
      expect(n.edge, ScheduleEdge.schoolStarts);
      expect(n.at, DateTime(2026, 12, 27, 8, 0)); // Sunday
      expect(n.label(friday), 'School hours start Sun at 08:00');
      final sundayMorning = DateTime(2026, 12, 27, 9, 0);
      expect(nextScheduleChange(quietHours: quiet, schoolHours: school, now: sundayMorning)!.edge,
          ScheduleEdge.schoolEnds);
    });

    test('nothing switched on', () {
      expect(
          nextScheduleChange(
              quietHours: const {'enabled': false, 'start': '22:00', 'end': '07:00'},
              schoolHours: const {},
              now: DateTime(2026, 12, 21)),
          isNull);
    });
  });

  group('network messages', () {
    test('offline vs server trouble', () {
      expect(classifyNetworkError("SocketException: Failed host lookup: 'x.onrender.com'"),
          NetworkProblem.offline);
      expect(classifyNetworkError('SocketException: Connection refused'),
          NetworkProblem.serverUnreachable);
      expect(classifyNetworkError('Connection closed before full header was received'),
          NetworkProblem.interrupted);
      expect(classifyNetworkError('HandshakeException: CERTIFICATE_VERIFY_FAILED'),
          NetworkProblem.secure);
      expect(networkMessage(NetworkProblem.offline), contains('No internet'));
      expect(networkMessage(NetworkProblem.serverUnreachable), contains('server'));
    });
  });
}

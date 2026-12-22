// Round 6 pure logic: the "listener paused" follow-up and the weekly summary.
import 'package:flutter_test/flutter_test.dart';

import 'package:cyberbully_guard/models/alert.dart';
import 'package:cyberbully_guard/models/family.dart';
import 'package:cyberbully_guard/services/guardian_reminders.dart';
import 'package:cyberbully_guard/services/protection_channel.dart';
import 'package:cyberbully_guard/services/weekly_summary.dart';

void main() {
  test('listener paused becomes a low-priority follow-up', () {
    final r = GuardianReminders.fromProtection([
      ('c1', 'Noa', const Protection('attention', true, [
        'Android paused the message listener on the phone. Opening the app on the phone usually restarts it.'
      ])),
      ('c2', 'Tal', const Protection('attention', true, ['Battery optimisation is on: protection may be delayed.'])),
      ('c3', 'Dan', const Protection('off', false, [])),
    ], const {});
    expect(r.map((x) => x.kind), [ReminderKind.listenerPaused, ReminderKind.protectionOff]);
    expect(r.first.title, 'Protection is paused on Noa\'s phone');
    expect(r.first.body, contains('Ask Noa to open CyberBully Guard once.'));
    final sorted = GuardianReminders.sorted(r);
    expect(sorted.first.kind, ReminderKind.protectionOff); // off outranks paused
  });

  group('weekly summary', () {
    final now = DateTime(2026, 12, 22, 12);
    var n = 0;
    Alert a(int daysAgo,
            {String cat = 'insult',
            int sev = 2,
            String child = 'c1',
            String status = 'new',
            bool test = false,
            int hour = 15,
            String app = 'WhatsApp'}) =>
        Alert.fromJson({
          'id': 'a${n++}',
          'child_id': child,
          'child_first_name': child == 'c1' ? 'Noa' : 'Tal',
          'message_text': 'SECRET',
          'source_app': app,
          'prob_bully': 0.9,
          'categories': [cat],
          'severity': sev,
          'timestamp': DateTime(now.year, now.month, now.day - daysAgo, hour).toUtc().toIso8601String(),
          'is_read': true,
          'status': status,
          if (test) 'is_test': true,
        });

    test('this week vs last, categories, children, extras', () {
      final s = WeeklySummary.build([
        a(0, sev: 3, hour: 23),
        a(1, cat: 'exclusion', hour: 2),
        a(1, cat: 'exclusion'),
        a(2, cat: 'exclusion', child: 'c2', status: 'resolved', app: 'Instagram'),
        a(8), // last week
        a(9, cat: 'threat'),
        a(20), // too old
        a(0, test: true), // test: ignored
        a(0, status: 'false_positive'), // not bullying: ignored
      ], now: now);
      expect(s.thisWeek, 4);
      expect(s.lastWeek, 2);
      expect(s.high, 1);
      expect(s.reviewed, 1);
      expect(s.lateNight, 2);
      expect(s.topApp, 'WhatsApp');
      expect(s.busiestDay, DateTime(2026, 12, 21));
      expect(s.trend, 'up');
      expect(s.categories.first.category, 'exclusion');
      expect(s.categories.first.thisWeek, 3);
      final threat = s.categories.firstWhere((c) => c.category == 'threat');
      expect(threat.thisWeek, 0);
      expect(threat.lastWeek, 1);
      expect(s.children.first.name, 'Noa');
      expect(s.children.first.thisWeek, 3);
      expect(s.children.first.high, 1);
      final h = s.highlights();
      expect(h.first, contains('up from 2'));
      expect(h.any((x) => x.contains('high severity')), isTrue);
      expect(h.any((x) => x.contains('exclusion')), isTrue);
      expect(h.any((x) => x.contains('late at night')), isTrue);
      expect(h.join(' '), isNot(contains('SECRET')));
    });

    test('quiet fortnight and steady trend', () {
      expect(WeeklySummary.build(const [], now: now).highlights().single, contains('No harmful'));
      final steady = WeeklySummary.build([a(0), a(1), a(8), a(9)], now: now);
      expect(steady.trend, 'steady');
      expect(WeeklySummary.build([a(0)], now: now).trend, 'new');
      expect(WeeklySummary.build([a(8), a(9), a(10)], now: now).trend, 'down');
    });
  });

  test('a refused help request is flagged for the app to send', () {
    final s = ProtectionStatus.fromMap({'helpPending': true, 'helpNeedsApp': true});
    expect(s.helpPending && s.helpNeedsApp, isTrue);
    expect(ProtectionStatus.fromMap(const {}).helpNeedsApp, isFalse);
  });
}

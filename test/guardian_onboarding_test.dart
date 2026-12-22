import 'package:flutter_test/flutter_test.dart';

import 'package:cyberbully_guard/models/alert.dart';
import 'package:cyberbully_guard/models/summary.dart';
import 'package:cyberbully_guard/screens/guardian/alerts_controller.dart';
import 'package:cyberbully_guard/services/guardian_onboarding.dart';

Alert alert(String id,
        {String text = 'you are dumb',
        String? sender = 'Dan',
        List<String> cats = const ['insult'],
        String status = 'new',
        bool read = false}) =>
    Alert.fromJson({
      'id': id,
      'child_id': 'c1',
      'child_first_name': 'Noa',
      'message_text': text,
      'source_app': 'WhatsApp',
      'sender': sender,
      'prob_bully': 0.9,
      'categories': cats,
      'severity': 2,
      'timestamp': DateTime.now().toUtc().toIso8601String(),
      'is_read': read,
      'status': status,
    });

void main() {
  test('onboarding steps and next action', () {
    final empty = GuardianOnboarding.from(
        familyCreated: true, registered: 0, linked: 0, protectedChildren: 0, testAlertSeen: false);
    expect(empty.doneCount, 1);
    expect(empty.next!.step, OnboardingStep.childAdded);
    expect(empty.complete, isFalse);

    final added = GuardianOnboarding.from(
        familyCreated: true, registered: 1, linked: 0, protectedChildren: 0, testAlertSeen: false);
    expect(added.next!.step, OnboardingStep.childLinked);

    final done = GuardianOnboarding.from(
        familyCreated: true, registered: 1, linked: 1, protectedChildren: 1, testAlertSeen: true);
    expect(done.complete, isTrue);
    expect(done.next, isNull);
    expect(done.progress, 1);
  });

  test('share text holds the code and no personal data', () {
    final t = inviteShareText('AB12CD34');
    expect(t, contains('AB12CD34'));
    expect(t, contains('sign up as a child'));
  });

  test('search, category and status filters', () {
    final a = alert('a', text: 'You are SO stupid');
    final b = alert('b', text: 'nobody likes you', sender: 'Group: Maya', cats: const ['exclusion']);
    final c = alert('c', cats: const ['threat'], status: 'resolved');
    final all = [a, b, c];
    List<String> ids(AlertFilter f) => [for (final x in all) if (f.matches(x)) x.id];

    expect(ids(const AlertFilter(query: 'stupid')), ['a']);
    expect(ids(const AlertFilter(query: 'maya')), ['b']);
    expect(ids(const AlertFilter(query: 'exclusion')), ['b']); // category name
    expect(ids(const AlertFilter(query: 'noa')), ['a', 'b', 'c']); // child name
    expect(ids(const AlertFilter(categories: {'threat', 'exclusion'})), ['b', 'c']);
    expect(ids(const AlertFilter(status: AlertStatus.resolved)), ['c']);
    expect(ids(const AlertFilter(status: AlertStatus.open)), ['a', 'b']);

    const f = AlertFilter(query: 'x', status: AlertStatus.resolved, categories: {'insult'});
    expect(f.activeCount, 3);
    expect(f.isEmpty, isFalse);
    final cleared = f.copyWith(status: null, categories: const {}, query: '');
    expect(cleared.isEmpty, isTrue);
    expect(f.copyWith(unreadOnly: true).status, AlertStatus.resolved); // kept
  });

  test('digest and senders parse', () {
    final d = Digest.fromJson({
      'total': 3,
      'hours': 24,
      'children': [
        {'child_id': 'c1', 'first_name': 'Noa', 'alerts': 3, 'high': 1, 'unseen': 2,
          'by_category': {'insult': 2, 'threat': 1}},
      ],
    });
    expect(d.total, 3);
    expect(d.high, 1);
    expect(d.children.single.byCategory['insult'], 2);

    final s = SenderStat.fromJson({
      'sender': 'Dan',
      'child_id': 'c1',
      'child_first_name': 'Noa',
      'alerts': 5,
      'last_7_days': 4,
      'previous_7_days': 1,
      'trend': 'up',
      'max_severity': 3,
      'by_category': {'insult': 5},
      'last_seen': '2026-12-21T10:00:00',
    });
    expect(s.trend, 'up');
    expect(s.lastSeen, isNotNull);
    expect(trendLabel('up'), contains('More'));
    expect(trendLabel('steady', current: 0, previous: 0), 'Nothing either week');
    expect(Digest.fromJson(const {}).total, 0);
  });
}

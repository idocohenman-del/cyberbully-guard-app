// Round 6 pure logic: the "listener paused" follow-up and the weekly summary.
import 'package:flutter_test/flutter_test.dart';

import 'package:cyberbully_guard/models/family.dart';
import 'package:cyberbully_guard/services/guardian_reminders.dart';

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
}

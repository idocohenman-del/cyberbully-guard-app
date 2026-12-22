import 'package:flutter_test/flutter_test.dart';

import 'package:cyberbully_guard/services/schedule_status.dart';

void main() {
  const quiet = {'enabled': true, 'start': '22:00', 'end': '07:00'};
  const school = {
    'enabled': true,
    'days': [0, 1, 2, 3, 6], // Mon-Thu + Sun
    'start': '08:00',
    'end': '14:00',
    'hold_pushes': true,
  };

  // 2026-12-20 is a Sunday, 2026-12-25 a Friday.
  DateTime at(int day, int h, int m) => DateTime(2026, 12, day, h, m);

  test('parseHhmm', () {
    expect(parseHhmm('00:00'), 0);
    expect(parseHhmm('23:59'), 1439);
    expect(parseHhmm('24:00'), isNull);
    expect(parseHhmm('7:00'), isNull);
    expect(parseHhmm(null), isNull);
  });

  test('quiet hours wrap midnight', () {
    for (final (t, want) in [
      (at(21, 23, 0), true),
      (at(21, 2, 0), true),
      (at(21, 7, 0), false),
      (at(21, 21, 59), false),
      (at(21, 22, 0), true),
    ]) {
      final s = ScheduleStatus.compute(quietHours: quiet, schoolHours: const {}, now: t);
      expect(s.quietNow, want, reason: '$t');
      expect(s.holding, want);
    }
    final s = ScheduleStatus.compute(quietHours: quiet, schoolHours: const {}, now: at(21, 23, 0));
    expect(s.until, '07:00');
    expect(s.headline, contains('Quiet hours until 07:00'));
  });

  test('disabled or equal start/end is never quiet', () {
    expect(
        ScheduleStatus.compute(
                quietHours: const {'enabled': false, 'start': '22:00', 'end': '07:00'},
                schoolHours: const {},
                now: at(21, 23, 0))
            .quietNow,
        isFalse);
    expect(
        ScheduleStatus.compute(
                quietHours: const {'enabled': true, 'start': '10:00', 'end': '10:00'},
                schoolHours: const {},
                now: at(21, 10, 0))
            .quietNow,
        isFalse);
  });

  test('school hours use the server weekday (0 = Monday)', () {
    final sunday = ScheduleStatus.compute(quietHours: const {}, schoolHours: school, now: at(20, 9, 0));
    expect(sunday.schoolNow, isTrue);
    expect(sunday.holding, isTrue);
    expect(sunday.headline, contains('School hours until 14:00'));
    final friday = ScheduleStatus.compute(quietHours: const {}, schoolHours: school, now: at(25, 9, 0));
    expect(friday.schoolNow, isFalse);
    final after = ScheduleStatus.compute(quietHours: const {}, schoolHours: school, now: at(20, 14, 0));
    expect(after.schoolNow, isFalse);
    expect(after.headline, isNull);

    final noHold = ScheduleStatus.compute(
        quietHours: const {}, schoolHours: {...school, 'hold_pushes': false}, now: at(20, 9, 0));
    expect(noHold.holding, isFalse);
    expect(noHold.headline, contains('still notify'));
  });

  test('urgent-only mode wins the headline', () {
    final s = ScheduleStatus.compute(
        quietHours: const {}, schoolHours: const {}, pushMode: 'urgent_only', now: at(20, 12, 0));
    expect(s.urgentOnly, isTrue);
    expect(s.headline, contains('Urgent-only'));
  });

  test('day labels', () {
    expect(daysLabel([0, 1, 2, 3, 6]), 'Sun-Thu');
    expect(daysLabel([0, 1, 2, 3, 4]), 'Mon-Fri');
    expect(daysLabel([0, 1, 2, 3, 4, 5, 6]), 'every day');
    expect(daysLabel([2]), 'Wed');
    expect(daysLabel([0, 2]), 'Mon, Wed');
    expect(daysLabel([]), 'no days');
  });
}

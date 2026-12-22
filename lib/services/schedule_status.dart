/// "Are notifications being held right now?", from the family settings
/// (quiet hours, school hours, urgent-only mode). Mirrors api/policy.py
/// (in_quiet_hours / in_school_hours / hold_reason) using the phone's clock.
/// Pure Dart: unit-tested in test/schedule_status_test.dart.
library;

/// "22:00" -> 1320 minutes. null for anything else.
int? parseHhmm(Object? v) {
  if (v is! String) return null;
  final m = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)$').firstMatch(v.trim());
  if (m == null) return null;
  return int.parse(m.group(1)!) * 60 + int.parse(m.group(2)!);
}

/// Server weekday (Python): 0 = Monday ... 6 = Sunday.
int serverWeekday(DateTime t) => t.weekday - 1;

const _dayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// "Sun-Thu" style label for a list of server weekdays.
String daysLabel(List<int> days) {
  final set = days.where((d) => d >= 0 && d <= 6).toSet();
  if (set.isEmpty) return 'no days';
  if (set.length == 7) return 'every day';
  // Look for one run in week order starting on Sunday (Israel's week), then Monday.
  for (final order in const [
    [6, 0, 1, 2, 3, 4, 5],
    [0, 1, 2, 3, 4, 5, 6],
  ]) {
    final idx = [for (var i = 0; i < 7; i++) if (set.contains(order[i])) i];
    if (idx.last - idx.first + 1 == idx.length) {
      return idx.length == 1
          ? _dayNames[order[idx.first]]
          : '${_dayNames[order[idx.first]]}-${_dayNames[order[idx.last]]}';
    }
  }
  return [for (final d in const [6, 0, 1, 2, 3, 4, 5]) if (set.contains(d)) _dayNames[d]].join(', ');
}

class ScheduleStatus {
  const ScheduleStatus({
    required this.quietNow,
    required this.schoolNow,
    required this.holding,
    required this.urgentOnly,
    this.until,
    this.quietConfigured = false,
    this.schoolConfigured = false,
    this.quietLabel,
    this.schoolLabel,
  });

  final bool quietNow;
  final bool schoolNow;

  /// Non-urgent pushes are being held right now (quiet hours, or school hours
  /// with hold_pushes). Urgent (high severity) alerts always push.
  final bool holding;
  final bool urgentOnly;

  /// "07:00": when the current hold ends.
  final String? until;

  final bool quietConfigured;
  final bool schoolConfigured;

  /// "22:00-07:00" / "Sun-Thu 08:00-14:00".
  final String? quietLabel;
  final String? schoolLabel;

  /// One line for the dashboard, or null when nothing is special.
  String? get headline {
    if (urgentOnly) return 'Urgent-only mode: only high-severity alerts send a notification.';
    if (quietNow && holding) {
      return 'Quiet hours until $until. Non-urgent alerts wait; urgent ones still notify you.';
    }
    if (schoolNow && holding) {
      return 'School hours until $until. Non-urgent alerts wait; urgent ones still notify you.';
    }
    if (schoolNow) return 'School hours now (until $until). Alerts still notify you.';
    return null;
  }

  static ScheduleStatus compute({
    required Map<String, dynamic> quietHours,
    required Map<String, dynamic> schoolHours,
    String pushMode = 'instant',
    required DateTime now,
  }) {
    final t = now.hour * 60 + now.minute;

    final qOn = quietHours['enabled'] == true;
    final qs = parseHhmm(quietHours['start']);
    final qe = parseHhmm(quietHours['end']);
    var quiet = false;
    if (qOn && qs != null && qe != null && qs != qe) {
      quiet = qs < qe ? (qs <= t && t < qe) : (t >= qs || t < qe);
    }

    final sOn = schoolHours['enabled'] == true;
    final ss = parseHhmm(schoolHours['start']);
    final se = parseHhmm(schoolHours['end']);
    final days = (schoolHours['days'] is List)
        ? (schoolHours['days'] as List).whereType<int>().toList()
        : const <int>[];
    final school = sOn &&
        ss != null &&
        se != null &&
        days.contains(serverWeekday(now)) &&
        ss <= t &&
        t < se;
    final holdSchool = school && schoolHours['hold_pushes'] == true;

    String? until;
    if (quiet) {
      until = quietHours['end'] as String?;
    } else if (school) {
      until = schoolHours['end'] as String?;
    }

    return ScheduleStatus(
      quietNow: quiet,
      schoolNow: school,
      holding: quiet || holdSchool,
      urgentOnly: pushMode == 'urgent_only',
      until: until,
      quietConfigured: qOn && qs != null && qe != null,
      schoolConfigured: sOn && ss != null && se != null,
      quietLabel: qOn ? '${quietHours['start']}-${quietHours['end']}' : null,
      schoolLabel: sOn ? '${daysLabel(days)} ${schoolHours['start']}-${schoolHours['end']}' : null,
    );
  }
}

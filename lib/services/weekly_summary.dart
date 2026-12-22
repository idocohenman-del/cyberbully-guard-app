import '../models/alert.dart';

/// "This week at a glance", computed on the phone from the alerts already
/// loaded (the dashboard loads the last 14 days). Counts only: never message
/// text. Test alerts and alerts marked "not bullying" are left out.
/// Pure Dart: unit-tested in test/round6_logic_test.dart.
class CategoryWeek {
  const CategoryWeek(this.category, this.thisWeek, this.lastWeek);
  final String category;
  final int thisWeek;
  final int lastWeek;
  int get change => thisWeek - lastWeek;
}

class ChildWeek {
  const ChildWeek(this.childId, this.name, this.thisWeek, this.lastWeek, this.high);
  final String childId;
  final String name;
  final int thisWeek;
  final int lastWeek;
  final int high;
}

class WeeklySummary {
  const WeeklySummary({
    required this.thisWeek,
    required this.lastWeek,
    required this.high,
    required this.categories,
    required this.children,
    required this.reviewed,
    this.busiestDay,
    this.lateNight = 0,
    this.topApp,
  });

  final int thisWeek;
  final int lastWeek;
  final int high;
  final List<CategoryWeek> categories; // this week's biggest first
  final List<ChildWeek> children;
  final int reviewed; // this week's alerts already resolved
  final DateTime? busiestDay;
  final int lateNight; // this week, 22:00-06:00 on this phone's clock
  final String? topApp;

  /// 'up' / 'down' / 'steady' / 'new' (same rule as the server's reports).
  String get trend {
    if (lastWeek == 0) return thisWeek > 0 ? 'new' : 'steady';
    final diff = (thisWeek - lastWeek).abs();
    final band = (lastWeek * 0.2).round();
    if (diff <= (band < 1 ? 1 : band)) return 'steady';
    return thisWeek > lastWeek ? 'up' : 'down';
  }

  static bool _counts(Alert a) => !a.isTest && a.status != AlertStatus.falsePositive;

  static WeeklySummary build(List<Alert> alerts, {DateTime? now}) {
    final n = now ?? DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    final weekStart = today.subtract(const Duration(days: 6));
    final prevStart = weekStart.subtract(const Duration(days: 7));

    var thisWeek = 0, lastWeek = 0, high = 0, reviewed = 0, late = 0;
    final catThis = <String, int>{}, catLast = <String, int>{};
    final kids = <String, List<int>>{}; // id -> [this, last, high]
    final names = <String, String>{};
    final perDay = <DateTime, int>{};
    final apps = <String, int>{};

    for (final a in alerts.where(_counts)) {
      final t = a.timestamp;
      final inThis = !t.isBefore(weekStart);
      final inLast = !inThis && !t.isBefore(prevStart);
      if (!inThis && !inLast) continue;
      names[a.childId] = a.childName;
      final k = kids.putIfAbsent(a.childId, () => [0, 0, 0]);
      final cats = inThis ? catThis : catLast;
      for (final c in a.categories) {
        cats[c] = (cats[c] ?? 0) + 1;
      }
      if (inThis) {
        thisWeek++;
        k[0]++;
        if (a.severity.level >= 3) {
          high++;
          k[2]++;
        }
        if (a.status == AlertStatus.resolved) reviewed++;
        if (t.hour >= 22 || t.hour < 6) late++;
        final day = DateTime(t.year, t.month, t.day);
        perDay[day] = (perDay[day] ?? 0) + 1;
        apps[a.sourceApp] = (apps[a.sourceApp] ?? 0) + 1;
      } else {
        lastWeek++;
        k[1]++;
      }
    }

    final allCats = {...catThis.keys, ...catLast.keys};
    final categories = [
      for (final c in allCats) CategoryWeek(c, catThis[c] ?? 0, catLast[c] ?? 0),
    ]..sort((a, b) {
        final r = b.thisWeek.compareTo(a.thisWeek);
        return r != 0 ? r : b.lastWeek.compareTo(a.lastWeek);
      });
    final children = [
      for (final e in kids.entries) ChildWeek(e.key, names[e.key] ?? 'Child', e.value[0], e.value[1], e.value[2]),
    ]..sort((a, b) => b.thisWeek.compareTo(a.thisWeek));

    DateTime? busiest;
    var most = 0;
    perDay.forEach((d, c) {
      if (c > most) {
        most = c;
        busiest = d;
      }
    });
    String? topApp;
    var topN = 0;
    apps.forEach((app, c) {
      if (c > topN) {
        topN = c;
        topApp = app;
      }
    });

    return WeeklySummary(
      thisWeek: thisWeek,
      lastWeek: lastWeek,
      high: high,
      categories: categories,
      children: children,
      reviewed: reviewed,
      busiestDay: busiest,
      lateNight: late,
      topApp: topApp,
    );
  }

  /// A few plain sentences for the top of the screen.
  List<String> highlights() {
    if (thisWeek == 0 && lastWeek == 0) {
      return const ['No harmful messages were detected in the last two weeks.'];
    }
    final out = <String>[
      switch (trend) {
        'up' => '$thisWeek alerts this week, up from $lastWeek last week.',
        'down' => '$thisWeek alerts this week, down from $lastWeek last week.',
        'new' => '$thisWeek alerts this week, after a quiet week before.',
        _ => '$thisWeek alerts this week, about the same as last week ($lastWeek).',
      },
    ];
    if (high > 0) out.add('$high ${high == 1 ? 'was' : 'were'} high severity: start with those.');
    final rising = categories.where((c) => c.change >= 2).toList();
    if (rising.isNotEmpty) {
      out.add('More ${categoryName(rising.first.category).toLowerCase()} than last week '
          '(${rising.first.thisWeek} vs ${rising.first.lastWeek}).');
    }
    if (lateNight > 0 && thisWeek > 0 && lateNight * 3 >= thisWeek) {
      out.add('$lateNight of them arrived late at night (22:00-06:00).');
    }
    return out;
  }
}

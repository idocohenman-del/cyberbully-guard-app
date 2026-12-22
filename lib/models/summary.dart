/// Models for GET /alerts/digest and GET /alerts/senders. Counts only: the
/// server never puts message text in these.
library;

int _i(Object? v) => v is num ? v.toInt() : 0;
String _s(Object? v, [String d = '']) => v is String && v.trim().isNotEmpty ? v : d;
Map<String, int> _counts(Object? v) => {
      if (v is Map)
        for (final e in v.entries)
          if (e.value is num) e.key.toString(): (e.value as num).toInt(),
    };
DateTime? _time(Object? raw) {
  if (raw is! String || raw.isEmpty) return null;
  final hasZone = raw.endsWith('Z') || RegExp(r'[+-]\d\d:?\d\d$').hasMatch(raw);
  return DateTime.tryParse(hasZone ? raw : '${raw}Z')?.toLocal();
}

class DigestChild {
  const DigestChild({
    required this.childId,
    required this.firstName,
    required this.alerts,
    required this.high,
    required this.unseen,
    required this.byCategory,
  });

  final String childId;
  final String firstName;
  final int alerts;
  final int high;
  final int unseen;
  final Map<String, int> byCategory;

  factory DigestChild.fromJson(Map<String, dynamic> j) => DigestChild(
        childId: _s(j['child_id']),
        firstName: _s(j['first_name'], 'Your child'),
        alerts: _i(j['alerts']),
        high: _i(j['high']),
        unseen: _i(j['unseen']),
        byCategory: _counts(j['by_category']),
      );
}

class Digest {
  const Digest({required this.total, required this.children, required this.hours, this.body});
  final int total;
  final List<DigestChild> children;
  final int hours;

  /// The same one-line summary the daily push sends.
  final String? body;

  int get high => children.fold(0, (n, c) => n + c.high);

  factory Digest.fromJson(Map<String, dynamic> j) => Digest(
        total: _i(j['total']),
        hours: j['hours'] is num ? (j['hours'] as num).toInt() : 24,
        body: j['body'] is String ? j['body'] as String : null,
        children: [
          if (j['children'] is List)
            for (final c in (j['children'] as List).whereType<Map<String, dynamic>>())
              DigestChild.fromJson(c),
        ],
      );
}

/// One sender who sent the child harmful messages (GET /alerts/senders).
class SenderStat {
  const SenderStat({
    required this.sender,
    required this.childId,
    required this.childName,
    required this.alerts,
    required this.last7,
    required this.previous7,
    required this.trend,
    required this.maxSeverity,
    required this.byCategory,
    this.firstSeen,
    this.lastSeen,
  });

  final String sender;
  final String childId;
  final String childName;
  final int alerts;
  final int last7;
  final int previous7;
  final String trend; // new / up / down / steady
  final int maxSeverity;
  final Map<String, int> byCategory;
  final DateTime? firstSeen;
  final DateTime? lastSeen;

  factory SenderStat.fromJson(Map<String, dynamic> j) => SenderStat(
        sender: _s(j['sender'], 'Unknown sender'),
        childId: _s(j['child_id']),
        childName: _s(j['child_first_name'], 'Child'),
        alerts: _i(j['alerts']),
        last7: _i(j['last_7_days']),
        previous7: _i(j['previous_7_days']),
        trend: _s(j['trend'], 'steady'),
        maxSeverity: j['max_severity'] is num ? (j['max_severity'] as num).toInt() : 2,
        byCategory: _counts(j['by_category']),
        firstSeen: _time(j['first_seen']),
        lastSeen: _time(j['last_seen']),
      );
}

/// "up" with arrow etc. for a trend string from the server.
String trendLabel(String trend, {int? current, int? previous}) => switch (trend) {
      'up' => 'More than the week before',
      'down' => 'Fewer than the week before',
      'new' => 'New this week',
      _ => (current ?? 0) == 0 && (previous ?? 0) == 0 ? 'Nothing either week' : 'About the same',
    };

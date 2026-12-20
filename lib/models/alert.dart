import '../theme/app_theme.dart';

/// Guardian-side review state of an alert. `open` is the only value the
/// current server knows; the others need A's status endpoint (see
/// ServerFeatures.alertStatus). Unknown strings map to [open].
enum AlertStatus {
  open('open', 'Open'),
  resolved('resolved', 'Resolved'),
  falsePositive('false_positive', 'Not bullying');

  const AlertStatus(this.wire, this.label);
  final String wire;
  final String label;

  static AlertStatus parse(String? s) =>
      AlertStatus.values.firstWhere((v) => v.wire == s, orElse: () => AlertStatus.open);
}

/// Display names for model categories. Categories the app doesn't know yet
/// (the model may add some) fall back to a prettified version of the key.
const Map<String, String> kCategoryNames = {
  'insult': 'Insult',
  'exclusion': 'Exclusion',
  'threat': 'Threat',
  'sexual': 'Sexual harassment',
  'self_harm': 'Self-harm pressure',
  'identity_hate': 'Hate speech',
  'bullying': 'Bullying',
};

String categoryName(String key) {
  final known = kCategoryNames[key];
  if (known != null) return known;
  final words = key.replaceAll('_', ' ').trim();
  return words.isEmpty ? 'Other' : '${words[0].toUpperCase()}${words.substring(1)}';
}

class Alert {
  Alert({
    required this.id,
    required this.childId,
    required this.childName,
    required this.messageText,
    required this.sourceApp,
    required this.sender,
    required this.probBully,
    required this.categories,
    required this.severity,
    required this.repeated,
    required this.timestamp,
    required this.isRead,
    required this.status,
  });

  final String id;
  final String childId;
  final String childName;
  final String messageText;
  final String sourceApp;
  final String? sender;
  final double probBully;
  final List<String> categories;
  final Severity severity;
  final bool repeated;
  final DateTime timestamp; // local time
  bool isRead;
  AlertStatus status;

  String get primaryCategory => categories.isEmpty ? 'bullying' : categories.first;

  factory Alert.fromJson(Map<String, dynamic> j) {
    final cats = (j['categories'] as List?)?.whereType<String>().toList() ?? const <String>[];
    return Alert(
      id: j['id'] as String,
      childId: j['child_id'] as String? ?? '',
      childName: (j['child_first_name'] as String?)?.trim().isNotEmpty == true
          ? j['child_first_name'] as String
          : 'Child',
      messageText: j['message_text'] as String? ?? '',
      sourceApp: (j['source_app'] as String?)?.trim().isNotEmpty == true
          ? j['source_app'] as String
          : 'Unknown app',
      sender: (j['sender'] as String?)?.trim().isNotEmpty == true ? j['sender'] as String : null,
      probBully: (j['prob_bully'] as num?)?.toDouble() ?? 0,
      categories: cats.isEmpty ? const ['bullying'] : cats,
      severity: Severity.fromLevel((j['severity'] as num?)?.toInt()),
      repeated: j['repeated'] == true,
      // Server timestamps are UTC; older rows may lack the "Z" suffix.
      timestamp: _parseTime(j['timestamp'] as String?),
      isRead: j['is_read'] == true,
      status: AlertStatus.parse(j['status'] as String?),
    );
  }

  static DateTime _parseTime(String? raw) {
    if (raw == null) return DateTime.fromMillisecondsSinceEpoch(0);
    final hasZone = raw.endsWith('Z') || RegExp(r'[+-]\d\d:?\d\d$').hasMatch(raw);
    final parsed = DateTime.tryParse(hasZone ? raw : '${raw}Z');
    return (parsed ?? DateTime.fromMillisecondsSinceEpoch(0)).toLocal();
  }
}

/// One page of alerts. [hasMore] is false once the server returns no new ids.
class AlertPage {
  const AlertPage(this.items, {required this.hasMore});
  final List<Alert> items;
  final bool hasMore;
}

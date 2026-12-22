import '../theme/app_theme.dart';

/// Guardian-side review state of an alert.
///
/// The server has four states: new, seen, resolved, false_positive. The app
/// shows "new" and "seen" as one [open] state (read/unread is [Alert.isRead]).
/// Sending `open` is the server's "reopen" (stored as seen).
enum AlertStatus {
  open('open', 'Open'),
  resolved('resolved', 'Resolved'),
  falsePositive('false_positive', 'Not bullying');

  const AlertStatus(this.wire, this.label);
  final String wire;
  final String label;

  static AlertStatus parse(String? s) => switch (s) {
        'resolved' => AlertStatus.resolved,
        'false_positive' => AlertStatus.falsePositive,
        _ => AlertStatus.open, // new / seen / open / missing
      };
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
  'test': 'Test alert',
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
    this.guardianNote,
    this.scores = const {},
    this.isTest = false,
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

  /// The guardian's own note (<= 200 chars), shared by both guardians.
  String? guardianNote;

  /// Model probability per flagged category (0..1). Empty on old alerts.
  final Map<String, double> scores;

  /// Sent by the child's "Test protection" button: not a real message. The
  /// server leaves these out of summaries and reports; the app shows a TEST
  /// badge and leaves them out of its own counts.
  final bool isTest;

  /// Restored from the offline copy on this phone (see OfflineCache): the
  /// message text is not in that copy.
  bool cached = false;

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
      guardianNote: (j['guardian_note'] as String?)?.trim().isNotEmpty == true
          ? j['guardian_note'] as String
          : null,
      scores: {
        if (j['scores'] is Map)
          for (final e in (j['scores'] as Map).entries)
            if (e.value is num) e.key.toString(): (e.value as num).toDouble(),
      },
      isTest: j['is_test'] == true || (j['categories'] is List && (j['categories'] as List).contains('test')),
    );
  }

  /// Shown instead of the message for alerts restored offline.
  static const offlineText = 'Connect to the internet to see this message.';

  /// What the offline copy keeps: everything needed for lists and counts,
  /// never the message text, scores or the guardian's note.
  Map<String, dynamic> toCacheJson() => {
        'id': id,
        'child_id': childId,
        'child_first_name': childName,
        'source_app': sourceApp,
        if (sender != null) 'sender': sender,
        'prob_bully': probBully,
        'categories': categories,
        'severity': severity.level,
        'repeated': repeated,
        'timestamp': timestamp.toUtc().toIso8601String(),
        'is_read': isRead,
        'status': switch (status) {
          AlertStatus.resolved => 'resolved',
          AlertStatus.falsePositive => 'false_positive',
          AlertStatus.open => isRead ? 'seen' : 'new',
        },
        if (isTest) 'is_test': true,
      };

  factory Alert.fromCacheJson(Map<String, dynamic> j) =>
      Alert.fromJson({...j, 'message_text': offlineText})..cached = true;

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

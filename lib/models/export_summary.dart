import 'dart:convert';

/// What's in a GET /auth/export file, in numbers, so the person knows what
/// they are about to save or share. Pure Dart (test/round4_logic_test.dart).
class ExportSummary {
  const ExportSummary({
    required this.role,
    required this.alerts,
    required this.checkins,
    required this.sessions,
    required this.devices,
    required this.children,
    required this.guardians,
    required this.containsMessages,
    required this.bytes,
  });

  final String role;
  final int alerts;
  final int checkins;
  final int sessions;
  final int devices;
  final int children;
  final int guardians;

  /// Flagged message text is in the file (alerts with a non-empty text).
  final bool containsMessages;

  /// Size of the pretty-printed JSON.
  final int bytes;

  static int _len(Object? v) => v is List ? v.length : 0;

  factory ExportSummary.of(Map<String, dynamic> j) {
    final account = j['account'] is Map ? j['account'] as Map : const {};
    final family = j['family'] is Map ? j['family'] as Map : const {};
    final alerts = j['alerts'] is List ? j['alerts'] as List : const [];
    return ExportSummary(
      role: account['role'] is String ? account['role'] as String : 'unknown',
      alerts: alerts.length,
      checkins: _len(j['checkins']),
      sessions: _len(j['sessions']),
      devices: _len(j['devices']),
      children: _len(family['children']),
      guardians: _len(family['guardians']),
      containsMessages: alerts.any((a) =>
          a is Map && a['message_text'] is String && (a['message_text'] as String).isNotEmpty),
      bytes: utf8.encode(pretty(j)).length,
    );
  }

  static String pretty(Map<String, dynamic> j) => const JsonEncoder.withIndent('  ').convert(j);

  /// "cyberbully-guard-export-2026-12-22.json"
  static String fileName(DateTime now) {
    String two(int n) => n.toString().padLeft(2, '0');
    return 'cyberbully-guard-export-${now.year}-${two(now.month)}-${two(now.day)}.json';
  }

  /// Android's share sheet can't carry very large texts: save the file instead.
  bool get shareable => bytes <= 300 * 1024;

  String get sizeLabel =>
      bytes < 1024 ? '$bytes B' : (bytes < 1024 * 1024 ? '${(bytes / 1024).toStringAsFixed(0)} KB'
          : '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB');
}

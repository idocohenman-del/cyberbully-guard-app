part of '../api_service.dart';

/// Check-ins and reports for guardians.
abstract final class _ReportsApi {
  static Future<List<CheckInTemplate>> checkinTemplates() async =>
      ((_asList(await _send('GET', '/checkins/templates'))) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map((t) => CheckInTemplate(t['id'] as String? ?? '', t['text'] as String? ?? ''))
          .where((t) => t.id.isNotEmpty)
          .toList();

  static Future<Map<String, dynamic>> sendCheckin(String childId,
          {String? templateId, String? message}) async =>
      _asMap(await _send('POST', '/checkins', body: {
        'child_id': childId,
        'template_id': ?templateId,
        if (message != null && message.trim().isNotEmpty) 'message': message.trim(),
      }));

  static Future<List<CheckIn>> listCheckins({String? childId, int days = 30, int? limit}) async =>
      ((_asList(await _send('GET', '/checkins', query: {
                'days': '$days',
                'child_id': ?childId,
                if (limit != null) 'limit': '${limit.clamp(1, 500)}',
              }))) ??
              const [])
          .whereType<Map<String, dynamic>>()
          .map(CheckIn.fromJson)
          .toList();

  static Future<void> ackCheckin(String id) => _send('PUT', '/checkins/$id/ack');

  static Future<WellbeingReport> wellbeing({int days = 7, String? childId}) async =>
      WellbeingReport.fromJson(_asMap(await _send('GET', '/reports/wellbeing', query: {
        'days': '$days',
        'child_id': ?childId,
      })));

  static Future<RiskInsights> insights({int days = 30, String? childId}) async =>
      RiskInsights.fromJson(_asMap(await _send('GET', '/reports/insights', query: {
        'days': '$days',
        'child_id': ?childId,
      })));
}

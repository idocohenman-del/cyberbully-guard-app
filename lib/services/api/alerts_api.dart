part of '../api_service.dart';

/// Alerts for guardians: list, review, explain, coach, digest, senders.
abstract final class _AlertsApi {
  static Future<AlertPage> getAlerts({
    int limit = 50,
    DateTime? before,
    DateTime? since,
    String? childId,
    int? minSeverity,
  }) async {
    final list = await _send('GET', '/alerts', query: {
      'limit': '$limit',
      if (before != null) 'before': before.toUtc().toIso8601String(),
      if (since != null) 'since': since.toUtc().toIso8601String(),
      'child_id': ?childId,
      if (minSeverity != null && minSeverity > 0) 'min_severity': '$minSeverity',
    });
    final items = <Alert>[];
    for (final m in (_asList(list) ?? const []).whereType<Map<String, dynamic>>()) {
      final a = _alertOrNull(m);
      if (a != null) items.add(a); // one odd row must not hide every alert
    }
    // More than we asked for = the server doesn't page, so this is everything.
    final hasMore = items.length == limit;
    return AlertPage(items, hasMore: hasMore);
  }

  static Future<Alert> getAlert(String alertId) async =>
      _alertOrNull(_asMap(await _send('GET', '/alerts/$alertId'))) ?? (throw _unexpected);

  static Future<void> markAlertRead(String alertId) =>
      _send('PUT', '/alerts/$alertId/read');

  static Future<void> markAlertUnread(String alertId) =>
      _send('PUT', '/alerts/$alertId/status', body: {'status': 'new'});

  static Future<void> deleteAlert(String alertId) => _send('DELETE', '/alerts/$alertId');

  static Future<Map<String, dynamic>> setAlertStatus(
    String alertId,
    AlertStatus status, {
    String? note,
    bool shareText = false,
  }) async {
    if (!ServerFeatures.has(ServerFeatures.alertStatus)) {
      throw const ApiException('This server version cannot store review status yet.',
          kind: ApiErrorKind.unsupported);
    }
    final data = await _send('PUT', '/alerts/$alertId/status', body: {
      'status': status.wire,
      if (note != null) 'note': note.trim(),
      if (status != AlertStatus.open) 'share_text': shareText,
    });
    return data is Map<String, dynamic> ? data : const {};
  }

  static Future<AlertExplanation> explainAlert(String alertId) async =>
      AlertExplanation.fromJson(
          _asMap(await _send('GET', '/alerts/$alertId/explain')));

  static Future<CoachPlan> coach(String alertId, {String? ageBand}) async =>
      CoachPlan.fromJson(_asMap(await _send('GET', '/alerts/$alertId/coach',
          query: {'age_band': ?ageBand})));

  static Future<Map<String, dynamic>> digest({int hours = 24}) async =>
      _asMap(await _send('GET', '/alerts/digest', query: {'hours': '$hours'}));

  static Future<Digest> digestSummary({int hours = 24}) async =>
      Digest.fromJson(await digest(hours: hours));

  static Future<List<SenderStat>> senders({int days = 30, String? childId}) async =>
      ((_asList(await _send('GET', '/alerts/senders', query: {
                'days': '$days',
                'child_id': ?childId,
              }))) ??
              const [])
          .whereType<Map<String, dynamic>>()
          .map(SenderStat.fromJson)
          .toList();
}

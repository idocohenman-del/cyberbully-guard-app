part of '../api_service.dart';

/// The child's phone: link status, help, test alert, check-in replies, pairing.
abstract final class _ChildApi {
  static Future<Map<String, dynamic>?> getChildStatus() async {
    try {
      return _asMap(await _send('GET', '/family/child-status'));
    } on ApiException catch (e) {
      if (e.statusCode == 404) return null;
      rethrow;
    }
  }

  static Future<int> sendHelpRequest({String? note}) async {
    if (!ServerFeatures.has(ServerFeatures.helpRequest)) {
      throw const ApiException('Not available on this server yet.',
          kind: ApiErrorKind.unsupported);
    }
    final body = {if (note != null && note.trim().isNotEmpty) 'note': note.trim()};
    try {
      final device = await Session.deviceToken();
      dynamic data;
      if (device != null) {
        try {
          data = await _send('POST', '/alerts/help', body: body, token: device);
        } on ApiException catch (e) {
          if (!e.isAuth) rethrow; // device token revoked: try the normal sign-in
        }
      }
      data ??= await _send('POST', '/alerts/help', body: body);
      return data is Map ? ((data['notified_guardians'] as num?)?.toInt() ?? 0) : 0;
    } on ApiException catch (e) {
      // No internet / server waking up: never lose a call for help. The phone
      // keeps it and sends it the moment it is online, even if the app closes.
      if (e.isNetwork && await ProtectionChannel.queueHelp(note)) {
        throw const ApiException(helpQueuedMessage, kind: ApiErrorKind.network);
      }
      rethrow;
    }
  }

  static Future<int> sendHelpWithSession(String? note) async {
    final data = await _send('POST', '/alerts/help',
        body: {if (note != null && note.trim().isNotEmpty) 'note': note.trim()});
    return data is Map ? ((data['notified_guardians'] as num?)?.toInt() ?? 0) : 0;
  }

  static const helpQueuedMessage =
      'No connection right now, so your request is saved on this phone. It is sent '
      'automatically as soon as you are online, and you\'ll get a notification. '
      'If it\'s urgent, call your guardian or 1201 (ERAN).';

  static Future<TestAlertResult> sendTestAlert() async {
    if (!ServerFeatures.has(ServerFeatures.testAlert)) {
      await ServerFeatures.load(force: true); // server may have been updated since the cache
    }
    if (!ServerFeatures.has(ServerFeatures.testAlert)) {
      throw const ApiException('The server doesn\'t support test alerts yet.',
          kind: ApiErrorKind.unsupported);
    }
    final device = await Session.deviceToken();
    var rejected = false;
    if (device != null) {
      try {
        final data = await _send('POST', '/alerts/test', token: device);
        return TestAlertResult.fromJson(
            data is Map<String, dynamic> ? data : const <String, dynamic>{},
            viaDeviceToken: true);
      } on ApiException catch (e) {
        if (!e.isAuth) rethrow;
        rejected = true; // revoked: try the child's own sign-in so the rest is still tested
      }
    }
    final data = await _send('POST', '/alerts/test');
    return TestAlertResult.fromJson(
        data is Map<String, dynamic> ? data : const <String, dynamic>{},
        deviceTokenRejected: rejected);
  }

  static Future<void> sendOkSignal() => _send('POST', '/checkins/help', body: {'kind': 'ok'});

  static Future<List<PendingCheckIn>> pendingCheckins() async =>
      ((_asList(await _send('GET', '/checkins/pending'))) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(PendingCheckIn.fromJson)
          .toList();

  static Future<int> replyCheckin(String id, String response, {String? note}) async {
    final data = await _send('POST', '/checkins/$id/reply', body: {
      'response': response,
      if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
    });
    return data is Map ? ((data['notified_guardians'] as num?)?.toInt() ?? 0) : 0;
  }

  static Future<Map<String, dynamic>> childConfig({String? token}) async =>
      _asMap(await _send('GET', '/family/child-config', token: token));

  static Future<Map<String, dynamic>> registerDevice({String? name, String? replaces}) async =>
      _asMap(await _send('POST', '/devices/register', body: {
        'name': ?name,
        'replaces': ?replaces,
      }));
}

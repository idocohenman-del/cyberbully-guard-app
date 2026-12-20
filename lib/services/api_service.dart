import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../config.dart';
import '../models/alert.dart';
import 'server_features.dart';
import 'session.dart';

/// Every failed call throws this, with a message that is safe to show the user.
class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode, this.kind = ApiErrorKind.server});

  final String message;
  final int? statusCode;
  final ApiErrorKind kind;

  bool get isNetwork => kind == ApiErrorKind.network;
  bool get isAuth => kind == ApiErrorKind.auth;
  bool get isUnsupported => kind == ApiErrorKind.unsupported;

  @override
  String toString() => message;
}

enum ApiErrorKind { network, auth, server, unsupported }

/// Thin HTTP client for the FastAPI backend.
///
/// - one timeout policy (the free Render instance can take ~30-60 s to wake);
/// - a 401 anywhere logs the user out through [Session.expire];
/// - message text is never logged or cached here.
class ApiService {
  ApiService._();

  static final http.Client _client = http.Client();
  static const _timeout = Duration(seconds: 45);

  static Map<String, String> _headers({bool auth = true, String? token}) => {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (auth && (token ?? Session.token) != null)
          'Authorization': 'Bearer ${token ?? Session.token}',
      };

  static Future<dynamic> _send(
    String method,
    String path, {
    Object? body,
    Map<String, String>? query,
    bool auth = true,
    String? token,
  }) async {
    final uri = Uri.parse('$kBaseUrl$path').replace(queryParameters: query);
    final req = http.Request(method, uri)..headers.addAll(_headers(auth: auth, token: token));
    if (body != null) req.body = jsonEncode(body);

    final http.Response res;
    try {
      res = await http.Response.fromStream(await _client.send(req).timeout(_timeout));
    } on TimeoutException {
      throw const ApiException(
        'The server is taking a while to respond. It may be waking up, so try again in a moment.',
        kind: ApiErrorKind.network,
      );
    } on SocketException {
      throw const ApiException('No connection. Check your internet and try again.',
          kind: ApiErrorKind.network);
    } on http.ClientException {
      throw const ApiException('No connection. Check your internet and try again.',
          kind: ApiErrorKind.network);
    }

    dynamic data;
    if (res.body.isNotEmpty) {
      try {
        data = jsonDecode(utf8.decode(res.bodyBytes));
      } on FormatException {
        data = null;
      }
    }

    if (res.statusCode >= 200 && res.statusCode < 300) return data;

    final detail = _detail(data);
    final notAuthenticated = res.statusCode == 403 && detail == 'Not authenticated';
    if (auth && (res.statusCode == 401 || notAuthenticated)) {
      await Session.expire();
      throw ApiException('Your session expired. Please sign in again.',
          statusCode: res.statusCode, kind: ApiErrorKind.auth);
    }
    if (res.statusCode == 429) {
      throw ApiException('Too many requests. Wait a minute and try again.',
          statusCode: res.statusCode);
    }
    if (res.statusCode >= 500) {
      throw ApiException('The server had a problem. Try again shortly.',
          statusCode: res.statusCode);
    }
    throw ApiException(detail ?? 'Request failed (${res.statusCode}).', statusCode: res.statusCode);
  }

  /// FastAPI returns {"detail": "text"} or {"detail": [{"msg": ...}, ...]}.
  static String? _detail(dynamic data) {
    if (data is! Map) return null;
    final d = data['detail'];
    if (d is String) return d;
    if (d is List && d.isNotEmpty) {
      final first = d.first;
      if (first is Map) {
        final field = (first['loc'] is List && (first['loc'] as List).isNotEmpty)
            ? (first['loc'] as List).last.toString().replaceAll('_', ' ')
            : null;
        final msg = first['msg']?.toString() ?? 'invalid value';
        return field == null ? msg : '$field: $msg';
      }
    }
    return null;
  }

  // ── Auth ───────────────────────────────────────────────────────────────────

  static Future<Map<String, dynamic>> register({
    required String email,
    required String password,
    required String role,
    required String firstName,
    required String lastName,
    required String idNumber,
  }) async {
    final data = await _send('POST', '/auth/register', auth: false, body: {
      'email': email,
      'password': password,
      'role': role,
      'first_name': firstName,
      'last_name': lastName,
      'id_number': idNumber,
    }) as Map<String, dynamic>;
    await _storeLogin(data);
    return data;
  }

  static Future<Map<String, dynamic>> login({
    required String email,
    required String password,
  }) async {
    final data = await _send('POST', '/auth/login',
        auth: false, body: {'email': email, 'password': password}) as Map<String, dynamic>;
    await _storeLogin(data);
    return data;
  }

  static Future<void> _storeLogin(Map<String, dynamic> data) => Session.save(
        token: data['access_token'] as String,
        role: data['role'] as String,
        userId: data['user_id'] as String,
      );

  static Future<void> updateFcmToken(String fcmToken) async {
    if (Session.token == null) return;
    await _send('PUT', '/auth/fcm-token', body: {'fcm_token': fcmToken});
  }

  // ── Alerts (guardian) ──────────────────────────────────────────────────────

  /// Newest first. Sends `limit` and `before` (ISO time of the oldest alert
  /// already shown). The current server ignores both and returns up to 500,
  /// which this method detects, so paging works with old and new servers.
  /// TODO(api): A to honour ?limit=&before= on GET /alerts.
  static Future<AlertPage> getAlerts({int limit = 50, DateTime? before}) async {
    final list = await _send('GET', '/alerts', query: {
      'limit': '$limit',
      if (before != null) 'before': before.toUtc().toIso8601String(),
    }) as List<dynamic>;
    final items = list.whereType<Map<String, dynamic>>().map(Alert.fromJson).toList();
    // More than we asked for = the server doesn't page, so this is everything.
    final hasMore = items.length == limit;
    return AlertPage(items, hasMore: hasMore);
  }

  static Future<void> markAlertRead(String alertId) =>
      _send('PUT', '/alerts/$alertId/read');

  /// Deletes the alert and the stored message.
  static Future<void> deleteAlert(String alertId) => _send('DELETE', '/alerts/$alertId');

  /// Resolved / false positive. Needs A's endpoint; throws [ApiErrorKind.unsupported]
  /// on servers that don't have it so the UI can explain instead of failing.
  static Future<void> setAlertStatus(String alertId, AlertStatus status) async {
    if (!ServerFeatures.has(ServerFeatures.alertStatus)) {
      throw const ApiException('This server version cannot store review status yet.',
          kind: ApiErrorKind.unsupported);
    }
    await _send('PUT', '/alerts/$alertId/status', body: {'status': status.wire});
  }

  // ── Family ─────────────────────────────────────────────────────────────────

  /// Idempotent on the server: returns the existing family if there is one.
  static Future<Map<String, dynamic>> createFamily() async =>
      await _send('POST', '/family/create') as Map<String, dynamic>;

  /// Returns {} when the guardian has no family yet (404).
  static Future<Map<String, dynamic>> getFamily() async {
    try {
      return await _send('GET', '/family/members') as Map<String, dynamic>;
    } on ApiException catch (e) {
      if (e.statusCode == 404) return {};
      rethrow;
    }
  }

  static Future<Map<String, dynamic>> joinFamily(String inviteCode) async =>
      await _send('POST', '/family/join', body: {'invite_code': inviteCode})
          as Map<String, dynamic>;

  static Future<void> removeChild(String childId) =>
      _send('DELETE', '/family/members/$childId');

  static Future<List<dynamic>> getRegisteredChildren() async =>
      (await _send('GET', '/family/registered-children') as List<dynamic>?) ?? const [];

  static Future<Map<String, dynamic>> addRegisteredChild({
    required String firstName,
    required String lastName,
    required String idNumber,
  }) async =>
      await _send('POST', '/family/registered-children', body: {
        'first_name': firstName,
        'last_name': lastName,
        'id_number': idNumber,
      }) as Map<String, dynamic>;

  static Future<void> removeRegisteredChild(String rcId) =>
      _send('DELETE', '/family/registered-children/$rcId');

  // ── Child ──────────────────────────────────────────────────────────────────

  /// null = not linked to a family yet (server answers 404).
  static Future<Map<String, dynamic>?> getChildStatus() async {
    try {
      return await _send('GET', '/family/child-status') as Map<String, dynamic>;
    } on ApiException catch (e) {
      if (e.statusCode == 404) return null;
      rethrow;
    }
  }

  /// "I need help" from the child. Contains no message text, only an optional
  /// short note the child typed themselves.
  static Future<void> sendHelpRequest({String? note}) async {
    if (!ServerFeatures.has(ServerFeatures.helpRequest)) {
      throw const ApiException('Not available on this server yet.',
          kind: ApiErrorKind.unsupported);
    }
    await _send('POST', '/alerts/help', body: {
      if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
    });
  }
}

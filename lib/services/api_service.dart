import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../config.dart';
import '../models/alert.dart';
import '../models/family.dart';
import '../models/summary.dart';
import '../models/test_alert.dart';
import 'child_protection.dart';
import 'friendly_errors.dart';
import 'network_errors.dart';
import 'protection_channel.dart';
import 'retry_policy.dart';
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

  static final http.Client _realClient = http.Client();

  /// Tests only: answer requests with a fake (package:http/testing.dart MockClient).
  static http.Client? debugClient;

  static http.Client get _client => debugClient ?? _realClient;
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
    bool retried = false,
    bool sessionOn401 = true, // false where 401 means "wrong password", not "signed out"
  }) async {
    final uri = Uri.parse('$kBaseUrl$path').replace(
        queryParameters: (query == null || query.isEmpty) ? null : query);
    final sentToken = token ?? Session.token;
    final res = await _transport(method, uri, _headers(auth: auth, token: token), body);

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
    final authFailed = res.statusCode == 401 || notAuthenticated;
    // An explicit token (the child phone's device token) failing is not the
    // UI session failing: report it, don't sign the user out.
    if (auth && token == null && authFailed && sessionOn401) {
      // Another request refreshed the session while this one was in flight:
      // the 401 is for the old access token. Retry once with the new one
      // instead of rotating the refresh token a second time.
      if (!retried && Session.token != null && Session.token != sentToken) {
        return _send(method, path, body: body, query: query, auth: auth, retried: true);
      }
      if (!retried && Session.refreshToken != null) {
        final ok = await _refreshSession();
        if (ok == true) {
          return _send(method, path, body: body, query: query, auth: auth, retried: true);
        }
        if (ok == null) {
          // Stay signed in: the refresh itself couldn't reach the server.
          throw const ApiException(
              'Couldn\'t renew your sign-in right now (no connection, or the server is '
              'starting). Try again in a moment.',
              kind: ApiErrorKind.network);
        }
      }
      await Session.expire();
      throw ApiException('Your session expired. Please sign in again.',
          statusCode: res.statusCode, kind: ApiErrorKind.auth);
    }
    if (authFailed) {
      throw ApiException(detail ?? 'Not signed in.', statusCode: res.statusCode, kind: ApiErrorKind.auth);
    }
    if (res.statusCode == 429) {
      throw ApiException(detail?.contains('per child per day') == true
              ? detail!
              : 'Too many requests. Wait a minute and try again.',
          statusCode: res.statusCode);
    }
    if (res.statusCode >= 500) {
      throw ApiException('The server had a problem. Try again shortly.',
          statusCode: res.statusCode);
    }
    if (res.statusCode == 404 && detail == 'Not Found') {
      // FastAPI's own 404 = this server version doesn't have the route.
      throw ApiException('Not available on this server yet.',
          statusCode: 404, kind: ApiErrorKind.unsupported);
    }
    throw ApiException(detail ?? 'Request failed (${res.statusCode}).', statusCode: res.statusCode);
  }

  static const _retry = RetryPolicy.standard;

  /// Sends one request. GETs are retried with backoff after a dropped
  /// connection or a gateway error (the free server restarting), and once
  /// after a timeout (it may have been waking up). Other methods are never
  /// repeated here: the server may already have acted on them.
  static Future<http.Response> _transport(
      String method, Uri uri, Map<String, String> headers, Object? body) async {
    var attempt = 0;
    var timeouts = 0;
    while (true) {
      final req = http.Request(method, uri)..headers.addAll(headers);
      if (body != null) req.body = jsonEncode(body);
      try {
        final res = await http.Response.fromStream(await _client.send(req).timeout(_timeout));
        if (_retry.shouldRetryStatus(method, res.statusCode, attempt)) {
          await Future<void>.delayed(_retry.delay(attempt));
          attempt++;
          continue;
        }
        return res;
      } on TimeoutException {
        if (_retry.shouldRetryTimeout(method, timeouts)) {
          timeouts++;
          continue;
        }
        throw const ApiException(
          'The server is taking a while to respond. It may be waking up, so try again in a moment.',
          kind: ApiErrorKind.network,
        );
      } on SocketException catch (e) {
        if (_retry.shouldRetryNetwork(method, attempt)) {
          await Future<void>.delayed(_retry.delay(attempt));
          attempt++;
          continue;
        }
        throw _networkError(e.toString());
      } on HandshakeException catch (e) {
        throw _networkError('handshake: $e');
      } on IOException catch (e) {
        // HttpException and other I/O failures: a network problem, not a crash.
        throw _networkError(e.toString());
      } on http.ClientException catch (e) {
        if (_retry.shouldRetryNetwork(method, attempt)) {
          await Future<void>.delayed(_retry.delay(attempt));
          attempt++;
          continue;
        }
        throw _networkError(e.message);
      }
    }
  }

  /// The server's answer had an unexpected shape (wrong version, proxy page):
  /// a readable error instead of a raw type error on screen.
  static const _unexpected = ApiException(
      'The server sent an answer this app doesn\'t understand. Try again, or update the app.');

  static Map<String, dynamic> _asMap(dynamic data) {
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return data.cast<String, dynamic>();
    throw _unexpected;
  }

  /// null stays null (callers default it); anything but a list is an error.
  static List<dynamic>? _asList(dynamic data) {
    if (data == null || data is List) return data as List<dynamic>?;
    throw _unexpected;
  }

  static String _stringOrThrow(Object? v) => v is String ? v : throw _unexpected;

  static Alert? _alertOrNull(Map<String, dynamic> m) {
    try {
      return Alert.fromJson(m);
    } catch (_) {
      return null;
    }
  }

  static ApiException _networkError(String raw) =>
      ApiException(networkMessage(classifyNetworkError(raw)), kind: ApiErrorKind.network);

  // ── Session refresh (rotating refresh tokens) ──────────────────────────────

  static Future<bool?>? _refreshing;

  /// Single-flight: ten calls failing at once trigger ONE refresh. The server
  /// rotates the refresh token, so two parallel refreshes would race.
  /// true = new tokens stored, false = rejected (really signed out),
  /// null = network problem (stay signed in, try later).
  static Future<bool?> _refreshSession() {
    return _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);
  }

  static Future<bool?> _doRefresh() async {
    final rt = Session.refreshToken;
    if (rt == null) return false;
    try {
      final res = await _client
          .post(Uri.parse('$kBaseUrl/auth/refresh'),
              headers: _headers(auth: false), body: jsonEncode({'refresh_token': rt}))
          .timeout(_timeout);
      // Signed out, or signed in again (another account), while this was in
      // flight: the answer belongs to a session that no longer exists. Never
      // store it (that would resurrect a signed-out session).
      if (Session.refreshToken != rt || Session.role == null) {
        return Session.token != null && Session.refreshToken != null;
      }
      if (res.statusCode == 401 || res.statusCode == 422) return false;
      if (res.statusCode != 200) return null;
      final data = jsonDecode(utf8.decode(res.bodyBytes));
      final access = data is Map ? data['access_token'] : null;
      if (access is! String) return null; // unexpected answer: stay signed in, try later
      final refresh = data['refresh_token'];
      await Session.updateTokens(token: access, refreshToken: refresh is String ? refresh : null);
      if (Session.role == 'child') unawaited(ChildProtection.syncNative());
      return true;
    } on TimeoutException {
      return null;
    } on SocketException {
      return null;
    } on http.ClientException {
      return null;
    } on FormatException {
      return null;
    }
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
    final data = _asMap(await _friendly(
        AuthStep.register,
        _send('POST', '/auth/register', auth: false, body: {
          'email': email,
          'password': password,
          'role': role,
          'first_name': firstName,
          'last_name': lastName,
          'id_number': idNumber,
        })));
    await _storeLogin(data);
    return data;
  }

  static Future<Map<String, dynamic>> login({
    required String email,
    required String password,
  }) async {
    final data = _asMap(await _friendly(
        AuthStep.login,
        _send('POST', '/auth/login', auth: false, body: {
          'email': email,
          'password': password,
          'device': 'Android phone', // shown in the account's session list
        })));
    await _storeLogin(data);
    return data;
  }

  /// Same error, plainer words (see friendly_errors.dart).
  static Future<dynamic> _friendly(AuthStep step, Future<dynamic> call) async {
    try {
      return await call;
    } on ApiException catch (e) {
      if (e.isNetwork) rethrow;
      final nicer = friendlyAuthError(step, e.statusCode, e.message);
      if (nicer == null) rethrow;
      throw ApiException(nicer, statusCode: e.statusCode, kind: e.kind);
    }
  }

  static Future<void> _storeLogin(Map<String, dynamic> data) {
    final token = data['access_token'], role = data['role'], id = data['user_id'];
    if (token is! String || role is! String || id is! String) throw _unexpected;
    final refresh = data['refresh_token'];
    return Session.save(
      token: token,
      role: role,
      userId: id,
      refreshToken: refresh is String ? refresh : null,
    );
  }

  static Future<void> updateFcmToken(String fcmToken) async {
    if (Session.token == null) return;
    await _send('PUT', '/auth/fcm-token', body: {'fcm_token': fcmToken});
  }

  /// Ends this phone's session on the server (best effort: never blocks the
  /// local sign-out). On a child's phone it also unpairs the device token.
  static Future<void> signOutOnServer({String? fcmToken}) async {
    final rt = Session.refreshToken;
    final device = await Session.deviceToken();
    await Future.wait([
      if (rt != null)
        _send('POST', '/auth/logout', auth: false, body: {
          'refresh_token': rt,
          if (fcmToken != null) 'fcm_token': fcmToken,
        }).then((_) => null, onError: (_) => null),
      if (device != null)
        _send('DELETE', '/devices/me', token: device).then((_) => null, onError: (_) => null),
    ]);
  }

  /// GET /health: {status, model_ready, model_source}. No sign-in needed.
  static Future<Map<String, dynamic>> health() async =>
      _asMap(await _send('GET', '/health', auth: false));

  /// Everything stored about this account (GET /auth/export, 5 per hour).
  static Future<Map<String, dynamic>> exportData() async =>
      _asMap(await _send('GET', '/auth/export'));

  /// "Sign out everywhere" (lost phone): every session and device token ends.
  static Future<void> logoutEverywhere() => _send('POST', '/auth/logout-all');

  /// Permanent. The server needs the password and the word DELETE.
  static Future<Map<String, dynamic>> deleteAccount(String password) async =>
      _asMap(await _send('POST', '/auth/delete-account',
          sessionOn401: false,
          body: {'password': password, 'confirm': 'DELETE'}));

  // ── Alerts (guardian) ──────────────────────────────────────────────────────

  /// Newest first. `before` = time of the oldest alert already shown (paging).
  /// Older servers ignore the query and return up to 500, which this method
  /// detects, so paging works with old and new servers.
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
      if (childId != null) 'child_id': childId,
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

  /// One alert (to open it from a tapped push). Needs GET /alerts/{id}.
  static Future<Alert> getAlert(String alertId) async =>
      _alertOrNull(_asMap(await _send('GET', '/alerts/$alertId'))) ?? (throw _unexpected);

  static Future<void> markAlertRead(String alertId) =>
      _send('PUT', '/alerts/$alertId/read');

  /// Back to unread (Undo after "Mark all read"): the server's status "new".
  static Future<void> markAlertUnread(String alertId) =>
      _send('PUT', '/alerts/$alertId/status', body: {'status': 'new'});

  /// Deletes the alert and the stored message.
  static Future<void> deleteAlert(String alertId) => _send('DELETE', '/alerts/$alertId');

  /// Resolved / false positive. Needs A's endpoint; throws [ApiErrorKind.unsupported]
  /// on servers that don't have it so the UI can explain instead of failing.
  ///
  /// [shareText]: the guardian ticked "share this message to improve
  /// detection" (default off). Only then does the server keep a copy of the
  /// text for retraining; otherwise only labels and scores are recorded.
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

  /// Why the alert fired, in plain words. Never contains the message text.
  static Future<AlertExplanation> explainAlert(String alertId) async =>
      AlertExplanation.fromJson(
          _asMap(await _send('GET', '/alerts/$alertId/explain')));

  /// Conversation coach for this alert. [ageBand] is kept on this phone only
  /// (the server never stores the child's age).
  static Future<CoachPlan> coach(String alertId, {String? ageBand}) async =>
      CoachPlan.fromJson(_asMap(await _send('GET', '/alerts/$alertId/coach',
          query: {if (ageBand != null) 'age_band': ageBand})));

  /// Same summary the daily push sends, for an in-app card.
  static Future<Map<String, dynamic>> digest({int hours = 24}) async =>
      _asMap(await _send('GET', '/alerts/digest', query: {'hours': '$hours'}));

  /// [digest] as a model (the dashboard's "Today" card).
  static Future<Digest> digestSummary({int hours = 24}) async =>
      Digest.fromJson(await digest(hours: hours));

  /// Who keeps sending harmful messages, with a 7-day trend. No message text.
  static Future<List<SenderStat>> senders({int days = 30, String? childId}) async =>
      ((_asList(await _send('GET', '/alerts/senders', query: {
                'days': '$days',
                if (childId != null) 'child_id': childId,
              }))) ??
              const [])
          .whereType<Map<String, dynamic>>()
          .map(SenderStat.fromJson)
          .toList();

  // ── Family ─────────────────────────────────────────────────────────────────

  /// Idempotent on the server: returns the existing family if there is one.
  static Future<Map<String, dynamic>> createFamily() async =>
      _asMap(await _send('POST', '/family/create'));

  /// Returns {} when the guardian has no family yet (404).
  static Future<Map<String, dynamic>> getFamily() async {
    try {
      return _asMap(await _send('GET', '/family/members'));
    } on ApiException catch (e) {
      if (e.statusCode == 404) return {};
      rethrow;
    }
  }

  static Future<Map<String, dynamic>> joinFamily(String inviteCode) async =>
      _asMap(await _send('POST', '/family/join', body: {'invite_code': inviteCode}));

  static Future<void> removeChild(String childId) =>
      _send('DELETE', '/family/members/$childId');

  static Future<List<dynamic>> getRegisteredChildren() async =>
      (_asList(await _send('GET', '/family/registered-children'))) ?? const [];

  static Future<Map<String, dynamic>> addRegisteredChild({
    required String firstName,
    required String lastName,
    required String idNumber,
  }) async =>
      _asMap(await _send('POST', '/family/registered-children', body: {
        'first_name': firstName,
        'last_name': lastName,
        'id_number': idNumber,
      }));

  static Future<void> removeRegisteredChild(String rcId) =>
      _send('DELETE', '/family/registered-children/$rcId');

  // ── Family settings, co-guardians, phones (guardian) ──────────────────────

  static Future<FamilySettings> getSettings() async =>
      FamilySettings.fromJson(_asMap(await _send('GET', '/family/settings')));

  /// Partial update: send only the changed keys. The server validates and
  /// answers 422 with a readable message for bad values.
  static Future<FamilySettings> updateSettings(Map<String, dynamic> changes) async =>
      FamilySettings.fromJson(
          _asMap(await _send('PUT', '/family/settings', body: changes)));

  /// New child invite code; children already linked stay linked.
  static Future<String> rotateInviteCode() async =>
      _stringOrThrow(_asMap(await _send('POST', '/family/invite/rotate'))['invite_code']);

  static Future<GuardiansInfo> getGuardians() async =>
      GuardiansInfo.fromJson(_asMap(await _send('GET', '/family/guardians')));

  /// One-time code for a second guardian, valid 48 h. Shown once only.
  static Future<Map<String, dynamic>> inviteGuardian() async =>
      _asMap(await _send('POST', '/family/guardians/invite'));

  static Future<Map<String, dynamic>> joinAsGuardian(String code) async =>
      _asMap(await _send('POST', '/family/guardians/join', body: {'code': code.trim().toUpperCase()}));

  /// The owner removes a co-guardian, or a co-guardian leaves (own id).
  static Future<void> removeGuardian(String guardianId) =>
      _send('DELETE', '/family/guardians/$guardianId');

  static Future<List<ChildDevice>> getDevices() async =>
      ((_asList(await _send('GET', '/family/devices'))) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ChildDevice.fromJson)
          .toList();

  static Future<void> revokeDevice(String deviceId) => _send('DELETE', '/family/devices/$deviceId');

  // ── Check-ins (guardian) ───────────────────────────────────────────────────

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
        if (templateId != null) 'template_id': templateId,
        if (message != null && message.trim().isNotEmpty) 'message': message.trim(),
      }));

  /// [limit]: the server returns at most this many, newest first (it
  /// defaults to 100 and allows up to 500).
  static Future<List<CheckIn>> listCheckins({String? childId, int days = 30, int? limit}) async =>
      ((_asList(await _send('GET', '/checkins', query: {
                'days': '$days',
                if (childId != null) 'child_id': childId,
                if (limit != null) 'limit': '${limit.clamp(1, 500)}',
              }))) ??
              const [])
          .whereType<Map<String, dynamic>>()
          .map(CheckIn.fromJson)
          .toList();

  static Future<void> ackCheckin(String id) => _send('PUT', '/checkins/$id/ack');

  // ── Reports (guardian) ─────────────────────────────────────────────────────

  static Future<WellbeingReport> wellbeing({int days = 7, String? childId}) async =>
      WellbeingReport.fromJson(_asMap(await _send('GET', '/reports/wellbeing', query: {
        'days': '$days',
        if (childId != null) 'child_id': childId,
      })));

  static Future<RiskInsights> insights({int days = 30, String? childId}) async =>
      RiskInsights.fromJson(_asMap(await _send('GET', '/reports/insights', query: {
        'days': '$days',
        if (childId != null) 'child_id': childId,
      })));

  // ── Child ──────────────────────────────────────────────────────────────────

  /// null = not linked to a family yet (server answers 404).
  static Future<Map<String, dynamic>?> getChildStatus() async {
    try {
      return _asMap(await _send('GET', '/family/child-status'));
    } on ApiException catch (e) {
      if (e.statusCode == 404) return null;
      rethrow;
    }
  }

  /// "I need help" from the child. Contains no message text, only an optional
  /// short note the child typed themselves (the server never puts it in a push).
  ///
  /// Uses the phone's device token first, so asking for help works even when
  /// the child's sign-in has run out. Returns how many guardians were notified.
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

  /// The pending "I need help" whose device token was refused, sent with the
  /// child's own sign-in. Returns how many guardians were notified.
  static Future<int> sendHelpWithSession(String? note) async {
    final data = await _send('POST', '/alerts/help',
        body: {if (note != null && note.trim().isNotEmpty) 'note': note.trim()});
    return data is Map ? ((data['notified_guardians'] as num?)?.toInt() ?? 0) : 0;
  }

  /// Shown when "I need help" was kept for later (see [sendHelpRequest]).
  static const helpQueuedMessage =
      'No connection right now, so your request is saved on this phone. It is sent '
      'automatically as soon as you are online, and you\'ll get a notification. '
      'If it\'s urgent, call your guardian or 1201 (ERAN).';

  /// The child's "Test protection" button: the server runs its model on a
  /// fixed sample (nothing from this phone is sent) and pushes every guardian
  /// a notification marked TEST. Uses the phone's device token first, the same
  /// credentials the background sender uses, so it tests that path too.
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

  /// "I'm OK" from the child (no push; the guardian sees it in the app).
  static Future<void> sendOkSignal() => _send('POST', '/checkins/help', body: {'kind': 'ok'});

  static Future<List<PendingCheckIn>> pendingCheckins() async =>
      ((_asList(await _send('GET', '/checkins/pending'))) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(PendingCheckIn.fromJson)
          .toList();

  /// [response]: ok / talk / help. Returns how many guardians were notified.
  static Future<int> replyCheckin(String id, String response, {String? note}) async {
    final data = await _send('POST', '/checkins/$id/reply', body: {
      'response': response,
      if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
    });
    return data is Map ? ((data['notified_guardians'] as num?)?.toInt() ?? 0) : 0;
  }

  /// Which apps the guardian wants checked (empty = all supported apps).
  static Future<Map<String, dynamic>> childConfig({String? token}) async =>
      _asMap(await _send('GET', '/family/child-config', token: token));

  /// Pairs this phone: a long-lived, revocable token for the native sender.
  /// Needs the child's normal sign-in. [replaces] = this phone's old device id.
  static Future<Map<String, dynamic>> registerDevice({String? name, String? replaces}) async =>
      _asMap(await _send('POST', '/devices/register', body: {
        if (name != null) 'name': name,
        if (replaces != null) 'replaces': replaces,
      }));
}

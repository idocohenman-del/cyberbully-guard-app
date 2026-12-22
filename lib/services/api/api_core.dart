part of '../api_service.dart';

// Shared transport for every ApiService call: one timeout and retry
// policy, the 401 → refresh → retry flow, and safe parsing helpers.

final http.Client _realClient = http.Client();

http.Client get _client => ApiService.debugClient ?? _realClient;

const _timeout = Duration(seconds: 45);

Map<String, String> _headers({bool auth = true, String? token}) => {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (auth && (token ?? Session.token) != null)
        'Authorization': 'Bearer ${token ?? Session.token}',
    };

Future<dynamic> _send(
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

const _retry = RetryPolicy.standard;

/// Sends one request. GETs are retried with backoff after a dropped
/// connection or a gateway error (the free server restarting), and once
/// after a timeout (it may have been waking up). Other methods are never
/// repeated here: the server may already have acted on them.
Future<http.Response> _transport(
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
const _unexpected = ApiException(
    'The server sent an answer this app doesn\'t understand. Try again, or update the app.');

Map<String, dynamic> _asMap(dynamic data) {
  if (data is Map<String, dynamic>) return data;
  if (data is Map) return data.cast<String, dynamic>();
  throw _unexpected;
}

/// null stays null (callers default it); anything but a list is an error.
List<dynamic>? _asList(dynamic data) {
  if (data == null || data is List) return data as List<dynamic>?;
  throw _unexpected;
}

String _stringOrThrow(Object? v) => v is String ? v : throw _unexpected;

Alert? _alertOrNull(Map<String, dynamic> m) {
  try {
    return Alert.fromJson(m);
  } catch (_) {
    return null;
  }
}

ApiException _networkError(String raw) =>
    ApiException(networkMessage(classifyNetworkError(raw)), kind: ApiErrorKind.network);

Future<bool?>? _refreshing;

/// Single-flight: ten calls failing at once trigger ONE refresh. The server
/// rotates the refresh token, so two parallel refreshes would race.
/// true = new tokens stored, false = rejected (really signed out),
/// null = network problem (stay signed in, try later).
Future<bool?> _refreshSession() {
  return _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);
}

Future<bool?> _doRefresh() async {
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
String? _detail(dynamic data) {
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

part of '../api_service.dart';

/// Sign-up, sign-in, sessions and the account.
abstract final class _AuthApi {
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

  static Future<void> signOutOnServer({String? fcmToken}) async {
    final rt = Session.refreshToken;
    final device = await Session.deviceToken();
    await Future.wait([
      if (rt != null)
        _send('POST', '/auth/logout', auth: false, body: {
          'refresh_token': rt,
          'fcm_token': ?fcmToken,
        }).then((_) => null, onError: (_) => null),
      if (device != null)
        _send('DELETE', '/devices/me', token: device).then((_) => null, onError: (_) => null),
    ]);
  }

  static Future<Map<String, dynamic>> health() async =>
      _asMap(await _send('GET', '/health', auth: false));

  static Future<Map<String, dynamic>> exportData() async =>
      _asMap(await _send('GET', '/auth/export'));

  static Future<void> logoutEverywhere() => _send('POST', '/auth/logout-all');

  static Future<Map<String, dynamic>> deleteAccount(String password) async =>
      _asMap(await _send('POST', '/auth/delete-account',
          sessionOn401: false,
          body: {'password': password, 'confirm': 'DELETE'}));
}

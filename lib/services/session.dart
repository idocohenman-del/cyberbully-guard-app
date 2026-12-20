import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

/// Why the user is being sent back to the login screen.
enum LogoutReason { userRequested, sessionExpired }

/// Owns the stored login (token, role, user id) and broadcasts session expiry
/// so the app can return to the login screen from anywhere.
///
/// Keys are unchanged from the original app ('token', 'role', 'user_id',
/// 'child_token', 'family_id') so existing installs stay signed in.
class Session {
  Session._();

  static const _kToken = 'token';
  static const _kRole = 'role';
  static const _kUserId = 'user_id';
  static const _kChildToken = 'child_token';
  static const _kFamilyId = 'family_id';

  static String? _token;
  static String? _role;

  static final _expired = StreamController<LogoutReason>.broadcast();

  /// Fires when the server rejects our token (HTTP 401). main.dart listens
  /// and navigates to the login screen.
  static Stream<LogoutReason> get onLoggedOut => _expired.stream;

  static Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    _token = p.getString(_kToken);
    _role = p.getString(_kRole);
  }

  static String? get token => _token;
  static String? get role => _role;
  static bool get isGuardian => _role == 'guardian';
  static bool get isSignedIn => _token != null && _role != null;

  static Future<void> save({
    required String token,
    required String role,
    required String userId,
  }) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kToken, token);
    await p.setString(_kRole, role);
    await p.setString(_kUserId, userId);
    if (role == 'child') await p.setString(_kChildToken, token);
    _token = token;
    _role = role;
  }

  static Future<String?> childToken() async {
    final p = await SharedPreferences.getInstance();
    return p.getString(_kChildToken);
  }

  static Future<String?> familyId() async =>
      (await SharedPreferences.getInstance()).getString(_kFamilyId);

  static Future<void> setFamilyId(String id) async =>
      (await SharedPreferences.getInstance()).setString(_kFamilyId, id);

  /// Clears the login. Other preferences (theme, privacy toggles) are kept.
  static Future<void> clear() async {
    final p = await SharedPreferences.getInstance();
    for (final k in [_kToken, _kRole, _kUserId, _kChildToken, _kFamilyId]) {
      await p.remove(k);
    }
    _token = null;
    _role = null;
  }

  static bool _expiring = false;

  /// Called by ApiService on a 401. Debounced so ten parallel failing requests
  /// produce one navigation, not ten.
  static Future<void> expire() async {
    if (_expiring || _token == null) return;
    _expiring = true;
    try {
      await clear();
      _expired.add(LogoutReason.sessionExpired);
    } finally {
      _expiring = false;
    }
  }

  static Future<void> logout() async {
    await clear();
    _expired.add(LogoutReason.userRequested);
  }
}

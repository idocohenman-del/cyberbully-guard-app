import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import 'offline_cache.dart';
import 'protection_channel.dart';

/// Why the user is being sent back to the login screen.
enum LogoutReason { userRequested, sessionExpired }

/// Owns the stored login (token, role, user id) and broadcasts session expiry
/// so the app can return to the login screen from anywhere.
///
/// Keys are unchanged from the original app ('token', 'role', 'user_id',
/// 'child_token', 'family_id') so existing installs stay signed in.
///
/// Round 3: also the rotating refresh token (so a 24 h access token no longer
/// signs anyone out) and, on a child's phone, the long-lived device token the
/// native sender uses (so protection never pauses when the access token expires).
class Session {
  Session._();

  static const _kToken = 'token';
  static const _kRole = 'role';
  static const _kUserId = 'user_id';
  static const _kChildToken = 'child_token';
  static const _kFamilyId = 'family_id';
  static const _kRefresh = 'refresh_token';
  static const _kDeviceToken = 'device_token';
  static const _kDeviceId = 'device_id';

  static String? _token;
  static String? _role;
  static String? _refresh;
  static String? _userId;

  static final _expired = StreamController<LogoutReason>.broadcast();

  /// Fires when the server rejects our token (HTTP 401). main.dart listens
  /// and navigates to the login screen.
  static Stream<LogoutReason> get onLoggedOut => _expired.stream;

  static Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    _token = p.getString(_kToken);
    _role = p.getString(_kRole);
    _refresh = p.getString(_kRefresh);
    _userId = p.getString(_kUserId);
  }

  static String? get token => _token;
  static String? get role => _role;
  static String? get refreshToken => _refresh;
  static String? get userId => _userId;
  static bool get isGuardian => _role == 'guardian';
  static bool get isSignedIn => _token != null && _role != null;

  static Future<void> save({
    required String token,
    required String role,
    required String userId,
    String? refreshToken,
  }) async {
    final p = await SharedPreferences.getInstance();
    // A different account on this phone: forget the previous one's device pairing.
    final previous = p.getString(_kUserId);
    if (previous != null && previous != userId) {
      await p.remove(_kDeviceToken);
      await p.remove(_kDeviceId);
      await p.remove(_kFamilyId);
      // The previous account's protection must not keep running on this
      // phone (e.g. a guardian signing in where a child's session had expired).
      await ProtectionChannel.clear();
      await OfflineCache.clearAll();
    }
    await p.setString(_kToken, token);
    await p.setString(_kRole, role);
    await p.setString(_kUserId, userId);
    if (role == 'child') await p.setString(_kChildToken, token);
    if (refreshToken != null) {
      await p.setString(_kRefresh, refreshToken);
    } else {
      await p.remove(_kRefresh); // old server: no refresh token
    }
    _token = token;
    _role = role;
    _userId = userId;
    _refresh = refreshToken;
  }

  /// After POST /auth/refresh: the new pair replaces the old one (rotation).
  static Future<void> updateTokens({required String token, String? refreshToken}) async {
    final p = await SharedPreferences.getInstance();
    // Store the refresh token FIRST: the old one is already spent on the server.
    if (refreshToken != null) {
      await p.setString(_kRefresh, refreshToken);
      _refresh = refreshToken;
    }
    await p.setString(_kToken, token);
    if (_role == 'child') await p.setString(_kChildToken, token);
    _token = token;
  }

  // ── Child phone: device token for the native sender ───────────────────────

  static Future<String?> deviceToken() async =>
      (await SharedPreferences.getInstance()).getString(_kDeviceToken);

  static Future<String?> deviceId() async =>
      (await SharedPreferences.getInstance()).getString(_kDeviceId);

  static Future<void> saveDevice({required String token, required String id}) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kDeviceToken, token);
    await p.setString(_kDeviceId, id);
  }

  static Future<void> clearDevice() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(_kDeviceToken);
    await p.remove(_kDeviceId);
  }

  static Future<String?> childToken() async {
    final p = await SharedPreferences.getInstance();
    return p.getString(_kChildToken);
  }

  static Future<String?> familyId() async =>
      (await SharedPreferences.getInstance()).getString(_kFamilyId);

  static Future<void> setFamilyId(String id) async =>
      (await SharedPreferences.getInstance()).setString(_kFamilyId, id);

  /// The server says this child is in no family (never joined, or removed).
  static Future<void> clearFamilyId() async =>
      (await SharedPreferences.getInstance()).remove(_kFamilyId);

  /// Clears the login. Other preferences (theme, privacy toggles) are kept.
  /// [keepDevice]: an expired UI session must not stop protection: the native
  /// sender keeps its device token, and the next sign-in re-pairs (`replaces`).
  static Future<void> clear({bool keepDevice = false}) async {
    final p = await SharedPreferences.getInstance();
    for (final k in [_kToken, _kRole, _kChildToken, _kFamilyId, _kRefresh,
      if (!keepDevice) ...[_kUserId, _kDeviceToken, _kDeviceId]]) {
      await p.remove(k);
    }
    _token = null;
    _role = null;
    _refresh = null;
    if (!keepDevice) _userId = null;
  }

  static bool _expiring = false;

  /// Called by ApiService on a 401. Debounced so ten parallel failing requests
  /// produce one navigation, not ten.
  static Future<void> expire() async {
    if (_expiring || _token == null) return;
    _expiring = true;
    try {
      await clear(keepDevice: true);
      _expired.add(LogoutReason.sessionExpired);
    } finally {
      _expiring = false;
    }
  }

  static Future<void> logout() async {
    await OfflineCache.clearAll(); // the offline copy of alerts/family goes too
    await clear();
    _expired.add(LogoutReason.userRequested);
  }
}

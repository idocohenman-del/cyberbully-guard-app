import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';

/// Which optional endpoints the server actually has.
///
/// FastAPI publishes its routes at /openapi.json, so instead of shipping
/// feature flags the app reads that once (cached 12 h) and only shows buttons
/// the server can handle. Older servers simply hide the new UI.
///
/// The paths below match the server's docs/API_CHANGES.md (Round 3 mapping).
class ServerFeatures {
  ServerFeatures._();

  // ── Contracts (method + OpenAPI path template) ─────────────────────────────
  static const alertStatus = 'PUT /alerts/{alert_id}/status';
  static const helpRequest = 'POST /alerts/help';
  static const monitorBatch = 'POST /alerts/monitor/batch';
  static const heartbeat = 'POST /devices/heartbeat';
  static const refreshToken = 'POST /auth/refresh';
  // v3 / Round 3
  static const deviceRegister = 'POST /devices/register';
  static const explain = 'GET /alerts/{alert_id}/explain';
  static const coach = 'GET /alerts/{alert_id}/coach';
  static const familySettings = 'GET /family/settings';
  static const wellbeing = 'GET /reports/wellbeing';
  static const insights = 'GET /reports/insights';
  static const checkins = 'POST /checkins';
  static const checkinsPending = 'GET /checkins/pending';
  static const guardians = 'GET /family/guardians';
  static const devices = 'GET /family/devices';
  static const childConfig = 'GET /family/child-config';
  // night round
  static const testAlert = 'POST /alerts/test';
  static const senders = 'GET /alerts/senders';
  static const digest = 'GET /alerts/digest';

  static const _kCache = 'server_features_v2';
  static const _kCacheAt = 'server_features_at_v2';
  static const _ttl = Duration(hours: 12);

  static const _kVersion = 'server_version_v1';

  static Set<String> _routes = const {};
  static String? _version;

  /// The server's API version (OpenAPI info.version), once known.
  static String? get serverVersion => _version;
  static bool _loaded = false;

  static bool has(String route) => _routes.contains(route);

  /// Loads from cache, refreshing from the server if stale. Never throws:
  /// on any failure the app behaves like the oldest server.
  static Future<void> load({bool force = false}) async {
    final prefs = await SharedPreferences.getInstance();
    final cachedAt = prefs.getInt(_kCacheAt) ?? 0;
    final fresh = DateTime.now().millisecondsSinceEpoch - cachedAt < _ttl.inMilliseconds;
    final cached = prefs.getStringList(_kCache);
    if (cached != null) _routes = cached.toSet();
    _version ??= prefs.getString(_kVersion);
    if (_loaded && fresh && !force) return;
    if (cached != null && fresh && !force) {
      _loaded = true;
      return;
    }
    try {
      final res = await http
          .get(Uri.parse('$kBaseUrl/openapi.json'))
          .timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) return;
      final spec = jsonDecode(res.body) as Map<String, dynamic>;
      final paths = (spec['paths'] as Map?)?.cast<String, dynamic>() ?? const {};
      final routes = <String>{};
      paths.forEach((path, ops) {
        if (ops is Map) {
          for (final m in ops.keys) {
            routes.add('${m.toString().toUpperCase()} $path');
          }
        }
      });
      _routes = routes;
      _loaded = true;
      final info = spec['info'];
      final v = info is Map ? info['version'] : null;
      if (v is String && v.isNotEmpty) {
        _version = v;
        await prefs.setString(_kVersion, v);
      }
      await prefs.setStringList(_kCache, routes.toList());
      await prefs.setInt(_kCacheAt, DateTime.now().millisecondsSinceEpoch);
    } catch (_) {
      // Offline or server asleep: keep whatever we had.
    }
  }
}

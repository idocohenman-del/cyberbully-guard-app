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
/// The endpoint paths below are the contracts proposed to App Agent A in
/// docs/FRONTEND.md. TODO(api): if A's docs/API_CHANGES.md names a different
/// path, change the constant here — nothing else needs to move.
class ServerFeatures {
  ServerFeatures._();

  // ── Contracts (method + OpenAPI path template) ─────────────────────────────
  static const alertStatus = 'PUT /alerts/{alert_id}/status';
  static const helpRequest = 'POST /alerts/help';
  static const monitorBatch = 'POST /alerts/monitor/batch';
  static const heartbeat = 'POST /devices/heartbeat';
  static const refreshToken = 'POST /auth/refresh';

  static const _kCache = 'server_features_v1';
  static const _kCacheAt = 'server_features_at_v1';
  static const _ttl = Duration(hours: 12);

  static Set<String> _routes = const {};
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
      await prefs.setStringList(_kCache, routes.toList());
      await prefs.setInt(_kCacheAt, DateTime.now().millisecondsSinceEpoch);
    } catch (_) {
      // Offline or server asleep: keep whatever we had.
    }
  }
}

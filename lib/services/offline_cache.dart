import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/alert.dart';
import 'session.dart';

/// A copy of what the guardian last saw, so the app opens without internet
/// (or while the free server wakes up) instead of showing an error.
///
/// Privacy: alerts are stored WITHOUT their message text, scores or notes
/// (see Alert.toCacheJson), per signed-in account, and wiped on sign-out.
/// The family snapshot holds names, the invite code and protection state.
class OfflineCache {
  OfflineCache._();

  static const _prefix = 'offline_v1_';
  /// Enough for the dashboard's two weeks in most families (~250 bytes each,
  /// no message text).
  static const maxAlerts = 500;

  static String _key(String what) => '$_prefix${what}_${Session.userId ?? 'anon'}';

  // ── alerts ────────────────────────────────────────────────────────────────

  static String encodeAlerts(List<Alert> alerts, DateTime savedAt) => jsonEncode({
        'saved_at': savedAt.toUtc().toIso8601String(),
        'items': [for (final a in alerts.take(maxAlerts)) a.toCacheJson()],
      });

  static CachedAlerts? decodeAlerts(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final j = jsonDecode(raw);
      if (j is! Map) return null;
      final at = DateTime.tryParse('${j['saved_at']}')?.toLocal();
      final items = j['items'];
      if (at == null || items is! List) return null;
      return CachedAlerts(
        [
          for (final m in items.whereType<Map>())
            Alert.fromCacheJson(m.cast<String, dynamic>()),
        ],
        at,
      );
    } catch (_) {
      return null; // a broken or older copy: ignore it rather than crash
    }
  }

  static Future<void> saveAlerts(List<Alert> alerts) async {
    if (Session.userId == null) return;
    final fresh = alerts.where((a) => !a.cached).toList();
    final p = await SharedPreferences.getInstance();
    await p.setString(_key('alerts'), encodeAlerts(fresh, DateTime.now()));
  }

  static Future<CachedAlerts?> loadAlerts() async {
    if (Session.userId == null) return null;
    final p = await SharedPreferences.getInstance();
    return decodeAlerts(p.getString(_key('alerts')));
  }

  // ── family (guardian) ─────────────────────────────────────────────────────

  static Future<void> saveFamily(Map<String, dynamic> snapshot) async {
    if (Session.userId == null) return;
    final p = await SharedPreferences.getInstance();
    await p.setString(
        _key('family'),
        jsonEncode({
          'saved_at': DateTime.now().toUtc().toIso8601String(),
          'data': snapshot,
        }));
  }

  /// (data, savedAt) or null.
  static Future<(Map<String, dynamic>, DateTime)?> loadFamily() async {
    if (Session.userId == null) return null;
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_key('family'));
    if (raw == null) return null;
    try {
      final j = jsonDecode(raw);
      if (j is! Map || j['data'] is! Map) return null;
      final at = DateTime.tryParse('${j['saved_at']}')?.toLocal() ?? DateTime.now();
      return ((j['data'] as Map).cast<String, dynamic>(), at);
    } on FormatException {
      return null;
    }
  }

  /// Sign-out: nothing of this account stays on the phone.
  static Future<void> clearAll() async {
    final p = await SharedPreferences.getInstance();
    for (final k in p.getKeys().where((k) => k.startsWith(_prefix)).toList()) {
      await p.remove(k);
    }
  }
}

class CachedAlerts {
  const CachedAlerts(this.alerts, this.savedAt);
  final List<Alert> alerts;
  final DateTime savedAt;
}

/// "10 min ago" style, without Flutter (used in controller messages).
String savedAgo(DateTime t, {DateTime? now}) {
  final d = (now ?? DateTime.now()).difference(t);
  if (d.isNegative || d.inMinutes < 1) return 'just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  if (d.inDays == 1) return 'yesterday';
  return '${d.inDays} days ago';
}

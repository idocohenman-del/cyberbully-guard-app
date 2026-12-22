import 'package:flutter/foundation.dart';

import 'api_service.dart';
import 'offline_cache.dart';
import 'protection_history.dart';

/// Everything the guardian's home screen needs about the family, loaded in
/// one go (online), or the last saved copy when there is no connection.
class FamilySnapshot {
  const FamilySnapshot({
    required this.inviteCode,
    required this.children,
    required this.registered,
    this.cachedAt,
  });

  final String? inviteCode;

  /// GET /family/members children[].
  final List<Map<String, dynamic>> children;

  /// GET /family/registered-children.
  final List<Map<String, dynamic>> registered;

  /// Set when this is the offline copy.
  final DateTime? cachedAt;
  bool get fromCache => cachedAt != null;

  Map<String, dynamic> toJson() =>
      {'invite_code': inviteCode, 'children': children, 'registered': registered};

  factory FamilySnapshot.fromJson(Map<String, dynamic> j, {DateTime? cachedAt}) => FamilySnapshot(
        inviteCode: j['invite_code'] as String?,
        children: _maps(j['children']),
        registered: _maps(j['registered']),
        cachedAt: cachedAt,
      );

  static List<Map<String, dynamic>> _maps(Object? v) => v is List
      ? [for (final m in v.whereType<Map>()) m.cast<String, dynamic>()]
      : <Map<String, dynamic>>[];

  /// True while the screen shows the start-up copy and fresh data is loading
  /// (for an "Updating..." hint; the design decides how it looks).
  static final updating = ValueNotifier<bool>(false);

  /// The saved copy from the last successful load, or null. Used at start-up
  /// so the Children tab paints before the network answers.
  static Future<FamilySnapshot?> cached() async {
    final c = await OfflineCache.loadFamily();
    return c == null ? null : FamilySnapshot.fromJson(c.$1, cachedAt: c.$2);
  }

  /// [load] that never throws: (snapshot, null) or (null, the error). Safe to
  /// start early and await later.
  static Future<(FamilySnapshot?, ApiException?)> loadResult() async {
    try {
      return (await load(), null);
    } on ApiException catch (e) {
      return (null, e);
    }
  }

  /// Creates the family if needed (idempotent), then reads members and
  /// registered children. Offline: the saved copy, else the error.
  static Future<FamilySnapshot> load() async {
    try {
      final family = await ApiService.createFamily();
      final results = await Future.wait<Object>([
        ApiService.getFamily(),
        ApiService.getRegisteredChildren(),
      ]);
      final members = results[0] as Map<String, dynamic>;
      final snap = FamilySnapshot(
        inviteCode: family['invite_code'] as String?,
        children: _maps(members['children']),
        registered: _maps(results[1]),
      );
      OfflineCache.saveFamily(snap.toJson()).ignore();
      ProtectionHistory.recordFromMembers(snap.children).ignore();
      return snap;
    } on ApiException catch (e) {
      if (!e.isNetwork) rethrow;
      final cached = await OfflineCache.loadFamily();
      if (cached == null) rethrow;
      return FamilySnapshot.fromJson(cached.$1, cachedAt: cached.$2);
    }
  }
}

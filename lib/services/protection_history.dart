import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'session.dart';

/// One change of a child's protection state as the guardian's app saw it
/// (on / attention / off / silent / unknown, from GET /family/members).
class ProtectionEvent {
  const ProtectionEvent(this.childId, this.state, this.at);
  final String childId;
  final String state;
  final DateTime at;

  Map<String, dynamic> toJson() =>
      {'c': childId, 's': state, 't': at.toUtc().toIso8601String()};

  static ProtectionEvent? fromJson(Object? v) {
    if (v is! Map) return null;
    final c = v['c'], s = v['s'];
    final t = DateTime.tryParse('${v['t']}');
    if (c is! String || s is! String || t == null) return null;
    return ProtectionEvent(c, s, t.toLocal());
  }
}

/// A small, local history of protection state per child, so the guardian can
/// see "off since Tuesday 21:40" even though the server only keeps the
/// current state. States only: no messages, no app usage.
///
/// [record] is pure (unit-tested); [save]/[load] persist per account.
class ProtectionHistory {
  ProtectionHistory._();

  static const maxPerChild = 40;
  static const keep = Duration(days: 30);

  /// Appends a change for each child whose state differs from its last
  /// recorded one. "unknown" never replaces a known state (a failed fetch is
  /// not a change). Old and excess entries are dropped.
  static List<ProtectionEvent> record(
      List<ProtectionEvent> history, Map<String, String> current, DateTime now) {
    final out = [...history];
    for (final e in current.entries) {
      ProtectionEvent? last;
      for (final h in out) {
        if (h.childId == e.key && (last == null || h.at.isAfter(last.at))) last = h;
      }
      if (e.value == 'unknown' && last != null) continue;
      if (last == null || last.state != e.value) out.add(ProtectionEvent(e.key, e.value, now));
    }
    final cutoff = now.subtract(keep);
    out.removeWhere((h) => h.at.isBefore(cutoff));
    out.sort((a, b) => a.at.compareTo(b.at));
    final perChild = <String, int>{};
    final trimmed = <ProtectionEvent>[];
    for (final h in out.reversed) {
      final n = (perChild[h.childId] ?? 0) + 1;
      perChild[h.childId] = n;
      if (n <= maxPerChild) trimmed.add(h);
    }
    return trimmed.reversed.toList(growable: false);
  }

  /// Newest first, for one child.
  static List<ProtectionEvent> forChild(List<ProtectionEvent> history, String childId) =>
      history.where((h) => h.childId == childId).toList().reversed.toList(growable: false);

  /// How long the child has been in [state] now (null when not in it).
  static Duration? since(List<ProtectionEvent> history, String childId, DateTime now) {
    final mine = forChild(history, childId);
    return mine.isEmpty ? null : now.difference(mine.first.at);
  }

  static String encode(List<ProtectionEvent> h) => jsonEncode([for (final e in h) e.toJson()]);

  static List<ProtectionEvent> decode(String? raw) {
    if (raw == null || raw.isEmpty) return const [];
    try {
      final j = jsonDecode(raw);
      if (j is! List) return const [];
      return j.map(ProtectionEvent.fromJson).whereType<ProtectionEvent>().toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  // Shares the offline prefix, so signing out clears it with the rest.
  static String get _key => 'offline_v1_protection_${Session.userId ?? 'anon'}';

  static Future<List<ProtectionEvent>> load() async =>
      decode((await SharedPreferences.getInstance()).getString(_key));

  /// [members]: GET /family/members children[] (uses "id" and "protection").
  static Future<void> recordFromMembers(List<Map<String, dynamic>> members) async {
    if (Session.userId == null) return;
    final current = <String, String>{
      for (final m in members)
        if (m['id'] is String) m['id'] as String: (m['protection'] as String?) ?? 'unknown',
    };
    if (current.isEmpty) return;
    final p = await SharedPreferences.getInstance();
    final next = record(decode(p.getString(_key)), current, DateTime.now());
    await p.setString(_key, encode(next));
  }
}

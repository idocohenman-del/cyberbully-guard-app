import '../models/family.dart';

/// The child's "I need help" signals (a check-in with response "help", sent
/// by the child or as a reply to a guardian's check-in), for the guardian's
/// history view. Pure Dart: unit-tested in test/round7_logic_test.dart.
class HelpHistory {
  const HelpHistory(this.items);

  /// Check-ins asked for at once (the server's maximum).
  static const fetchLimit = 500;

  /// The server returned a full page: older check-ins (and so maybe older
  /// help requests) were not loaded.
  static bool isTruncated(int fetched) => fetched >= fetchLimit;

  /// Newest first.
  final List<CheckIn> items;

  factory HelpHistory.from(Iterable<CheckIn> all) {
    final list = all.where((c) => c.isHelp).toList()
      ..sort((a, b) => _at(b).compareTo(_at(a)));
    return HelpHistory(list);
  }

  static DateTime _at(CheckIn c) =>
      c.respondedAt ?? c.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);

  /// When the child asked (the reply time for answers to a guardian's check-in).
  static DateTime? askedAt(CheckIn c) => c.respondedAt ?? c.createdAt;

  int get unseen => items.where((c) => !c.acknowledged).length;

  /// child id -> number of help requests.
  Map<String, int> get perChild {
    final out = <String, int>{};
    for (final c in items) {
      out[c.childId] = (out[c.childId] ?? 0) + 1;
    }
    return out;
  }

  HelpHistory forChild(String? childId) =>
      childId == null ? this : HelpHistory(items.where((c) => c.childId == childId).toList());

  /// Marks one as seen (after PUT /checkins/{id}/ack) without reloading.
  HelpHistory acknowledged(String id) => withAck(id, true);

  /// Undo before the server was told (the ack is sent after a short delay).
  HelpHistory unacknowledged(String id) => withAck(id, false);

  HelpHistory withAck(String id, bool seen) => HelpHistory([
        for (final c in items)
          c.id == id
              ? CheckIn(
                  id: c.id,
                  childId: c.childId,
                  childName: c.childName,
                  fromChild: c.fromChild,
                  message: c.message,
                  response: c.response,
                  note: c.note,
                  createdAt: c.createdAt,
                  respondedAt: c.respondedAt,
                  acknowledged: seen,
                )
              : c,
      ]);
}

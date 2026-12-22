/// What a tapped push should open. The server puts ids only in a push's data
/// (never message text): {"type": "alert", "alert_id": "..."}.
/// Pure Dart: unit-tested in test/round4_logic_test.dart.
library;

/// The alert id to open, or null (older server / another kind of push).
String? alertIdFromPush(Map<String, dynamic> data) {
  final type = data['type'];
  final id = data['alert_id'];
  if (id is! String || id.trim().isEmpty) return null;
  if (type != null && type != 'alert') return null;
  return id.trim();
}

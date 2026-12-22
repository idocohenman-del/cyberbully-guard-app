/// Per-app on/off for the guardian's quick toggles. The server stores
/// `monitored_apps` in the family settings: an EMPTY list means "every
/// supported app". Pure Dart: unit-tested in test/round5_logic_test.dart.
library;

bool _same(String a, String b) => a.trim().toLowerCase() == b.trim().toLowerCase();

/// Is [app] checked with this [monitored] list?
bool isAppOn(List<String> monitored, String app) =>
    monitored.isEmpty || monitored.any((m) => _same(m, app));

/// The list to send after switching [app] [on] or off. [all] = every app the
/// server supports (limits.app_names). Returns [] when every app ends up on
/// (the server's "all"), or null when the change would switch every app off
/// (not allowed: empty already means "all").
List<String>? toggleApp({
  required List<String> monitored,
  required List<String> all,
  required String app,
  required bool on,
}) {
  final current = monitored.isEmpty ? [...all] : [...monitored];
  if (on) {
    if (!current.any((m) => _same(m, app))) current.add(app);
  } else {
    current.removeWhere((m) => _same(m, app));
    if (current.isEmpty) return null;
  }
  final everyApp = all.isNotEmpty && all.every((a) => current.any((m) => _same(m, a)));
  return everyApp ? <String>[] : current;
}

/// "All apps" / "5 of 9 apps".
String appsSummary(List<String> monitored, List<String> all) {
  if (monitored.isEmpty) return 'All ${all.length} apps are checked';
  final on = all.where((a) => isAppOn(monitored, a)).length;
  return '$on of ${all.length} apps are checked';
}

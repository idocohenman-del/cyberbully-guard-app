import 'protection_channel.dart';

/// Text for "Copy diagnostics" (About & privacy): what a bug report needs and
/// nothing personal. Versions, role, Android level and protection flags and
/// times only: never message text, names, emails, tokens, ids or the invite
/// code. Pure Dart: unit-tested in test/round12_logic_test.dart.
String buildDiagnostics({
  required String appVersion,
  String? serverVersion,
  String? modelStatus,
  String? role,
  ProtectionStatus? status,
  bool? linked,
  required DateTime now,
}) {
  String ago(DateTime? t) {
    if (t == null) return 'never';
    final m = now.difference(t).inMinutes;
    if (m < 60) return '$m min ago';
    final h = m ~/ 60;
    return h < 48 ? '$h h ago' : '${h ~/ 24} d ago';
  }

  String yn(bool v) => v ? 'yes' : 'no';
  final lines = <String>[
    'CyberBully Guard diagnostics',
    'Time: ${now.toUtc().toIso8601String()}',
    'App: $appVersion',
    'Server: ${serverVersion ?? 'unknown'}',
    'Model: ${modelStatus ?? 'unknown'}',
    'Role: ${role ?? 'signed out'}',
  ];
  final s = status;
  if (s != null && s.androidSdk != null) lines.add('Android API: ${s.androidSdk}');
  if (role == 'child' && s != null) {
    lines.addAll([
      if (linked != null) 'Linked to a family: ${yn(linked)}',
      'Notification access: ${yn(s.notificationAccess)}',
      'Listener running: ${yn(s.listenerConnected)}'
          '${s.listenerLostAt != null ? ' (stopped ${ago(s.listenerLostAt)})' : ''}',
      'Battery exemption: ${yn(s.batteryExempt)}',
      'Protection set up: ${yn(s.configured)}',
      'Sign-in expired: ${yn(s.authExpired)}',
      'Not linked (phone saw): ${yn(s.notLinked)}',
      'Waiting to send: ${s.queued}',
      'Last sent: ${ago(s.lastSentAt)}',
      'Last check-in: ${ago(s.lastHeartbeatAt)}',
      'Help request waiting: ${yn(s.helpPending)}${s.helpNeedsApp ? ' (needs the app)' : ''}',
    ]);
  }
  return lines.join('\n');
}

/// "Ready" / "Starting up" / "Can't reach the server" / "Checking..." for
/// GET /health's model_ready ([checked] false = still asking).
String modelStatusLabel({required bool checked, bool? ready}) {
  if (!checked) return 'Checking...';
  if (ready == null) return 'Can\'t reach the server';
  return ready ? 'Ready' : 'Starting up';
}

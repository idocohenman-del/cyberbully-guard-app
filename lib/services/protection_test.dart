import '../models/test_alert.dart';
import 'protection_channel.dart';
import 'server_features.dart';

/// One line of the "Test protection" screen.
enum CheckState { ok, warn, fail, skipped }

class ProtectionCheck {
  const ProtectionCheck(this.id, this.title, this.state, this.detail);
  final String id;
  final String title;
  final CheckState state;
  final String detail;

  bool get blocking => state == CheckState.fail;
}

/// Pure logic for the "Test protection" screen, unit-tested in
/// test/protection_test_test.dart.
class ProtectionTest {
  ProtectionTest._();

  /// Checks that need no network: what the phone itself knows.
  static List<ProtectionCheck> local(ProtectionStatus s, {DateTime? now}) => [
        ProtectionCheck(
          'access',
          'Notification access',
          s.notificationAccess ? CheckState.ok : CheckState.fail,
          s.notificationAccess
              ? 'CyberBully Guard can see new chat notifications.'
              : 'Off. Without it nothing can be checked. Tap "Fix" to turn it on.',
        ),
        ProtectionCheck(
          'listener',
          'Listening for messages',
          !s.notificationAccess
              ? CheckState.skipped
              : (s.listenerConnected ? CheckState.ok : CheckState.warn),
          !s.notificationAccess
              ? 'Needs notification access first.'
              : s.listenerConnected
                  ? 'Android has started the message listener.'
                  : s.listenerLostAt != null
                      ? 'Android stopped the listener ${_since(s.listenerLostAt!, now ?? DateTime.now())}. '
                          'The app asked it to restart; if this stays, turn notification access off '
                          'and on again, or restart the phone.'
                      : 'Android hasn\'t started the listener yet. If this stays, turn notification '
                          'access off and on again, or restart the phone.',
        ),
        ProtectionCheck(
          'signin',
          'Signed in on this phone',
          s.authExpired || !s.configured ? CheckState.fail : CheckState.ok,
          s.authExpired
              ? 'Protection is paused: please sign in again.'
              : !s.configured
                  ? 'Protection isn\'t set up on this phone yet. Pull down to refresh, or sign in again.'
                  : 'The background sender has its key.',
        ),
        ProtectionCheck(
          'battery',
          'Works when the phone is resting',
          s.batteryExempt ? CheckState.ok : CheckState.warn,
          s.batteryExempt
              ? 'Battery saving won\'t pause protection.'
              : 'Recommended: allow CyberBully Guard to run in the background.',
        ),
        if (s.queued > 0)
          ProtectionCheck('queue', 'Waiting to send', CheckState.warn,
              '${s.queued} waiting for internet. They are sent automatically.'),
        if (s.helpPending)
          const ProtectionCheck('help', 'Help request waiting', CheckState.warn,
              'Your "I need help" is saved and is sent as soon as the phone is online.'),
        if (s.configured && !s.authExpired) _lastContact(s, now ?? DateTime.now()),
      ];

  /// Heartbeats are every ~6 h: more than 13 h without one means the phone
  /// hasn't been able to reach the server for a while.
  static ProtectionCheck _lastContact(ProtectionStatus s, DateTime now) {
    final last = s.lastHeartbeatAt ?? s.lastSentAt;
    if (last == null) {
      return const ProtectionCheck('contact', 'Last contact with the server', CheckState.skipped,
          'Not yet. The first check-in happens soon after setup.');
    }
    final h = now.difference(last).inHours;
    final ago = h < 1 ? 'less than an hour ago' : (h < 48 ? '$h h ago' : '${h ~/ 24} days ago');
    return ProtectionCheck('contact', 'Last contact with the server',
        h > 13 ? CheckState.warn : CheckState.ok,
        h > 13 ? '$ago. Check that the phone has internet.' : ago);
  }

  static String _since(DateTime t, DateTime now) {
    final m = now.difference(t).inMinutes;
    if (m < 60) return '${m < 1 ? 1 : m} min ago';
    final h = m ~/ 60;
    return h < 48 ? '$h h ago' : '${h ~/ 24} days ago';
  }

  /// The round trip through the server (POST /alerts/test).
  /// [serverVersion] defaults to the version from the server's API
  /// description (ServerFeatures), shown so a bug report has it.
  static List<ProtectionCheck> server(TestAlertResult r, {String? serverVersion}) {
    final v = serverVersion ?? ServerFeatures.serverVersion;
    final ver = v == null ? '' : ' Server version $v.';
    return [
        ProtectionCheck(
          'server',
          'Server reached',
          r.sent ? CheckState.ok : CheckState.fail,
          r.sent
              ? (r.deviceTokenRejected
                  ? 'Reached, but this phone\'s protection key was refused. Sign out and in again '
                      'so messages are sent in the background.'
                  : 'The test went through the same connection protection uses.$ver')
              : 'The server didn\'t accept the test.$ver',
        ),
        ProtectionCheck(
          'model',
          'Detection is running',
          !r.modelOk ? CheckState.warn : (r.modelFlagged ? CheckState.ok : CheckState.warn),
          !r.modelOk
              ? 'Model status: starting up. It didn\'t answer right now; alerts are '
                  'checked again when it is back.'
              : r.modelFlagged
                  ? 'Model status: ready. It recognised a sample hurtful message.'
                  : 'The model answered but didn\'t flag the sample. Your guardian can make '
                      'detection more sensitive in Family settings.',
        ),
        ProtectionCheck(
          'guardian',
          'Guardian notified',
          r.notifiedGuardians > 0 ? CheckState.ok : CheckState.warn,
          r.notifiedGuardians > 0
              ? 'A notification marked TEST went to '
                  '${r.notifiedGuardians == 1 ? 'your guardian' : '${r.notifiedGuardians} guardians'}.'
              : 'Saved in your guardian\'s app, but no guardian phone could get a notification. '
                  'They should open the app and allow notifications.',
        ),
      ];
  }

  /// The one-line verdict on top of the screen.
  static CheckState overall(List<ProtectionCheck> checks) {
    if (checks.any((c) => c.state == CheckState.fail)) return CheckState.fail;
    if (checks.any((c) => c.state == CheckState.warn)) return CheckState.warn;
    return CheckState.ok;
  }
}

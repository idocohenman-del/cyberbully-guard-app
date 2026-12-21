import 'api_service.dart';
import 'protection_channel.dart';
import 'server_features.dart';
import 'session.dart';

/// Keeps the native sender on the child's phone supplied with the right
/// credentials and app filter.
///
/// The native pipeline sends with the phone's **device token** (long-lived,
/// revocable by the guardian, scoped to monitor/heartbeat/help/config). Before
/// Round 3 it used the child's 24 h access token, so protection paused every
/// day. Older servers without device tokens still get the access token.
class ChildProtection {
  ChildProtection._();

  static Future<void>? _running;

  /// [forcePair]: after a password sign-in, always pair afresh (the old token of
  /// this phone is revoked with `replaces`). Otherwise pair only when this
  /// phone has no device token yet (first start after the update). A revoked
  /// token is NOT silently replaced: the child must sign in with the password,
  /// so a guardian's "revoke this phone" cannot be undone by the app itself.
  static Future<void> syncNative({bool forcePair = false}) async {
    if (Session.role != 'child') return;
    final running = _running;
    if (running != null) {
      await running;
      if (!forcePair) return; // that run did the same work
    }
    final run = _sync(forcePair);
    _running = run;
    try {
      await run;
    } finally {
      if (identical(_running, run)) _running = null;
    }
  }

  static Future<void> _sync(bool forcePair) async {
    await ServerFeatures.load();
    var device = await Session.deviceToken();
    final canPair = ServerFeatures.has(ServerFeatures.deviceRegister) && Session.token != null;
    if (canPair && (forcePair || device == null)) {
      try {
        final d = await ApiService.registerDevice(
          name: 'Android phone',
          replaces: await Session.deviceId(),
        );
        final token = d['device_token'] as String?;
        final id = d['device_id'] as String?;
        if (token != null && id != null) {
          await Session.saveDevice(token: token, id: id);
          device = token;
        }
      } on ApiException {
        // 400 = not linked to a family yet, or offline: keep what we have and
        // try again on the next start / after joining.
      }
    }

    List<String>? apps;
    if (ServerFeatures.has(ServerFeatures.childConfig)) {
      try {
        final cfg = await ApiService.childConfig(token: device);
        apps = (cfg['monitored_apps'] as List?)?.whereType<String>().toList();
      } on ApiException {
        apps = null; // keep the native side's last known filter
      }
    }

    final token = device ?? Session.token;
    if (token != null) {
      await ProtectionChannel.configure(childToken: token, monitoredApps: apps);
    }
  }
}

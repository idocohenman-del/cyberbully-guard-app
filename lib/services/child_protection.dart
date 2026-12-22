import 'dart:async';

import 'api_service.dart';
import 'protection_channel.dart';
import 'retry_policy.dart';
import 'server_features.dart';
import 'session.dart';

/// Is this child account in a family? [unknown] = couldn't ask (offline).
enum LinkState { linked, notLinked, unknown }

/// Keeps the native sender on the child's phone supplied with the right
/// credentials and app filter.
///
/// The native pipeline sends with the phone's **device token** (long-lived,
/// revocable by the guardian, scoped to monitor/heartbeat/help/config). Before
/// Round 3 it used the child's 24 h access token, so protection paused every
/// day. Older servers without device tokens still get the access token.
///
/// Night round: nothing is paired or configured until the server confirms the
/// child is in a family ([checkLinked] / a successful join). Before that every
/// phone endpoint answers 400 "not linked", which used to surface as
/// confusing errors.
class ChildProtection {
  ChildProtection._();

  static Future<void>? _running;

  /// Asks the server (GET /family/child-status) and caches the answer.
  /// When the child is in no family, the native sender is stopped and the
  /// phone's pairing forgotten (a removed child's device token is revoked on
  /// the server anyway), so nothing keeps failing in the background.
  static Future<LinkState> checkLinked() async {
    if (Session.role != 'child') return LinkState.unknown;
    try {
      final s = await ApiService.getChildStatus();
      if (s == null) {
        await _forgetFamily();
        return LinkState.notLinked;
      }
      final fid = s['family_id'];
      if (fid is String && fid.isNotEmpty) await Session.setFamilyId(fid);
      return LinkState.linked;
    } on ApiException {
      return LinkState.unknown;
    } catch (_) {
      // Anything unexpected (odd answer, platform error): treat as "couldn't
      // ask" so the screen offers a retry instead of failing silently.
      return LinkState.unknown;
    }
  }

  static bool _watching = false;
  static bool _sendingHelp = false;

  /// Call once at start-up (main.dart). Whenever the native side reports a
  /// change (and when the app comes back to the front), a help request whose
  /// phone key was refused is sent with the child's own sign-in.
  static void watchPendingHelp() {
    if (_watching) return;
    _watching = true;
    ProtectionChannel.onStatusChanged.listen((_) => sendPendingHelp());
  }

  static Future<void> sendPendingHelp() async {
    if (_sendingHelp || Session.role != 'child' || Session.token == null) return;
    _sendingHelp = true;
    try {
      final s = await ProtectionChannel.status();
      if (!s.helpPending || !s.helpNeedsApp) return;
      final note = await ProtectionChannel.pendingHelpNote();
      try {
        final n = await ApiService.sendHelpWithSession(note);
        await ProtectionChannel.helpFinished(sent: true, notified: n);
      } on ApiException catch (e) {
        // Offline: try again on the next status change. Signed out (auth): the
        // login screen shows; the request stays until the child signs in.
        if (e.isNetwork || e.isAuth) return;
        await ProtectionChannel.helpFinished(sent: false);
      }
    } finally {
      _sendingHelp = false;
    }
  }

  static Future<void> _forgetFamily() async {
    _pairDone();
    await Session.clearFamilyId();
    await ProtectionChannel.clear();
    await Session.clearDevice();
  }

  /// [forcePair]: after a password sign-in or joining, always pair afresh (the
  /// old token of this phone is revoked with `replaces`). Otherwise pair only
  /// when this phone has no device token yet. A revoked token is NOT silently
  /// replaced: the child must sign in with the password, so a guardian's
  /// "revoke this phone" cannot be undone by the app itself.
  ///
  /// Does nothing until the child is known to be in a family.
  static Future<void> syncNative({bool forcePair = false}) async {
    if (Session.role != 'child') {
      _pairDone(); // signed out (or a guardian): drop any pairing retry
      return;
    }
    final running = _running;
    if (running != null) {
      await running;
      if (!forcePair) return; // that run did the same work
    }
    final run = _sync(forcePair);
    _running = run;
    try {
      await run;
    } on ApiException {
      // Handled inside; anything left is retried on the next sync.
    } finally {
      if (identical(_running, run)) _running = null;
    }
  }

  // Pairing that failed for network reasons (server waking up) is retried a
  // few times while the app runs, instead of leaving the phone on the 24 h
  // access token until the next app start. A failed *forced* pairing (after a
  // password sign-in) stays forced, because the old key may be revoked.
  static Timer? _pairRetry;
  static int _pairAttempts = 0;
  static bool _forcePending = false;
  static const _pairPolicy =
      RetryPolicy(base: Duration(seconds: 20), cap: Duration(minutes: 5), maxRetries: 5);

  static void _schedulePairRetry(bool force) {
    if (force) _forcePending = true;
    if ((_pairRetry?.isActive ?? false) || _pairAttempts >= _pairPolicy.maxRetries) return;
    _pairRetry = Timer(_pairPolicy.delay(_pairAttempts++), () {
      unawaited(syncNative(forcePair: _forcePending));
    });
  }

  static void _pairDone() {
    _pairRetry?.cancel();
    _pairRetry = null;
    _pairAttempts = 0;
    _forcePending = false;
  }

  static Future<void> _sync(bool forcePair) async {
    if (await Session.familyId() == null) return; // not linked (yet): nothing to set up
    forcePair = forcePair || _forcePending;
    await ServerFeatures.load();
    var device = await Session.deviceToken();
    final canPair = ServerFeatures.has(ServerFeatures.deviceRegister) && Session.token != null;
    if (canPair && (forcePair || device == null)) {
      try {
        final d = await ApiService.registerDevice(
          name: 'Android phone',
          replaces: await Session.deviceId(),
        );
        final token = d['device_token'];
        final id = d['device_id'];
        if (token is String && id is String) {
          await Session.saveDevice(token: token, id: id);
          device = token;
          _pairDone();
        }
      } on ApiException catch (e) {
        if (e.statusCode == 400) {
          // "not linked to any family": the cached family id was stale.
          _pairDone();
          await _forgetFamily();
          return;
        }
        // Offline / server waking up: try again shortly (and on the next start).
        if (e.isNetwork || (e.statusCode ?? 0) >= 500) _schedulePairRetry(forcePair);
      }
    }

    List<String>? apps;
    if (ServerFeatures.has(ServerFeatures.childConfig)) {
      try {
        final cfg = await ApiService.childConfig(token: device);
        final m = cfg['monitored_apps'];
        apps = m is List ? m.whereType<String>().toList() : null;
      } on ApiException {
        apps = null; // keep the native side's last known filter
      }
    }

    final token = device ?? Session.token;
    if (token != null) {
      await ProtectionChannel.configure(childToken: token, monitoredApps: apps);
    }
    await sendPendingHelp();
  }
}

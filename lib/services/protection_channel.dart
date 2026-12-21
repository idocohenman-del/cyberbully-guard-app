import 'dart:async';

import 'package:flutter/services.dart';

import '../config.dart';
import 'server_features.dart';

/// Snapshot of the native protection pipeline on the child's phone.
class ProtectionStatus {
  const ProtectionStatus({
    required this.notificationAccess,
    required this.listenerConnected,
    required this.batteryExempt,
    required this.configured,
    required this.authExpired,
    required this.notLinked,
    required this.queued,
    this.lastSentAt,
    this.lastHeartbeatAt,
  });

  final bool notificationAccess;
  final bool listenerConnected;
  final bool batteryExempt;
  final bool configured;
  final bool authExpired;
  final bool notLinked;
  final int queued;
  final DateTime? lastSentAt;
  final DateTime? lastHeartbeatAt;

  static const unknown = ProtectionStatus(
    notificationAccess: false,
    listenerConnected: false,
    batteryExempt: false,
    configured: false,
    authExpired: false,
    notLinked: false,
    queued: 0,
  );

  /// Everything needed for protection is in place.
  bool get isProtected => notificationAccess && configured && !authExpired && !notLinked;

  factory ProtectionStatus.fromMap(Map<dynamic, dynamic> m) {
    DateTime? ms(Object? v) =>
        (v is int && v > 0) ? DateTime.fromMillisecondsSinceEpoch(v) : null;
    return ProtectionStatus(
      notificationAccess: m['notificationAccess'] == true,
      listenerConnected: m['listenerConnected'] == true,
      batteryExempt: m['batteryExempt'] == true,
      configured: m['configured'] == true,
      authExpired: m['authExpired'] == true,
      notLinked: m['notLinked'] == true,
      queued: (m['queued'] as num?)?.toInt() ?? 0,
      lastSentAt: ms(m['lastSentAt']),
      lastHeartbeatAt: ms(m['lastHeartbeatAt']),
    );
  }
}

/// Dart side of the 'com.cyberbullyguard/notifications' MethodChannel.
///
/// Since the power redesign the NATIVE side reads, filters, queues and sends
/// notifications itself (so protection works with the app closed). Dart only
/// hands it the server URL + child token and shows status. Message text
/// never crosses into Dart.
class ProtectionChannel {
  ProtectionChannel._();

  static const _channel = MethodChannel('com.cyberbullyguard/notifications');
  static final _verdicts = StreamController<bool>.broadcast();
  static final _status = StreamController<void>.broadcast();

  /// `true` each time the server flagged a message (no content attached).
  static Stream<bool> get onVerdict => _verdicts.stream;

  /// Native state changed (listener connected, auth expired, queue drained...).
  static Stream<void> get onStatusChanged => _status.stream;

  static void initialize() {
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'onVerdict':
          final args = call.arguments;
          _verdicts.add(args is Map && args['flagged'] == true);
        case 'onStatusChanged':
          _status.add(null);
      }
      return null;
    });
  }

  static Future<T?> _call<T>(String method, [Object? args]) async {
    try {
      return await _channel.invokeMethod<T>(method, args);
    } on MissingPluginException {
      return null; // not Android (or tests)
    } on PlatformException {
      return null;
    }
  }

  /// Give the native pipeline what it needs to send on its own.
  ///
  /// [childToken] is the phone's device token when paired (see
  /// ChildProtection), else the child's access token (older servers).
  /// [monitoredApps]: the guardian's app filter (empty = every supported app;
  /// null = keep the last known list). Switched-off apps never leave the phone.
  static Future<void> configure({required String childToken, List<String>? monitoredApps}) =>
      _call<void>('configure', {
        'baseUrl': kBaseUrl,
        'token': childToken,
        'batchSupported': ServerFeatures.has(ServerFeatures.monitorBatch),
        'heartbeatSupported': ServerFeatures.has(ServerFeatures.heartbeat),
        if (monitoredApps != null) 'monitoredApps': monitoredApps,
      });

  /// Child signed out: stop sending, drop anything queued.
  static Future<void> clear() => _call<void>('clearConfig');

  static Future<ProtectionStatus> status() async {
    final m = await _call<Map<dynamic, dynamic>>('getStatus');
    return m == null ? ProtectionStatus.unknown : ProtectionStatus.fromMap(m);
  }

  static Future<void> openNotificationAccessSettings() => _call<void>('openSettings');

  /// Shows the system "Allow app to run in background?" dialog.
  /// Returns false if the dialog could not be shown (then use [openBatterySettings]).
  static Future<bool> requestBatteryExemption() async =>
      await _call<bool>('requestBatteryExemption') ?? false;

  static Future<void> openBatterySettings() => _call<void>('openBatterySettings');

  static Future<void> flushNow() => _call<void>('flushNow');
}

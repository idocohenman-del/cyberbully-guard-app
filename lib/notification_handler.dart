import 'dart:async';
import 'package:flutter/services.dart';
import 'services/api_service.dart';

class NotificationHandler {
  static const _channel = MethodChannel('com.cyberbullyguard/notifications');
  static final _detectedController = StreamController<void>.broadcast();

  /// Listen to this stream in ChildHome to update the detected count UI.
  static Stream<void> get onBullyDetected => _detectedController.stream;

  /// Call once at app startup. Sets the handler permanently — survives
  /// screen navigation and guardian/child account switching.
  static void initialize() {
    _channel.setMethodCallHandler(_handle);
  }

  static Future<void> _handle(MethodCall call) async {
    if (call.method != 'onNotification') return;
    final data = Map<String, dynamic>.from(call.arguments as Map);
    final text = data['text'] as String? ?? '';
    final app    = data['app']    as String? ?? '';
    final sender = data['sender'] as String? ?? '';
    if (text.isEmpty) return;

    // The server classifies the message and decides whether it is bullying.
    // The phone never decides, so a modified app can't fake or hide alerts.
    try {
      final verdict = await ApiService.monitor(text: text, sourceApp: app, sender: sender);
      if (verdict['flagged'] == true) _detectedController.add(null);
    } catch (_) {}
  }
}

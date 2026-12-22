import 'package:flutter/services.dart';

/// Small Android actions without extra packages (MainActivity.kt):
/// open the dialer, the share sheet, or this app's system settings page.
/// Every call is best effort and returns false when it couldn't be done
/// (not Android, no app to handle it, tests).
class NativeActions {
  NativeActions._();

  // Same channel as ProtectionChannel; only ProtectionChannel sets a handler.
  static const _channel = MethodChannel('com.cyberbullyguard/notifications');

  static Future<bool> _call(String method, [Object? args]) async {
    try {
      return await _channel.invokeMethod<bool>(method, args) ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Opens the phone app with [number] typed in. The person still taps Call.
  static Future<bool> dial(String number) =>
      _call('dial', {'number': number.replaceAll(RegExp(r'[^0-9+*#]'), '')});

  /// Android share sheet (WhatsApp, SMS, e-mail...).
  static Future<bool> shareText(String text, {String? subject}) =>
      _call('shareText', {'text': text, if (subject != null) 'subject': subject});

  /// Saves [text] as a file in the phone's Downloads folder (Android 10+).
  static Future<bool> saveDownload(String fileName, String text,
          {String mimeType = 'application/json'}) =>
      _call('saveDownload', {'name': fileName, 'text': text, 'mime': mimeType});

  /// This app's "App info" page (needed for Android 13+ "Allow restricted
  /// settings" before notification access can be switched on).
  static Future<bool> openAppDetails() => _call('openAppDetails');
}

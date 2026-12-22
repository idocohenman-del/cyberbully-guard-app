// Pumps the real ChildHome (Firebase is optional there) with a fake native
// status in light, dark and 1.8x text: linked & protected with a help request
// waiting, and protection needing attention. No server: the feature list is
// cached as empty, so nothing optional is called; the one server call
// (child-status) fails in tests and the screen keeps the cached link.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:cyberbully_guard/screens/child_home.dart';
import 'package:cyberbully_guard/services/session.dart';
import 'package:cyberbully_guard/theme/app_theme.dart';

const _channel = MethodChannel('com.cyberbullyguard/notifications');

Future<void> _setUp(Map<String, Object?> status) async {
  SharedPreferences.setMockInitialValues({
    'token': 'test-access-token',
    'role': 'child',
    'user_id': 'child-1',
    'family_id': 'family-1',
    'battery_prompt_shown': true,
    'server_features_v2': <String>[],
    'server_features_at_v2': DateTime.now().millisecondsSinceEpoch,
  });
  await Session.load();
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_channel, (call) async {
    if (call.method == 'getStatus') return status;
    return null;
  });
}

Future<void> _pump(WidgetTester tester, {bool dark = false, double textScale = 1.0}) async {
  tester.view.physicalSize = const Size(360, 2400) * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light(),
    darkTheme: AppTheme.dark(),
    themeMode: dark ? ThemeMode.dark : ThemeMode.light,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(textScale), disableAnimations: true),
      child: child!,
    ),
    home: const ChildHome(),
  ));
  // 4 s: long enough for any retry backoff of the (failing) child-status call.
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Map<String, Object?> _status({
  bool access = true,
  bool listener = true,
  bool battery = true,
  bool helpPending = false,
}) =>
    {
      'notificationAccess': access,
      'listenerConnected': listener,
      'batteryExempt': battery,
      'configured': true,
      'authExpired': false,
      'notLinked': false,
      'queued': 0,
      'lastHeartbeatAt': DateTime.now().subtract(const Duration(hours: 1)).millisecondsSinceEpoch,
      'helpPending': helpPending,
      'helpQueuedAt': helpPending
          ? DateTime.now().subtract(const Duration(minutes: 4)).millisecondsSinceEpoch
          : 0,
    };

void main() {
  for (final (name, dark, scale) in [
    ('light', false, 1.0),
    ('dark', true, 1.0),
    ('large text', false, 1.8),
  ]) {
    testWidgets('child home: protected, help waiting ($name)', (tester) async {
      await _setUp(_status(helpPending: true));
      await _pump(tester, dark: dark, textScale: scale);
      expect(tester.takeException(), isNull);
      expect(find.textContaining('Help request waiting to send'), findsOneWidget);
      expect(find.text('Something bothering you?'), findsOneWidget);
    });

    testWidgets('child home: notification access off ($name)', (tester) async {
      await _setUp(_status(access: false, listener: false, battery: false));
      await _pump(tester, dark: dark, textScale: scale);
      expect(tester.takeException(), isNull);
      expect(find.text('Turn on notification access'), findsOneWidget);
    });
  }
}

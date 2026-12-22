// Pumps real screens (no Firebase, no server) at a small phone size, with
// large text and in dark mode, to catch layout overflows and build errors.
// The native channel is faked so the child screens get a known status.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:cyberbully_guard/screens/child/join_family_view.dart';
import 'package:cyberbully_guard/screens/child/safety_tips_screen.dart';
import 'package:cyberbully_guard/screens/child/support_screen.dart';
import 'package:cyberbully_guard/screens/child/test_protection_screen.dart';
import 'package:cyberbully_guard/screens/login_screen.dart';
import 'package:cyberbully_guard/theme/app_theme.dart';

const _channel = MethodChannel('com.cyberbullyguard/notifications');

Map<String, Object?> _fakeStatus = {};

void _fakeNative() {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_channel, (call) async {
    if (call.method == 'getStatus') return _fakeStatus;
    return null;
  });
}

Future<void> _pump(WidgetTester tester, Widget screen,
    {bool dark = false, double textScale = 1.0, Size size = const Size(360, 690)}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light(),
    darkTheme: AppTheme.dark(),
    themeMode: dark ? ThemeMode.dark : ThemeMode.light,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(textScale),
        disableAnimations: true, // no endless shimmer/pulse in tests
      ),
      child: child!,
    ),
    home: screen,
  ));
  // A few frames: let async initState work (fake channel, prefs) land.
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    _fakeStatus = {
      'notificationAccess': true,
      'listenerConnected': false,
      'batteryExempt': false,
      'configured': true,
      'authExpired': false,
      'notLinked': false,
      'queued': 3,
      'listenerLostAt': DateTime.now().subtract(const Duration(hours: 3)).millisecondsSinceEpoch,
      'helpPending': true,
    };
    _fakeNative();
  });

  final variants = <String, (bool, double)>{
    'light': (false, 1.0),
    'dark': (true, 1.0),
    'large text': (false, 1.8),
  };

  for (final v in variants.entries) {
    final (dark, scale) = v.value;

    testWidgets('login screen builds (${v.key})', (tester) async {
      await _pump(tester, const LoginScreen(), dark: dark, textScale: scale);
      expect(tester.takeException(), isNull);
      expect(find.byType(LoginScreen), findsOneWidget);
    });

    testWidgets('join family builds (${v.key})', (tester) async {
      await _pump(
          tester,
          Scaffold(body: JoinFamilyView(onJoined: (_) async {}, onSignOut: () {})),
          dark: dark,
          textScale: scale);
      expect(tester.takeException(), isNull);
      expect(find.text('Connect'), findsWidgets);
    });

    testWidgets('support + tips screens build (${v.key})', (tester) async {
      await _pump(tester, SupportScreen(onAskGuardian: () {}), dark: dark, textScale: scale);
      expect(tester.takeException(), isNull);
      await _pump(tester, const SafetyTipsScreen(),
          dark: dark, textScale: scale, size: const Size(360, 3000)); // tall: build every section
      expect(tester.takeException(), isNull);
      expect(find.text('WhatsApp'), findsOneWidget);
    });

    testWidgets('test protection shows the fake phone status (${v.key})', (tester) async {
      await _pump(tester, const TestProtectionScreen(),
          dark: dark, textScale: scale, size: const Size(360, 3000));
      expect(tester.takeException(), isNull);
      expect(find.textContaining('Help request waiting'), findsOneWidget);
      expect(find.textContaining('stopped the listener'), findsOneWidget);
    });
  }

  testWidgets('join shows a child-friendly hint for a short code', (tester) async {
    await _pump(tester, Scaffold(body: JoinFamilyView(onJoined: (_) async {})));
    await tester.enterText(find.byType(TextField), 'ab1');
    await tester.ensureVisible(find.text('Connect').last);
    await tester.pump();
    await tester.tap(find.text('Connect').last);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('too short'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

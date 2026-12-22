// First-run screens: the child's notification-access guide and battery setup
// (1-2-3 steppers) and the guardian dashboard before any child is added.
// Light, dark and 1.8x text at 360x690; fails with the full error details
// (widget + file:line) if a layout breaks.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:cyberbully_guard/screens/child/battery_setup_screen.dart';
import 'package:cyberbully_guard/screens/child/notification_access_sheet.dart';
import 'package:cyberbully_guard/screens/guardian/alerts_controller.dart';
import 'package:cyberbully_guard/screens/guardian/dashboard_tab.dart';
import 'package:cyberbully_guard/theme/app_theme.dart';

const _channel = MethodChannel('com.cyberbullyguard/notifications');

void _fakePhone({required bool batteryExempt}) {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_channel, (call) async {
    if (call.method == 'getStatus') {
      return <String, Object?>{
        'notificationAccess': true,
        'batteryExempt': batteryExempt,
      };
    }
    return null;
  });
}

/// Lists build only rows near the screen, so scroll a text into view first.
Future<void> _reveal(WidgetTester tester, Finder f) async {
  if (f.evaluate().isNotEmpty) return;
  await tester.scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).first);
  await tester.pump();
}

Future<void> _pump(WidgetTester tester, Widget screen,
    {bool dark = false, double textScale = 1.0}) async {
  tester.view.physicalSize = const Size(360, 690) * 3;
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
    home: screen,
  ));
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

/// Runs [body] while collecting framework errors and fails with their full
/// details (error-causing widget and file:line).
Future<void> _expectClean(WidgetTester tester, Future<void> Function() body) async {
  final original = FlutterError.onError;
  final errors = <FlutterErrorDetails>[];
  FlutterError.onError = (details) {
    errors.add(details);
    original?.call(details);
  };
  try {
    await body();
  } finally {
    FlutterError.onError = original;
  }
  final pending = tester.takeException();
  if (errors.isEmpty && pending == null) return;
  final text = errors.isEmpty
      ? '$pending'
      : errors.map((d) => d.toString()).join('\n----------------\n');
  debugPrint(text);
  fail('Layout error(s) on this screen:\n$text');
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_channel, null));

  const variants = <String, (bool, double)>{
    'light': (false, 1.0),
    'dark': (true, 1.0),
    'large text': (false, 1.8),
    'dark large text': (true, 1.8),
  };

  for (final v in variants.entries) {
    final (dark, scale) = v.value;

    testWidgets('battery setup, not yet allowed (${v.key})', (tester) async {
      _fakePhone(batteryExempt: false);
      await _expectClean(
          tester, () => _pump(tester, const BatterySetupScreen(), dark: dark, textScale: scale));
      await _reveal(tester, find.text('Allow in background'));
      expect(find.text('Allow in background'), findsOneWidget);
      await _reveal(tester, find.textContaining('Step 1 of 3'));
      expect(find.textContaining('Step 1 of 3'), findsOneWidget);
    });

    testWidgets('battery setup, allowed (${v.key})', (tester) async {
      _fakePhone(batteryExempt: true);
      await _expectClean(
          tester, () => _pump(tester, const BatterySetupScreen(), dark: dark, textScale: scale));
      await _reveal(tester, find.text('All steps done'));
      expect(find.text('All steps done'), findsOneWidget);
    });

    testWidgets('notification access guide (${v.key})', (tester) async {
      await _expectClean(tester, () async {
        await _pump(
          tester,
          Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: FilledButton(
                  onPressed: () => showNotificationAccessSheet(context),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
          dark: dark,
          textScale: scale,
        );
        await tester.tap(find.text('open'));
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 200));
        }
      });
      expect(find.text('Turn on notification access'), findsOneWidget);
      expect(find.textContaining('Step 1 of 4'), findsOneWidget);
    });

    testWidgets('guardian dashboard before the first child (${v.key})', (tester) async {
      final ctrl = AlertsController()..debugSetAlerts(const []);
      await _expectClean(
        tester,
        () => _pump(
          tester,
          Scaffold(
            body: DashboardTab(
              controller: ctrl,
              children: const [],
              onOpenAlert: (_) {},
              onShowAlerts: (_) {},
              onShowChildren: () {},
              onAddChild: () {},
            ),
          ),
          dark: dark,
          textScale: scale,
        ),
      );
      expect(find.text('Add your first child'), findsWidgets);
    });
  }
}

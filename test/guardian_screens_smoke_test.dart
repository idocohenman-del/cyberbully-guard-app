// Pumps guardian screens with fixed data (no Firebase, no server) at a small
// phone size with 1.8x text and in dark mode, to catch layout exceptions.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:cyberbully_guard/models/alert.dart';
import 'package:cyberbully_guard/models/family.dart';
import 'package:cyberbully_guard/screens/about_privacy_screen.dart';
import 'package:cyberbully_guard/screens/guardian/alerts_controller.dart';
import 'package:cyberbully_guard/screens/guardian/alerts_tab.dart';
import 'package:cyberbully_guard/screens/guardian/app_toggles_card.dart';
import 'package:cyberbully_guard/screens/guardian/weekly_summary_screen.dart';
import 'package:cyberbully_guard/theme/app_theme.dart';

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

var _n = 0;
Alert _alert({
  int daysAgo = 0,
  String cat = 'insult',
  int sev = 2,
  bool read = false,
  String status = 'new',
  String child = 'Noa',
  bool test = false,
  String? sender = 'A sender with a rather long display name in a group chat',
}) {
  final now = DateTime.now();
  return Alert.fromJson({
    'id': 'a${_n++}',
    'child_id': child == 'Noa' ? 'c1' : 'c2',
    'child_first_name': child,
    'message_text': 'A long flagged message that has to wrap over several lines in the list '
        'without overflowing, even with very large text turned on in Android settings.',
    'source_app': 'WhatsApp',
    'sender': sender,
    'prob_bully': 0.93,
    'categories': [cat, if (sev == 3) 'threat'],
    'severity': sev,
    'repeated': sev == 3,
    'timestamp': now.subtract(Duration(days: daysAgo, hours: 1)).toUtc().toIso8601String(),
    'is_read': read,
    'status': status,
    if (test) 'is_test': true,
  });
}

List<Alert> _alerts() => [
      _alert(sev: 3),
      _alert(cat: 'exclusion', child: 'Tal Long-Surname'),
      _alert(daysAgo: 1, read: true, status: 'resolved'),
      _alert(daysAgo: 2, cat: 'identity_hate', sender: null),
      _alert(daysAgo: 3, test: true, sev: 1, cat: 'test'),
      _alert(daysAgo: 8),
      _alert(daysAgo: 9, cat: 'exclusion', status: 'false_positive', read: true),
    ];

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final (name, dark, scale) in [
    ('light', false, 1.0),
    ('dark', true, 1.0),
    ('large text', false, 1.8),
  ]) {
    testWidgets('alerts tab with alerts ($name)', (tester) async {
      final ctrl = AlertsController()..debugSetAlerts(_alerts());
      addTearDown(ctrl.dispose);
      await _pump(
          tester,
          Scaffold(
              body: AlertsTab(
                  controller: ctrl,
                  onOpen: (_) {},
                  children: const {'c1': 'Noa', 'c2': 'Tal Long-Surname'})),
          dark: dark,
          textScale: scale);
      expect(tester.takeException(), isNull);
      expect(find.byType(AlertsTab), findsOneWidget);
    });

    testWidgets('alerts tab empty and filtered ($name)', (tester) async {
      final ctrl = AlertsController()..debugSetAlerts(const []);
      addTearDown(ctrl.dispose);
      await _pump(tester, Scaffold(body: AlertsTab(controller: ctrl, onOpen: (_) {}, children: const {})),
          dark: dark, textScale: scale);
      expect(tester.takeException(), isNull);
      ctrl.setFilter(const AlertFilter(query: 'nothing matches this'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
    });

    testWidgets('weekly summary with fixed data ($name)', (tester) async {
      final ctrl = AlertsController()..debugSetAlerts(_alerts());
      addTearDown(ctrl.dispose);
      await _pump(tester, WeeklySummaryScreen(controller: ctrl),
          dark: dark, textScale: scale, size: const Size(360, 3000));
      expect(tester.takeException(), isNull);
      expect(find.textContaining('alerts this week'), findsWidgets);
    });

    testWidgets('app toggles card ($name)', (tester) async {
      final settings = FamilySettings.fromJson({
        'settings': {
          'monitored_apps': ['WhatsApp', 'Instagram'],
        },
        'limits': {
          'app_names': ['WhatsApp', 'WhatsApp Business', 'Instagram', 'Threads', 'TikTok',
            'Snapchat', 'Telegram', 'Discord', 'Messages'],
        },
      });
      await _pump(
          tester,
          Scaffold(body: ListView(children: [AppTogglesCard(debugSettings: settings)])),
          dark: dark,
          textScale: scale);
      expect(tester.takeException(), isNull);
      expect(find.textContaining('2 of 9 apps'), findsOneWidget);
    });

    testWidgets('about & privacy ($name)', (tester) async {
      await _pump(tester, const AboutPrivacyScreen(),
          dark: dark, textScale: scale, size: const Size(360, 4000));
      expect(tester.takeException(), isNull);
      expect(find.textContaining('Safe messages are not stored'), findsOneWidget);
    });
  }
}

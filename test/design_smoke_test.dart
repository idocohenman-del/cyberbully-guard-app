// Design smoke tests: guardian screens that load from the server (coach,
// reports, guardians, phones, family settings) and the remove-child dialog,
// pumped with a fake server (MockClient behind ApiService.debugClient) at a
// small phone size, in light and dark mode and with 1.8x text. They only
// check that every layout builds without exceptions or overflow.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:cyberbully_guard/models/alert.dart';
import 'package:cyberbully_guard/screens/guardian/coach_screen.dart';
import 'package:cyberbully_guard/screens/guardian/devices_screen.dart';
import 'package:cyberbully_guard/screens/guardian/family_settings_screen.dart';
import 'package:cyberbully_guard/screens/guardian/guardians_screen.dart';
import 'package:cyberbully_guard/screens/guardian/mark_read_dialog.dart';
import 'package:cyberbully_guard/screens/guardian/remove_child_dialog.dart';
import 'package:cyberbully_guard/screens/guardian/reports_screen.dart';
import 'package:cyberbully_guard/services/api_service.dart';
import 'package:cyberbully_guard/services/server_features.dart';
import 'package:cyberbully_guard/theme/app_theme.dart';

const _longName = 'Alexandra-Gabriella';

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
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

/// Runs [body] (pumps, taps, drags) while collecting Flutter framework errors,
/// then fails with the full details: the error-causing widget and its
/// file:line, not only the one-line message that takeException() gives.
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

/// Answers each GET by path with fixed JSON; anything else gets {}.
void _fakeServer() {
  final routes = <String, Object>{
    '/family/settings': {
      'settings': {
        'push_mode': 'instant',
        'daily_digest': true,
        'digest_hour': 19,
        'catchup_push': true,
        'health_alerts': true,
        'quiet_hours': {'enabled': true, 'start': '22:00', 'end': '07:00'},
        'school_hours': {
          'enabled': true,
          'start': '08:00',
          'end': '14:00',
          'days': [0, 1, 2, 3, 4],
          'hold_pushes': true,
        },
        'sensitivity': {
          'insult': 'normal',
          'exclusion': 'high',
          'threat': 'normal',
          'sexual': 'normal',
          'self_harm': 'normal',
          'identity_hate': 'low',
        },
        'monitored_apps': ['WhatsApp', 'Instagram'],
        'checkins_enabled': true,
        'retention_days': 30,
      },
      'limits': {
        'max_retention_days': 30,
        'categories': ['insult', 'exclusion', 'threat', 'sexual', 'self_harm', 'identity_hate'],
        'cannot_be_off': ['threat', 'self_harm'],
      },
    },
    '/family/guardians': {
      'guardians': [
        {
          'id': 'g1',
          'first_name': 'Very-Long-First-Name',
          'last_name': 'And-An-Even-Longer-Last-Name',
          'email': 'a.really.long.email.address@example-family-domain.com',
          'is_owner': true,
          'is_me': true,
        },
        {
          'id': 'g2',
          'first_name': 'Second',
          'last_name': 'Guardian',
          'email': 'second@example.com',
          'is_owner': false,
          'is_me': false,
        },
      ],
      'invite_pending': true,
      'invite_expires_at': DateTime.now().toUtc().add(const Duration(hours: 30)).toIso8601String(),
    },
    '/family/devices': [
      {
        'id': 'd1',
        'child_id': 'c1',
        'child_first_name': _longName,
        'name': 'Samsung Galaxy A54 with a long model name',
        'paired': true,
        'created_at': '2026-12-01T10:00:00Z',
        'last_heartbeat_at': DateTime.now().toUtc().toIso8601String(),
        'app_version': '1.0.0',
        'protection': {
          'state': 'attention',
          'protection_on': true,
          'reasons': [
            'Battery optimisation is on, so alerts may arrive late when the phone rests.',
          ],
        },
      },
      {
        'id': 'd2',
        'child_id': 'c2',
        'child_first_name': 'Noa',
        'name': 'Pixel',
        'paired': true,
        'protection': {'state': 'off', 'protection_on': false, 'reasons': ['Notification access is off.']},
      },
    ],
    '/reports/wellbeing': {
      'period': {'days': 7},
      'comparison_complete': false,
      'children': [
        {
          'child_id': 'c1',
          'first_name': _longName,
          'alerts_total': 12,
          'previous_period_total': 4,
          'trend': 'up',
          'by_category': {'insult': 6, 'exclusion': 3, 'identity_hate': 2, 'threat': 1},
          'by_severity': {'1': 2, '2': 7, '3': 3},
          'by_day': [
            for (var d = 0; d < 7; d++) {'date': '2026-12-${10 + d}', 'alerts': d % 3},
          ],
          'top_apps': [
            {'app': 'WhatsApp', 'alerts': 8},
          ],
          'repeat_senders': 2,
          'help_requests': 1,
          'checkins_sent': 3,
          'checkins_answered': 2,
          'false_positives': 1,
          'summary': [
            'More alerts than the week before, mostly insults in group chats in the evening.',
          ],
        },
      ],
    },
    '/reports/insights': {
      'days': 30,
      'total': 20,
      'apps': [
        {
          'app': 'WhatsApp group chats with a long name',
          'alerts': 14,
          'share': 70,
          'high': 3,
          'top_category': 'insult',
          'peak_band': 'late',
          'late_share': 40,
        },
        {'app': 'Instagram', 'alerts': 6, 'share': 30, 'high': 0, 'peak_band': 'school'},
      ],
      'bands': [
        {'band': 'night', 'label': 'Night', 'alerts': 2},
        {'band': 'morning', 'label': 'Morning', 'alerts': 1},
        {'band': 'school', 'label': 'School hours', 'alerts': 6},
        {'band': 'afternoon', 'label': 'Afternoon', 'alerts': 3},
        {'band': 'evening', 'label': 'Evening', 'alerts': 5},
        {'band': 'late', 'label': 'After 22:00', 'alerts': 3},
      ],
      'by_hour': [for (var h = 0; h < 24; h++) h % 5],
      'insights': [
        'Most alerts come from one group chat in the evening.',
        'Alerts after 22:00 doubled compared with last month.',
      ],
      'late_share': 15,
      'school_share': 30,
    },
    '/alerts/a1/coach': {
      'age_band': '11-13',
      'age_bands': ['8-10', '11-13', '14-17'],
      'urgent': true,
      'urgent_note': 'This looks like a threat. Save the messages and consider telling the school.',
      'tone': 'Calm and curious. Your child is not in trouble.',
      'before_you_start': ['Pick a quiet moment, not right after school.'],
      'openers': ['I saw something that worried me. Do you want to talk about it?'],
      'listen_for': ['Who else is in the group, and how long it has been going on.'],
      'avoid': ['Taking the phone away as a punishment.'],
      'next_steps': ['Block and report together.', 'Agree who to tell at school.'],
      'if_not_ready': ['Say you are there when they want to talk.'],
      'resources': [
        {
          'name': 'ERAN emotional first aid',
          'contact': '1201',
          'when': 'Any time, free and anonymous',
          'region': 'IL',
        },
        {
          'name': 'National online safety hotline',
          'contact': '105 or https://www.gov.il/105-online-safety',
          'when': 'For online threats and blackmail',
          'region': 'IL',
        },
      ],
      'privacy': 'Ideas are general and never include the message text.',
    },
  };
  ApiService.debugClient = MockClient((http.Request req) async {
    final body = routes[req.url.path] ?? <String, Object>{};
    return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
  });
}

Alert _alert() => Alert.fromJson({
      'id': 'a1',
      'child_id': 'c1',
      'child_first_name': _longName,
      'message_text': 'A long message',
      'source_app': 'WhatsApp',
      'sender': 'Someone',
      'prob_bully': 0.9,
      'categories': ['threat'],
      'severity': 3,
      'timestamp': DateTime.now().toUtc().toIso8601String(),
    });

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({
      // ServerFeatures reads this cache first, so no /openapi.json request.
      'server_features_v2': [
        ServerFeatures.familySettings,
        ServerFeatures.guardians,
        ServerFeatures.devices,
        ServerFeatures.wellbeing,
        ServerFeatures.insights,
        ServerFeatures.coach,
        ServerFeatures.checkins,
      ],
      'server_features_at_v2': DateTime.now().millisecondsSinceEpoch,
    });
    await ServerFeatures.load();
    _fakeServer();
  });
  tearDown(() => ApiService.debugClient = null);

  const variants = <String, (bool, double)>{
    'light': (false, 1.0),
    'dark': (true, 1.0),
    'large text': (false, 1.8),
    'dark large text': (true, 1.8),
  };

  for (final v in variants.entries) {
    final (dark, scale) = v.value;

    testWidgets('coach (${v.key})', (tester) async {
      await _expectClean(
          tester, () => _pump(tester, CoachScreen(alert: _alert()), dark: dark, textScale: scale));
      expect(find.byType(CoachScreen), findsOneWidget);
    });

    testWidgets('reports: wellbeing and patterns (${v.key})', (tester) async {
      await _expectClean(
          tester,
          () => _pump(tester, const ReportsScreen(children: {'c1': _longName, 'c2': 'Noa'}),
              dark: dark, textScale: scale));
      await _expectClean(
          tester,
          () => _pump(tester,
              const ReportsScreen(children: {'c1': _longName, 'c2': 'Noa'}, initialTab: 1),
              dark: dark, textScale: scale));
    });

    testWidgets('guardians (${v.key})', (tester) async {
      await _expectClean(
          tester, () => _pump(tester, const GuardiansScreen(), dark: dark, textScale: scale));
      expect(find.byType(GuardiansScreen), findsOneWidget);
    });

    testWidgets('children\'s phones (${v.key})', (tester) async {
      await _expectClean(
          tester, () => _pump(tester, const DevicesScreen(), dark: dark, textScale: scale));
      expect(find.byType(DevicesScreen), findsOneWidget);
    });

    testWidgets('family settings (${v.key})', (tester) async {
      await _expectClean(tester, () async {
        await _pump(tester, const FamilySettingsScreen(), dark: dark, textScale: scale);
        // Build the lower sections too.
        await tester.drag(find.byType(ListView).first, const Offset(0, -2000));
        await tester.pump(const Duration(milliseconds: 200));
      });
    });

    for (final (unread, filtered) in const [(2500, true), (3, false)]) {
      testWidgets('mark-read dialog, $unread unread (${v.key})', (tester) async {
        await _expectClean(tester, () async {
          await _pump(
            tester,
            Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: FilledButton(
                    onPressed: () =>
                        askMarkReadCount(context, unread: unread, filtered: filtered),
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
            dark: dark,
            textScale: scale,
          );
          await tester.tap(find.text('open'));
          await tester.pump(const Duration(milliseconds: 300));
        });
        if (unread > kMarkReadChoiceAbove) {
          expect(find.text('Newest $kMarkReadNewest'), findsOneWidget);
          expect(find.text('All $unread'), findsOneWidget);
        } else {
          expect(find.text('Mark read'), findsOneWidget);
        }
      });
    }

    testWidgets('remove-child dialog (${v.key})', (tester) async {
      await _expectClean(tester, () async {
      await _pump(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: FilledButton(
                onPressed: () => confirmRemoveChild(context, name: _longName),
                child: const Text('open'),
              ),
            ),
          ),
        ),
        dark: dark,
        textScale: scale,
      );
      await tester.tap(find.text('open'));
      await tester.pump(const Duration(milliseconds: 300));
      });
      expect(find.text('Remove'), findsOneWidget);
    });
  }
}

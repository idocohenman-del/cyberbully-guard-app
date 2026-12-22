// Wide layouts: landscape phone / tablet (1280x800) and tablet portrait
// (800x1280). Login, the guardian home on every tab (NavigationRail when wide,
// bottom bar otherwise) with a fake server, and the child home. Fails with
// the full error details (widget + file:line) if a layout breaks.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:cyberbully_guard/screens/child_home.dart';
import 'package:cyberbully_guard/screens/guardian_home.dart';
import 'package:cyberbully_guard/screens/login_screen.dart';
import 'package:cyberbully_guard/services/api_service.dart';
import 'package:cyberbully_guard/services/session.dart';
import 'package:cyberbully_guard/theme/app_theme.dart';

const _channel = MethodChannel('com.cyberbullyguard/notifications');

const _sizes = <String, Size>{
  'landscape 1280x800': Size(1280, 800),
  'tablet 800x1280': Size(800, 1280),
};

Future<void> _pump(WidgetTester tester, Widget screen, Size size,
    {bool dark = false, int frames = 8}) async {
  tester.view.physicalSize = size * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light(),
    darkTheme: AppTheme.dark(),
    themeMode: dark ? ThemeMode.dark : ThemeMode.light,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: true),
      child: child!,
    ),
    home: screen,
  ));
  for (var i = 0; i < frames; i++) {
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

Map<String, Object?> _alertJson(int i) => {
      'id': 'a$i',
      'child_id': 'c1',
      'child_first_name': 'Noa',
      'message_text': 'A flagged message number $i that is long enough to wrap in the list.',
      'source_app': 'WhatsApp',
      'sender': 'Sender $i',
      'prob_bully': 0.9,
      'categories': [i.isEven ? 'insult' : 'exclusion'],
      'severity': 1 + i % 3,
      'timestamp': DateTime.now().toUtc().subtract(Duration(hours: i * 7)).toIso8601String(),
      'is_read': i > 2,
      'status': 'new',
    };

void _fakeGuardianServer() {
  final routes = <String, Object>{
    '/alerts': [for (var i = 0; i < 6; i++) _alertJson(i)],
    '/family/create': {'family_id': 'f1', 'invite_code': 'AB12CD34'},
    '/family/members': {
      'children': [
        {
          'id': 'c1',
          'first_name': 'Noa',
          'last_name': 'Levi',
          'protection': 'on',
          'protection_on': true,
          'last_heartbeat_at': DateTime.now().toUtc().toIso8601String(),
        },
      ],
    },
    '/family/registered-children': <Object>[],
  };
  ApiService.debugClient = MockClient((http.Request req) async {
    final body = routes[req.url.path] ?? <String, Object>{};
    return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
  });
}

Finder _nav(String label) {
  final rail = find.byType(NavigationRail);
  final container = rail.evaluate().isNotEmpty ? rail : find.byType(NavigationBar);
  return find.descendant(of: container, matching: find.text(label)).first;
}

void main() {
  tearDown(() {
    ApiService.debugClient = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
  });

  for (final size in _sizes.entries) {
    for (final dark in [false, true]) {
      final name = '${size.key}${dark ? ', dark' : ''}';

      testWidgets('login ($name)', (tester) async {
        SharedPreferences.setMockInitialValues({});
        await _expectClean(tester, () => _pump(tester, const LoginScreen(), size.value, dark: dark));
        expect(find.byType(LoginScreen), findsOneWidget);
      });

      testWidgets('guardian home, every tab ($name)', (tester) async {
        SharedPreferences.setMockInitialValues({
          'token': 'test-access-token',
          'role': 'guardian',
          'user_id': 'guardian-1',
          'server_features_v2': <String>[],
          'server_features_at_v2': DateTime.now().millisecondsSinceEpoch,
        });
        await Session.load();
        _fakeGuardianServer();
        await _expectClean(tester, () async {
          await _pump(tester, const GuardianHome(), size.value, dark: dark);
          for (final tab in ['Alerts', 'Children', 'Overview']) {
            await tester.tap(_nav(tab));
            for (var i = 0; i < 4; i++) {
              await tester.pump(const Duration(milliseconds: 200));
            }
          }
        });
        if (size.value.width >= 840) {
          expect(find.byType(NavigationRail), findsOneWidget);
          expect(find.byType(NavigationBar), findsNothing);
        } else {
          expect(find.byType(NavigationBar), findsOneWidget);
        }
        // Leave the screen so its timers and listeners are disposed.
        await tester.pumpWidget(const SizedBox());
      });

      testWidgets('child home ($name)', (tester) async {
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
          if (call.method == 'getStatus') {
            return <String, Object?>{
              'notificationAccess': true,
              'listenerConnected': true,
              'batteryExempt': true,
              'configured': true,
              'authExpired': false,
              'notLinked': false,
              'queued': 0,
              'lastHeartbeatAt': DateTime.now().millisecondsSinceEpoch,
              'helpPending': false,
              'helpQueuedAt': 0,
            };
          }
          return null;
        });
        // 20 frames: room for the retry backoff of the (failing) child-status call.
        await _expectClean(
            tester, () => _pump(tester, const ChildHome(), size.value, dark: dark, frames: 20));
        expect(find.byType(ChildHome), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      });
    }
  }
}

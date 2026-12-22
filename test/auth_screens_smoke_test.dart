// Sign-in, sign-up and join screens with a fake server (package:http's
// MockClient behind ApiService.debugClient) at 1.8x text: the friendly
// error messages show, and nothing overflows.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:cyberbully_guard/screens/child/join_family_view.dart';
import 'package:cyberbully_guard/screens/login_screen.dart';
import 'package:cyberbully_guard/screens/register_screen.dart';
import 'package:cyberbully_guard/services/api_service.dart';
import 'package:cyberbully_guard/services/child_onboarding.dart';
import 'package:cyberbully_guard/theme/app_theme.dart';

Future<void> _pump(WidgetTester tester, Widget screen, {double textScale = 1.8}) async {
  tester.view.physicalSize = const Size(360, 2600) * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light(),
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

/// Every request gets [status] with {"detail": [detail]}.
void _fakeServer(int status, String detail) {
  ApiService.debugClient = MockClient((http.Request req) async =>
      http.Response(jsonEncode({'detail': detail}), status,
          headers: {'content-type': 'application/json'}));
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Finder _field(String label) =>
    find.ancestor(of: find.text(label), matching: find.byType(TextFormField)).first;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => ApiService.debugClient = null);

  testWidgets('login: too many tries shows the friendly message', (tester) async {
    _fakeServer(429, 'too many failed logins for this account, try again later');
    await _pump(tester, const LoginScreen());
    await tester.enterText(_field('Email'), 'parent@example.com');
    await tester.enterText(_field('Password'), 'password123');
    await tester.ensureVisible(find.text('Sign in').last);
    await tester.tap(find.text('Sign in').last);
    await _settle(tester);
    expect(tester.takeException(), isNull);
    expect(find.textContaining('15 minutes'), findsOneWidget);
  });

  testWidgets('login: wrong password', (tester) async {
    _fakeServer(401, 'invalid credentials');
    await _pump(tester, const LoginScreen());
    await tester.enterText(_field('Email'), 'parent@example.com');
    await tester.enterText(_field('Password'), 'wrong-password');
    await tester.ensureVisible(find.text('Sign in').last);
    await tester.tap(find.text('Sign in').last);
    await _settle(tester);
    expect(tester.takeException(), isNull);
    expect(find.textContaining('Wrong email or password'), findsOneWidget);
  });

  testWidgets('register: email already in use', (tester) async {
    _fakeServer(409, 'email already registered');
    await _pump(tester, const RegisterScreen());
    await tester.enterText(_field('First name'), 'Dana');
    await tester.enterText(_field('Last name'), 'Levi');
    await tester.enterText(_field('Email'), 'dana@example.com');
    await tester.enterText(_field('Password'), 'password123');
    await tester.enterText(_field('Your ID number'), '123456789');
    // "Create account" is also the app bar title: tap the button itself.
    final button = find.widgetWithText(FilledButton, 'Create account');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await _settle(tester);
    expect(tester.takeException(), isNull);
    expect(find.textContaining('already exists'), findsOneWidget);
  });

  testWidgets('join: removed-from-family notice', (tester) async {
    await _pump(tester,
        Scaffold(body: JoinFamilyView(onJoined: (_) async {}, notice: kUnlinkedNotice)));
    expect(tester.takeException(), isNull);
    expect(find.textContaining('Protection on this phone has stopped'), findsOneWidget);
  });

  testWidgets('join: guardian has not added the child yet (server 403)', (tester) async {
    _fakeServer(403, 'Your guardian has to add your profile (name + ID) before you can join.');
    await _pump(tester, Scaffold(body: JoinFamilyView(onJoined: (_) async {})));
    await tester.enterText(find.byType(TextField), 'AB12CD34');
    await tester.ensureVisible(find.text('Connect').last);
    await tester.tap(find.text('Connect').last);
    await _settle(tester);
    expect(tester.takeException(), isNull);
    expect(find.textContaining('needs to add you first'), findsOneWidget);
  });
}

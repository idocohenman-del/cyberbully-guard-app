// The child's "I need help" when the server can't be reached, end to end
// through ApiService with a fake HTTP client and the native channel mocked:
// it is queued on the phone, and a request whose phone key was refused is
// sent later with the child's own sign-in.
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:cyberbully_guard/services/api_service.dart';
import 'package:cyberbully_guard/services/child_protection.dart';
import 'package:cyberbully_guard/services/server_features.dart';
import 'package:cyberbully_guard/services/session.dart';

const _channel = MethodChannel('com.cyberbullyguard/notifications');

final _calls = <MethodCall>[];
bool _queueAccepted = true;
Map<String, Object?> _status = {};

void _mockNative() {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_channel, (call) async {
    _calls.add(call);
    switch (call.method) {
      case 'queueHelp':
        return _queueAccepted;
      case 'getStatus':
        return _status;
      case 'pendingHelpNote':
        return 'scared';
    }
    return null;
  });
}

Future<void> _signedInChild() async {
  SharedPreferences.setMockInitialValues({
    'token': 'child-access-token',
    'role': 'child',
    'user_id': 'child-1',
    'family_id': 'family-1',
    'server_features_v2': <String>['POST /alerts/help'],
    'server_features_at_v2': DateTime.now().millisecondsSinceEpoch,
  });
  await Session.load();
  await ServerFeatures.load();
}

MethodCall? _call(String method) {
  for (final c in _calls) {
    if (c.method == method) return c;
  }
  return null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    _calls.clear();
    _queueAccepted = true;
    _status = {};
    _mockNative();
    await _signedInChild();
  });
  tearDown(() => ApiService.debugClient = null);

  group('offline "I need help"', () {
    test('no connection: kept on the phone, with the note', () async {
      ApiService.debugClient =
          MockClient((_) async => throw http.ClientException('Failed host lookup'));
      await expectLater(
        ApiService.sendHelpRequest(note: ' please call '),
        throwsA(isA<ApiException>()
            .having((e) => e.message, 'message', ApiService.helpQueuedMessage)
            .having((e) => e.isNetwork, 'isNetwork', isTrue)),
      );
      final q = _call('queueHelp');
      expect(q, isNotNull);
      expect((q!.arguments as Map)['note'], ' please call ');
    });

    test('phone can\'t queue (protection not set up): the network error is shown', () async {
      _queueAccepted = false;
      ApiService.debugClient =
          MockClient((_) async => throw http.ClientException('Failed host lookup'));
      await expectLater(
        ApiService.sendHelpRequest(),
        throwsA(isA<ApiException>()
            .having((e) => e.message, 'message', isNot(ApiService.helpQueuedMessage))
            .having((e) => e.isNetwork, 'isNetwork', isTrue)),
      );
    });

    test('online: sent straight away, nothing queued', () async {
      ApiService.debugClient = MockClient((req) async {
        expect(req.url.path, '/alerts/help');
        expect(req.headers['Authorization'], 'Bearer child-access-token');
        return http.Response(jsonEncode({'notified_guardians': 2}), 201);
      });
      expect(await ApiService.sendHelpRequest(note: 'hi'), 2);
      expect(_call('queueHelp'), isNull);
    });

    test('a server error (not the network) is not queued', () async {
      ApiService.debugClient = MockClient((_) async => http.Response('{"detail":"boom"}', 500));
      await expectLater(ApiService.sendHelpRequest(), throwsA(isA<ApiException>()));
      expect(_call('queueHelp'), isNull);
    });
  });

  group('help refused by a revoked phone key', () {
    test('sent with the child\'s sign-in, then reported to the phone', () async {
      _status = {'helpPending': true, 'helpNeedsApp': true};
      String? sentNote;
      ApiService.debugClient = MockClient((req) async {
        sentNote = (jsonDecode(req.body) as Map)['note'] as String?;
        return http.Response(jsonEncode({'notified_guardians': 1}), 201);
      });
      await ChildProtection.sendPendingHelp();
      expect(sentNote, 'scared');
      final done = _call('helpFinished');
      expect(done, isNotNull);
      expect((done!.arguments as Map)['sent'], isTrue);
      expect((done.arguments as Map)['notified'], 1);
    });

    test('still offline: left for the next try', () async {
      _status = {'helpPending': true, 'helpNeedsApp': true};
      ApiService.debugClient =
          MockClient((_) async => throw http.ClientException('Failed host lookup'));
      await ChildProtection.sendPendingHelp();
      expect(_call('helpFinished'), isNull);
    });

    test('nothing pending or the phone can send it itself: no request', () async {
      var hits = 0;
      ApiService.debugClient = MockClient((_) async {
        hits++;
        return http.Response('{}', 201);
      });
      _status = {'helpPending': true, 'helpNeedsApp': false};
      await ChildProtection.sendPendingHelp();
      _status = {'helpPending': false};
      await ChildProtection.sendPendingHelp();
      expect(hits, 0);
      expect(_call('helpFinished'), isNull);
    });
  });
}

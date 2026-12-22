// Round 15: the dashboard paints from the offline copy at start-up, and
// "Mark all read" offers the newest 50 when there are many.
import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:cyberbully_guard/models/alert.dart';
import 'package:cyberbully_guard/screens/guardian/alerts_controller.dart';
import 'package:cyberbully_guard/screens/guardian/mark_read_dialog.dart';
import 'package:cyberbully_guard/services/api_service.dart';
import 'package:cyberbully_guard/services/offline_cache.dart';
import 'package:cyberbully_guard/services/session.dart';

Alert _a(String id, DateTime t, {String text = 'SECRET words'}) => Alert.fromJson({
      'id': id,
      'child_id': 'c1',
      'child_first_name': 'Noa',
      'message_text': text,
      'source_app': 'WhatsApp',
      'prob_bully': 0.9,
      'categories': ['insult'],
      'severity': 2,
      'timestamp': t.toUtc().toIso8601String(),
      'is_read': false,
      'status': 'new',
    });

Future<void> _flush() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime.now();

  setUp(() async {
    SharedPreferences.setMockInitialValues({'token': 't', 'role': 'guardian', 'user_id': 'g1'});
    await Session.load();
  });
  tearDown(() => ApiService.debugClient = null);

  test('start-up paints the saved copy, then the fresh list replaces it', () async {
    await OfflineCache.saveAlerts([_a('old1', now), _a('old2', now)]);
    final gate = Completer<AlertPage>();
    final c = AlertsController(fetch: ({int limit = 50, DateTime? before, DateTime? since}) {
      return since != null ? gate.future : Future.value(const AlertPage([], hasMore: false));
    });
    final done = c.refresh();
    await _flush();
    expect(c.loadedOnce, isTrue);
    expect(c.warmingUp, isTrue);
    expect(c.showingCached, isFalse); // not "offline": just loading
    expect(c.all.map((a) => a.id), ['old1', 'old2']);
    expect(c.all.first.messageText, Alert.offlineText); // never the stored text
    gate.complete(AlertPage([for (var i = 0; i < 60; i++) _a('n$i', now.subtract(Duration(minutes: i)))],
        hasMore: false));
    await done;
    expect(c.warmingUp, isFalse);
    expect(c.all.length, 60);
    expect(c.all.first.messageText, 'SECRET words');
    c.dispose();
  });

  test('no network after the warm start: the banner shows the saved copy', () async {
    await OfflineCache.saveAlerts([_a('old1', now)]);
    final c = AlertsController(
        fetch: ({int limit = 50, DateTime? before, DateTime? since}) =>
            Future.error(const ApiException('No internet', kind: ApiErrorKind.network)));
    await c.refresh();
    expect(c.showingCached, isTrue);
    expect(c.warmingUp, isFalse);
    expect(c.all.single.id, 'old1');
    c.dispose();
  });

  test('mark-read choices', () {
    expect(markReadChoices(0), isEmpty);
    expect(markReadChoices(7), [7]);
    expect(markReadChoices(kMarkReadChoiceAbove), [kMarkReadChoiceAbove]);
    expect(markReadChoices(2500), [kMarkReadNewest, 2500]);
  });

  test('markAllRead(limit) marks only the newest ones', () async {
    ApiService.debugClient = MockClient(
        (http.Request _) async => http.Response(jsonEncode({'status': 'marked_read'}), 200));
    final c = AlertsController()
      ..debugSetAlerts([for (var i = 0; i < 120; i++) _a('a$i', now.subtract(Duration(minutes: i)))]);
    expect(await c.markAllRead(limit: kMarkReadNewest), kMarkReadNewest);
    expect(c.all.take(kMarkReadNewest).every((a) => a.isRead), isTrue);
    expect(c.all.skip(kMarkReadNewest).every((a) => !a.isRead), isTrue);
    expect(c.unreadCount, 70);
    c.dispose();
  });
}

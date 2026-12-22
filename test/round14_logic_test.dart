// Round 14: the dashboard window loads every alert of 14 days in pages (with a
// safety cap), help history truncation, and progress for "Mark all read".
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:cyberbully_guard/models/alert.dart';
import 'package:cyberbully_guard/screens/guardian/alerts_controller.dart';
import 'package:cyberbully_guard/services/api_service.dart';
import 'package:cyberbully_guard/services/help_history.dart';

Alert _a(int i, DateTime t, {bool read = false}) => Alert.fromJson({
      'id': 'a$i',
      'child_id': 'c1',
      'child_first_name': 'Noa',
      'message_text': 'x',
      'source_app': 'WhatsApp',
      'prob_bully': 0.9,
      'categories': ['insult'],
      'severity': 2,
      'timestamp': t.toUtc().toIso8601String(),
      'is_read': read,
      'status': read ? 'seen' : 'new',
    });

/// A fake server holding [all] (newest first) that honours limit/before/since.
class FakeServer {
  FakeServer(this.all);
  final List<Alert> all;
  final calls = <String>[];

  Future<AlertPage> fetch({int limit = 50, DateTime? before, DateTime? since}) async {
    calls.add('limit=$limit before=${before != null} since=${since != null}');
    final rows = all
        .where((a) =>
            (before == null || a.timestamp.isBefore(before)) &&
            (since == null || a.timestamp.isAfter(since)))
        .take(limit)
        .toList();
    return AlertPage(rows, hasMore: rows.length == limit);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => ApiService.debugClient = null);

  final now = DateTime.now();

  test('loads every alert of the last 14 days, beyond the old 300 cap', () async {
    // 700 alerts spread over 13 days, then some older ones.
    final all = [
      for (var i = 0; i < 700; i++) _a(i, now.subtract(Duration(minutes: 20 + i * 26))),
      for (var i = 700; i < 760; i++) _a(i, now.subtract(Duration(days: 20, minutes: i))),
    ];
    final server = FakeServer(all);
    final c = AlertsController(fetch: server.fetch);
    await c.refresh();
    expect(c.all.length, 700);
    expect(c.windowCapped, isFalse);
    expect(c.hasMore, isTrue); // older alerts load on scroll
    expect(server.calls.first, 'limit=200 before=false since=true');
    expect(server.calls.length, 4); // 200 + 200 + 200 + 100
    c.dispose();
  });

  test('safety cap: stops at maxWindowAlerts and says so', () async {
    final n = AlertsController.maxWindowAlerts + 300;
    final all = [for (var i = 0; i < n; i++) _a(i, now.subtract(Duration(seconds: 30 + i * 60)))];
    final c = AlertsController(fetch: FakeServer(all).fetch);
    await c.refresh();
    expect(c.all.length, AlertsController.maxWindowAlerts);
    expect(c.windowCapped, isTrue);
    c.dispose();
  });

  test('a quiet fortnight still shows older alerts in the list', () async {
    final all = [for (var i = 0; i < 80; i++) _a(i, now.subtract(Duration(days: 20, hours: i)))];
    final server = FakeServer(all);
    final c = AlertsController(fetch: server.fetch);
    await c.refresh();
    expect(c.all.length, AlertsController.pageSize);
    expect(c.hasMore, isTrue);
    expect(c.windowCapped, isFalse);
    c.dispose();
  });

  test('help history truncation', () {
    expect(HelpHistory.isTruncated(HelpHistory.fetchLimit), isTrue);
    expect(HelpHistory.isTruncated(HelpHistory.fetchLimit - 1), isFalse);
  });

  test('mark all read reports progress and clears it', () async {
    ApiService.debugClient = MockClient(
        (http.Request _) async => http.Response(jsonEncode({'status': 'marked_read'}), 200));
    final c = AlertsController()
      ..debugSetAlerts([for (var i = 0; i < 10; i++) _a(i, now.subtract(Duration(minutes: i)))]);
    final seen = <double?>[];
    c.addListener(() => seen.add(c.bulkProgress));
    expect(c.bulkProgress, isNull);
    final ok = await c.markAllRead();
    expect(ok, 10);
    expect(c.bulkProgress, isNull);
    // 0 at the start, then after each chunk of 4: 0.4, 0.8, 1.0
    expect(seen.whereType<double>().toList(), [0.0, 0.4, 0.8, 1.0]);
    expect(c.all.every((a) => a.isRead), isTrue);
    c.dispose();
  });
}

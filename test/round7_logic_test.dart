// Round 7 pure logic: help-request history and the privacy facts content.
import 'package:flutter_test/flutter_test.dart';

import 'package:cyberbully_guard/models/family.dart';
import 'package:cyberbully_guard/services/help_history.dart';
import 'package:cyberbully_guard/services/privacy_facts.dart';

CheckIn _c(String id, {String child = 'c1', String? response, bool fromChild = true,
        bool ack = false, int hoursAgo = 1, String? note}) =>
    CheckIn.fromJson({
      'id': id,
      'child_id': child,
      'child_first_name': child == 'c1' ? 'Noa' : 'Tal',
      'initiator': fromChild ? 'child' : 'guardian',
      'response': response,
      'note': note,
      'created_at': DateTime.now().subtract(Duration(hours: hoursAgo)).toUtc().toIso8601String(),
      'responded_at': response == null
          ? null
          : DateTime.now().subtract(Duration(hours: hoursAgo)).toUtc().toIso8601String(),
      'acknowledged': ack,
    });

void main() {
  test('only help signals, newest first, counts and acknowledge', () {
    final h = HelpHistory.from([
      _c('old', response: 'help', hoursAgo: 30, ack: true),
      _c('ok', response: 'ok'),
      _c('reply', response: 'help', fromChild: false, hoursAgo: 5, child: 'c2'),
      _c('new', response: 'help', note: 'scared', hoursAgo: 1),
      _c('unanswered', fromChild: false),
    ]);
    expect(h.items.map((c) => c.id), ['new', 'reply', 'old']);
    expect(h.unseen, 2);
    expect(h.perChild, {'c1': 2, 'c2': 1});
    expect(h.forChild('c2').items.single.id, 'reply');
    expect(h.forChild(null).items.length, 3);
    final after = h.acknowledged('new');
    expect(after.unseen, 1);
    expect(after.items.first.note, 'scared');
    expect(HelpHistory.askedAt(after.items.first), isNotNull);
    final undone = after.unacknowledged('new');
    expect(undone.unseen, 2);
    expect(undone.items.first.acknowledged, isFalse);
  });

  test('privacy facts state the key promises', () {
    final all = PrivacyFacts.sections.expand((s) => s.points).join(' ');
    expect(all, contains('Safe messages are not stored'));
    expect(all, contains('280 characters'));
    expect(all, contains('Download my data'));
    expect(all, contains('Delete account'));
  });
}

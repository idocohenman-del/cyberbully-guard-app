import 'package:flutter_test/flutter_test.dart';

import 'package:cyberbully_guard/services/child_onboarding.dart';

void main() {
  test('invite codes are normalised', () {
    expect(normalizeInviteCode(' ab12-cd34 '), 'AB12CD34');
    expect(normalizeInviteCode('Code: AB12 CD34'), 'AB12CD34');
    expect(normalizeInviteCode('Invite code: ab12cd34'), 'AB12CD34');
    expect(normalizeInviteCode('CODE1234'), 'CODE1234'); // a real code starting with CODE stays
    expect(normalizeInviteCode('ab12cd34'), 'AB12CD34');
  });

  test('code length hints', () {
    expect(inviteCodeProblem(''), isNotNull);
    expect(inviteCodeProblem('AB1'), contains('short'));
    expect(inviteCodeProblem('AB12CD34'), isNull);
    expect(inviteCodeProblem('A' * 13), contains('long'));
  });

  test('server refusals become child-friendly problems', () {
    final notAdded = explainJoinError(
        statusCode: 403,
        message: 'Your guardian has to add your profile (name + ID) before you can join.');
    expect(notAdded.askGuardian, isTrue);
    expect(notAdded.title, contains('add you'));

    final mismatch = explainJoinError(
        statusCode: 403,
        message: 'Your ID number does not match any child registered by the guardian. '
            'Ask your guardian to add your profile first.');
    expect(mismatch.askGuardian, isTrue);
    expect(mismatch.title, contains('ID number'));

    expect(explainJoinError(statusCode: 404, message: 'invite code not found').title,
        'Code not found');
    expect(explainJoinError(statusCode: 409, message: 'You are already linked').body,
        'You are already linked');
    expect(explainJoinError(statusCode: 429, message: 'x').title, 'Too many tries');
    expect(explainJoinError(message: 'No connection.', network: true).title,
        contains('reach'));
    expect(explainJoinError(statusCode: 403, message: 'only child accounts can join a family').title,
        contains('guardian account'));
    expect(explainJoinError(statusCode: 500, message: 'Server problem').body, 'Server problem');
  });
}

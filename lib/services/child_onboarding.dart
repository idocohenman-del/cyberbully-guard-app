/// Pure helpers for the child's "Join your family" flow (unit-tested in
/// test/child_onboarding_test.dart). No Flutter, no I/O.
library;

/// Invite codes are 8 capital letters/digits. People type them with spaces,
/// dashes or lower case, or paste "Invite code: AB12CD34": drop such a label,
/// then keep letters and digits.
String normalizeInviteCode(String raw) => raw
    .toUpperCase()
    .replaceFirst(RegExp(r'^\s*(INVITE\s*)?CODE(\s*[:=]\s*|\s+)'), '')
    .replaceAll(RegExp(r'[^A-Z0-9]'), '');

/// null = looks fine; otherwise a short hint to show under the field.
String? inviteCodeProblem(String normalized) {
  if (normalized.isEmpty) return 'Enter the code from your guardian\'s app.';
  if (normalized.length < 6) return 'That looks too short. The code has 8 letters and numbers.';
  if (normalized.length > 12) return 'That looks too long. The code has 8 letters and numbers.';
  return null;
}

/// What went wrong when joining, in words a child understands, plus what to do.
class JoinProblem {
  const JoinProblem(this.title, this.body, {this.askGuardian = false});
  final String title;
  final String body;

  /// The fix is on the guardian's phone (show the "what your guardian does" steps).
  final bool askGuardian;
}

/// Maps the server's answer to POST /family/join (api/routers/family.py).
/// [network] = no connection / timeout.
JoinProblem explainJoinError({int? statusCode, required String message, bool network = false}) {
  final m = message.toLowerCase();
  if (network) {
    return JoinProblem('Can\'t reach the server', message);
  }
  if (statusCode == 404 || m.contains('invite code not found')) {
    return const JoinProblem(
      'Code not found',
      'Check the code with your guardian. If they made a new code, the old one stops working.',
    );
  }
  if (statusCode == 403 && m.contains('has to add your profile')) {
    return const JoinProblem(
      'Your guardian needs to add you first',
      'Ask your guardian to open CyberBully Guard, go to Children and tap "Add child". '
          'They enter your first name, last name and ID number, the same ones you signed up with. '
          'Then try the code again.',
      askGuardian: true,
    );
  }
  if (statusCode == 403 && (m.contains('does not match') || m.contains('id number'))) {
    return const JoinProblem(
      'Your ID number doesn\'t match',
      'The ID number your guardian entered for you is different from the one you signed up with, '
          'or that profile is already linked to another account. Ask your guardian to check it '
          'under Children (they can remove it and add you again).',
      askGuardian: true,
    );
  }
  if (statusCode == 403 && m.contains('only child')) {
    return const JoinProblem(
      'This is a guardian account',
      'Only child accounts can join with an invite code. Sign out and sign in with the child\'s account.',
    );
  }
  if (statusCode == 409) {
    return JoinProblem('Already in another family', message);
  }
  if (statusCode == 429) {
    return const JoinProblem(
      'Too many tries',
      'Wait about 10 minutes, then try again.',
    );
  }
  return JoinProblem('Couldn\'t connect', message);
}

/// Shown on the join screen when a child who was linked no longer is.
const kUnlinkedNotice =
    'Your guardian removed this account from the family, or the family was deleted. '
    'Protection on this phone has stopped. To turn it back on, ask your guardian for the '
    'invite code and join again.';

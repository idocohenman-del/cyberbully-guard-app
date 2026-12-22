/// Turns the server's terse sign-up / sign-in refusals into plain words.
/// Pure Dart: unit-tested in test/round8_logic_test.dart.
library;

enum AuthStep { login, register }

/// null = keep the message as it is.
String? friendlyAuthError(AuthStep step, int? statusCode, String message) {
  final m = message.toLowerCase();
  if (step == AuthStep.login) {
    if (statusCode == 401 || m.contains('invalid credentials')) {
      return 'Wrong email or password. Check them and try again.';
    }
    if (statusCode == 429) {
      return 'Too many wrong tries for this account. Wait about 15 minutes, then try again.';
    }
  }
  if (step == AuthStep.register) {
    if (statusCode == 409 || m.contains('already registered')) {
      return 'An account with this email already exists. Sign in instead, or use another email.';
    }
    if (m.contains('email')) return 'That email address doesn\'t look right.';
    if (m.contains('password')) return 'The password needs at least 8 characters.';
    if (m.contains('id number') || m.contains('id_number')) {
      return 'Check the ID number (up to 12 digits).';
    }
    if (m.contains('first name') || m.contains('last name')) {
      return 'Please fill in your first and last name.';
    }
  }
  return null;
}

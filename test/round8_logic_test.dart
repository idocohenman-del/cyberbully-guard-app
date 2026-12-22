// Round 8 pure logic: friendly sign-up / sign-in errors.
import 'package:flutter_test/flutter_test.dart';

import 'package:cyberbully_guard/services/friendly_errors.dart';

void main() {
  test('login', () {
    expect(friendlyAuthError(AuthStep.login, 401, 'invalid credentials'), contains('Wrong email'));
    expect(friendlyAuthError(AuthStep.login, 429, 'Too many requests.'), contains('15 minutes'));
    expect(friendlyAuthError(AuthStep.login, 500, 'The server had a problem.'), isNull);
  });

  test('register', () {
    expect(friendlyAuthError(AuthStep.register, 409, 'email already registered'),
        contains('already exists'));
    expect(friendlyAuthError(AuthStep.register, 422, 'email: Value error, invalid email'),
        contains('email address'));
    expect(friendlyAuthError(AuthStep.register, 422, 'password: String should have at least 8 characters'),
        contains('8 characters'));
    expect(friendlyAuthError(AuthStep.register, 422, 'id number: String should have at most 12 characters'),
        contains('ID number'));
    expect(friendlyAuthError(AuthStep.register, 422, 'first name: String should have at least 1 character'),
        contains('first and last name'));
    expect(friendlyAuthError(AuthStep.register, 400, 'something else'), isNull);
  });
}

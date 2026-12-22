import 'package:flutter_test/flutter_test.dart';

import 'package:cyberbully_guard/services/retry_policy.dart';

void main() {
  const p = RetryPolicy.standard;

  test('backoff doubles and is capped', () {
    expect(p.delay(0), const Duration(milliseconds: 800));
    expect(p.delay(1), const Duration(milliseconds: 1600));
    expect(p.delay(2), const Duration(milliseconds: 3200));
    expect(p.delay(3), const Duration(seconds: 6));
    expect(p.delay(50), const Duration(seconds: 6));
    expect(p.delay(-1), Duration.zero);
  });

  test('only GET is retried', () {
    expect(p.shouldRetryNetwork('GET', 0), isTrue);
    expect(p.shouldRetryNetwork('get', 1), isTrue);
    expect(p.shouldRetryNetwork('GET', 2), isFalse);
    expect(p.shouldRetryNetwork('POST', 0), isFalse);
    expect(p.shouldRetryNetwork('PUT', 0), isFalse);
    expect(p.shouldRetryNetwork('DELETE', 0), isFalse);
  });

  test('gateway errors are retried, others are not', () {
    for (final code in [502, 503, 504]) {
      expect(p.shouldRetryStatus('GET', code, 0), isTrue, reason: '$code');
    }
    for (final code in [200, 400, 401, 404, 429, 500]) {
      expect(p.shouldRetryStatus('GET', code, 0), isFalse, reason: '$code');
    }
    expect(p.shouldRetryStatus('POST', 503, 0), isFalse);
    expect(p.shouldRetryStatus('GET', 503, 2), isFalse);
  });

  test('one retry after a timeout', () {
    expect(p.shouldRetryTimeout('GET', 0), isTrue);
    expect(p.shouldRetryTimeout('GET', 1), isFalse);
    expect(p.shouldRetryTimeout('POST', 0), isFalse);
  });
}

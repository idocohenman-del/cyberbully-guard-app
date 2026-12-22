/// When and how long to wait before retrying a request.
///
/// Pure Dart (no I/O) so it is unit-tested in test/retry_policy_test.dart.
/// Only idempotent requests (GET) are retried: a POST that timed out may have
/// been processed by the server already (e.g. a help request), so repeating it
/// is up to the caller.
class RetryPolicy {
  const RetryPolicy({
    this.maxRetries = 2,
    this.base = const Duration(milliseconds: 800),
    this.cap = const Duration(seconds: 6),
    this.maxTimeoutRetries = 1,
  });

  /// Retries after a fast failure (no connection, 502/503/504).
  final int maxRetries;

  /// Retries after a timeout. Each timeout already cost the full request
  /// timeout, so this stays small (Render's free tier wakes in ~30-60 s, so
  /// one more try usually lands on an awake server).
  final int maxTimeoutRetries;

  final Duration base;
  final Duration cap;

  static const standard = RetryPolicy();

  /// Exponential backoff: base, 2*base, 4*base ... capped. [attempt] starts at 0.
  Duration delay(int attempt) {
    if (attempt < 0) return Duration.zero;
    final shift = attempt > 10 ? 10 : attempt;
    final ms = base.inMilliseconds * (1 << shift);
    return ms > cap.inMilliseconds ? cap : Duration(milliseconds: ms);
  }

  /// Gateway errors while the server is (re)starting: worth another try.
  static bool retryableStatus(int code) => code == 502 || code == 503 || code == 504;

  static bool isIdempotent(String method) => method.toUpperCase() == 'GET';

  bool shouldRetryStatus(String method, int code, int attempt) =>
      isIdempotent(method) && attempt < maxRetries && retryableStatus(code);

  bool shouldRetryNetwork(String method, int attempt) =>
      isIdempotent(method) && attempt < maxRetries;

  bool shouldRetryTimeout(String method, int timeoutsSoFar) =>
      isIdempotent(method) && timeoutsSoFar < maxTimeoutRetries;
}

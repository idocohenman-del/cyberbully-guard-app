/// The retry rules of a queued "I need help", mirrored from
/// android/.../HelpRetry.kt (the native sender uses that copy). This Dart
/// copy exists so the rules are unit-tested (test/round5_logic_test.dart)
/// and can be shown to the child. Keep the two in sync.
library;

enum HelpAction { done, retry, giveUp }

class HelpRetry {
  HelpRetry._();

  static const giveUpAfter = Duration(hours: 48);
  static const baseDelay = Duration(seconds: 15);
  static const maxDelay = Duration(minutes: 15);

  /// [code]: HTTP status, or null for a network failure (offline, timeout).
  static HelpAction decide(int? code, Duration age) {
    if (age > giveUpAfter) return HelpAction.giveUp;
    if (code == null) return HelpAction.retry;
    if (code >= 200 && code <= 299) return HelpAction.done;
    if (code == 408 || code == 429 || code >= 500) return HelpAction.retry;
    return HelpAction.giveUp; // 400/401/403/404/422: this phone can't send it
  }

  /// Wait before retry number [attempt] (0-based): 15 s, 30 s, 1 m, 2 m ... 15 m.
  static Duration delay(int attempt) {
    if (attempt <= 0) return baseDelay;
    final shift = attempt > 10 ? 10 : attempt;
    final ms = baseDelay.inMilliseconds << shift;
    return ms > maxDelay.inMilliseconds ? maxDelay : Duration(milliseconds: ms);
  }
}

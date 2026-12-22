package com.cyberbullyguard.cyberbully_guard

/**
 * Pure retry rules for a queued "I need help" (no Android types, so they are
 * easy to reason about). Mirrored in Dart by lib/services/help_retry.dart and
 * unit-tested there (test/round5_logic_test.dart): keep the two in sync.
 */
object HelpRetry {
    /** NEEDS_APP: the phone's key was refused (401/403); the app sends it with the
     *  child's own sign-in next time it opens. */
    enum class Action { DONE, RETRY, GIVE_UP, NEEDS_APP }

    const val GIVE_UP_MS = 48L * 60 * 60 * 1000
    const val BASE_DELAY_MS = 15_000L
    const val MAX_DELAY_MS = 15L * 60 * 1000

    /** [code]: HTTP status, or null for a network failure (offline, timeout). */
    fun decide(code: Int?, ageMs: Long): Action {
        if (ageMs > GIVE_UP_MS) return Action.GIVE_UP
        if (code == null) return Action.RETRY
        return when {
            code in 200..299 -> Action.DONE
            code == 408 || code == 429 || code >= 500 -> Action.RETRY
            code == 401 || code == 403 -> Action.NEEDS_APP
            else -> Action.GIVE_UP // 400/404/422: this request can't be sent
        }
    }

    /** Wait before retry number [attempt] (0-based): 15 s, 30 s, 1 m, 2 m ... 15 m. */
    fun delayMs(attempt: Int): Long {
        if (attempt <= 0) return BASE_DELAY_MS
        val shift = if (attempt > 10) 10 else attempt
        val d = BASE_DELAY_MS shl shift
        return if (d > MAX_DELAY_MS) MAX_DELAY_MS else d
    }
}

package com.cyberbullyguard.cyberbully_guard

import android.app.job.JobInfo
import android.app.job.JobScheduler
import android.content.ComponentName
import android.content.Context
import org.json.JSONObject
import java.util.concurrent.atomic.AtomicBoolean

/**
 * "I need help" that couldn't be sent (no internet, server waking up): kept
 * here and sent by the system as soon as there is a network, even with the
 * app closed. The child then gets a notification with the result.
 *
 * Holds at most ONE request (the child's short note, which only the guardian
 * sees). Uses the same device token as the protection sender.
 */
object HelpQueue {
    const val JOB_HELP = 4203
    private const val FILE = "cbg_help"
    private const val K_PENDING = "pending"
    private const val K_NOTE = "note"
    private const val K_AT = "queued_at"
    private const val K_ATTEMPT = "attempt"
    private const val K_NEEDS_APP = "needs_app"
    private const val PATH = "/alerts/help"

    private val sending = AtomicBoolean(false)

    private fun p(ctx: Context) =
        ctx.applicationContext.getSharedPreferences(FILE, Context.MODE_PRIVATE)

    fun isPending(ctx: Context): Boolean = p(ctx).getBoolean(K_PENDING, false)
    fun queuedAt(ctx: Context): Long = p(ctx).getLong(K_AT, 0L)

    /** The phone's key was refused: the app must send it with the child's sign-in. */
    fun needsApp(ctx: Context): Boolean = p(ctx).getBoolean(K_NEEDS_APP, false)

    /** The child's own note of the pending request (for the app to send). */
    fun note(ctx: Context): String? = p(ctx).getString(K_NOTE, null)

    /** The app sent (or gave up on) the pending request itself. */
    fun finishedByApp(ctx: Context, sent: Boolean, notified: Int) {
        if (isPending(ctx)) finish(ctx.applicationContext, sent, notified)
    }

    /** false = protection isn't set up on this phone (nothing to send with). */
    fun queue(ctx: Context, note: String?): Boolean {
        val app = ctx.applicationContext
        if (!ProtectionPrefs.isConfigured(app)) return false
        p(app).edit()
            .putBoolean(K_PENDING, true)
            .putString(K_NOTE, note?.trim()?.take(140)?.ifEmpty { null })
            .putLong(K_AT, System.currentTimeMillis())
            .putInt(K_ATTEMPT, 0)
            .putBoolean(K_NEEDS_APP, false)
            .apply()
        schedule(app, 0L)
        send(app, null) // try right away; the job is the fallback
        NativeBridge.statusChanged()
        return true
    }

    fun clear(ctx: Context) {
        p(ctx).edit().clear().apply()
        runCatching { scheduler(ctx).cancel(JOB_HELP) }
    }

    /** [done] (from the job): `true` = retry later. */
    fun send(ctx: Context, done: ((Boolean) -> Unit)?) {
        val app = ctx.applicationContext
        if (!isPending(app) || needsApp(app)) { // needsApp: waits for the app to open
            done?.invoke(false)
            return
        }
        if (!sending.compareAndSet(false, true)) {
            done?.invoke(true)
            return
        }
        Thread {
            try {
                sendBlocking(app)
            } finally {
                sending.set(false)
                // Retries are scheduled here with our own backoff (HelpRetry), so the
                // job itself never asks the system to retry.
                done?.invoke(false)
            }
        }.start()
    }

    private fun sendBlocking(app: Context) {
        val base = ProtectionPrefs.baseUrl(app)
        val token = ProtectionPrefs.token(app)
        if (base == null || token == null) {
            finish(app, sent = false, notified = 0)
            return
        }
        val body = JSONObject()
        p(app).getString(K_NOTE, null)?.let { body.put("note", it) }
        val r = ApiClient(base, token).post(PATH, body.toString())
        val code = when (r) {
            is HttpResult.Ok -> r.code
            is HttpResult.Error -> r.code
            is HttpResult.Network -> null
        }
        when (HelpRetry.decide(code, System.currentTimeMillis() - queuedAt(app))) {
            HelpRetry.Action.DONE -> {
                val text = (r as? HttpResult.Ok)?.body.orEmpty()
                val n = runCatching { JSONObject(text).optInt("notified_guardians", 0) }.getOrDefault(0)
                finish(app, sent = true, notified = n)
            }
            HelpRetry.Action.RETRY -> {
                val attempt = p(app).getInt(K_ATTEMPT, 0)
                p(app).edit().putInt(K_ATTEMPT, attempt + 1).apply()
                schedule(app, HelpRetry.delayMs(attempt))
            }
            HelpRetry.Action.GIVE_UP -> finish(app, sent = false, notified = 0)
            HelpRetry.Action.NEEDS_APP -> {
                p(app).edit().putBoolean(K_NEEDS_APP, true).apply()
                Notices.helpNeedsApp(app)
                NativeBridge.statusChanged()
            }
        }
    }

    private fun finish(app: Context, sent: Boolean, notified: Int) {
        clear(app)
        Notices.helpResult(app, sent, notified)
        NativeBridge.helpResult(sent, notified)
        NativeBridge.statusChanged()
    }

    private fun scheduler(ctx: Context) =
        ctx.getSystemService(Context.JOB_SCHEDULER_SERVICE) as JobScheduler

    /** Replaces any pending help job (same id): runs after [delayMs] once there is a network. */
    private fun schedule(ctx: Context, delayMs: Long) {
        val info = JobInfo.Builder(JOB_HELP, ComponentName(ctx, ProtectionJobService::class.java))
            .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
            .setMinimumLatency(delayMs)
            .setPersisted(true)
            .build()
        runCatching { scheduler(ctx).schedule(info) }
    }
}

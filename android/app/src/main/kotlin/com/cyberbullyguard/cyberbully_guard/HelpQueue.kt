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
    private const val PATH = "/alerts/help"
    private const val GIVE_UP_MS = 48L * 60 * 60 * 1000

    private val sending = AtomicBoolean(false)

    private fun p(ctx: Context) =
        ctx.applicationContext.getSharedPreferences(FILE, Context.MODE_PRIVATE)

    fun isPending(ctx: Context): Boolean = p(ctx).getBoolean(K_PENDING, false)
    fun queuedAt(ctx: Context): Long = p(ctx).getLong(K_AT, 0L)

    /** false = protection isn't set up on this phone (nothing to send with). */
    fun queue(ctx: Context, note: String?): Boolean {
        val app = ctx.applicationContext
        if (!ProtectionPrefs.isConfigured(app)) return false
        p(app).edit()
            .putBoolean(K_PENDING, true)
            .putString(K_NOTE, note?.trim()?.take(140)?.ifEmpty { null })
            .putLong(K_AT, System.currentTimeMillis())
            .apply()
        schedule(app)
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
        if (!isPending(app)) {
            done?.invoke(false)
            return
        }
        if (!sending.compareAndSet(false, true)) {
            done?.invoke(true)
            return
        }
        Thread {
            var retry = false
            try {
                retry = sendBlocking(app)
            } finally {
                sending.set(false)
                done?.invoke(retry)
            }
        }.start()
    }

    /** Returns true if it should be tried again later. */
    private fun sendBlocking(app: Context): Boolean {
        val base = ProtectionPrefs.baseUrl(app)
        val token = ProtectionPrefs.token(app)
        if (base == null || token == null) {
            finish(app, sent = false, notified = 0)
            return false
        }
        if (System.currentTimeMillis() - queuedAt(app) > GIVE_UP_MS) {
            finish(app, sent = false, notified = 0)
            return false
        }
        val body = JSONObject()
        p(app).getString(K_NOTE, null)?.let { body.put("note", it) }
        return when (val r = ApiClient(base, token).post(PATH, body.toString())) {
            is HttpResult.Ok -> {
                val n = runCatching { JSONObject(r.body).optInt("notified_guardians", 0) }.getOrDefault(0)
                finish(app, sent = true, notified = n)
                false
            }
            is HttpResult.Error -> when {
                r.code == 408 || r.code == 429 || r.code >= 500 -> true
                else -> {
                    // 401/403/400: this phone can't send any more (signed out, removed).
                    finish(app, sent = false, notified = 0)
                    false
                }
            }
            is HttpResult.Network -> true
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

    private fun schedule(ctx: Context) {
        val info = JobInfo.Builder(JOB_HELP, ComponentName(ctx, ProtectionJobService::class.java))
            .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
            .setBackoffCriteria(10_000L, JobInfo.BACKOFF_POLICY_EXPONENTIAL)
            .setPersisted(true)
            .build()
        runCatching { scheduler(ctx).schedule(info) }
    }
}

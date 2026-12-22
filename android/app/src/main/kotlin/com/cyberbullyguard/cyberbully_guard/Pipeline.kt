package com.cyberbullyguard.cyberbully_guard

import android.app.job.JobInfo
import android.app.job.JobScheduler
import android.content.ComponentName
import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.Process
import android.os.SystemClock
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone

/**
 * The send side of protection: debounce -> batch -> send -> retry later.
 *
 * Power design:
 *  - Event driven only. Nothing runs unless a chat notification arrived, a
 *    retry job fires (system-scheduled, network-constrained) or the 6 h
 *    heartbeat job fires. No polling loops, no alarms, no wakelocks.
 *  - A notification usually arrives right after the chat app used the radio,
 *    so we send within a few seconds and ride that same radio wake-up. Bursts
 *    (group chats) are coalesced by a short debounce into one request.
 *  - If the send can't happen now (offline, Doze, server asleep/erroring) the
 *    queue is persisted encrypted and a JobScheduler job retries with
 *    exponential backoff when the system says there is network.
 *
 * All work runs on one low-priority background thread, so calls are naturally
 * serialized and never block the listener's main-thread callback.
 */
object Pipeline {
    // Endpoint contracts. TODO(api): keep in sync with A's docs/API_CHANGES.md.
    private const val MONITOR_PATH = "/alerts/monitor"
    private const val BATCH_PATH = "/alerts/monitor/batch"
    private const val HEARTBEAT_PATH = "/devices/heartbeat"

    private const val DEBOUNCE_MS = 3_000L
    private const val MAX_WAIT_MS = 10_000L      // a steady stream still flushes every 10 s
    private const val BATCH_SIZE = 25

    const val JOB_FLUSH = 4201
    const val JOB_HEARTBEAT = 4202
    private const val RETRY_FIRST_DELAY_MS = 20_000L
    private const val RETRY_BACKOFF_MS = 30_000L  // 30 s, 1 m, 2 m ... capped by the OS at 5 h
    private const val HEARTBEAT_PERIOD_MS = 6L * 60 * 60 * 1000
    private const val HEARTBEAT_FLEX_MS = 60L * 60 * 1000

    private val handler: Handler by lazy {
        val t = HandlerThread("cbg-pipeline", Process.THREAD_PRIORITY_BACKGROUND)
        t.start()
        Handler(t.looper)
    }

    @Volatile private var appCtx: Context? = null
    private var firstPendingAt = 0L // pipeline thread only
    private val debouncedFlush = Runnable { appCtx?.let { flush(it, null) } }

    // ── Entry points ─────────────────────────────────────────────────────────

    /** From the notification listener (main thread). Returns immediately. */
    fun submit(ctx: Context, items: List<QueueItem>) {
        val app = ctx.applicationContext
        appCtx = app
        if (!ProtectionPrefs.isConfigured(app)) return // no child signed in: never queue
        // The guardian switched this app off: drop it here, before it is queued or sent.
        val wanted = items.filter { ProtectionPrefs.isAppMonitored(app, it.app) }
        if (wanted.isEmpty()) return
        handler.post {
            MessageQueue.restoreOnce(app)
            wanted.forEach { MessageQueue.add(it) }
            if (ProtectionPrefs.authExpired(app)) {
                // Hold (encrypted) until the child signs in again; sending would just 401.
                MessageQueue.persist(app)
                NativeBridge.statusChanged()
                return@post
            }
            val now = SystemClock.uptimeMillis()
            if (firstPendingAt == 0L) firstPendingAt = now
            handler.removeCallbacks(debouncedFlush)
            val delay = minOf(DEBOUNCE_MS, maxOf(0L, firstPendingAt + MAX_WAIT_MS - now))
            handler.postDelayed(debouncedFlush, delay)
        }
    }

    /** Send whatever is queued now. [done] gets `true` if the caller (a job) should retry. */
    fun flushNow(ctx: Context, done: ((Boolean) -> Unit)? = null) {
        val app = ctx.applicationContext
        appCtx = app
        handler.post { flush(app, done) }
    }

    fun heartbeat(ctx: Context, done: (Boolean) -> Unit) {
        val app = ctx.applicationContext
        appCtx = app
        handler.post { sendHeartbeat(app, done) }
    }

    /** Right after pairing / sign-in: report health once so the guardian sees
     *  "protected" now instead of after the first 6 h job. At most once an hour. */
    fun heartbeatIfStale(ctx: Context) {
        val app = ctx.applicationContext
        if (!ProtectionPrefs.heartbeatSupported(app)) return
        val last = ProtectionPrefs.lastHeartbeatAt(app)
        if (last > 0 && System.currentTimeMillis() - last < 60L * 60 * 1000) return
        appCtx = app
        handler.post { sendHeartbeat(app) { } } // a failure just waits for the periodic job
    }

    /** Child signed out: forget everything queued and stop all jobs. */
    fun reset(ctx: Context) {
        val app = ctx.applicationContext
        handler.post {
            handler.removeCallbacks(debouncedFlush)
            firstPendingAt = 0L
            MessageQueue.clear(app)
            cancelJobs(app)
        }
    }

    /** Idempotent: make sure the right jobs exist (after configure, boot, update). */
    fun ensureScheduled(ctx: Context) {
        val app = ctx.applicationContext
        appCtx = app
        if (!ProtectionPrefs.isConfigured(app)) return
        if (ProtectionPrefs.heartbeatSupported(app)) scheduleHeartbeat(app) else cancelJob(app, JOB_HEARTBEAT)
        handler.post {
            MessageQueue.restoreOnce(app)
            if (MessageQueue.size() > 0) scheduleFlushJob(app)
        }
    }

    // ── Flush ────────────────────────────────────────────────────────────────

    private enum class Stop { RETRY, AUTH, NOT_LINKED }

    private class SendResult(val finished: List<String>, val flagged: Int, val stop: Stop?)

    private fun flush(ctx: Context, done: ((Boolean) -> Unit)?) {
        handler.removeCallbacks(debouncedFlush)
        firstPendingAt = 0L
        MessageQueue.restoreOnce(ctx)

        val base = ProtectionPrefs.baseUrl(ctx)
        val token = ProtectionPrefs.token(ctx)
        if (base == null || token == null) {
            MessageQueue.clear(ctx)
            done?.invoke(false)
            return
        }
        if (ProtectionPrefs.authExpired(ctx) || MessageQueue.size() == 0) {
            MessageQueue.persist(ctx) // deletes the file when empty
            done?.invoke(false)
            return
        }
        if (!hasNetwork(ctx)) {
            defer(ctx, done)
            return
        }

        val client = ApiClient(base, token)
        var flagged = 0
        var stop: Stop? = null
        var sent = 0
        while (true) {
            val batch = MessageQueue.peek(BATCH_SIZE)
            if (batch.isEmpty()) break
            val r = if (ProtectionPrefs.batchSupported(ctx)) sendBatch(ctx, client, batch)
                    else sendEach(client, batch)
            MessageQueue.remove(r.finished)
            sent += r.finished.size
            flagged += r.flagged
            if (r.stop != null) { stop = r.stop; break }
        }

        if (sent > 0) {
            ProtectionPrefs.markSent(ctx, sent)
            ProtectionPrefs.setNotLinked(ctx, false)
        }
        if (flagged > 0) NativeBridge.verdict(true)

        when (stop) {
            null -> {
                MessageQueue.persist(ctx) // queue is empty: removes the file
                if (done == null) cancelJob(ctx, JOB_FLUSH)
                done?.invoke(false)
            }
            Stop.RETRY -> defer(ctx, done)
            Stop.AUTH -> {
                ProtectionPrefs.setAuthExpired(ctx, true)
                MessageQueue.persist(ctx)
                Notices.authExpired(ctx)
                done?.invoke(false)
            }
            Stop.NOT_LINKED -> {
                // The server will reject everything until the child joins a family.
                ProtectionPrefs.setNotLinked(ctx, true)
                MessageQueue.clear(ctx)
                done?.invoke(false)
            }
        }
        NativeBridge.statusChanged()
    }

    private fun defer(ctx: Context, done: ((Boolean) -> Unit)?) {
        MessageQueue.persist(ctx)
        if (done != null) done(true) else scheduleFlushJob(ctx)
        NativeBridge.statusChanged()
    }

    private fun sendBatch(ctx: Context, client: ApiClient, batch: List<QueueItem>): SendResult {
        val arr = JSONArray()
        batch.forEach { arr.put(itemJson(it, withId = true)) }
        val body = JSONObject().put("items", arr).toString()
        return when (val r = client.post(BATCH_PATH, body)) {
            is HttpResult.Ok -> {
                val json = runCatching { JSONObject(r.body) }.getOrNull()
                val results = json?.optJSONArray("results")
                if (results == null) {
                    // Unexpected body: the server accepted the batch, don't resend it.
                    SendResult(batch.map { it.id }, 0, null)
                } else {
                    var flagged = 0
                    val done = HashSet<String>(results.length() * 2)
                    for (i in 0 until results.length()) {
                        val o = results.optJSONObject(i) ?: continue
                        o.optString("client_id").takeIf { it.isNotEmpty() }?.let { done += it }
                        // A resend of something already handled is not a new flag.
                        if (o.optBoolean("flagged") && !o.optBoolean("duplicate")) flagged++
                    }
                    val incomplete = json?.optBoolean("incomplete") == true
                    // A server that answers every item but doesn't echo ids: all done.
                    val finished = if (done.isEmpty() && !incomplete && results.length() >= batch.size)
                        batch.map { it.id } else batch.map { it.id }.filter { it in done }
                    // "incomplete": the model failed part-way. Keep the rest and retry later.
                    val stop = if (incomplete || finished.size < batch.size) Stop.RETRY else null
                    SendResult(finished, flagged, stop)
                }
            }
            is HttpResult.Error -> when (r.code) {
                // Server has no batch endpoint (yet): remember and fall back.
                404, 405 -> { ProtectionPrefs.setBatchSupported(ctx, false); sendEach(client, batch) }
                // One bad item fails the whole batch: send singly to isolate it.
                413, 422 -> sendEach(client, batch)
                else -> classify(r.code)?.let { SendResult(emptyList(), 0, it) }
                    ?: SendResult(batch.map { it.id }, 0, null) // other 4xx: can never succeed
            }
            is HttpResult.Network -> SendResult(emptyList(), 0, Stop.RETRY)
        }
    }

    private fun sendEach(client: ApiClient, batch: List<QueueItem>): SendResult {
        val finished = ArrayList<String>(batch.size)
        var flagged = 0
        for (item in batch) {
            when (val r = client.post(MONITOR_PATH, itemJson(item, withId = false).toString())) {
                is HttpResult.Ok -> {
                    finished += item.id
                    if (runCatching { JSONObject(r.body).optBoolean("flagged") }.getOrDefault(false)) flagged++
                }
                is HttpResult.Error -> {
                    val stop = classify(r.code)
                    if (stop != null) return SendResult(finished, flagged, stop)
                    finished += item.id // permanent rejection (e.g. 422): drop it
                }
                is HttpResult.Network -> return SendResult(finished, flagged, Stop.RETRY)
            }
        }
        return SendResult(finished, flagged, null)
    }

    /** null = permanent failure for this item only. */
    private fun classify(code: Int): Stop? = when {
        code == 401 || code == 403 -> Stop.AUTH
        code == 400 -> Stop.NOT_LINKED // "child is not linked to any family"
        code == 408 || code == 429 || code >= 500 -> Stop.RETRY
        else -> null
    }

    private fun itemJson(it: QueueItem, withId: Boolean): JSONObject = JSONObject().apply {
        if (withId) {
            put("client_id", it.id)
            put("posted_at", iso(it.postedAt))
        }
        put("text", it.text)
        if (it.app.isNotEmpty()) put("source_app", it.app)
        if (it.sender.isNotEmpty()) put("sender", it.sender)
    }

    // ── Heartbeat ────────────────────────────────────────────────────────────

    private fun sendHeartbeat(ctx: Context, done: (Boolean) -> Unit) {
        val base = ProtectionPrefs.baseUrl(ctx)
        val token = ProtectionPrefs.token(ctx)
        if (base == null || token == null || !ProtectionPrefs.heartbeatSupported(ctx) ||
            ProtectionPrefs.authExpired(ctx)) {
            done(false)
            return
        }
        MessageQueue.restoreOnce(ctx)
        val lastSent = ProtectionPrefs.lastSentAt(ctx)
        val body = JSONObject()
            .put("notification_access", ProtectionPrefs.notificationAccess(ctx))
            .put("listener_connected", ProtectionPrefs.listenerConnected(ctx))
            .put("battery_optimization_exempt", ProtectionPrefs.batteryExempt(ctx))
            .put("queued", MessageQueue.size())
            .put("sent_since_last", ProtectionPrefs.sentSinceHeartbeat(ctx))
            .put("last_sent_at", if (lastSent > 0) iso(lastSent) else JSONObject.NULL)
            .put("app_version", ProtectionPrefs.appVersion(ctx))
            .put("android_sdk", Build.VERSION.SDK_INT)
            .toString()

        when (val r = ApiClient(base, token).post(HEARTBEAT_PATH, body)) {
            is HttpResult.Ok -> {
                ProtectionPrefs.markHeartbeat(ctx)
                // The reply carries the guardian's app filter: no extra request for it.
                runCatching { JSONObject(r.body).optJSONObject("config")?.optJSONArray("monitored_apps") }
                    .getOrNull()?.let { arr ->
                        ProtectionPrefs.setMonitoredApps(ctx, (0 until arr.length()).map { arr.optString(it) })
                    }
                NativeBridge.statusChanged()
                // The radio is already up: send anything that was waiting.
                if (MessageQueue.size() > 0) flush(ctx, null)
                done(false)
            }
            is HttpResult.Error -> when (classify(r.code)) {
                Stop.AUTH -> {
                    ProtectionPrefs.setAuthExpired(ctx, true)
                    Notices.authExpired(ctx)
                    NativeBridge.statusChanged()
                    done(false)
                }
                Stop.RETRY -> done(true)
                Stop.NOT_LINKED -> {
                    // 400: the child left / was removed from the family. The app shows "Join".
                    ProtectionPrefs.setNotLinked(ctx, true)
                    NativeBridge.statusChanged()
                    done(false)
                }
                else -> done(false) // 404 etc.: server doesn't take heartbeats
            }
            is HttpResult.Network -> done(true)
        }
    }

    // ── Jobs ─────────────────────────────────────────────────────────────────

    private fun scheduler(ctx: Context) =
        ctx.getSystemService(Context.JOB_SCHEDULER_SERVICE) as JobScheduler

    private fun isPending(js: JobScheduler, id: Int): Boolean =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) js.getPendingJob(id) != null
        else js.allPendingJobs.any { it.id == id }

    private fun component(ctx: Context) = ComponentName(ctx, ProtectionJobService::class.java)

    private fun scheduleFlushJob(ctx: Context) {
        val js = scheduler(ctx)
        if (isPending(js, JOB_FLUSH)) return
        val info = JobInfo.Builder(JOB_FLUSH, component(ctx))
            .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
            .setMinimumLatency(RETRY_FIRST_DELAY_MS)
            .setBackoffCriteria(RETRY_BACKOFF_MS, JobInfo.BACKOFF_POLICY_EXPONENTIAL)
            .setPersisted(true)
            .build()
        runCatching { js.schedule(info) }
    }

    private fun scheduleHeartbeat(ctx: Context) {
        val js = scheduler(ctx)
        if (isPending(js, JOB_HEARTBEAT)) return // rescheduling would reset the period
        val b = JobInfo.Builder(JOB_HEARTBEAT, component(ctx))
            .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
            .setBackoffCriteria(RETRY_BACKOFF_MS, JobInfo.BACKOFF_POLICY_EXPONENTIAL)
            .setPersisted(true)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            b.setPeriodic(HEARTBEAT_PERIOD_MS, HEARTBEAT_FLEX_MS)
        } else {
            b.setPeriodic(HEARTBEAT_PERIOD_MS)
        }
        runCatching { js.schedule(b.build()) }
    }

    private fun cancelJob(ctx: Context, id: Int) = runCatching { scheduler(ctx).cancel(id) }

    private fun cancelJobs(ctx: Context) {
        cancelJob(ctx, JOB_FLUSH)
        cancelJob(ctx, JOB_HEARTBEAT)
    }

    // ── Helpers ──────────────────────────────────────────────────────────────

    @Suppress("DEPRECATION")
    private fun hasNetwork(ctx: Context): Boolean {
        val cm = ctx.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            val caps = cm.getNetworkCapabilities(cm.activeNetwork ?: return false) ?: return false
            caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
        } else {
            cm.activeNetworkInfo?.isConnected == true
        }
    }

    private fun iso(ms: Long): String =
        SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss'Z'", Locale.US)
            .apply { timeZone = TimeZone.getTimeZone("UTC") }
            .format(Date(ms))
}

package com.cyberbullyguard.cyberbully_guard

import android.content.ComponentName
import android.content.Context
import android.content.SharedPreferences
import android.os.Build
import android.os.PowerManager
import android.provider.Settings

/**
 * Native configuration and health state of the protection pipeline.
 *
 * Holds the server URL and the child's token (handed over from Dart through
 * the "configure" channel call) so the listener can send with the Flutter UI
 * closed. Never holds message text: queued messages live in [MessageQueue].
 */
object ProtectionPrefs {
    private const val FILE = "cbg_native"

    private const val K_BASE_URL = "base_url"
    private const val K_TOKEN = "token"
    private const val K_BATCH = "batch_supported"
    private const val K_HEARTBEAT = "heartbeat_supported"
    private const val K_AUTH_EXPIRED = "auth_expired"
    private const val K_AUTH_NOTIFIED = "auth_notified"
    private const val K_NOT_LINKED = "not_linked"
    private const val K_LAST_SENT = "last_sent_at"
    private const val K_LAST_HEARTBEAT = "last_heartbeat_at"
    private const val K_LISTENER = "listener_connected"
    private const val K_SENT_COUNT = "sent_since_heartbeat"
    private const val K_MONITORED = "monitored_apps"   // guardian's filter, lower-case app names
    private const val K_LISTENER_LOST = "listener_lost_at"  // when Android unbound the listener (0 = bound)
    // One notice per problem (cleared when it is fixed): see Health.kt
    const val ONCE_LISTENER = "notified_listener_lost"
    const val ONCE_ACCESS = "notified_access_off"

    private fun p(ctx: Context): SharedPreferences =
        ctx.applicationContext.getSharedPreferences(FILE, Context.MODE_PRIVATE)

    fun baseUrl(ctx: Context): String? = p(ctx).getString(K_BASE_URL, null)
    fun token(ctx: Context): String? = p(ctx).getString(K_TOKEN, null)
    fun isConfigured(ctx: Context): Boolean = baseUrl(ctx) != null && token(ctx) != null

    fun batchSupported(ctx: Context): Boolean = p(ctx).getBoolean(K_BATCH, false)
    fun setBatchSupported(ctx: Context, v: Boolean) = p(ctx).edit().putBoolean(K_BATCH, v).apply()
    fun heartbeatSupported(ctx: Context): Boolean = p(ctx).getBoolean(K_HEARTBEAT, false)

    /** Returns true if the token changed (a fresh sign-in). */
    fun configure(
        ctx: Context,
        baseUrl: String,
        token: String,
        batch: Boolean,
        heartbeat: Boolean,
    ): Boolean {
        val changed = token != token(ctx)
        p(ctx).edit().apply {
            putString(K_BASE_URL, baseUrl.trimEnd('/'))
            putString(K_TOKEN, token)
            putBoolean(K_BATCH, batch)
            putBoolean(K_HEARTBEAT, heartbeat)
            if (changed) {
                putBoolean(K_AUTH_EXPIRED, false)
                putBoolean(K_AUTH_NOTIFIED, false)
                putBoolean(K_NOT_LINKED, false)
            }
        }.apply()
        return changed
    }

    fun clear(ctx: Context) {
        monitoredCache = null
        p(ctx).edit().clear().apply()
    }

    // ── Guardian's app filter (from /family/child-config and the heartbeat reply) ──
    // Empty = every supported app. Checked before anything is queued, so a
    // switched-off app's messages never leave the phone.
    @Volatile private var monitoredCache: Set<String>? = null

    fun monitoredApps(ctx: Context): Set<String> =
        monitoredCache ?: (p(ctx).getStringSet(K_MONITORED, null)?.toSet() ?: emptySet())
            .also { monitoredCache = it }

    fun setMonitoredApps(ctx: Context, apps: Collection<String>) {
        val clean = apps.map { it.trim().lowercase() }.filter { it.isNotEmpty() }.toSet()
        monitoredCache = clean
        p(ctx).edit().putStringSet(K_MONITORED, clean).apply()
    }

    fun isAppMonitored(ctx: Context, appLabel: String): Boolean {
        val set = monitoredApps(ctx)
        return set.isEmpty() || appLabel.trim().lowercase() in set
    }

    fun authExpired(ctx: Context) = p(ctx).getBoolean(K_AUTH_EXPIRED, false)
    fun setAuthExpired(ctx: Context, v: Boolean) = p(ctx).edit().putBoolean(K_AUTH_EXPIRED, v).apply()

    /** True only the first time it is called after an expiry (one notice per expiry). */
    fun takeAuthNotice(ctx: Context): Boolean {
        if (p(ctx).getBoolean(K_AUTH_NOTIFIED, false)) return false
        p(ctx).edit().putBoolean(K_AUTH_NOTIFIED, true).apply()
        return true
    }

    fun notLinked(ctx: Context) = p(ctx).getBoolean(K_NOT_LINKED, false)
    fun setNotLinked(ctx: Context, v: Boolean) = p(ctx).edit().putBoolean(K_NOT_LINKED, v).apply()

    fun lastSentAt(ctx: Context) = p(ctx).getLong(K_LAST_SENT, 0L)
    fun markSent(ctx: Context, count: Int) {
        val prefs = p(ctx)
        prefs.edit()
            .putLong(K_LAST_SENT, System.currentTimeMillis())
            .putInt(K_SENT_COUNT, prefs.getInt(K_SENT_COUNT, 0) + count)
            .apply()
    }

    fun sentSinceHeartbeat(ctx: Context) = p(ctx).getInt(K_SENT_COUNT, 0)
    fun lastHeartbeatAt(ctx: Context) = p(ctx).getLong(K_LAST_HEARTBEAT, 0L)
    fun markHeartbeat(ctx: Context) = p(ctx).edit()
        .putLong(K_LAST_HEARTBEAT, System.currentTimeMillis())
        .putInt(K_SENT_COUNT, 0)
        .apply()

    fun listenerConnected(ctx: Context) = p(ctx).getBoolean(K_LISTENER, false)
    fun setListenerConnected(ctx: Context, v: Boolean) {
        val prefs = p(ctx)
        val e = prefs.edit().putBoolean(K_LISTENER, v)
        if (v) {
            e.putLong(K_LISTENER_LOST, 0L).putBoolean(ONCE_LISTENER, false)
        } else if (prefs.getLong(K_LISTENER_LOST, 0L) == 0L) {
            e.putLong(K_LISTENER_LOST, System.currentTimeMillis())
        }
        e.apply()
    }

    /** When Android last unbound the listener without it coming back (0 = it is bound). */
    fun listenerLostAt(ctx: Context): Long = p(ctx).getLong(K_LISTENER_LOST, 0L)

    /** True only the first time for [key] until [resetOnce] (one notice per problem). */
    fun takeOnce(ctx: Context, key: String): Boolean {
        val prefs = p(ctx)
        if (prefs.getBoolean(key, false)) return false
        prefs.edit().putBoolean(key, true).apply()
        return true
    }

    fun resetOnce(ctx: Context, key: String) = p(ctx).edit().putBoolean(key, false).apply()

    // ── Live system checks (cheap, no I/O beyond a settings read) ───────────

    fun notificationAccess(ctx: Context): Boolean {
        val flat = Settings.Secure.getString(
            ctx.contentResolver, "enabled_notification_listeners"
        ) ?: return false
        val cn = ComponentName(ctx, NotificationService::class.java)
        return flat.split(':').any {
            ComponentName.unflattenFromString(it) == cn
        }
    }

    fun batteryExempt(ctx: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return true
        val pm = ctx.getSystemService(Context.POWER_SERVICE) as PowerManager
        return pm.isIgnoringBatteryOptimizations(ctx.packageName)
    }

    fun appVersion(ctx: Context): String = runCatching {
        ctx.packageManager.getPackageInfo(ctx.packageName, 0).versionName ?: "?"
    }.getOrDefault("?")
}

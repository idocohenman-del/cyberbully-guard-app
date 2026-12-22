package com.cyberbullyguard.cyberbully_guard

import android.content.ComponentName
import android.content.Context
import android.os.Build
import android.service.notification.NotificationListenerService

/**
 * Keeps the message listener alive and tells the child (once per problem)
 * when protection silently stopped: notification access switched off, or
 * Android unbinding the listener and not bringing it back.
 *
 * Runs on the 6 h heartbeat job and when the app opens: no extra wake-ups.
 */
object ListenerWatch {
    private const val LOST_NOTICE_AFTER_MS = 2L * 60 * 60 * 1000

    fun rebind(ctx: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) return
        runCatching {
            NotificationListenerService.requestRebind(ComponentName(ctx, NotificationService::class.java))
        }
    }

    fun check(ctx: Context) {
        val app = ctx.applicationContext
        if (!ProtectionPrefs.isConfigured(app) || ProtectionPrefs.authExpired(app)) return
        if (!ProtectionPrefs.notificationAccess(app)) {
            if (ProtectionPrefs.takeOnce(app, ProtectionPrefs.ONCE_ACCESS)) Notices.accessOff(app)
            return
        }
        ProtectionPrefs.resetOnce(app, ProtectionPrefs.ONCE_ACCESS)
        if (ProtectionPrefs.listenerConnected(app)) {
            Notices.clearHealth(app)
            return
        }
        rebind(app)
        val lost = ProtectionPrefs.listenerLostAt(app)
        if (lost > 0 && System.currentTimeMillis() - lost > LOST_NOTICE_AFTER_MS &&
            ProtectionPrefs.takeOnce(app, ProtectionPrefs.ONCE_LISTENER)
        ) {
            Notices.listenerLost(app)
        }
    }
}

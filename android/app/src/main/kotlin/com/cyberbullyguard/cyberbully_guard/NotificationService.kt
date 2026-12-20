package com.cyberbullyguard.cyberbully_guard

import android.content.ComponentName
import android.os.Build
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

/**
 * Reads chat-app notifications and hands them to [Pipeline]. Android binds this
 * service itself (survives swipe-away, Doze, reboot), so no foreground service
 * or wakelock is needed. Callbacks stay cheap; sending is on the pipeline thread.
 */
class NotificationService : NotificationListenerService() {

    override fun onListenerConnected() {
        super.onListenerConnected()
        ProtectionPrefs.setListenerConnected(this, true)
        Pipeline.ensureScheduled(this)
        if (ProtectionPrefs.isConfigured(this)) Pipeline.flushNow(this)
        NativeBridge.statusChanged()
    }

    override fun onListenerDisconnected() {
        super.onListenerDisconnected()
        ProtectionPrefs.setListenerConnected(this, false)
        NativeBridge.statusChanged()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            runCatching { requestRebind(ComponentName(this, NotificationService::class.java)) }
        }
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        if (sbn.packageName !in NotificationFilter.MONITORED_APPS) return
        if (!ProtectionPrefs.isConfigured(this)) return
        val items = NotificationFilter.process(this, sbn)
        if (items.isNotEmpty()) Pipeline.submit(this, items)
    }
}

package com.cyberbullyguard.cyberbully_guard

import android.app.Notification
import android.os.Handler
import android.os.Looper
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import io.flutter.plugin.common.MethodChannel

class NotificationService : NotificationListenerService() {

    companion object {
        var channel: MethodChannel? = null

        // Only messaging and social apps are read. Banking texts, login codes,
        // email and everything else on the phone are never sent anywhere.
        val MONITORED_APPS = setOf(
            "com.whatsapp", "com.whatsapp.w4b",
            "com.instagram.android", "com.instagram.barcelona",   // Instagram, Threads
            "com.zhiliaoapp.musically", "com.ss.android.ugc.trill", // TikTok
            "com.snapchat.android",
            "org.telegram.messenger", "org.telegram.messenger.web",
            "com.discord",
            "com.facebook.orca", "com.facebook.katana",
            "com.google.android.apps.messaging", "com.samsung.android.messaging",
            "com.android.mms",
            "com.twitter.android", "com.reddit.frontpage",
            "com.roblox.client",
        )
    }

    private val seen = mutableSetOf<String>()

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        val pkg = sbn.packageName
        if (pkg !in MONITORED_APPS) return

        val n = sbn.notification
        // Group summaries just say "5 new messages" - skip them, the real messages arrive separately.
        if (n.flags and Notification.FLAG_GROUP_SUMMARY != 0) return

        val extras = n.extras
        val text = listOfNotNull(
            extras.getCharSequence(Notification.EXTRA_TEXT)?.toString(),
            extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString(),
            n.tickerText?.toString(),
        ).firstOrNull { it.isNotBlank() && it != "Sensitive notification content hidden" }
            ?.trim() ?: return

        // Who sent it (contact name, or "Group: Person" for group chats).
        val sender = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()?.trim() ?: ""

        // Deduplicate: the same message is often re-posted when the notification updates.
        val key = "$pkg:$sender:${text.hashCode()}"
        if (!seen.add(key)) return
        Handler(Looper.getMainLooper()).postDelayed({ seen.remove(key) }, 60_000)

        val appName = runCatching {
            val pm = applicationContext.packageManager
            pm.getApplicationLabel(pm.getApplicationInfo(pkg, 0)).toString()
        }.getOrDefault(pkg)

        val data = mapOf("text" to text, "app" to appName, "sender" to sender)
        Handler(Looper.getMainLooper()).post {
            channel?.invokeMethod("onNotification", data)
        }
    }
}

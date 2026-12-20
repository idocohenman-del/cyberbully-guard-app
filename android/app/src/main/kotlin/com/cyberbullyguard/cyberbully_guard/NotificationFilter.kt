package com.cyberbullyguard.cyberbully_guard

import android.app.Notification
import android.app.Person
import android.content.Context
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.service.notification.StatusBarNotification

/**
 * Decides, as cheaply as possible, whether a notification is worth sending.
 *
 * Ordered so the common case exits first: the package allowlist is a single
 * hash lookup, so the ~95% of notifications from other apps cost almost
 * nothing. Everything here runs on the listener's main-thread callback and
 * never touches disk or network.
 */
object NotificationFilter {

    // Only messaging and social apps are read. Banking texts, login codes,
    // email and everything else on the phone are never sent anywhere.
    val MONITORED_APPS = setOf(
        "com.whatsapp", "com.whatsapp.w4b",
        "com.instagram.android", "com.instagram.barcelona",     // Instagram, Threads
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

    // Notification.CATEGORY_* values that are never a message someone wrote.
    private val SKIP_CATEGORIES = setOf(
        "call", "missed_call", "transport", "progress", "service", "sys", "alarm",
        "navigation", "status", "err", "recommendation", "promo", "event", "reminder",
        "location_sharing", "stopwatch", "workout",
    )

    // Placeholders apps post instead of the message itself.
    private val PLACEHOLDERS = setOf(
        "sensitive notification content hidden", "contents hidden", "new message",
        "checking for new messages", "this message was deleted", "message deleted",
        "photo", "📷 photo", "video", "🎥 video", "gif", "sticker", "voice message",
        "🎤 voice message", "audio", "📎 attachment", "missed voice call", "missed video call",
        "incoming call", "ongoing call", "calling…", "ringing…",
    )
    private val COUNT_ONLY = Regex("""^\(?\d+\)?\s+(new\s+)?messages?(\s+from\s+\d+\s+chats?)?$""",
        RegexOption.IGNORE_CASE)

    private const val MAX_TEXT = 2000        // server MonitorRequest.text max_length
    private const val MAX_SENDER = 80        // server MonitorRequest.sender max_length
    private const val MAX_APP = 60           // server MonitorRequest.source_app max_length
    private const val MESSAGES_PER_POST = 5  // newest N of a MessagingStyle history
    private const val HISTORY_MAX_AGE_MS = 30L * 60 * 1000

    // ── Dedup: apps re-post the same notification on every update ───────────
    private const val DEDUP_CAPACITY = 512
    private const val DEDUP_WINDOW_MS = 10L * 60 * 1000
    private val seen = object : LinkedHashMap<String, Long>(DEDUP_CAPACITY, 0.75f, false) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, Long>?) =
            size > DEDUP_CAPACITY
    }

    // Fixed names: no PackageManager call per notification, and no need for
    // package-visibility <queries> on Android 11+. Unknown packages fall back.
    private val APP_NAMES = mapOf(
        "com.whatsapp" to "WhatsApp", "com.whatsapp.w4b" to "WhatsApp Business",
        "com.instagram.android" to "Instagram", "com.instagram.barcelona" to "Threads",
        "com.zhiliaoapp.musically" to "TikTok", "com.ss.android.ugc.trill" to "TikTok",
        "com.snapchat.android" to "Snapchat",
        "org.telegram.messenger" to "Telegram", "org.telegram.messenger.web" to "Telegram",
        "com.discord" to "Discord",
        "com.facebook.orca" to "Messenger", "com.facebook.katana" to "Facebook",
        "com.google.android.apps.messaging" to "Messages",
        "com.samsung.android.messaging" to "Samsung Messages", "com.android.mms" to "Messages",
        "com.twitter.android" to "X", "com.reddit.frontpage" to "Reddit",
        "com.roblox.client" to "Roblox",
    )
    private val labelCache = HashMap<String, String>()

    /** Returns the messages in this notification that should be sent (often none). */
    fun process(ctx: Context, sbn: StatusBarNotification): List<QueueItem> {
        val pkg = sbn.packageName
        if (pkg !in MONITORED_APPS) return emptyList()

        val n = sbn.notification ?: return emptyList()
        if (n.flags and Notification.FLAG_GROUP_SUMMARY != 0) return emptyList()
        if (n.flags and Notification.FLAG_ONGOING_EVENT != 0) return emptyList()
        if (n.flags and Notification.FLAG_FOREGROUND_SERVICE != 0) return emptyList()
        if (n.category != null && n.category in SKIP_CATEGORIES) return emptyList()

        val extras = n.extras ?: return emptyList()
        if (isMediaOrProgress(extras)) return emptyList()

        val now = System.currentTimeMillis()
        val messages = extractMessages(extras, now)
        if (messages.isEmpty()) return emptyList()

        val app = appLabel(ctx, pkg)
        val out = ArrayList<QueueItem>(messages.size)
        for (m in messages) {
            val text = m.text.trim()
            if (!isMeaningful(text)) continue
            val key = "$pkg|${m.sender}|${m.time}|${text.length}|${text.hashCode()}"
            if (!firstSighting(key)) continue
            out += QueueItem.create(
                text = text.take(MAX_TEXT),
                app = app.take(MAX_APP),
                sender = m.sender.take(MAX_SENDER),
            )
        }
        return out
    }

    private class Msg(val text: String, val sender: String, val time: Long)

    /**
     * MessagingStyle notifications carry a history; we take the newest few
     * incoming ones (dedup drops the ones already sent). Messages with no
     * sender are the child's own replies and are skipped. Anything else falls
     * back to title + text, as before.
     */
    @Suppress("DEPRECATION")
    private fun extractMessages(extras: Bundle, now: Long): List<Msg> {
        val conversation = extras.getCharSequence("android.conversationTitle")?.toString()?.trim()
        val history = extras.getParcelableArray("android.messages")
        if (history != null && history.isNotEmpty()) {
            val parsed = history.takeLast(MESSAGES_PER_POST).mapNotNull { p ->
                val b = p as? Bundle ?: return@mapNotNull null
                val text = b.getCharSequence("text")?.toString() ?: return@mapNotNull null
                val time = b.getLong("time", 0L)
                Msg(text, senderName(b).orEmpty(), time)
            }
            val incoming = parsed.filter { it.sender.isNotEmpty() }
            if (incoming.isNotEmpty()) {
                return incoming
                    .filter { it.time == 0L || now - it.time < HISTORY_MAX_AGE_MS }
                    .map {
                        val who = if (!conversation.isNullOrEmpty() && conversation != it.sender)
                            "$conversation: ${it.sender}" else it.sender
                        Msg(it.text, who, it.time)
                    }
            }
            // Every entry lacked a sender: the app doesn't fill it in, use the fallback.
        }

        val text = listOfNotNull(
            extras.getCharSequence(Notification.EXTRA_TEXT)?.toString(),
            extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString(),
        ).firstOrNull { it.isNotBlank() } ?: return emptyList()
        val sender = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()?.trim().orEmpty()
        return listOf(Msg(text, sender, 0L))
    }

    @Suppress("DEPRECATION")
    private fun senderName(b: Bundle): String? {
        b.getCharSequence("sender")?.toString()?.trim()?.takeIf { it.isNotEmpty() }?.let { return it }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            val person = b.get("sender_person") as? Person
            person?.name?.toString()?.trim()?.takeIf { it.isNotEmpty() }?.let { return it }
        }
        return null
    }

    private fun isMediaOrProgress(extras: Bundle): Boolean {
        if (extras.containsKey(Notification.EXTRA_MEDIA_SESSION)) return true
        val template = extras.getString(Notification.EXTRA_TEMPLATE).orEmpty()
        if (template.contains("MediaStyle")) return true
        if (extras.getInt(Notification.EXTRA_PROGRESS_MAX, 0) > 0) return true
        if (extras.getBoolean(Notification.EXTRA_PROGRESS_INDETERMINATE, false)) return true
        return false
    }

    private fun isMeaningful(text: String): Boolean {
        if (text.length < 2) return false
        val lower = text.lowercase()
        if (lower in PLACEHOLDERS) return false
        if (COUNT_ONLY.matches(lower)) return false
        return true
    }

    private fun firstSighting(key: String): Boolean {
        val now = SystemClock.elapsedRealtime()
        val last = seen[key]
        if (last != null && now - last < DEDUP_WINDOW_MS) return false
        seen[key] = now
        return true
    }

    private fun appLabel(ctx: Context, pkg: String): String = APP_NAMES[pkg] ?: labelCache.getOrPut(pkg) {
        runCatching {
            val pm = ctx.packageManager
            pm.getApplicationLabel(pm.getApplicationInfo(pkg, 0)).toString()
        }.getOrDefault(pkg)
    }
}

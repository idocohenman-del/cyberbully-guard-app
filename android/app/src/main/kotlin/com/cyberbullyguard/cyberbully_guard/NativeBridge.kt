package com.cyberbullyguard.cyberbully_guard

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodChannel

/** Native -> Dart events. Only booleans/status cross the channel, never message text. */
object NativeBridge {
    @Volatile var channel: MethodChannel? = null
    private val main = Handler(Looper.getMainLooper())

    fun verdict(flagged: Boolean) = post("onVerdict", mapOf("flagged" to flagged))
    fun statusChanged() = post("onStatusChanged", null)
    fun helpResult(sent: Boolean, notified: Int) =
        post("onHelpResult", mapOf("sent" to sent, "notified" to notified))

    private fun post(method: String, args: Any?) {
        if (channel == null) return
        main.post { runCatching { channel?.invokeMethod(method, args) } }
    }
}

/** The app's own notifications on the child's phone. None ever contain message text. */
object Notices {
    private const val CHANNEL_ID = "cbg_status"
    private const val ID_AUTH = 4301
    private const val ID_LISTENER = 4302
    private const val ID_ACCESS = 4303
    private const val ID_HELP = 4304

    fun authExpired(ctx: Context) {
        if (!ProtectionPrefs.takeAuthNotice(ctx)) return
        show(ctx, ID_AUTH, "Protection paused", "Open CyberBully Guard and sign in again.")
    }

    fun clearAuth(ctx: Context) = cancel(ctx, ID_AUTH)

    /** Android stopped the message listener and hasn't restarted it for a while. */
    fun listenerLost(ctx: Context) = show(
        ctx, ID_LISTENER, "Protection needs a restart",
        "Open CyberBully Guard. If that doesn't help, turn notification access off and on again."
    )

    /** Notification access was switched off. */
    fun accessOff(ctx: Context) = show(
        ctx, ID_ACCESS, "Protection is off",
        "Notification access for CyberBully Guard was turned off. Open the app to turn it back on."
    )

    fun clearHealth(ctx: Context) {
        cancel(ctx, ID_LISTENER)
        cancel(ctx, ID_ACCESS)
    }

    /** Result of an "I need help" that was waiting for the internet. */
    fun helpResult(ctx: Context, sent: Boolean, notified: Int) = show(
        ctx, ID_HELP,
        if (sent) "Your guardian has been told" else "Your help request couldn't be sent",
        when {
            sent && notified > 0 -> "Your request for help went through. You did the right thing."
            sent -> "It was saved, but their phone may not get a notification. Call them if you can."
            else -> "Please call your guardian or an adult you trust. You can also call 1201 (ERAN)."
        }
    )

    /** The phone's key was refused: opening the app sends the request with the child's sign-in. */
    fun helpNeedsApp(ctx: Context) = show(
        ctx, ID_HELP, "Open CyberBully Guard to send your help request",
        "Your request is saved. Open the app and it is sent right away. " +
            "If it's urgent, call your guardian or 1201 (ERAN)."
    )

    private fun show(ctx: Context, id: Int, title: String, text: String) {
        if (Build.VERSION.SDK_INT >= 33 &&
            ctx.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) return
        val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            nm.createNotificationChannel(
                NotificationChannel(CHANNEL_ID, "Protection status", NotificationManager.IMPORTANCE_DEFAULT)
                    .apply { description = "Tells you when protection needs attention. Never shows messages." }
            )
        }
        val open = Intent(ctx, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        val pi = PendingIntent.getActivity(
            ctx, id, open, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        @Suppress("DEPRECATION")
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O)
            Notification.Builder(ctx, CHANNEL_ID) else Notification.Builder(ctx)
        val n = builder
            .setSmallIcon(R.drawable.ic_stat_shield)
            .setContentTitle(title)
            .setContentText(text)
            .setStyle(Notification.BigTextStyle().bigText(text))
            .setContentIntent(pi)
            .setAutoCancel(true)
            .setVisibility(Notification.VISIBILITY_PUBLIC) // safe: no personal content
            .build()
        runCatching { nm.notify(id, n) }
    }

    private fun cancel(ctx: Context, id: Int) {
        val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        runCatching { nm.cancel(id) }
    }
}

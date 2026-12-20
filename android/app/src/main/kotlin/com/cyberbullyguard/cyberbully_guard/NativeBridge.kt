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

    private fun post(method: String, args: Any?) {
        if (channel == null) return
        main.post { runCatching { channel?.invokeMethod(method, args) } }
    }
}

/** The app's own notifications on the child's phone. None ever contain message text. */
object Notices {
    private const val CHANNEL_ID = "cbg_status"
    private const val ID_AUTH = 4301

    fun authExpired(ctx: Context) {
        if (!ProtectionPrefs.takeAuthNotice(ctx)) return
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
            ctx, 0, open, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        @Suppress("DEPRECATION")
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O)
            Notification.Builder(ctx, CHANNEL_ID) else Notification.Builder(ctx)
        val n = builder
            .setSmallIcon(android.R.drawable.ic_dialog_info)
            .setContentTitle("Protection paused")
            .setContentText("Open CyberBully Guard and sign in again.")
            .setContentIntent(pi)
            .setAutoCancel(true)
            .setVisibility(Notification.VISIBILITY_PUBLIC) // safe: no personal content
            .build()
        runCatching { nm.notify(ID_AUTH, n) }
    }

    fun clearAuth(ctx: Context) {
        val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.cancel(ID_AUTH)
    }
}

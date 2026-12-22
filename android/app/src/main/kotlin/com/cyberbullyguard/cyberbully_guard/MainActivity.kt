package com.cyberbullyguard.cyberbully_guard

import android.annotation.SuppressLint
import android.content.ComponentName
import android.content.ContentValues
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import android.provider.Settings
import android.service.notification.NotificationListenerService
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private val channelName = "com.cyberbullyguard/notifications"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val mc = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
        NativeBridge.channel = mc

        mc.setMethodCallHandler { call, result ->
            when (call.method) {
                "configure" -> {
                    val base = call.argument<String>("baseUrl")
                    val token = call.argument<String>("token")
                    if (base == null || token == null) { result.success(null); return@setMethodCallHandler }
                    val changed = ProtectionPrefs.configure(
                        this, base, token,
                        call.argument<Boolean>("batchSupported") ?: false,
                        call.argument<Boolean>("heartbeatSupported") ?: false,
                    )
                    call.argument<List<String>>("monitoredApps")?.let {
                        ProtectionPrefs.setMonitoredApps(this, it)
                    }
                    if (changed) Notices.clearAuth(this)
                    Pipeline.ensureScheduled(this)
                    Pipeline.heartbeatIfStale(this)
                    ensureListenerBound()
                    Pipeline.flushNow(this)
                    result.success(null)
                }
                "clearConfig" -> {
                    HelpQueue.clear(this)
                    Pipeline.reset(this)
                    ProtectionPrefs.clear(this)
                    result.success(null)
                }
                "getStatus" -> result.success(
                    mapOf(
                        "notificationAccess" to ProtectionPrefs.notificationAccess(this),
                        "listenerConnected" to ProtectionPrefs.listenerConnected(this),
                        "batteryExempt" to ProtectionPrefs.batteryExempt(this),
                        "configured" to ProtectionPrefs.isConfigured(this),
                        "authExpired" to ProtectionPrefs.authExpired(this),
                        "notLinked" to ProtectionPrefs.notLinked(this),
                        "queued" to MessageQueue.size(),
                        "lastSentAt" to ProtectionPrefs.lastSentAt(this),
                        "lastHeartbeatAt" to ProtectionPrefs.lastHeartbeatAt(this),
                        "listenerLostAt" to ProtectionPrefs.listenerLostAt(this),
                        "helpPending" to HelpQueue.isPending(this),
                        "helpQueuedAt" to HelpQueue.queuedAt(this),
                        "helpNeedsApp" to HelpQueue.needsApp(this),
                        "androidSdk" to Build.VERSION.SDK_INT,
                    )
                )
                "queueHelp" -> result.success(HelpQueue.queue(this, call.argument<String>("note")))
                "pendingHelpNote" -> result.success(HelpQueue.note(this))
                "helpFinished" -> {
                    HelpQueue.finishedByApp(
                        this,
                        call.argument<Boolean>("sent") ?: false,
                        call.argument<Int>("notified") ?: 0,
                    )
                    result.success(null)
                }
                "rebindListener" -> {
                    ListenerWatch.rebind(this) // no notice: the child is looking at the app
                    result.success(null)
                }
                "checkPermission" -> result.success(ProtectionPrefs.notificationAccess(this))
                "openSettings" -> {
                    startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
                    result.success(null)
                }
                // Old Dart versions called this to start the (removed) foreground service.
                "startMonitoring" -> { ensureListenerBound(); result.success(null) }
                "stopMonitoring" -> result.success(null)
                "requestBatteryExemption" -> result.success(requestBatteryExemption())
                "openBatterySettings" -> {
                    runCatching { startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)) }
                    result.success(null)
                }
                "flushNow" -> { Pipeline.flushNow(this); result.success(null) }
                // Night round: small actions without extra Flutter packages.
                "dial" -> {
                    val number = call.argument<String>("number").orEmpty()
                    result.success(number.isNotEmpty() && runCatching {
                        // ACTION_DIAL only fills in the number: no CALL_PHONE permission needed.
                        startActivity(Intent(Intent.ACTION_DIAL, Uri.parse("tel:" + Uri.encode(number))))
                    }.isSuccess)
                }
                "shareText" -> {
                    val text = call.argument<String>("text").orEmpty()
                    val subject = call.argument<String>("subject")
                    result.success(text.isNotEmpty() && runCatching {
                        val send = Intent(Intent.ACTION_SEND).apply {
                            type = "text/plain"
                            putExtra(Intent.EXTRA_TEXT, text)
                            if (subject != null) putExtra(Intent.EXTRA_SUBJECT, subject)
                        }
                        startActivity(Intent.createChooser(send, null))
                    }.isSuccess)
                }
                "saveDownload" -> result.success(
                    saveToDownloads(
                        call.argument<String>("name") ?: "cyberbully-guard-export.json",
                        call.argument<String>("text").orEmpty(),
                        call.argument<String>("mime") ?: "application/json",
                    )
                )
                "openAppDetails" -> result.success(runCatching {
                    startActivity(
                        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))
                    )
                }.isSuccess)
                else -> result.notImplemented()
            }
        }
    }

    override fun onResume() {
        super.onResume()
        // Back in the app (e.g. from a notice): let Dart re-check status and pending help.
        NativeBridge.statusChanged()
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        NativeBridge.channel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    /** MediaStore Downloads (Android 10+): no storage permission needed. */
    private fun saveToDownloads(name: String, text: String, mime: String): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q || text.isEmpty()) return false
        return runCatching {
            val values = ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, name)
                put(MediaStore.MediaColumns.MIME_TYPE, mime)
                put(MediaStore.MediaColumns.IS_PENDING, 1)
            }
            val uri = contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                ?: return@runCatching false
            val out = contentResolver.openOutputStream(uri) ?: return@runCatching false
            out.use { it.write(text.toByteArray(Charsets.UTF_8)) }
            values.clear()
            values.put(MediaStore.MediaColumns.IS_PENDING, 0)
            contentResolver.update(uri, values, null, null)
            true
        }.getOrDefault(false)
    }

    private fun ensureListenerBound() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N && ProtectionPrefs.notificationAccess(this) &&
            !ProtectionPrefs.listenerConnected(this)
        ) {
            runCatching {
                NotificationListenerService.requestRebind(ComponentName(this, NotificationService::class.java))
            }
        }
    }

    @SuppressLint("BatteryLife")
    private fun requestBatteryExemption(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return false
        if (ProtectionPrefs.batteryExempt(this)) return true
        return runCatching {
            startActivity(
                Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.parse("package:$packageName"))
            )
            true
        }.getOrDefault(false)
    }
}

package com.cyberbullyguard.cyberbully_guard

import android.annotation.SuppressLint
import android.content.ComponentName
import android.content.Intent
import android.net.Uri
import android.os.Build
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
                    )
                )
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
                else -> result.notImplemented()
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        NativeBridge.channel = null
        super.cleanUpFlutterEngine(flutterEngine)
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

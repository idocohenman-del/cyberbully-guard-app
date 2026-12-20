package com.cyberbullyguard.cyberbully_guard

import android.content.ComponentName
import android.content.Intent
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private val channel = "com.cyberbullyguard/notifications"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val mc = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channel)
        NotificationService.channel = mc

        mc.setMethodCallHandler { call, result ->
            when (call.method) {
                "checkPermission" -> result.success(isAccessGranted())
                "openSettings" -> {
                    startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
                    result.success(null)
                }
                "startMonitoring" -> {
                    startForegroundService(Intent(this, MonitoringService::class.java))
                    result.success(null)
                }
                "stopMonitoring" -> {
                    stopService(Intent(this, MonitoringService::class.java))
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun isAccessGranted(): Boolean {
        val flat = Settings.Secure.getString(
            contentResolver, "enabled_notification_listeners"
        ) ?: return false
        val cn = ComponentName(this, NotificationService::class.java).flattenToString()
        return flat.contains(cn)
    }
}

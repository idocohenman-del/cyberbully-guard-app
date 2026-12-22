package com.cyberbullyguard.cyberbully_guard

import android.app.job.JobParameters
import android.app.job.JobService
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.service.notification.NotificationListenerService

/** System-scheduled work: network-constrained retries with backoff, and the 6 h heartbeat. */
class ProtectionJobService : JobService() {
    override fun onStartJob(params: JobParameters): Boolean {
        when (params.jobId) {
            Pipeline.JOB_FLUSH -> Pipeline.flushNow(this) { retry -> jobFinished(params, retry) }
            Pipeline.JOB_HEARTBEAT -> {
                ListenerWatch.check(this)
                Pipeline.heartbeat(this) { retry -> jobFinished(params, retry) }
            }
            HelpQueue.JOB_HELP -> HelpQueue.send(this) { retry -> jobFinished(params, retry) }
            else -> return false
        }
        return true // work continues on the pipeline thread
    }

    override fun onStopJob(params: JobParameters): Boolean = true
}

/** After reboot / app update: re-arm jobs and ask Android to rebind the listener. */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED -> {
                if (!ProtectionPrefs.isConfigured(context)) return
                Pipeline.ensureScheduled(context)
                if (HelpQueue.isPending(context)) HelpQueue.send(context, null)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N && ProtectionPrefs.notificationAccess(context)) {
                    runCatching {
                        NotificationListenerService.requestRebind(
                            ComponentName(context, NotificationService::class.java)
                        )
                    }
                }
            }
        }
    }
}

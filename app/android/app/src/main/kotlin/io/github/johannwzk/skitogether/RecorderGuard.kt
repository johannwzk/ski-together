package io.github.johannwzk.skitogether

import android.Manifest.permission.ACCESS_BACKGROUND_LOCATION
import android.app.ActivityManager
import android.app.ActivityManager.RunningAppProcessInfo
import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.PowerManager
import android.os.SystemClock
import com.pravera.flutter_foreground_task.models.ForegroundServiceAction
import com.pravera.flutter_foreground_task.models.ForegroundServiceStatus
import com.pravera.flutter_foreground_task.service.RestartReceiver

/**
 * Brings the recorder back when the system killed the app, or tells the person
 * when Android does not allow that.
 */
object RecorderGuard {
    /** Whether the recorder lives in this process. */
    var recorderRuns = false

    private const val WATCH_EVERY_MS = 10 * 60 * 1000L

    /** To be called before anything else runs in a new process. */
    fun onProcessStart(context: Context) {
        if (!recordingExpected(context) || mayUseLocationInBackground(context)) return
        // Without that permission a restarted location service is not merely
        // refused, it crashes the app, and is then started again and again.
        // The session stays open and continues as soon as the app is opened.
        ForegroundServiceStatus.setData(context, ForegroundServiceAction.API_STOP)
        val me = RunningAppProcessInfo()
        ActivityManager.getMyMemoryState(me)
        if (me.importance != RunningAppProcessInfo.IMPORTANCE_FOREGROUND) tellInterrupted(context)
    }

    /**
     * Looks after the recorder every now and then. The service restarts itself;
     * this is for the times when a battery saver has stopped it for good.
     */
    fun watch(context: Context) {
        context.getSystemService(AlarmManager::class.java).setAndAllowWhileIdle(
            AlarmManager.ELAPSED_REALTIME_WAKEUP,
            SystemClock.elapsedRealtime() + WATCH_EVERY_MS,
            PendingIntent.getBroadcast(
                context, 0, Intent(context, WatchReceiver::class.java),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE),
        )
    }

    class WatchReceiver : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            if (!recordingExpected(context)) return
            watch(context)
            if (recorderRuns) return
            if (mayStartInBackground(context)) {
                RestartReceiver().onReceive(context, intent)
            } else {
                tellInterrupted(context)
            }
        }
    }

    private fun tellInterrupted(context: Context) =
        if (NoticeTexts.get(context, "onlyHelp", "").isEmpty()) Notice.INTERRUPTED.show(context)
        else Notice.INTERRUPTED.show(
            context,
            NoticeTexts.get(context, "helpInterrupted.title", "Call for help interrupted"),
            NoticeTexts.get(context, "helpInterrupted.text", "Your phone stopped the app. Tap here to keep your call going."))

    fun recordingExpected(context: Context) =
        !ForegroundServiceStatus.getData(context).isCorrectlyStopped()

    private fun mayUseLocationInBackground(context: Context) =
        Build.VERSION.SDK_INT < 29 ||
            context.checkSelfPermission(ACCESS_BACKGROUND_LOCATION) == PackageManager.PERMISSION_GRANTED

    fun mayStartInBackground(context: Context) =
        mayUseLocationInBackground(context) && (Build.VERSION.SDK_INT < 31 ||
            context.getSystemService(PowerManager::class.java)
                .isIgnoringBatteryOptimizations(context.packageName))
}

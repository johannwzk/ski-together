package io.github.johannwzk.skitogether

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log
import com.pravera.flutter_foreground_task.models.ForegroundServiceAction
import com.pravera.flutter_foreground_task.models.ForegroundServiceStatus
import com.pravera.flutter_foreground_task.service.ForegroundServiceManager
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

/**
 * Wakes the recorder when the ski time begins. Whether there is something to
 * record then, and when that ends, is decided by the recorder (`ski_times.dart`).
 */
object SkiTimesAlarm {
    private const val FROM = "from"
    private const val TO = "to"
    /** The digits of the chosen weekdays, 1 is Monday. */
    private const val DAYS = "days"
    private const val LAST_DAY = "lastDay"
    /** The day that was skipped or stopped by hand. */
    private const val SKIPPED = "skipped"
    /** How to start the service, as JSON: while no Dart runs, nobody else knows. */
    private const val START = "start"
    /** The day on which the recorder was woken, or did not need to be. */
    private const val WOKEN = "woken"

    private fun kept(context: Context) = context.getSharedPreferences("skiTimes", Context.MODE_PRIVATE)

    /** Null switches the ski times off. */
    fun set(context: Context, times: Map<String, Any>?) {
        kept(context).edit().clear().apply {
            if (times != null) {
                putInt(FROM, times[FROM] as Int)
                putInt(TO, times[TO] as Int)
                for (key in listOf(DAYS, LAST_DAY, SKIPPED)) putString(key, times[key] as String)
                putString(START, times[START] as String)
            }
        }.commit()
        if (times != null) {
            @Suppress("UNCHECKED_CAST")
            NoticeTexts.keep(context, times["texts"] as Map<String, String>)
            // With the app open the screens see to it that recording starts.
            if (isNow(context)) setWoken(context)
        }
        setAlarm(context)
    }

    private fun isNow(context: Context): Boolean {
        val now = System.currentTimeMillis()
        return isDay(context, now) &&
            now >= today(kept(context).getInt(FROM, 0)) && now < today(kept(context).getInt(TO, 0))
    }

    /** Whether recording starts by itself on the day of [time]. */
    private fun isDay(context: Context, time: Long): Boolean {
        val day = dayName(time)
        val sundayFirst = Calendar.getInstance().apply { timeInMillis = time }.get(Calendar.DAY_OF_WEEK)
        val weekday = (sundayFirst + 5) % 7 + 1
        return weekday.toString() in kept(context).getString(DAYS, "")!! &&
            day <= kept(context).getString(LAST_DAY, "")!! && day != kept(context).getString(SKIPPED, "")
    }

    private fun setWoken(context: Context) =
        kept(context).edit().putString(WOKEN, dayName(System.currentTimeMillis())).commit()

    private fun setAlarm(context: Context) {
        val alarms = context.getSystemService(AlarmManager::class.java)
        val alarm = PendingIntent.getBroadcast(
            context, 1, Intent(context, Receiver::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val from = kept(context).getInt(FROM, 0)
        val next = (0..7).map { today(from, daysLater = it) }
            .firstOrNull { it > System.currentTimeMillis() && isDay(context, it) } ?: return alarms.cancel(alarm)
        // Takes the place of the one before, so that there is no moment without one.
        try {
            // Allowed without a permission of its own to an app that is exempt from the
            // battery optimization, and without that the recorder may not start either.
            alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next, alarm)
        } catch (_: SecurityException) {
            alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next, alarm)
        }
    }

    class Receiver : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            if (!kept(context).contains(FROM)) return
            val woken = kept(context).getString(WOKEN, null) == dayName(System.currentTimeMillis())
            if (isNow(context) && !woken) {
                setWoken(context)
                // Someone who started by hand simply goes on.
                if (!RecorderGuard.recordingExpected(context) && !startRecorder(context)) {
                    Notice.SKI_TIME_TAP.show(context, until = today(kept(context).getInt(TO, 0)))
                }
            }
            setAlarm(context)
        }
    }

    private fun startRecorder(context: Context): Boolean {
        if (!RecorderGuard.mayStartInBackground(context)) return false
        try {
            ForegroundServiceManager().start(context, plain(JSONObject(kept(context).getString(START, "")!!)))
            return true
        } catch (e: Exception) {
            Log.w("SkiTimes", "The recorder may not start", e)
            // Else it would be taken for one that was killed.
            ForegroundServiceStatus.setData(context, ForegroundServiceAction.API_STOP)
            return false
        }
    }

    /** The maps and lists that the plugin gets from Dart otherwise. */
    private fun plain(json: Any?): Any? = when (json) {
        is JSONObject -> json.keys().asSequence().associateWith { plain(json.get(it)) }
        is JSONArray -> List(json.length()) { plain(json.get(it)) }
        JSONObject.NULL -> null
        else -> json
    }

    /** Not midnight plus some minutes, which is an hour off when the clocks change. */
    private fun today(minutes: Int, daysLater: Int = 0) = Calendar.getInstance().apply {
        set(get(Calendar.YEAR), get(Calendar.MONTH), get(Calendar.DAY_OF_MONTH) + daysLater,
            minutes / 60, minutes % 60, 0)
        set(Calendar.MILLISECOND, 0)
    }.timeInMillis

    private fun dayName(time: Long) = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date(time))
}

package io.github.johannwzk.skitogether

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel

/**
 * The phone's battery saver. What it does to the GPS is up to the maker of the phone, and
 * there is no exception for an app that records: on some phones the GPS is off for
 * everybody as soon as the screen is.
 */
object BatterySaver {
    /** Opens its page in the phone's settings. */
    val LINK: Uri = Uri.parse("skitogether://batterySaver")

    /** "off", "on", or "stops" when it stops the GPS together with the screen. */
    fun state(context: Context): String {
        val power = context.getSystemService(PowerManager::class.java)
        if (!power.isPowerSaveMode) return "off"
        // Before Android 9 nobody tells, and stopping the GPS was the usual thing.
        if (Build.VERSION.SDK_INT < 28) return "stops"
        return when (power.locationPowerSaveMode) {
            PowerManager.LOCATION_MODE_GPS_DISABLED_WHEN_SCREEN_OFF,
            PowerManager.LOCATION_MODE_ALL_DISABLED_WHEN_SCREEN_OFF,
            PowerManager.LOCATION_MODE_THROTTLE_REQUESTS_WHEN_SCREEN_OFF -> "stops"
            // LOCATION_MODE_FOREGROUND_ONLY, Android's own choice, spares a foreground service.
            else -> "on"
        }
    }

    fun openSettings(activity: Activity): Boolean {
        for (page in listOf(Settings.ACTION_BATTERY_SAVER_SETTINGS, Settings.ACTION_SETTINGS)) {
            try {
                activity.startActivity(Intent(page))
                return true
            } catch (_: ActivityNotFoundException) {
            }
        }
        return false
    }
}

/** Tells the recorder the state of the battery saver, now and whenever it changes. */
class BatterySaverChannel(private val context: Context, messenger: BinaryMessenger) :
    EventChannel.StreamHandler {
    private val channel = EventChannel(messenger, "skitogether/batterySaver")
    private var receiver: BroadcastReceiver? = null

    init {
        channel.setStreamHandler(this)
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        onCancel(null)
        receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) =
                events.success(BatterySaver.state(context))
        }
        context.registerReceiver(receiver, IntentFilter(PowerManager.ACTION_POWER_SAVE_MODE_CHANGED))
        events.success(BatterySaver.state(context))
    }

    override fun onCancel(arguments: Any?) {
        receiver?.let(context::unregisterReceiver)
        receiver = null
    }

    fun dispose() {
        onCancel(null)
        channel.setStreamHandler(null)
    }
}

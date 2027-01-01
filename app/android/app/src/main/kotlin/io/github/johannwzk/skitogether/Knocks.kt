package io.github.johannwzk.skitogether

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.SystemClock
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import kotlin.math.sqrt

/**
 * Tells the recorder of hard knocks, as milliseconds since then. The sensor collects its
 * values for some seconds, so that the processor is not woken for each of them.
 */
class KnockChannel(context: Context, messenger: BinaryMessenger) :
    EventChannel.StreamHandler, SensorEventListener {
    private val channel = EventChannel(messenger, "skitogether/knocks")
    private val sensors = context.getSystemService(SensorManager::class.java)
    private var events: EventChannel.EventSink? = null
    private var hard = HARD
    private var last = 0L

    init {
        channel.setStreamHandler(this)
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        onCancel(null)
        val sensor = sensors.getDefaultSensor(Sensor.TYPE_ACCELEROMETER) ?: return
        this.events = events
        // Some sensors end at four times the gravity.
        hard = minOf(HARD, sensor.maximumRange * 0.9f)
        sensors.registerListener(this, sensor, EVERY_US, COLLECT_US)
    }

    override fun onSensorChanged(event: SensorEvent) {
        val (x, y, z) = event.values
        if (sqrt(x * x + y * y + z * z) < hard) return
        // One fall is many knocks.
        if (event.timestamp - last in 0 until 1_000_000_000) return
        last = event.timestamp
        // A few phones count from another moment.
        val ago = (SystemClock.elapsedRealtimeNanos() - event.timestamp) / 1_000_000
        events?.success(ago.coerceIn(0, COLLECT_US * 2L / 1000).toInt())
    }

    override fun onAccuracyChanged(sensor: Sensor, accuracy: Int) {}

    override fun onCancel(arguments: Any?) {
        sensors.unregisterListener(this)
        events = null
    }

    fun dispose() {
        onCancel(null)
        channel.setStreamHandler(null)
    }

    private companion object {
        /** Five times the gravity: a guess between the bumps of a piste and a hard fall. */
        const val HARD = 5 * SensorManager.GRAVITY_EARTH
        const val EVERY_US = 20_000
        const val COLLECT_US = 5_000_000
    }
}

package io.github.johannwzk.skitogether

import android.content.Context
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.location.LocationRequest
import android.location.OnNmeaMessageListener
import android.location.altitude.AltitudeConverter
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel

/**
 * Sends the fixes of the GPS chip to Dart, once a second and unfiltered, with
 * the height above sea level instead of the raw one above the ellipsoid. Asked
 * for "fused", it sends where Android thinks the phone is, also indoors.
 */
class GpsChannel(private val context: Context, messenger: BinaryMessenger) :
    EventChannel.StreamHandler {
    private val channel = EventChannel(messenger, "skitogether/gps")
    private val main = Handler(Looper.getMainLooper())
    private var listening: Listening? = null

    init {
        channel.setStreamHandler(this)
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        listening?.stop()
        listening = null
        val next = Listening(events, fused = arguments == "fused")
        try {
            next.start()
            listening = next
        } catch (e: Exception) {
            // Permission taken away, or a device without GPS.
            next.stop()
            events.error("gps", e.message, null)
        }
    }

    override fun onCancel(arguments: Any?) {
        listening?.stop()
        listening = null
    }

    fun dispose() {
        onCancel(null)
        channel.setStreamHandler(null)
    }

    private inner class Listening(private val events: EventChannel.EventSink, private val fused: Boolean) :
        LocationListener, OnNmeaMessageListener {
        private val manager = context.getSystemService(LocationManager::class.java)

        // Looking up the sea level reads files, so stay off the main thread.
        private val thread = HandlerThread("gps").apply { start() }
        private val handler = Handler(thread.looper)
        private val converter =
            if (Build.VERSION.SDK_INT >= 34) AltitudeConverter() else null
        private var stopped = false

        // Before Android 14 only the chip's text messages tell the sea level.
        private var geoidHeight: Double? = null
        private var fixesWithoutGeoid = 0

        @Suppress("MissingPermission") // Missing means SecurityException, handled above.
        fun start() {
            if (converter == null) manager.addNmeaListener(this, handler)
            if (Build.VERSION.SDK_INT >= 31) {
                val request = LocationRequest.Builder(if (fused) 2000 else 1000)
                    .setQuality(LocationRequest.QUALITY_HIGH_ACCURACY)
                    .setMinUpdateIntervalMillis(500)
                    .build()
                val provider =
                    if (fused && manager.hasProvider(LocationManager.FUSED_PROVIDER)) LocationManager.FUSED_PROVIDER
                    else LocationManager.GPS_PROVIDER
                manager.requestLocationUpdates(provider, request, { handler.post(it) }, this)
            } else {
                manager.requestLocationUpdates(
                    LocationManager.GPS_PROVIDER, 1000, 0f, this, thread.looper)
            }
        }

        fun stop() {
            stopped = true
            manager.removeUpdates(this)
            manager.removeNmeaListener(this)
            thread.quitSafely()
        }

        override fun onLocationChanged(location: Location) {
            val fix = mapOf(
                "t" to location.time,
                "lat" to location.latitude,
                "lon" to location.longitude,
                "ele" to seaLevelAltitude(location),
                "v" to if (location.hasSpeed()) location.speed.toDouble() else null,
                "acc" to if (location.hasAccuracy()) location.accuracy.toDouble() else null,
            )
            main.post { if (!stopped) events.success(fix) }
        }

        private fun seaLevelAltitude(location: Location): Double? {
            if (!location.hasAltitude()) return null
            if (Build.VERSION.SDK_INT >= 34) {
                if (!location.hasMslAltitude()) {
                    try {
                        converter?.addMslAltitudeToLocation(context, location)
                    } catch (_: Exception) {
                        return null
                    }
                }
                return if (location.hasMslAltitude()) location.mslAltitudeMeters else null
            }
            // Wait a moment for the first message; jumping by 50 m later would
            // look like a climb.
            val geoid = geoidHeight ?: if (++fixesWithoutGeoid <= 10) return null else 0.0
            return location.altitude - geoid
        }

        override fun onNmeaMessage(message: String, timestamp: Long) {
            if (geoidHeight != null || message.length < 6 || message.substring(3, 6) != "GGA") return
            if (fixesWithoutGeoid > 10) return
            geoidHeight = message.split(',').getOrNull(11)?.toDoubleOrNull()
        }

        // Abstract before Android 11, so leaving them out crashes there.
        override fun onProviderEnabled(provider: String) {}
        override fun onProviderDisabled(provider: String) {}

        @Deprecated("Deprecated in Java")
        override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) {}
    }
}

package io.github.johannwzk.skitogether

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * The texts in the language of the app, as Dart sent them last. Kept, because
 * some notices are shown while no Dart runs. The English ones in the code are
 * for the time before the first recording.
 */
object NoticeTexts {
    private fun kept(context: Context) = context.getSharedPreferences("notices", Context.MODE_PRIVATE)

    fun get(context: Context, key: String, english: String) =
        kept(context).getString(key, null) ?: english

    fun keep(context: Context, texts: Map<String, String>) {
        kept(context).edit().apply { texts.forEach { (key, text) -> putString(key, text) } }.apply()
        if (Build.VERSION.SDK_INT < 26) return
        val manager = context.getSystemService(NotificationManager::class.java)
        for (channel in manager.notificationChannels) {
            channel.name = texts["${channel.id}.channel"] ?: continue
            texts["${channel.id}.channelText"]?.let { channel.description = it }
            // For one that exists this changes the name and nothing else.
            manager.createNotificationChannel(channel)
        }
    }
}

/** Notifications besides the one that shows that the recorder runs. */
enum class Notice(
    val id: Int,
    private val title: String,
    private val text: String,
    private val channel: String,
    private val channelName: String,
    private val loud: Boolean,
) {
    INTERRUPTED(7351, "Recording was interrupted", "Your phone stopped the app. Tap to continue your day.",
        "interrupted", "Recording interrupted", true),
    STILL_PAUSED(7352, "Still paused. Continue recording?", "You are on the move again.",
        "paused", "Recording still paused", true),
    SAVED(7353, "Your day was saved", "Recording ended by itself.",
        "saved", "Day saved", false),
    MEET(7354, "Meeting point", "", "meet", "Meeting point", true),
    // Takes the place of the one above, without a sound.
    MEET_CANCELLED(7354, "Meeting point cancelled", "", "meetCancelled", "Meeting point cancelled", false),
    SKI_TIME(7355, "Recording started", "", "skiTime", "Recording started by itself", false),
    // Takes the place of the one above, loud.
    NOT_RECORDING(7355, "Nothing is being recorded", "", "notRecording", "Nothing is being recorded", true),
    SKI_TIME_TAP(7356, "Tap to start recording", "Your phone does not let the app start by itself.",
        "skiTimeTap", "Reminder to start recording", true);

    /** [until] when it is of any use, in milliseconds like the clock. */
    fun show(context: Context, title: String? = null, text: String? = null, until: Long? = null) {
        fun own(key: String, english: String) = NoticeTexts.get(context, "$channel.$key", english)
        val manager = context.getSystemService(NotificationManager::class.java)
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(NotificationChannel(channel, own("channel", channelName),
                if (loud) NotificationManager.IMPORTANCE_HIGH else NotificationManager.IMPORTANCE_LOW)
                .apply { enableVibration(loud) })
            Notification.Builder(context, channel)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
                .setPriority(if (loud) Notification.PRIORITY_HIGH else Notification.PRIORITY_LOW)
                .setDefaults(if (loud) Notification.DEFAULT_ALL else 0)
        }
        val open = Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        when (id) {
            MEET.id -> open.setData(Uri.parse("skitogether://meet"))
            SKI_TIME.id, SKI_TIME_TAP.id -> open.setData(Uri.parse("skitogether://day"))
        }
        if (until != null && Build.VERSION.SDK_INT >= 26) {
            builder.setTimeoutAfter(until - System.currentTimeMillis())
        }
        builder.setSmallIcon(R.drawable.ic_recording)
            .setContentTitle(title ?: own("title", this.title))
            .setContentText(text ?: own("text", this.text))
            .setShowWhen(true)
            .setContentIntent(PendingIntent.getActivity(
                context, 0, open, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
            .setAutoCancel(true)
            // Otherwise Android may bundle it with the recorder's own one, and a tap
            // on the bundle only opens the app.
            .setGroup(channel)
        if (this == STILL_PAUSED) {
            val resume = PendingIntent.getBroadcast(
                context, id, Intent(context, ContinueReceiver::class.java),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            @Suppress("DEPRECATION") // The other constructor wants an Icon object, for no gain.
            builder.addAction(Notification.Action.Builder(
                0, NoticeTexts.get(context, "continue", "Continue"), resume).build())
        }
        manager.notify(id, builder.build())
    }

    fun clear(context: Context) =
        context.getSystemService(NotificationManager::class.java).cancel(id)
}

/** Lets the recorder show notices, and tells it when "Continue" was pressed. */
class NoticeChannel(private val context: Context, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "skitogether/notices")

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "texts" -> NoticeTexts.keep(context, call.arguments<Map<String, String>>()!!)
                "stillPaused" -> Notice.STILL_PAUSED.show(context)
                "saved" -> Notice.SAVED.show(context)
                "meet", "meetCancelled" ->
                    (if (call.method == "meet") Notice.MEET else Notice.MEET_CANCELLED)
                        .show(context, call.argument<String>("title"), call.argument<String>("text"))
                "skiTime" -> Notice.SKI_TIME.show(context, text = call.argument<String>("text"))
                "notRecording" ->
                    Notice.NOT_RECORDING.show(context, call.argument<String>("title"), call.argument<String>("text"))
                "clearSkiTime" -> Notice.SKI_TIME.clear(context)
                "clearMeet" -> Notice.MEET.clear(context)
                "clearPaused" -> Notice.STILL_PAUSED.clear(context)
                else -> return@setMethodCallHandler result.notImplemented()
            }
            result.success(null)
        }
        current = this
    }

    fun sendContinue() = channel.invokeMethod("continue", null)

    fun dispose() {
        channel.setMethodCallHandler(null)
        if (current === this) current = null
    }

    companion object {
        /** The one of the running recorder. */
        var current: NoticeChannel? = null
            private set
    }
}

class ContinueReceiver : BroadcastReceiver() {
    // Without a recorder the notice stays; tapping it opens the app.
    override fun onReceive(context: Context, intent: Intent) {
        NoticeChannel.current?.sendContinue()
    }
}

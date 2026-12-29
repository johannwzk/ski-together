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

/** Notifications besides the one that shows that the recorder runs. */
enum class Notice(
    val id: Int,
    val title: String,
    val text: String,
    private val channel: String,
    private val channelName: String,
    private val loud: Boolean,
) {
    INTERRUPTED(7351, "Recording was interrupted", "Android stopped the app. Tap to continue your day.",
        "interrupted", "Recording interrupted", true),
    STILL_PAUSED(7352, "Still paused. Continue recording?", "You are on the move again.",
        "paused", "Recording still paused", true),
    SAVED(7353, "Your day was saved", "Recording ended by itself.",
        "saved", "Day saved", false),
    MEET(7354, "Meeting point", "", "meet", "Meeting point", true),
    // Takes the place of the one above, without a sound.
    MEET_CANCELLED(7354, "Meeting point cancelled", "", "meetCancelled", "Meeting point cancelled", false);

    fun show(context: Context, title: String = this.title, text: String = this.text) {
        val manager = context.getSystemService(NotificationManager::class.java)
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(NotificationChannel(channel, channelName,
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
        if (id == MEET.id) open.setData(Uri.parse("skitogether://meet"))
        builder.setSmallIcon(R.drawable.ic_recording)
            .setContentTitle(title)
            .setContentText(text)
            .setShowWhen(true)
            .setContentIntent(PendingIntent.getActivity(
                context, 0, open, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
            .setAutoCancel(true)
        if (this == STILL_PAUSED) {
            val resume = PendingIntent.getBroadcast(
                context, id, Intent(context, ContinueReceiver::class.java),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            @Suppress("DEPRECATION") // The other constructor wants an Icon object, for no gain.
            builder.addAction(Notification.Action.Builder(0, "Continue", resume).build())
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
                "stillPaused" -> Notice.STILL_PAUSED.show(context)
                "saved" -> Notice.SAVED.show(context)
                "meet", "meetCancelled" ->
                    (if (call.method == "meet") Notice.MEET else Notice.MEET_CANCELLED)
                        .show(context, call.argument("title")!!, call.argument("text")!!)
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

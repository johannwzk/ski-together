package io.github.johannwzk.skitogether

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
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

    /** Whether the recorder runs, or ran last, only for my call for help. */
    fun onlyHelp(context: Context) = get(context, "help", "") == "only"

    /** Whether my call for help is out, also during a recording. */
    fun helpIsOut(context: Context) = onlyHelp(context) || get(context, "help", "") == "also"

    fun keep(context: Context, texts: Map<String, String>) {
        kept(context).edit().apply { texts.forEach { (key, text) -> putString(key, text) } }.apply()
        if (Build.VERSION.SDK_INT < 26) return
        val manager = context.getSystemService(NotificationManager::class.java)
        // Up to 0.3.0, not seen on the lock screen. A recording from before the update
        // still uses it.
        if (manager.activeNotifications.none { it.notification.channelId == "recording" }) {
            runCatching { manager.deleteNotificationChannel("recording") }
        }
        for (channel in manager.notificationChannels) {
            channel.name = texts["${channel.id}.channel"] ?: continue
            texts["${channel.id}.channelText"]?.let { channel.description = it }
            // For one that exists this changes the name and nothing else.
            manager.createNotificationChannel(channel)
        }
    }
}

val HELP_LINK: Uri = Uri.parse("skitogether://help")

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
        "skiTimeTap", "Reminder to start recording", true),
    // One for each member, told apart by its tag.
    MESSAGE(7357, "Message from the group", "", "message", "Messages from the group", true),
    HELP(7358, "Call for help", "", "help", "Calls for help", true),
    HELP_OVER(7358, "Call for help is over", "", "helpOver", "Call for help is over", false),
    // About my own call.
    HELP_LOST(7359, "Your friends no longer see your call for help", "", "help", "Calls for help", true),
    BATTERY_SAVER(7360, "Battery saver is on", "With the screen off, nothing is recorded. Tap to switch it off.",
        "batterySaver", "Battery saver", true);

    /**
     * [until] when it is of any use, [member] who it comes from, [at] when they said it;
     * times in milliseconds like the clock.
     */
    fun show(
        context: Context, title: String? = null, text: String? = null,
        until: Long? = null, member: String? = null, at: Long? = null,
    ) {
        fun own(key: String, english: String) = NoticeTexts.get(context, "$channel.$key", english)
        val manager = context.getSystemService(NotificationManager::class.java)
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(NotificationChannel(channel, own("channel", channelName),
                if (loud) NotificationManager.IMPORTANCE_HIGH else NotificationManager.IMPORTANCE_LOW)
                .apply {
                    enableVibration(loud)
                    if (channel == HELP.channel) {
                        // Heard through a helmet, and with the ringer off.
                        vibrationPattern = LONG_VIBRATION
                        setSound(RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM),
                            AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).build())
                    }
                })
            Notification.Builder(context, channel)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
                .setPriority(if (loud) Notification.PRIORITY_HIGH else Notification.PRIORITY_LOW)
                .setDefaults(if (loud) Notification.DEFAULT_ALL else 0)
        }
        val open = Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        when (id) {
            INTERRUPTED.id -> if (NoticeTexts.helpIsOut(context)) open.setData(HELP_LINK)
            HELP_LOST.id -> open.setData(HELP_LINK)
            MEET.id -> open.setData(Uri.parse("skitogether://meet"))
            BATTERY_SAVER.id -> open.setData(BatterySaver.LINK)
            SKI_TIME.id, SKI_TIME_TAP.id -> open.setData(Uri.parse("skitogether://day"))
        }
        if (until != null && Build.VERSION.SDK_INT >= 26) {
            builder.setTimeoutAfter(until - System.currentTimeMillis())
        }
        if (member != null) {
            open.setData(Uri.parse("skitogether://member").buildUpon().appendPath(member).build())
        }
        if (channel == HELP.channel) builder.setCategory(Notification.CATEGORY_ALARM)
        if (at != null) builder.setWhen(at)
        val shownText = text ?: own("text", this.text)
        // Otherwise a longer text stays cut when the notice is pulled down.
        if (channel == HELP.channel || this == MEET || this == BATTERY_SAVER) {
            builder.setStyle(Notification.BigTextStyle().bigText(shownText))
        }
        builder.setSmallIcon(R.drawable.ic_recording)
            .setContentTitle(title ?: own("title", this.title))
            .setContentText(shownText)
            .setShowWhen(true)
            .setContentIntent(PendingIntent.getActivity(
                context, 0, open, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
            .setAutoCancel(true)
            // Otherwise Android may bundle it with the recorder's own one, and a tap
            // on the bundle only opens the app.
            .setGroup(if (this == HELP_LOST) name else channel)
        if (this == STILL_PAUSED) {
            val resume = PendingIntent.getBroadcast(
                context, id, Intent(context, ContinueReceiver::class.java),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            @Suppress("DEPRECATION") // The other constructor wants an Icon object, for no gain.
            builder.addAction(Notification.Action.Builder(
                0, NoticeTexts.get(context, "continue", "Continue"), resume).build())
        }
        clearBundle(manager, member)
        manager.notify(member, id, builder.build())
        // Android bundles the notices of several friends, and from 16 on also this one
        // with the recorder's, and a tap on its own bundle only opens the app. This one
        // leads to the friend heard last, and with a single notice in it nobody sees it.
        if (loud && Build.VERSION.SDK_INT >= 26) {
            manager.notify(BUNDLE, id, builder.setGroupSummary(true)
                .setGroupAlertBehavior(Notification.GROUP_ALERT_CHILDREN).build())
        }
    }

    fun clear(context: Context, member: String? = null) {
        val manager = context.getSystemService(NotificationManager::class.java)
        clearBundle(manager, member)
        manager.cancel(member, id)
    }

    /** A bundle without [member] that holds nobody else would stay as a notice of its own. */
    private fun clearBundle(manager: NotificationManager, member: String?) {
        val shown = manager.activeNotifications.filter { it.id == id }
        val bundle = shown.find { it.tag == BUNDLE } ?: return
        val others = shown.any {
            it.tag != BUNDLE && it.tag != member && it.notification.group == bundle.notification.group
        }
        if (!others) manager.cancel(BUNDLE, id)
    }

    private companion object {
        const val BUNDLE = "bundle"
        val LONG_VIBRATION = longArrayOf(0, 1000, 500, 1000, 500, 1000)
    }
}

/**
 * Lets Dart show notices. The one of the [recorder] also tells it when "Continue"
 * was pressed.
 */
class NoticeChannel(private val context: Context, messenger: BinaryMessenger, recorder: Boolean) {
    private val channel = MethodChannel(messenger, "skitogether/notices")

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "texts" -> NoticeTexts.keep(context, call.arguments<Map<String, String>>()!!)
                "stillPaused" -> Notice.STILL_PAUSED.show(context)
                "saved" -> Notice.SAVED.show(context)
                "group" -> groupNotice(call).show(context, call.argument("title"), call.argument("text"),
                    member = call.argument("member"), at = call.argument("at"))
                "clearGroup" -> groupNotice(call).clear(context, call.argument("member"))
                "skiTime" -> Notice.SKI_TIME.show(context, text = call.argument<String>("text"))
                "notRecording" ->
                    Notice.NOT_RECORDING.show(context, call.argument<String>("title"), call.argument<String>("text"))
                "clearSkiTime" -> Notice.SKI_TIME.clear(context)
                "clearPaused" -> Notice.STILL_PAUSED.clear(context)
                "batterySaver" -> Notice.BATTERY_SAVER.show(context)
                "clearBatterySaver" -> Notice.BATTERY_SAVER.clear(context)
                else -> return@setMethodCallHandler result.notImplemented()
            }
            result.success(null)
        }
        if (recorder) current = this
    }

    private fun groupNotice(call: MethodCall) = when (val kind = call.argument<String>("kind")) {
        "meet" -> Notice.MEET
        "meetCancelled" -> Notice.MEET_CANCELLED
        "message" -> Notice.MESSAGE
        "help" -> Notice.HELP
        "helpOver" -> Notice.HELP_OVER
        "helpLost" -> Notice.HELP_LOST
        else -> error("no notice for $kind")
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

package io.github.johannwzk.skitogether

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var pdfTiles: PdfTiles? = null
    private var gps: GpsChannel? = null
    private var isShown = false

    /** The link that opened the app, until the screens have it. */
    private var newLink: Uri? = null

    /**
     * Android may create this screen again at any time, and hands over the very first
     * intent once more: its link was answered long ago, and later ones are missing.
     */
    override fun onCreate(savedInstanceState: Bundle?) {
        if (savedInstanceState == null) lead(intent)
        else intent.data = savedInstanceState.getString(NEW_LINK)?.let(Uri::parse)
        newLink = intent.data
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        lead(intent)
        if (!isShown) intent.data?.let { newLink = it }
        super.onNewIntent(intent)
    }

    /** The screens ask for links before they draw anything, and keep an invite themselves. */
    override fun onFlutterUiDisplayed() {
        super.onFlutterUiDisplayed()
        isShown = true
        newLink = null
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        newLink?.let { outState.putString(NEW_LINK, it.toString()) }
    }

    /**
     * The notice of the recorder is the one of flutter_foreground_task, whose tap only
     * opens the app. While it is about my call for help, it leads there. The one about the
     * battery saver leads to the phone's settings, with the app behind them.
     */
    private fun lead(intent: Intent) {
        if (intent.getStringExtra("intentData") == "onNotificationPressed" && NoticeTexts.onlyHelp(this)) {
            intent.data = HELP_LINK
        }
        if (intent.data == BatterySaver.LINK) {
            intent.data = null
            // Opened again from the list of apps, it is not the notice that was tapped.
            if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY == 0) {
                BatterySaver.openSettings(this)
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        NoticeChannel(applicationContext, messenger, recorder = false)
        pdfTiles = PdfTiles(applicationContext, messenger)
        gps = GpsChannel(applicationContext, messenger)
        LanguageChannel(applicationContext, messenger)
        MethodChannel(messenger, "skitogether/settings").setMethodCallHandler { call, result ->
            when (call.method) {
                "notifications" -> result.success(openNotificationSettings())
                "batterySaver" -> result.success(BatterySaver.openSettings(this))
                "batterySaverState" -> result.success(BatterySaver.state(this))
                else -> result.notImplemented()
            }
        }
        MethodChannel(messenger, "skitogether/skiTimes").setMethodCallHandler { call, result ->
            if (call.method != "set") return@setMethodCallHandler result.notImplemented()
            SkiTimesAlarm.set(applicationContext, call.arguments<Map<String, Any>>())
            result.success(null)
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        pdfTiles?.dispose()
        gps?.dispose()
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onResume() {
        super.onResume()
        // Being open is enough: the recorder continues, or starts, by itself.
        Notice.INTERRUPTED.clear(this)
        Notice.SKI_TIME_TAP.clear(this)
    }

    private fun openNotificationSettings() = try {
        startActivity(
            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
        )
        true
    } catch (_: ActivityNotFoundException) {
        false
    }

    private companion object {
        const val NEW_LINK = "newLink"
    }
}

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

    override fun onCreate(savedInstanceState: Bundle?) {
        leadToHelp(intent)
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        leadToHelp(intent)
        super.onNewIntent(intent)
    }

    /**
     * The notice of the recorder is the one of flutter_foreground_task, whose tap only
     * opens the app. While it is about my call for help, it leads there.
     */
    private fun leadToHelp(intent: Intent) {
        if (intent.getStringExtra("intentData") == "onNotificationPressed" && NoticeTexts.onlyHelp(this)) {
            intent.data = HELP_LINK
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        NoticeChannel(applicationContext, messenger, recorder = false)
        pdfTiles = PdfTiles(applicationContext, messenger)
        gps = GpsChannel(applicationContext, messenger)
        MethodChannel(messenger, "skitogether/settings").setMethodCallHandler { call, result ->
            if (call.method == "notifications") result.success(openNotificationSettings())
            else result.notImplemented()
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
}

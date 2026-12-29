package io.github.johannwzk.skitogether

import android.content.ActivityNotFoundException
import android.content.Intent
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "skitogether/settings")
            .setMethodCallHandler { call, result ->
                if (call.method == "notifications") result.success(openNotificationSettings())
                else result.notImplemented()
            }
    }

    override fun onResume() {
        super.onResume()
        // Being open is enough: the recorder continues by itself.
        Notice.INTERRUPTED.clear(this)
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

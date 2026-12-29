package io.github.johannwzk.skitogether

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "skitogether/skiTimes")
            .setMethodCallHandler { call, result ->
                if (call.method != "set") return@setMethodCallHandler result.notImplemented()
                SkiTimesAlarm.set(applicationContext, call.arguments<Map<String, Any>>())
                result.success(null)
            }
    }

    override fun onResume() {
        super.onResume()
        // Being open is enough: the recorder continues, or starts, by itself.
        Notice.INTERRUPTED.clear(this)
        Notice.SKI_TIME_TAP.clear(this)
    }
}

package io.github.johannwzk.skitogether

import android.app.Application
import com.pravera.flutter_foreground_task.FlutterForegroundTaskLifecycleListener
import com.pravera.flutter_foreground_task.FlutterForegroundTaskPlugin
import com.pravera.flutter_foreground_task.FlutterForegroundTaskStarter
import io.flutter.embedding.engine.FlutterEngine

class SkiApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        // Here and not in the activity, because Android may start the recorder
        // again without any screen.
        FlutterForegroundTaskPlugin.addTaskLifecycleListener(RecorderEngine())
        RecorderGuard.onProcessStart(this)
    }

    private inner class RecorderEngine : FlutterForegroundTaskLifecycleListener {
        private var gps: GpsChannel? = null

        override fun onEngineCreate(flutterEngine: FlutterEngine?) {
            gps?.dispose()
            gps = flutterEngine?.let { GpsChannel(this@SkiApplication, it.dartExecutor.binaryMessenger) }
            RecorderGuard.recorderRuns = true
            RecorderGuard.watch(this@SkiApplication)
        }

        override fun onEngineWillDestroy() {
            gps?.dispose()
            gps = null
            RecorderGuard.recorderRuns = false
        }

        override fun onTaskStart(starter: FlutterForegroundTaskStarter) {}
        override fun onTaskRepeatEvent() {}
        override fun onTaskDestroy() {}
    }
}

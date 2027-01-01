package io.github.johannwzk.skitogether

import android.app.Application
import com.pravera.flutter_foreground_task.FlutterForegroundTaskLifecycleListener
import com.pravera.flutter_foreground_task.FlutterForegroundTaskPlugin
import com.pravera.flutter_foreground_task.FlutterForegroundTaskStarter
import io.flutter.embedding.engine.FlutterEngine
import java.io.File

class SkiApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        // The process of PdfService has nothing to do with recording.
        if (File("/proc/self/cmdline").readText().trimEnd('\u0000').endsWith(":pdf")) return
        // Here and not in the activity, because Android may start the recorder
        // again without any screen.
        FlutterForegroundTaskPlugin.addTaskLifecycleListener(RecorderEngine())
        RecorderGuard.onProcessStart(this)
    }

    private inner class RecorderEngine : FlutterForegroundTaskLifecycleListener {
        private var gps: GpsChannel? = null
        private var notices: NoticeChannel? = null
        private var saver: BatterySaverChannel? = null
        private var knocks: KnockChannel? = null

        override fun onEngineCreate(flutterEngine: FlutterEngine?) {
            onEngineWillDestroy()
            flutterEngine?.dartExecutor?.binaryMessenger?.let {
                gps = GpsChannel(this@SkiApplication, it)
                notices = NoticeChannel(this@SkiApplication, it, recorder = true)
                saver = BatterySaverChannel(this@SkiApplication, it)
                knocks = KnockChannel(this@SkiApplication, it)
            }
            Notice.SKI_TIME_TAP.clear(this@SkiApplication)
            RecorderGuard.recorderRuns = true
            RecorderGuard.watch(this@SkiApplication)
        }

        override fun onEngineWillDestroy() {
            gps?.dispose()
            gps = null
            notices?.dispose()
            notices = null
            saver?.dispose()
            saver = null
            knocks?.dispose()
            knocks = null
            RecorderGuard.recorderRuns = false
        }

        override fun onTaskStart(starter: FlutterForegroundTaskStarter) {}
        override fun onTaskRepeatEvent() {}
        override fun onTaskDestroy() {}
    }
}

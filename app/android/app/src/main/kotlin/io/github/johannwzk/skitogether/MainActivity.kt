package io.github.johannwzk.skitogether

import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onResume() {
        super.onResume()
        // Being open is enough: the recorder continues by itself.
        RecorderGuard.clearInterrupted(this)
    }
}

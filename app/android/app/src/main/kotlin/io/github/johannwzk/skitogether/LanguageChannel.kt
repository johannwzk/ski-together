package io.github.johannwzk.skitogether

import android.app.LocaleManager
import android.content.Context
import android.os.Build
import android.os.LocaleList
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** The language of this app in Android's own settings, which know one since Android 13. */
class LanguageChannel(context: Context, messenger: BinaryMessenger) {
    init {
        MethodChannel(messenger, "skitogether/language").setMethodCallHandler { call, result ->
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return@setMethodCallHandler result.success(null)
            val android = context.getSystemService(LocaleManager::class.java)
            when (call.method) {
                "get" -> result.success(android.applicationLocales.run { if (isEmpty) "" else get(0).language })
                "set" -> {
                    // Empty is "as on the phone" here and there.
                    android.applicationLocales = LocaleList.forLanguageTags(call.arguments<String>())
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }
}

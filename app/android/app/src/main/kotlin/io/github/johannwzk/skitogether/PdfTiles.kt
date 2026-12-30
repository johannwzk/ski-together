package io.github.johannwzk.skitogether

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection
import android.os.Bundle
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.Message
import android.os.Messenger
import android.os.RemoteException
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** The app's side of [PdfService]: one piste map at a time. */
class PdfTiles(private val context: Context, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "skitogether/pdf")
    private var job: Job? = null

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "render" -> {
                    job?.fail("cancelled")
                    job = Job(call, result).also { it.start() }
                }
                "cancel" -> {
                    job?.fail("cancelled")
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        job?.fail("cancelled")
    }

    private inner class Job(call: MethodCall, private val result: MethodChannel.Result) :
        ServiceConnection {
        private val order = Bundle().apply {
            putString("pdf", call.argument<String>("pdf"))
            putInt("page", call.argument<Int>("page")!!)
            putDoubleArray("crop", call.argument<List<Double>>("crop")!!.toDoubleArray())
            putInt("width", call.argument<Int>("width")!!)
            putInt("levels", call.argument<Int>("levels")!!)
            putString("into", call.argument<String>("into"))
        }
        private var ended = false

        private val answers = Messenger(Handler(Looper.getMainLooper()) { message ->
            val data = message.data
            if (!ended) when (message.what) {
                PdfService.PROGRESS -> channel.invokeMethod("progress", data.getDouble("share"))
                PdfService.DONE -> end {
                    result.success(mapOf("width" to data.getInt("width"), "height" to data.getInt("height")))
                }
                PdfService.FAILED -> fail(data.getString("problem")!!, data.getString("text"))
            }
            true
        })

        fun start() {
            val service = Intent(context, PdfService::class.java)
            if (!context.bindService(service, this, Context.BIND_AUTO_CREATE)) fail("unreadable", "no service")
        }

        fun fail(problem: String, text: String? = null) = end { result.error(problem, text, null) }

        private fun end(answer: () -> Unit) {
            if (ended) return
            ended = true
            job = null
            // Also stops what is still being drawn.
            context.unbindService(this)
            answer()
        }

        override fun onServiceConnected(name: ComponentName, service: IBinder) {
            if (ended) return
            try {
                Messenger(service).send(Message.obtain().also { it.data = order; it.replyTo = answers })
            } catch (_: RemoteException) {
                // onServiceDisconnected follows.
            }
        }

        /** Its process has ended: mostly too little memory. */
        override fun onServiceDisconnected(name: ComponentName) = fail("unreadable", "the process ended")

        override fun onBindingDied(name: ComponentName) = fail("unreadable", "the binding died")
    }
}

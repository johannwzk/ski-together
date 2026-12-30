package io.github.johannwzk.skitogether

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.pdf.PdfRenderer
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.util.concurrent.Executors
import kotlin.math.ceil
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * Turns one page of a PDF into square pictures, as whole it would not fit into the memory.
 * Level 0 has the full size, each further one half of the one before. A picture is at
 * `level/x_y.jpg`.
 */
class PdfTiles(messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "skitogether/pdf")
    private val main = Handler(Looper.getMainLooper())
    private val worker = Executors.newSingleThreadExecutor()

    @Volatile
    private var cancelled = false

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "render" -> {
                    cancelled = false
                    worker.execute { answer(call, result) }
                }
                "cancel" -> {
                    cancelled = true
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    fun dispose() {
        cancelled = true
        channel.setMethodCallHandler(null)
        worker.shutdown()
    }

    private fun answer(call: MethodCall, result: MethodChannel.Result) {
        val into = File(call.argument<String>("into")!!)
        val size = try {
            render(
                File(call.argument<String>("pdf")!!),
                call.argument<Int>("page")!!,
                call.argument<List<Double>>("crop")!!,
                call.argument<Int>("width")!!,
                call.argument<Int>("levels")!!,
                into,
            )
        } catch (e: Throwable) {
            // Also OutOfMemoryError: a strange file must not end the recording.
            val code = when {
                cancelled -> "cancelled"
                into.usableSpace < 5_000_000 -> "full"
                else -> "unreadable"
            }
            main.post { result.error(code, e.toString(), null) }
            return
        }
        main.post { result.success(size) }
    }

    private fun render(
        pdf: File, pageNumber: Int, crop: List<Double>, width: Int, levels: Int, into: File,
    ): Map<String, Int> {
        ParcelFileDescriptor.open(pdf, ParcelFileDescriptor.MODE_READ_ONLY).use { file ->
            PdfRenderer(file).use { renderer ->
                renderer.openPage(min(pageNumber, renderer.pageCount) - 1).use { page ->
                    val (left, top, right, bottom) = crop
                    val scale = width / ((right - left) * page.width)
                    val height = (scale * (bottom - top) * page.height).roundToInt()
                    val toPicture = Matrix().apply {
                        setScale(scale.toFloat(), scale.toFloat())
                        postTranslate(
                            (-left * page.width * scale).toFloat(),
                            (-top * page.height * scale).toFloat(),
                        )
                    }
                    Blocks(page, toPicture, width, height, levels, into).render()
                    return mapOf("width" to width, "height" to height)
                }
            }
        }
    }

    private inner class Blocks(
        private val page: PdfRenderer.Page,
        private val toPicture: Matrix,
        private val width: Int,
        private val height: Int,
        private val levels: Int,
        private val into: File,
    ) {
        // What is drawn at once: a single tile of the smallest level.
        private val block = TILE shl (levels - 1)
        private val columns = ceil(width / block.toDouble()).toInt()
        private val rows = ceil(height / block.toDouble()).toInt()

        fun render() {
            val full = Bitmap.createBitmap(block, block, Bitmap.Config.ARGB_8888)
            try {
                for (y in 0 until rows) for (x in 0 until columns) {
                    if (cancelled) throw IOException("cancelled")
                    full.eraseColor(Color.WHITE)
                    val matrix = Matrix(toPicture)
                    matrix.postTranslate(-(x * block).toFloat(), -(y * block).toFloat())
                    val part = Rect(0, 0, min(block, width - x * block), min(block, height - y * block))
                    page.render(full, part, matrix, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                    save(full, x, y)
                    val share = (y * columns + x + 1) / (rows * columns).toDouble()
                    main.post { channel.invokeMethod("progress", share) }
                }
            } finally {
                full.recycle()
            }
        }

        private fun save(full: Bitmap, x: Int, y: Int) {
            var picture = full
            for (level in 0 until levels) {
                val count = 1 shl (levels - 1 - level)
                for (ty in 0 until count) for (tx in 0 until count) {
                    save(picture, tx, ty, level, x * count + tx, y * count + ty)
                }
                if (level == levels - 1) break
                val half = half(picture)
                if (picture !== full) picture.recycle()
                picture = half
            }
            if (picture !== full) picture.recycle()
        }

        private fun half(picture: Bitmap): Bitmap {
            val size = picture.width / 2
            val half = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
            Canvas(half).drawBitmap(
                picture, null, Rect(0, 0, size, size), Paint(Paint.FILTER_BITMAP_FLAG))
            return half
        }

        private fun save(from: Bitmap, tx: Int, ty: Int, level: Int, x: Int, y: Int) {
            // Nothing of the picture is there any more.
            if ((x * TILE shl level) >= width || (y * TILE shl level) >= height) return
            val tile = Bitmap.createBitmap(TILE, TILE, Bitmap.Config.ARGB_8888)
            try {
                Canvas(tile).drawBitmap(from, -(tx * TILE).toFloat(), -(ty * TILE).toFloat(), null)
                val file = File(into, "$level/${x}_$y.jpg")
                file.parentFile!!.mkdirs()
                file.outputStream().use {
                    if (!tile.compress(Bitmap.CompressFormat.JPEG, 88, it)) throw IOException("$file")
                }
            } finally {
                tile.recycle()
            }
        }
    }

    private companion object {
        const val TILE = 512
    }
}

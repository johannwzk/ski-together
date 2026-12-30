package io.github.johannwzk.skitogether

import android.app.Service
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.pdf.PdfRenderer
import android.os.Bundle
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.Message
import android.os.Messenger
import android.os.ParcelFileDescriptor
import android.os.Process
import android.os.RemoteException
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
 *
 * In a process of its own: Android's PDF reader ends the process when a file needs too much
 * memory, and that must not be the one that records.
 */
class PdfService : Service() {
    private val worker = Executors.newSingleThreadExecutor()

    @Volatile
    private var cancelled = false

    private val inbox = Messenger(Handler(Looper.getMainLooper()) { message ->
        val (job, to) = message.data to message.replyTo
        worker.execute { answer(job, to) }
        true
    })

    override fun onBind(intent: Intent): IBinder = inbox.binder

    override fun onUnbind(intent: Intent): Boolean {
        cancelled = true
        return false
    }

    override fun onDestroy() {
        // Gives its memory back at once. Nothing else lives here.
        Process.killProcess(Process.myPid())
    }

    private fun answer(job: Bundle, to: Messenger) {
        val into = File(job.getString("into")!!)
        val answer = try {
            render(
                File(job.getString("pdf")!!),
                job.getInt("page"),
                job.getDoubleArray("crop")!!,
                job.getInt("width"),
                job.getInt("levels"),
                into,
            ) { share -> to.tell(PROGRESS, Bundle().apply { putDouble("share", share) }) }
        } catch (e: Throwable) {
            // Also OutOfMemoryError.
            val problem = if (into.usableSpace < 5_000_000) "full" else "unreadable"
            return to.tell(FAILED, Bundle().apply {
                putString("problem", problem)
                putString("text", "$e")
            })
        }
        to.tell(DONE, answer)
    }

    private fun Messenger.tell(what: Int, data: Bundle) {
        try {
            send(Message.obtain(null, what).also { it.data = data })
        } catch (_: RemoteException) {
            cancelled = true // Nobody waits any more.
        }
    }

    private fun render(
        pdf: File, pageNumber: Int, crop: DoubleArray, width: Int, levels: Int, into: File,
        onProgress: (Double) -> Unit,
    ): Bundle {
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
                    Blocks(page, toPicture, width, height, levels, into).render(onProgress)
                    return Bundle().apply {
                        putInt("width", width)
                        putInt("height", height)
                    }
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

        fun render(onProgress: (Double) -> Unit) {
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
                    onProgress((y * columns + x + 1) / (rows * columns).toDouble())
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
                // Not `into` itself: it is gone when nobody waits any more.
                file.parentFile!!.mkdir()
                file.outputStream().use {
                    if (!tile.compress(Bitmap.CompressFormat.JPEG, 88, it)) throw IOException("$file")
                }
            } finally {
                tile.recycle()
            }
        }
    }

    companion object {
        const val PROGRESS = 1
        const val DONE = 2
        const val FAILED = 3
        private const val TILE = 512
    }
}

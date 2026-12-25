package com.example.together

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BitmapShader
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Shader
import android.os.Build
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import java.io.File
import java.nio.ByteBuffer
import java.util.Calendar
import java.util.GregorianCalendar
import java.util.TimeZone

/**
 * The home screen widget: how many days together, over the latest memory.
 *
 * The app leaves the day and the picture here, see `home_widget.dart`. The
 * widget itself never uses the network. It counts on by itself after midnight.
 */
class CoupleWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) =
        draw(context, ids)

    override fun onAppWidgetOptionsChanged(
        context: Context,
        manager: AppWidgetManager,
        id: Int,
        options: Bundle,
    ) = draw(context, intArrayOf(id))

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        when (intent.action) {
            NEW_DAY, Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED ->
                draw(context, ids(context))
        }
    }

    /** The last one was taken off the home screen. */
    override fun onDisabled(context: Context) {
        context.getSystemService(AlarmManager::class.java).cancel(newDay(context))
        savePhoto(context, null, null)
    }

    companion object {
        private const val NEW_DAY = "com.example.together.NEW_DAY"
        private const val SINCE = "since"
        private const val DAY = "day"
        private const val DAYS = "days"
        private const val PHOTO = "photo"

        /** More would only make the launcher slower. */
        private const val MAX_SIDE = 600

        private fun store(context: Context): SharedPreferences =
            context.getSharedPreferences("couple_widget", Context.MODE_PRIVATE)

        private fun photoFile(context: Context) = File(context.noBackupFilesDir, "widget.jpg")

        private fun ids(context: Context): IntArray =
            AppWidgetManager.getInstance(context)
                .getAppWidgetIds(ComponentName(context, CoupleWidget::class.java))

        /** Whether one is on the home screen, and which picture it has. */
        fun state(context: Context): Map<String, Any?> = mapOf(
            "placed" to ids(context).isNotEmpty(),
            "photo" to store(context).getString(PHOTO, null),
        )

        /** [since] is a day like 2026-03-14, the first one together. */
        fun show(context: Context, since: String, day: String, days: String) {
            store(context).edit()
                .putString(SINCE, since)
                .putString(DAY, day)
                .putString(DAYS, days)
                .apply()
            draw(context, ids(context))
        }

        /** Takes the pixels Flutter decoded, or null for no picture. */
        fun showPhoto(context: Context, name: String?, width: Int, height: Int, rgba: ByteArray?) {
            // Signed out while the picture was on its way.
            if (!store(context).contains(SINCE)) return
            val bitmap = rgba?.let {
                Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888).apply {
                    copyPixelsFromBuffer(ByteBuffer.wrap(it))
                }
            }
            savePhoto(context, name, bitmap)
            draw(context, ids(context))
        }

        /** Switched off, signed out or no pair: nothing of it stays. */
        fun clear(context: Context) {
            store(context).edit().clear().apply()
            photoFile(context).delete()
            draw(context, ids(context))
        }

        /** Lets the person put it on the home screen. False where Android can't ask. */
        fun pin(context: Context): Boolean {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
            val manager = AppWidgetManager.getInstance(context)
            return manager.isRequestPinAppWidgetSupported &&
                manager.requestPinAppWidget(
                    ComponentName(context, CoupleWidget::class.java),
                    null,
                    null,
                )
        }

        private fun savePhoto(context: Context, name: String?, bitmap: Bitmap?) {
            val file = photoFile(context)
            if (bitmap == null) {
                file.delete()
            } else {
                file.outputStream().use { bitmap.compress(Bitmap.CompressFormat.JPEG, 88, it) }
            }
            store(context).edit().putString(PHOTO, if (bitmap == null) null else name).apply()
        }

        private fun draw(context: Context, ids: IntArray) {
            if (ids.isEmpty()) return
            val store = store(context)
            val since = store.getString(SINCE, null)
            val picture = if (since == null) null else BitmapFactory.decodeFile(photoFile(context).path)
            val manager = AppWidgetManager.getInstance(context)
            for (id in ids) {
                val views = RemoteViews(context.packageName, R.layout.couple_widget)
                if (since != null) {
                    val count = daysSince(since)
                    views.setTextViewText(R.id.widget_count, "$count")
                    views.setTextViewText(
                        R.id.widget_caption,
                        store.getString(if (count == 1L) DAY else DAYS, ""),
                    )
                }
                if (picture == null) {
                    views.setViewVisibility(R.id.widget_photo, View.GONE)
                } else {
                    views.setImageViewBitmap(
                        R.id.widget_photo,
                        fitted(context, picture, manager.getAppWidgetOptions(id)),
                    )
                    views.setViewVisibility(R.id.widget_photo, View.VISIBLE)
                }
                context.packageManager.getLaunchIntentForPackage(context.packageName)?.let {
                    views.setOnClickPendingIntent(
                        R.id.widget_root,
                        PendingIntent.getActivity(context, 0, it, PendingIntent.FLAG_IMMUTABLE),
                    )
                }
                manager.updateAppWidget(id, views)
            }
            if (since != null) waitForNewDay(context)
        }

        /** The first day counts as day one, as in the app itself. */
        private fun daysSince(since: String): Long {
            val (year, month, day) = since.split("-").map { it.toInt() }
            val now = GregorianCalendar()
            val today = utcDay(
                now.get(Calendar.YEAR),
                now.get(Calendar.MONTH),
                now.get(Calendar.DAY_OF_MONTH),
            )
            val days = (today - utcDay(year, month - 1, day)) / (24 * 60 * 60 * 1000L)
            return maxOf(1L, days + 1)
        }

        /** In UTC every day has 24 hours, so days can be subtracted. */
        private fun utcDay(year: Int, month: Int, day: Int): Long =
            GregorianCalendar(TimeZone.getTimeZone("UTC")).run {
                clear()
                set(year, month, day)
                timeInMillis
            }

        /** Does not wake the phone: it comes when the screen is next in use. */
        private fun waitForNewDay(context: Context) {
            val midnight = GregorianCalendar().apply {
                add(Calendar.DAY_OF_MONTH, 1)
                set(Calendar.HOUR_OF_DAY, 0)
                set(Calendar.MINUTE, 0)
                set(Calendar.SECOND, 1)
            }
            context.getSystemService(AlarmManager::class.java)
                .set(AlarmManager.RTC, midnight.timeInMillis, newDay(context))
        }

        private fun newDay(context: Context): PendingIntent =
            PendingIntent.getBroadcast(
                context,
                0,
                Intent(context, CoupleWidget::class.java).setAction(NEW_DAY),
                PendingIntent.FLAG_IMMUTABLE,
            )

        /**
         * The middle of [picture] in the shape of this widget, with round corners
         * and a shade for the words. Older Androids can't do either in a widget.
         */
        private fun fitted(context: Context, picture: Bitmap, options: Bundle): Bitmap {
            val density = context.resources.displayMetrics.density
            val wide = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH).coerceAtLeast(110)
            val high = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT).coerceAtLeast(110)
            val scale = minOf(density, MAX_SIDE.toFloat() / maxOf(wide, high))
            val width = wide * scale
            val height = high * scale
            val result =
                Bitmap.createBitmap(width.toInt(), height.toInt(), Bitmap.Config.ARGB_8888)
            val zoom = maxOf(width / picture.width, height / picture.height)
            val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
            paint.shader = BitmapShader(picture, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP).apply {
                setLocalMatrix(
                    Matrix().apply {
                        setScale(zoom, zoom)
                        postTranslate(
                            (width - picture.width * zoom) / 2,
                            (height - picture.height * zoom) / 2,
                        )
                    },
                )
            }
            val canvas = Canvas(result)
            val area = RectF(0f, 0f, width, height)
            val corner = 22 * scale
            canvas.drawRoundRect(area, corner, corner, paint)
            paint.shader = LinearGradient(
                0f, height * 0.35f, 0f, height, 0x00000000, 0xB3000000.toInt(), Shader.TileMode.CLAMP,
            )
            canvas.drawRoundRect(area, corner, corner, paint)
            return result
        }
    }
}

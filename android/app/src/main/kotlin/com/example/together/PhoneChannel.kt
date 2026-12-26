package com.example.together

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.view.WindowManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** The few things the app needs from Android that Flutter has no call for. */
class PhoneChannel(private val activity: Activity, messenger: BinaryMessenger) {
    private val context: Context = activity.applicationContext

    init {
        MethodChannel(messenger, "together/phone").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "heartbeat" -> result.success(heartbeat())
                    "keepAwake" -> result.success(keepAwake(call.arguments == true))
                    "startClosedAppNews" ->
                        result.success(ClosedAppNews.start(context, call.arguments as String))
                    "stopClosedAppNews" -> result.success(ClosedAppNews.stop(context))
                    "takeOpened" -> result.success(takeOpened())
                    "showWidget" -> result.success(
                        CoupleWidget.show(
                            context,
                            since = call.argument<String>("since")!!,
                            day = call.argument<String>("day")!!,
                            days = call.argument<String>("days")!!,
                        ),
                    )
                    "showWidgetPhoto" -> result.success(
                        CoupleWidget.showPhoto(
                            context,
                            name = call.argument<String>("name"),
                            width = call.argument<Int>("width") ?: 0,
                            height = call.argument<Int>("height") ?: 0,
                            rgba = call.argument<ByteArray>("rgba"),
                        ),
                    )
                    "widgetState" -> result.success(CoupleWidget.state(context))
                    "clearWidget" -> result.success(CoupleWidget.clear(context))
                    "pinWidget" -> result.success(CoupleWidget.pin(context))
                    "askAlwaysLocation" -> result.success(askAlwaysLocation())
                    else -> result.notImplemented()
                }
            } catch (error: Exception) {
                result.error("phone", error.javaClass.simpleName, null)
            }
        }
    }

    /**
     * Opens this app's own settings page so the person can set Location to
     * "Allow all the time". Since Android 11 the all-the-time choice can only
     * be made there, not in a pop-up, so this is the honest way to ask.
     */
    private fun askAlwaysLocation() {
        val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
            .setData(Uri.fromParts("package", context.packageName, null))
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        context.startActivity(intent)
    }

    /** What the person tapped to get here, once. Null when they just opened the app. */
    private fun takeOpened(): String? {
        ClosedAppNews.clear(context)
        val open = activity.intent?.getStringExtra(ClosedAppNews.OPEN)
        activity.intent?.removeExtra(ClosedAppNews.OPEN)
        return open
    }

    private fun keepAwake(awake: Boolean) {
        val flag = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
        if (awake) activity.window.addFlags(flag) else activity.window.clearFlags(flag)
    }

    private fun heartbeat() {
        val vibrator = vibrator() ?: return
        if (!vibrator.hasVibrator()) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            vibrator.vibrate(VibrationEffect.createWaveform(HEARTBEAT, -1))
        } else {
            @Suppress("DEPRECATION")
            vibrator.vibrate(HEARTBEAT, -1)
        }
    }

    private fun vibrator(): Vibrator? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            context.getSystemService(VibratorManager::class.java)?.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
        }

    companion object {
        /** Wait, beat, wait, beat: twice. */
        val HEARTBEAT = longArrayOf(0, 70, 110, 110, 420, 70, 110, 110)
    }
}

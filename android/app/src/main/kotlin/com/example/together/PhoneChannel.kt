package com.example.together

import android.content.Context
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** The few things the app needs from Android that Flutter has no call for. */
class PhoneChannel(private val context: Context, messenger: BinaryMessenger) {
    init {
        MethodChannel(messenger, "together/phone").setMethodCallHandler { call, result ->
            when (call.method) {
                "heartbeat" -> {
                    heartbeat()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun heartbeat() {
        val vibrator = vibrator() ?: return
        if (!vibrator.hasVibrator()) return
        // Wait, beat, wait, beat: twice, and no repeat.
        val beats = longArrayOf(0, 70, 110, 110, 420, 70, 110, 110)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            vibrator.vibrate(VibrationEffect.createWaveform(beats, -1))
        } else {
            @Suppress("DEPRECATION")
            vibrator.vibrate(beats, -1)
        }
    }

    private fun vibrator(): Vibrator? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            context.getSystemService(VibratorManager::class.java)?.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
        }
}

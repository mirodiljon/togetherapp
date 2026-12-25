package com.example.together

import android.content.Intent
import android.content.pm.PackageManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        PhoneChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "together/build")
            .setMethodCallHandler { call, result ->
                if (call.method == "hasMapsKey") {
                    result.success(hasMapsKey())
                } else {
                    result.notImplemented()
                }
            }
    }

    /** A tapped notification while the app is still there. */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
    }

    /** Without a key Google Maps only draws a grey area, so the app shows a list instead. */
    private fun hasMapsKey(): Boolean {
        @Suppress("DEPRECATION")
        val info = packageManager.getApplicationInfo(packageName, PackageManager.GET_META_DATA)
        return !info.metaData?.getString("com.google.android.geo.API_KEY").isNullOrBlank()
    }
}

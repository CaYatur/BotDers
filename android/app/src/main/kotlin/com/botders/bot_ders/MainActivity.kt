package com.botders.bot_ders

import android.content.ComponentName
import android.content.pm.PackageManager
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Tablet/kiosk yardımcıları: ekranı açık tutma, uygulamaya sabitleme (lock task),
 * parlaklık ve "ana ekran uygulaması olarak aç" seçeneği.
 */
class MainActivity : FlutterActivity() {
    private val channel = "botders/kiosk"
    private var systemStt: SystemStt? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        systemStt = SystemStt(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channel).setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "keepScreenOn" -> {
                        val on = call.argument<Boolean>("on") ?: true
                        if (on) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        result.success(true)
                    }
                    "startLockTask" -> {
                        startLockTask()
                        result.success(true)
                    }
                    "stopLockTask" -> {
                        stopLockTask()
                        result.success(true)
                    }
                    "setBrightness" -> {
                        // -1 = sistem ayarı, 0..1 = sabit parlaklık
                        val value = (call.argument<Double>("value") ?: -1.0).toFloat()
                        val lp = window.attributes
                        lp.screenBrightness = if (value < 0f) WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE else value
                        window.attributes = lp
                        result.success(true)
                    }
                    "setLauncher" -> {
                        val on = call.argument<Boolean>("on") ?: false
                        val alias = ComponentName(this, "com.botders.bot_ders.HomeAlias")
                        packageManager.setComponentEnabledSetting(
                            alias,
                            if (on) PackageManager.COMPONENT_ENABLED_STATE_ENABLED
                            else PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                            PackageManager.DONT_KILL_APP
                        )
                        result.success(true)
                    }
                    "isLauncher" -> {
                        val alias = ComponentName(this, "com.botders.bot_ders.HomeAlias")
                        val state = packageManager.getComponentEnabledSetting(alias)
                        result.success(state == PackageManager.COMPONENT_ENABLED_STATE_ENABLED)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("KIOSK", e.message, null)
            }
        }
    }

    override fun onDestroy() {
        systemStt?.dispose()
        systemStt = null
        super.onDestroy()
    }
}

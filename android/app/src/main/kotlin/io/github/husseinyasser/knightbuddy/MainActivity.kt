package io.github.husseinyasser.knightbuddy

import android.content.Context
import android.os.BatteryManager
import android.os.PowerManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Asked by lib/learning/background_budget.dart.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "knightbuddy/battery")
            .setMethodCallHandler { call, result ->
                if (call.method == "ok") result.success(batteryOk()) else result.notImplemented()
            }
    }

    /** False in battery saver mode, or below 20% when not charging. */
    private fun batteryOk(): Boolean {
        val power = getSystemService(Context.POWER_SERVICE) as PowerManager
        if (power.isPowerSaveMode) return false
        val battery = getSystemService(Context.BATTERY_SERVICE) as BatteryManager
        if (battery.isCharging) return true
        val level = battery.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY)
        // Some phones do not tell: then the level is not a real percentage.
        return level !in 0..19
    }
}

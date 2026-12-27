package app.humdono.care

import android.annotation.SuppressLint
import android.content.Intent
import android.net.Uri
import android.os.PowerManager
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // While the app lock is on, screenshots and the recent-apps preview are blanked.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "humdono/secure").setMethodCallHandler { call, result ->
            val flag = WindowManager.LayoutParams.FLAG_SECURE
            if (call.arguments == true) window.addFlags(flag) else window.clearFlags(flag)
            result.success(null)
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "humdono/watch").setMethodCallHandler { call, result ->
            when (call.method) {
                "set" -> { PeekJob.set(applicationContext, call.arguments as Map<*, *>?); result.success(null) }
                // Google wakes the app by itself; only the line needs the exception.
                "batteryFree" -> result.success(!News.line(applicationContext) || batteryFree())
                "connected" -> result.success(LineService.connected)
                "askBattery" -> { askBattery(); result.success(null) }
                else -> result.notImplemented()
            }
        }
    }

    private fun batteryFree() = getSystemService(PowerManager::class.java).isIgnoringBatteryOptimizations(packageName)

    @SuppressLint("BatteryLife")
    private fun askBattery() {
        val ask = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.parse("package:$packageName"))
        // Some phones leave the direct question out; the list is always there.
        try { startActivity(ask) } catch (_: Exception) { try { startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)) } catch (_: Exception) {} }
    }

    override fun onStart() { super.onStart(); visible = true; News.clear(this) }
    override fun onResume() { super.onResume(); LineService.sync(applicationContext) } // the phone may have stopped it
    override fun onStop() { visible = false; super.onStop() }

    companion object { @Volatile var visible = false }
}

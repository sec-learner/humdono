package app.humdono.care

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
            PeekJob.set(applicationContext, call.arguments as Map<*, *>?)
            result.success(null)
        }
    }

    override fun onStart() { super.onStart(); visible = true }
    override fun onStop() { visible = false; super.onStop() }

    companion object { @Volatile var visible = false }
}

package app.humdono.care

import android.annotation.SuppressLint
import android.app.Activity
import android.content.ContentValues
import android.content.Intent
import android.graphics.Paint
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.provider.Settings
import android.view.WindowManager
import androidx.activity.result.contract.ActivityResultContracts
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import kotlin.concurrent.thread

class MainActivity : FlutterFragmentActivity() {
    // One question to the person at a time; a second one ends the first.
    private var asked: Pair<String?, MethodChannel.Result>? = null
    private val picker = registerForActivityResult(ActivityResultContracts.StartActivityForResult()) { r ->
        val (path, result) = asked ?: return@registerForActivityResult
        asked = null
        val uri = r.data?.data
        if (r.resultCode != Activity.RESULT_OK || uri == null) result.success(null)
        else if (path != null) work(result) { copy(File(path), uri); uri.toString() }
        else work(result) {
            contentResolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
            uri.toString()
        }
    }

    private fun ask(path: String?, result: MethodChannel.Result, intent: Intent) {
        asked?.second?.success(null)
        asked = path to result
        try { picker.launch(intent) } catch (e: Exception) { asked = null; result.error("none", e.message, null) }
    }

    private fun copy(from: File, to: Uri) = (contentResolver.openOutputStream(to, "w") ?: error("no file")).use { o -> from.inputStream().use { it.copyTo(o) } }
    private fun work(result: MethodChannel.Result, f: () -> Any?) {
        thread {
            val r = runCatching(f)
            runOnUiThread { r.fold({ result.success(it) }, { result.error("file", it.message, null) }) }
        }
    }

    /** A new file in the folder the person chose; [old] ones go only once it is there. */
    private fun intoFolder(tree: Uri, from: File, name: String, old: List<String>): String {
        val dir = DocumentsContract.buildDocumentUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree))
        val doc = DocumentsContract.createDocument(contentResolver, dir, "application/octet-stream", name) ?: error("no file")
        copy(from, doc)
        for (o in old) runCatching { DocumentsContract.deleteDocument(contentResolver, Uri.parse(o)) }
        return doc.toString()
    }

    private fun toGallery(from: File, name: String, mime: String): Boolean {
        if (Build.VERSION.SDK_INT < 29) return false
        val v = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, name); put(MediaStore.Images.Media.MIME_TYPE, mime)
            put(MediaStore.Images.Media.RELATIVE_PATH, "Pictures/Humdono")
        }
        copy(from, contentResolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, v) ?: return false)
        return true
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // While the app lock is on, screenshots and the recent-apps preview are blanked.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "humdono/secure").setMethodCallHandler { call, result ->
            val flag = WindowManager.LayoutParams.FLAG_SECURE
            if (call.arguments == true) window.addFlags(flag) else window.clearFlags(flag)
            result.success(null)
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "humdono/files").setMethodCallHandler { call, result ->
            fun s(k: String) = call.argument<String>(k)!!
            when (call.method) {
                "saveAs" -> ask(s("path"), result, Intent(Intent.ACTION_CREATE_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType(s("mime")).putExtra(Intent.EXTRA_TITLE, s("name")))
                "folder" -> ask(null, result, Intent(Intent.ACTION_OPEN_DOCUMENT_TREE))
                "intoFolder" -> work(result) { intoFolder(Uri.parse(s("tree")), File(s("path")), s("name"), call.argument<List<String>>("old")!!) }
                "gallery" -> work(result) { toGallery(File(s("path")), s("name"), s("mime")) }
                "phone" -> result.success("${android.os.Build.MANUFACTURER} ${android.os.Build.MODEL}, Android ${android.os.Build.VERSION.RELEASE}")
                // An app from the Play Store is updated there, and only there.
                "store" -> result.success(try {
                    val by = if (android.os.Build.VERSION.SDK_INT >= 30) packageManager.getInstallSourceInfo(packageName).installingPackageName
                    else @Suppress("DEPRECATION") packageManager.getInstallerPackageName(packageName)
                    by == "com.android.vending"
                } catch (_: Exception) { false })
                "open" -> result.success(try { startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(s("url")))); true } catch (_: Exception) { false })
                // Emoji newer than the phone would show as empty boxes.
                "glyphs" -> work(result) { val p = Paint(); (call.arguments as List<*>).filter { !p.hasGlyph(it as String) } }
                else -> result.notImplemented()
            }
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

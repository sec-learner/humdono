package app.humdono.care

import android.app.Application
import android.content.Context
import android.util.Log
import com.google.android.gms.tasks.Tasks
import com.google.firebase.FirebaseApp
import com.google.firebase.FirebaseOptions
import com.google.firebase.messaging.FirebaseMessaging
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import org.json.JSONObject

/**
 * Google wakes the phone when something came, so nothing has to keep running.
 * It is only told that, never what or from whom. Which Firebase project to use
 * is the server's to say. Where there is none, or the phone has no Google
 * services, [LineService] does the work instead.
 */
object Push {
    private const val LOG = "humdono"
    private val one = Executors.newSingleThreadExecutor() // in order, never two at a time
    private fun prefs(c: Context) = c.getSharedPreferences("push", Context.MODE_PRIVATE)

    /** Google knows this phone for the mailbox that is being watched now. */
    fun on(c: Context) = News.url(c).let { it != null && it == prefs(c).getString("url", null) }

    /** Must run before Firebase is touched, also when a push starts the app. */
    @Synchronized
    fun init(c: Context): Boolean {
        val j = JSONObject(prefs(c).getString("config", null) ?: return false)
        val o = FirebaseOptions.Builder().setProjectId(j.getString("project")).setGcmSenderId(j.getString("sender")).setApplicationId(j.getString("app")).setApiKey(j.getString("key")).build()
        FirebaseApp.getApps(c).firstOrNull { it.name == FirebaseApp.DEFAULT_APP_NAME }?.let { if (it.options == o) return true else it.delete() }
        FirebaseApp.initializeApp(c, o)
        return true
    }

    /** Makes what the server knows match what the owner wants now. */
    fun sync(c: Context) = one.execute {
        try { update(c) } catch (e: Exception) { Log.w(LOG, "push not updated: $e") } // looked at again in 15 minutes
        LineService.sync(c)
    }

    private fun update(c: Context) {
        val p = prefs(c)
        val want = if (News.instant(c)) News.url(c) else null
        // Unpaired, erased, switched off, or a new partner: the old address goes first.
        val gone = p.getString("url", null)?.takeIf { it != want } ?: p.getString("drop", null)
        if (gone != null) {
            p.edit().remove("url").putString("drop", gone).commit()
            try { ask("DELETE", "$gone/push"); p.edit().remove("drop").commit() } catch (e: Exception) { Log.w(LOG, "old address not removed: $e") }
        }
        if (want == null) return
        val config = ask("GET", want.substringBefore("/relay/") + "/push")
        if (config != null && !config.optBoolean("on")) { p.edit().remove("url").remove("config").commit(); return }
        if (config == null) return // an older server
        p.edit().putString("config", config.toString()).commit()
        if (!init(c)) return
        val token = try { Tasks.await(FirebaseMessaging.getInstance().token, 40, TimeUnit.SECONDS) } catch (e: Exception) {
            Log.w(LOG, "no token from Google: $e")
            return
        }
        ask("PUT", "$want/push", JSONObject().put("token", token))
        if (News.url(c) == want && News.instant(c)) p.edit().putString("url", want).putLong("at", System.currentTimeMillis()).commit()
    }

    /** From the 15 minute check: try again if it is not set up, and stay known. */
    fun keep(c: Context) {
        if (prefs(c).contains("drop") || News.instant(c) && (!on(c) || System.currentTimeMillis() - prefs(c).getLong("at", 0) > 86400000L)) sync(c)
    }

    fun forgetToken(c: Context) { prefs(c).edit().remove("at").commit(); sync(c) }

    /** Null when the server does not know the question. */
    private fun ask(method: String, url: String, body: JSONObject? = null): JSONObject? {
        val c = URL(url).openConnection() as HttpURLConnection
        c.connectTimeout = 15000
        c.readTimeout = 15000
        c.requestMethod = method
        try {
            if (body != null) { c.doOutput = true; c.setRequestProperty("content-type", "application/json"); c.outputStream.use { it.write(body.toString().toByteArray()) } }
            if (c.responseCode == 404 && method != "PUT") return null
            if (c.responseCode != 200) throw java.io.IOException("$method ${c.responseCode}")
            return JSONObject(c.inputStream.bufferedReader().readText())
        } finally { c.disconnect() }
    }

    /** The server's name for a mailbox: a hash, cut short. */
    fun short(url: String) = MessageDigest.getInstance("SHA-256").digest(url.substringAfterLast('/').toByteArray()).take(8).joinToString("") { "%02x".format(it) }
}

class PushService : FirebaseMessagingService() {
    override fun onMessageReceived(m: RemoteMessage) {
        val url = News.url(this) ?: return
        val n = m.data["n"]?.toLongOrNull() ?: return
        if (m.data["b"] == Push.short(url)) News.arrived(this, url, n) // not from an earlier partner
    }

    override fun onNewToken(token: String) = Push.forgetToken(applicationContext)
}

class App : Application() {
    override fun onCreate() {
        super.onCreate()
        try { Push.init(this) } catch (e: Exception) { Log.w("humdono", "push not started", e) }
    }
}

package app.humdono.care

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.ConnectivityManager
import android.net.Network
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import java.net.HttpURLConnection
import java.net.URL

/**
 * Holds one connection to the mailbox. The server writes a number on it when
 * something lands there. No account with Google or anyone else is needed.
 */
class LineService : Service() {
    @Volatile private var alive = false
    @Volatile private var open: HttpURLConnection? = null
    private var worker: Thread? = null
    private val waiter = Object()
    private var kicked = false
    private lateinit var wake: PowerManager.WakeLock

    // Moving from Wi-Fi to mobile data leaves a connection that looks fine and is dead.
    private val net = object : ConnectivityManager.NetworkCallback() {
        private var now: Network? = null
        override fun onAvailable(n: Network) { if (n != now) { now = n; reconnect() } }
        override fun onLost(n: Network) { if (n == now) now = null }
    }

    override fun onBind(i: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        current = this
        wake = getSystemService(PowerManager::class.java).newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "humdono:line").apply { setReferenceCounted(false) }
        try { getSystemService(ConnectivityManager::class.java).registerDefaultNetworkCallback(net) } catch (e: Exception) { Log.w(LOG, "network callback", e) }
    }

    override fun onStartCommand(i: Intent?, flags: Int, id: Int): Int {
        try {
            if (Build.VERSION.SDK_INT >= 34) startForeground(NOTE, note(), ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE) else startForeground(NOTE, note())
        } catch (e: Exception) { // Android said no; the 15 minute check still runs
            Log.w(LOG, "foreground refused", e)
            stopSelf()
            return START_NOT_STICKY
        }
        if (!News.instant(this)) {
            stopSelf()
            return START_NOT_STICKY
        }
        if (worker == null) {
            alive = true
            worker = Thread({ run() }, "humdono-line").apply { start() }
        } else if (i?.getBooleanExtra("changed", false) == true) reconnect()
        return START_STICKY
    }

    override fun onDestroy() {
        alive = false
        connected = false
        if (current === this) current = null
        try { getSystemService(ConnectivityManager::class.java).unregisterNetworkCallback(net) } catch (_: Exception) {}
        reconnect()
        if (wake.isHeld) wake.release()
        super.onDestroy()
    }

    private fun reconnect() {
        synchronized(waiter) { kicked = true; waiter.notifyAll() }
        // Closing a socket touches the network, which the main thread may not do.
        val c = open
        if (c != null) Thread { try { c.disconnect() } catch (_: Exception) {} }.start()
    }

    private fun run() {
        var pause = 3000L
        while (alive) {
            val url = News.url(this) ?: break
            synchronized(waiter) { kicked = false }
            val began = System.currentTimeMillis()
            try { listen(url) } catch (e: Exception) { Log.i(LOG, "line closed: ${e.javaClass.simpleName}") }
            connected = false
            open = null
            if (!alive) break
            // A connection that lasted was a good one, so start again quickly.
            if (System.currentTimeMillis() - began > 60000) pause = 3000L
            synchronized(waiter) { if (!kicked) waiter.wait(pause + (Math.random() * 2000).toLong()) else pause = 3000L }
            pause = (pause * 2).coerceAtMost(5 * 60 * 1000L)
        }
    }

    private fun listen(url: String) {
        val c = URL("$url/live").openConnection() as HttpURLConnection
        c.connectTimeout = 20000
        c.readTimeout = 95000 // the server says something every 40 seconds
        c.setRequestProperty("Accept-Encoding", "identity")
        open = c
        try {
            if (c.responseCode != 200) throw java.io.IOException("status ${c.responseCode}")
            c.inputStream.bufferedReader().use { r ->
                while (alive && News.url(this) == url) {
                    val l = r.readLine() ?: break
                    connected = true
                    // Numbers are news. "~" lines and blank ones are not.
                    val n = l.toLongOrNull() ?: continue
                    wake.acquire(10000)
                    News.arrived(this, url, n)
                }
            }
        } finally { c.disconnect() }
    }

    private fun note(): Notification {
        if (Build.VERSION.SDK_INT >= 26) getSystemService(NotificationManager::class.java)
            .createNotificationChannel(NotificationChannel("line", "Connection for instant messages", NotificationManager.IMPORTANCE_MIN).apply { setShowBadge(false) })
        return NotificationCompat.Builder(this, "line").setSmallIcon(R.drawable.ic_stat).setContentTitle(News.prefs(this).getString("quiet", "Humdono"))
            .setContentIntent(News.openApp(this)).setPriority(NotificationCompat.PRIORITY_MIN).setOngoing(true).setShowWhen(false)
            .setVisibility(NotificationCompat.VISIBILITY_SECRET).build()
    }

    companion object {
        private const val LOG = "humdono"
        private const val NOTE = 7003
        @Volatile var connected = false
        @Volatile private var current: LineService? = null
        private var url: String? = null

        /** Starts or stops the line to match what is wanted now. */
        fun sync(c: Context) {
            val i = Intent(c, LineService::class.java)
            if (!News.instant(c)) {
                url = null
                // Never stopService(): a start still on its way would then crash the app.
                // A service that is only now starting sees for itself that it is not wanted.
                current?.stopSelf()
                return
            }
            val u = News.url(c)
            try {
                ContextCompat.startForegroundService(c, i.putExtra("changed", url != null && url != u))
                url = u
            } catch (e: Exception) { Log.w(LOG, "line not started", e) } // not allowed from the background
        }
    }
}

class BootReceiver : BroadcastReceiver() {
    override fun onReceive(c: Context, i: Intent) = LineService.sync(c)
}

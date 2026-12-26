package app.humdono.care

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat
import java.net.HttpURLConnection
import java.net.URL
import org.json.JSONObject

/**
 * About twice an hour, asks the relay whether an update is waiting and says so.
 * It holds the mailbox address only, no key, so it cannot read anything.
 */
class PeekJob : JobService() {
    override fun onStartJob(params: JobParameters): Boolean {
        Thread {
            var retry = false
            try { peek() } catch (e: Exception) { retry = e is java.io.IOException }
            jobFinished(params, retry)
        }.start()
        return true
    }

    override fun onStopJob(params: JobParameters) = false

    private fun peek() {
        val p = prefs(this)
        val url = p.getString("url", null) ?: return
        val c = URL(url).openConnection() as HttpURLConnection
        c.connectTimeout = 15000
        c.readTimeout = 15000
        val last = try {
            if (c.responseCode != 200) return
            JSONObject(c.inputStream.bufferedReader().readText()).getLong("last")
        } finally { c.disconnect() }
        // Unpaired or erased while the request was running.
        if (p.getString("url", null) != url) return
        val told = p.getLong("told", 0)
        if (last <= told || MainActivity.visible) return
        p.edit().putLong("told", last).apply()
        val m = getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= 26) m.createNotificationChannel(NotificationChannel("partner", "Partner update", NotificationManager.IMPORTANCE_DEFAULT))
        val open = PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        m.notify("partner", 1, NotificationCompat.Builder(this, "partner").setSmallIcon(R.drawable.ic_stat)
            .setContentTitle(p.getString("title", "")).setContentText(p.getString("body", "")).setContentIntent(open).setAutoCancel(true).build())
    }

    companion object {
        private const val ID = 7001
        fun prefs(c: Context) = c.getSharedPreferences("peek", Context.MODE_PRIVATE)

        fun set(c: Context, a: Map<*, *>?) {
            val js = c.getSystemService(JobScheduler::class.java)
            c.getSystemService(NotificationManager::class.java).cancel("partner", 1)
            if (a == null) {
                js.cancel(ID)
                prefs(c).edit().clear().commit()
                return
            }
            val same = prefs(c).getString("url", null) == a["url"]
            prefs(c).edit().apply { if (!same) putLong("told", 0) }
                .putString("url", a["url"] as String).putString("title", a["title"] as String).putString("body", a["body"] as String).commit()
            if (!same || js.allPendingJobs.none { it.id == ID }) js.schedule(JobInfo.Builder(ID, ComponentName(c, PeekJob::class.java))
                .setPeriodic(30 * 60 * 1000L).setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY).setPersisted(true).build())
        }
    }
}

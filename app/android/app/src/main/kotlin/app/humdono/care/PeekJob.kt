package app.humdono.care

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import java.net.HttpURLConnection
import java.net.URL
import org.json.JSONObject

/**
 * The safety net. Every 15 minutes, the shortest Android allows, it asks whether
 * a message is waiting, and restarts the open line if the phone had stopped it.
 */
class PeekJob : JobService() {
    override fun onStartJob(params: JobParameters): Boolean {
        LineService.sync(applicationContext)
        Push.keep(applicationContext)
        Thread {
            var retry = false
            try { peek() } catch (e: Exception) { retry = e is java.io.IOException }
            jobFinished(params, retry)
        }.start()
        return true
    }

    override fun onStopJob(params: JobParameters) = false

    private fun peek() {
        val url = News.url(this) ?: return
        val c = URL("$url?peek=1").openConnection() as HttpURLConnection
        c.connectTimeout = 15000
        c.readTimeout = 15000
        val last = try {
            if (c.responseCode != 200) return
            JSONObject(c.inputStream.bufferedReader().readText()).getLong("last")
        } finally { c.disconnect() }
        News.arrived(this, url, last)
    }

    companion object {
        private const val ID = 7002

        fun set(c: Context, a: Map<*, *>?) {
            val js = c.getSystemService(JobScheduler::class.java)
            js.cancel(7001) // the half-hourly job of versions before 1.5
            News.clear(c)
            val p = News.prefs(c)
            if (a == null) {
                js.cancel(ID)
                p.edit().clear().commit()
            } else {
                val same = p.getString("url", null) == a["url"]
                p.edit().apply { if (!same) putLong("told", 0); for (k in listOf("url", "title", "body", "quiet")) putString(k, a[k] as String) }
                    .putBoolean("instant", a["instant"] != false).commit()
                if (!same || js.allPendingJobs.none { it.id == ID }) js.schedule(JobInfo.Builder(ID, ComponentName(c, PeekJob::class.java))
                    .setPeriodic(15 * 60 * 1000L).setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY).setPersisted(true).build())
            }
            Push.sync(c) // then starts or stops the line
        }
    }
}

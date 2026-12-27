package app.humdono.care

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import androidx.core.app.NotificationCompat

/**
 * What Google's push, the open line and the 15 minute check share: the mailbox to look
 * at, and the notification. Only the mailbox address is kept here, no key, so
 * none of them can read anything.
 */
object News {
    const val TAG = "partner"
    fun prefs(c: Context) = c.getSharedPreferences("peek", Context.MODE_PRIVATE)
    fun url(c: Context): String? = prefs(c).getString("url", null)?.substringBefore('?')
    fun instant(c: Context) = url(c) != null && prefs(c).getBoolean("instant", true)

    /** The permanent notification is only there when Google cannot do the job. */
    fun line(c: Context) = instant(c) && !Push.on(c)

    fun openApp(c: Context): PendingIntent = PendingIntent.getActivity(
        c, 0, Intent(Intent.ACTION_VIEW, Uri.parse("humdono://chat"), c, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)

    /** Tells the owner once per message, and never while the app is on screen. */
    @Synchronized
    fun arrived(c: Context, url: String, last: Long) {
        val p = prefs(c)
        // Unpaired or erased while the answer was on its way.
        if (url(c) != url || last <= p.getLong("told", 0) || MainActivity.visible) return
        p.edit().putLong("told", last).commit()
        val m = c.getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= 26) m.createNotificationChannel(NotificationChannel("messages", "Messages from your partner", NotificationManager.IMPORTANCE_HIGH))
        m.notify(TAG, 1, NotificationCompat.Builder(c, "messages").setSmallIcon(R.drawable.ic_stat)
            .setContentTitle(p.getString("title", "")).setContentText(p.getString("body", "")).setContentIntent(openApp(c))
            .setPriority(NotificationCompat.PRIORITY_HIGH).setDefaults(NotificationCompat.DEFAULT_ALL)
            .setCategory(NotificationCompat.CATEGORY_MESSAGE).setAutoCancel(true).build())
    }

    fun clear(c: Context) = c.getSystemService(NotificationManager::class.java).cancel(TAG, 1)
}

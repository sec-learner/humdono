package app.humdono.care

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import java.time.LocalDate

/** Shows today's care task. A love note replaces it only if the owner turned that on.
 * Never shows cycle or health information. */
class CareWidget : HomeWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) {
        val fresh = widgetData.getString("day", "") == LocalDate.now().toString()
        val text = widgetData.getString("task", null).takeIf { fresh } ?: context.getString(R.string.widget_stale)
        for (id in appWidgetIds) {
            val v = RemoteViews(context.packageName, R.layout.care_widget)
            v.setTextViewText(R.id.task, text)
            v.setTextViewText(R.id.label, widgetData.getString("label", null).takeIf { fresh } ?: context.getString(R.string.widget_label))
            v.setOnClickPendingIntent(R.id.root, HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java))
            appWidgetManager.updateAppWidget(id, v)
        }
    }
}

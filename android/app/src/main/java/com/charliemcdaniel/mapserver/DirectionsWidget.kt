package com.charliemcdaniel.mapserver

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.location.Location
import android.widget.RemoteViews
import kotlin.math.roundToInt

/** Home / lock-screen widget: distance + bearing to the current mark. */
class DirectionsWidget : AppWidgetProvider() {

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) updateWidget(context, manager, id)
    }

    companion object {
        fun updateAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(
                ComponentName(context, DirectionsWidget::class.java)
            )
            for (id in ids) updateWidget(context, manager, id)
        }

        private fun updateWidget(context: Context, manager: AppWidgetManager, id: Int) {
            val prefs = context.getSharedPreferences("mapserver", Context.MODE_PRIVATE)
            val text = if (!prefs.contains("target_lat")) {
                "➤ No mark set"
            } else {
                val results = FloatArray(2)
                Location.distanceBetween(
                    prefs.getFloat("last_lat", 0f).toDouble(),
                    prefs.getFloat("last_lng", 0f).toDouble(),
                    prefs.getFloat("target_lat", 0f).toDouble(),
                    prefs.getFloat("target_lng", 0f).toDouble(),
                    results
                )
                val dist = results[0].toDouble()
                val brg = (results[1].toDouble() + 360) % 360
                val compass = arrayOf("N", "NE", "E", "SE", "S", "SW", "W", "NW")[
                    (brg / 45).roundToInt() % 8
                ]
                val distText = if (dist < 1000) "${dist.roundToInt()} m"
                               else String.format("%.2f mi", dist / 1609.34)
                val name = prefs.getString("target_name", "Mark")
                "➤ $name $distText ${brg.roundToInt()}° $compass"
            }
            val views = RemoteViews(context.packageName, R.layout.widget_directions)
            views.setTextViewText(R.id.widget_text, text)
            val intent = Intent(context, MainActivity::class.java)
            val pending = PendingIntent.getActivity(
                context, 0, intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_text, pending)
            manager.updateAppWidget(id, views)
        }
    }
}

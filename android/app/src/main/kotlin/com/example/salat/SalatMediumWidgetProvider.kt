package com.example.salat

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent

class SalatMediumWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        SalatWidgetUpdater.updateMediumWidgets(context, appWidgetManager, appWidgetIds)
        if (SalatWidgetStore.needsRefresh(context)) {
            SalatWidgetUpdater.refreshFromApiAsync(context)
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action == SalatWidgetUpdater.ACTION_REFRESH_WIDGET) {
            val pendingResult = goAsync()
            SalatWidgetUpdater.refreshFromApiAsync(context) {
                pendingResult.finish()
            }
        }
    }
}

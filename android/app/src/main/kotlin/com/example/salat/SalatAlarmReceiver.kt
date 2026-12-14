package com.example.salat

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class SalatAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            SalatAlarmScheduler.ACTION_PRAYER_ALARM -> {
                val id = intent.getIntExtra("id", 1001)
                val title = intent.getStringExtra("title") ?: "Salat · Settat"
                val body = intent.getStringExtra("body") ?: "Prayer time reminder"
                val useAdhanAudio = intent.getBooleanExtra("useAdhanAudio", false)
                SalatAlarmScheduler.showNotification(context, id, title, body, useAdhanAudio)
                SalatWidgetUpdater.updateAllWidgets(context)
            }
            Intent.ACTION_BOOT_COMPLETED -> {
                SalatAlarmScheduler.rescheduleStoredAlarms(context)
                SalatWidgetUpdater.updateAllWidgets(context)
            }
        }
    }
}

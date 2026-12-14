package com.example.salat

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.net.Uri
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject

object SalatAlarmScheduler {
    const val ACTION_PRAYER_ALARM = "com.example.salat.ACTION_PRAYER_ALARM"
    private const val PREFS_NAME = "salat_alarm_prefs"
    private const val KEY_ALARMS_JSON = "scheduled_alarms"
    private const val CHANNEL_AUDIO = "salat_adhan_audio"
    private const val CHANNEL_DEFAULT = "salat_adhan_default"

    fun ensureChannels(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

        val soundUri = Uri.parse("android.resource://${context.packageName}/${R.raw.adhan_chime}")
        val audioAttributes = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_NOTIFICATION)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()

        val audioChannel = NotificationChannel(
            CHANNEL_AUDIO,
            "Adhan Alerts (With Chime)",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "Prayer time alerts with bundled Adhan chime sound"
            setSound(soundUri, audioAttributes)
            enableVibration(true)
        }

        val defaultChannel = NotificationChannel(
            CHANNEL_DEFAULT,
            "Prayer Reminders",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "Pre-prayer reminders and silent/standard Adhan alerts"
            enableVibration(true)
        }

        manager.createNotificationChannel(audioChannel)
        manager.createNotificationChannel(defaultChannel)
    }

    fun scheduleAlarms(context: Context, alarms: List<Map<*, *>>): Int {
        ensureChannels(context)
        cancelAll(context)

        val now = System.currentTimeMillis()
        val storedArray = JSONArray()
        var count = 0

        for (item in alarms) {
            val id = (item["id"] as? Number)?.toInt() ?: continue
            val triggerAt = (item["triggerAtMillis"] as? Number)?.toLong() ?: continue
            if (triggerAt <= now) continue

            val title = item["title"]?.toString() ?: "Salat · Settat"
            val body = item["body"]?.toString() ?: "Prayer time notification"
            val useAdhanAudio = item["useAdhanAudio"] == true

            scheduleSingleAlarm(context, id, triggerAt, title, body, useAdhanAudio)
            storedArray.put(
                JSONObject().apply {
                    put("id", id)
                    put("triggerAtMillis", triggerAt)
                    put("title", title)
                    put("body", body)
                    put("useAdhanAudio", useAdhanAudio)
                },
            )
            count++
        }

        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putString(KEY_ALARMS_JSON, storedArray.toString())
            .apply()

        return count
    }

    fun rescheduleStoredAlarms(context: Context) {
        ensureChannels(context)
        val raw = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .getString(KEY_ALARMS_JSON, null) ?: return
        val now = System.currentTimeMillis()
        try {
            val array = JSONArray(raw)
            for (i in 0 until array.length()) {
                val obj = array.optJSONObject(i) ?: continue
                val id = obj.optInt("id", -1)
                val triggerAt = obj.optLong("triggerAtMillis", 0L)
                if (id <= 0 || triggerAt <= now) continue
                scheduleSingleAlarm(
                    context = context,
                    id = id,
                    triggerAtMillis = triggerAt,
                    title = obj.optString("title", "Salat · Settat"),
                    body = obj.optString("body", "Prayer time notification"),
                    useAdhanAudio = obj.optBoolean("useAdhanAudio", false),
                )
            }
        } catch (_: Exception) {
        }
    }

    fun cancelAll(context: Context) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val raw = prefs.getString(KEY_ALARMS_JSON, null)
        if (!raw.isNullOrBlank()) {
            val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            try {
                val array = JSONArray(raw)
                for (i in 0 until array.length()) {
                    val obj = array.optJSONObject(i) ?: continue
                    val id = obj.optInt("id", -1)
                    if (id > 0) {
                        val pending = buildAlarmPendingIntent(
                            context,
                            id,
                            "",
                            "",
                            false,
                        )
                        alarmManager.cancel(pending)
                    }
                }
            } catch (_: Exception) {
            }
        }
        prefs.edit().remove(KEY_ALARMS_JSON).apply()
    }

    fun showNotification(
        context: Context,
        id: Int,
        title: String,
        body: String,
        useAdhanAudio: Boolean,
    ) {
        ensureChannels(context)
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

        val launchIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        val contentPending = PendingIntent.getActivity(context, id, launchIntent, flags)

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(
                context,
                if (useAdhanAudio) CHANNEL_AUDIO else CHANNEL_DEFAULT,
            )
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context).apply {
                if (useAdhanAudio) {
                    setSound(Uri.parse("android.resource://${context.packageName}/${R.raw.adhan_chime}"))
                }
            }
        }

        val notification = builder
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(body)
            .setAutoCancel(true)
            .setContentIntent(contentPending)
            .build()

        manager.notify(id, notification)
    }

    private fun scheduleSingleAlarm(
        context: Context,
        id: Int,
        triggerAtMillis: Long,
        title: String,
        body: String,
        useAdhanAudio: Boolean,
    ) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val pending = buildAlarmPendingIntent(context, id, title, body, useAdhanAudio)

        try {
            val canExact = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                alarmManager.canScheduleExactAlarms()
            } else {
                true
            }
            if (canExact && Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                alarmManager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAtMillis, pending)
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAtMillis, pending)
            } else {
                alarmManager.set(AlarmManager.RTC_WAKEUP, triggerAtMillis, pending)
            }
        } catch (_: SecurityException) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAtMillis, pending)
            } else {
                alarmManager.set(AlarmManager.RTC_WAKEUP, triggerAtMillis, pending)
            }
        }
    }

    private fun buildAlarmPendingIntent(
        context: Context,
        id: Int,
        title: String,
        body: String,
        useAdhanAudio: Boolean,
    ): PendingIntent {
        val intent = Intent(context, SalatAlarmReceiver::class.java).apply {
            action = ACTION_PRAYER_ALARM
            putExtra("id", id)
            putExtra("title", title)
            putExtra("body", body)
            putExtra("useAdhanAudio", useAdhanAudio)
        }
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        return PendingIntent.getBroadcast(context, id, intent, flags)
    }
}

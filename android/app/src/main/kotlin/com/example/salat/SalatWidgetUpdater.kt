package com.example.salat

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.view.View
import android.widget.RemoteViews
import java.util.concurrent.Executors

private data class WidgetThemeColors(
    val bgDrawable: Int,
    val pillNormal: Int,
    val pillNext: Int,
    val primaryText: Int,
    val secondaryText: Int,
    val mutedText: Int,
    val accentText: Int,
)

object SalatWidgetUpdater {
    const val ACTION_REFRESH_WIDGET = "com.example.salat.ACTION_REFRESH_WIDGET"

    private val executor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    fun updateAllWidgets(context: Context) {
        val manager = AppWidgetManager.getInstance(context)
        val smallIds = manager.getAppWidgetIds(ComponentName(context, SalatSmallWidgetProvider::class.java))
        if (smallIds.isNotEmpty()) {
            updateSmallWidgets(context, manager, smallIds)
        }

        val mediumIds = manager.getAppWidgetIds(ComponentName(context, SalatMediumWidgetProvider::class.java))
        if (mediumIds.isNotEmpty()) {
            updateMediumWidgets(context, manager, mediumIds)
        }

        val largeIds = manager.getAppWidgetIds(ComponentName(context, SalatLargeWidgetProvider::class.java))
        if (largeIds.isNotEmpty()) {
            updateLargeWidgets(context, manager, largeIds)
        }
    }

    fun refreshFromApiAsync(context: Context, onDone: (() -> Unit)? = null) {
        val appContext = context.applicationContext
        executor.execute {
            try {
                SalatWidgetStore.fetchTodayFromApi(appContext)
                mainHandler.post {
                    updateAllWidgets(appContext)
                }
            } finally {
                onDone?.invoke()
            }
        }
    }

    fun updateSmallWidgets(context: Context, manager: AppWidgetManager, appWidgetIds: IntArray) {
        val data = SalatWidgetStore.load(context)
        val snapshot = data?.let { SalatWidgetStore.computeSnapshot(it) }
        val colors = resolveThemeColors(data?.widgetTheme ?: SalatWidgetStore.getTheme(context))
        val alpha = ((data?.widgetOpacity ?: SalatWidgetStore.getOpacity(context)).coerceIn(0.4, 1.0) * 255).toInt()
        val arabicLang = (data?.widgetLanguage ?: SalatWidgetStore.getLanguage(context)) == "ar"

        for (widgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.widget_salat_small)
            attachCommonClicks(context, views, SalatSmallWidgetProvider::class.java)
            applyBackgroundAndTint(views, colors, alpha)

            views.setTextViewText(R.id.widget_city, if (arabicLang) "سطات" else "Settat")
            views.setTextColor(R.id.widget_city, colors.accentText)

            if (data != null && snapshot != null) {
                views.setTextViewText(R.id.widget_next_name, snapshot.displayTitle)
                views.setTextViewText(R.id.widget_next_arabic, snapshot.displayArabic)
                views.setTextViewText(R.id.widget_next_time, snapshot.displayTime)
                views.setTextViewText(R.id.widget_countdown, snapshot.countdownText)
                views.setTextColor(R.id.widget_next_name, colors.primaryText)
                views.setTextColor(R.id.widget_next_arabic, colors.secondaryText)
                views.setTextColor(R.id.widget_next_time, colors.accentText)
                views.setTextColor(R.id.widget_countdown, colors.secondaryText)
                views.setProgressBar(R.id.widget_progress, 100, snapshot.progressPercent, false)
                views.setViewVisibility(
                    R.id.widget_ramadan_badge,
                    if (snapshot.isRamadanMode) View.VISIBLE else View.GONE,
                )
                views.setTextViewText(
                    R.id.widget_ramadan_badge,
                    if (arabicLang) "صيام" else "Fasting",
                )
            } else {
                views.setTextViewText(R.id.widget_next_name, if (arabicLang) "صلاة سطات" else "Settat Salat")
                views.setTextViewText(R.id.widget_next_arabic, "سطات")
                views.setTextViewText(R.id.widget_next_time, "--:--")
                views.setTextViewText(R.id.widget_countdown, if (arabicLang) "انقر للتحديث" else "Tap to sync")
                views.setTextColor(R.id.widget_next_name, colors.primaryText)
                views.setTextColor(R.id.widget_next_arabic, colors.secondaryText)
                views.setTextColor(R.id.widget_next_time, colors.accentText)
                views.setTextColor(R.id.widget_countdown, colors.secondaryText)
                views.setProgressBar(R.id.widget_progress, 100, 0, false)
                views.setViewVisibility(R.id.widget_ramadan_badge, View.GONE)
            }

            manager.updateAppWidget(widgetId, views)
        }
    }

    fun updateMediumWidgets(context: Context, manager: AppWidgetManager, appWidgetIds: IntArray) {
        val data = SalatWidgetStore.load(context)
        val snapshot = data?.let { SalatWidgetStore.computeSnapshot(it) }
        val colors = resolveThemeColors(data?.widgetTheme ?: SalatWidgetStore.getTheme(context))
        val alpha = ((data?.widgetOpacity ?: SalatWidgetStore.getOpacity(context)).coerceIn(0.4, 1.0) * 255).toInt()
        val arabicLang = (data?.widgetLanguage ?: SalatWidgetStore.getLanguage(context)) == "ar"

        for (widgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.widget_salat_medium)
            attachCommonClicks(context, views, SalatMediumWidgetProvider::class.java)
            applyBackgroundAndTint(views, colors, alpha)

            views.setTextColor(R.id.widget_hijri, colors.primaryText)
            views.setTextColor(R.id.widget_badge, colors.accentText)
            views.setInt(R.id.widget_badge, "setBackgroundResource", colors.pillNext)

            if (data != null && snapshot != null) {
                val cityStr = if (arabicLang) "سطات" else data.city
                val hijriStr = if (arabicLang) data.hijriArabicLabel else data.hijriLabel
                val header = if (hijriStr.isNotBlank()) "$cityStr · $hijriStr" else "$cityStr · ${data.country}"
                views.setTextViewText(R.id.widget_hijri, header)
                views.setTextViewText(
                    R.id.widget_badge,
                    "${snapshot.displayTitle} · ${snapshot.countdownText}",
                )

                val dhuhrLabel = if (snapshot.isFriday) {
                    if (arabicLang) "الجمعة" else "Jumu'ah"
                } else {
                    if (arabicLang) "الظهر" else "Dhuhr"
                }

                bindMediumColumn(
                    views,
                    colors,
                    R.id.col_fajr,
                    R.id.col_fajr_name,
                    R.id.col_fajr_time,
                    if (arabicLang) "الفجر" else "Fajr",
                    data.fajr,
                    isNext = snapshot.nextKey == "Fajr",
                    isPassed = snapshot.passedKeys.contains("Fajr"),
                )
                bindMediumColumn(
                    views,
                    colors,
                    R.id.col_dhuhr,
                    R.id.col_dhuhr_name,
                    R.id.col_dhuhr_time,
                    dhuhrLabel,
                    data.dhuhr,
                    isNext = snapshot.nextKey == "Dhuhr",
                    isPassed = snapshot.passedKeys.contains("Dhuhr"),
                )
                bindMediumColumn(
                    views,
                    colors,
                    R.id.col_asr,
                    R.id.col_asr_name,
                    R.id.col_asr_time,
                    if (arabicLang) "العصر" else "Asr",
                    data.asr,
                    isNext = snapshot.nextKey == "Asr",
                    isPassed = snapshot.passedKeys.contains("Asr"),
                )
                bindMediumColumn(
                    views,
                    colors,
                    R.id.col_maghrib,
                    R.id.col_maghrib_name,
                    R.id.col_maghrib_time,
                    if (arabicLang) "المغرب" else "Maghrib",
                    data.maghrib,
                    isNext = snapshot.nextKey == "Maghrib",
                    isPassed = snapshot.passedKeys.contains("Maghrib"),
                )
                bindMediumColumn(
                    views,
                    colors,
                    R.id.col_isha,
                    R.id.col_isha_name,
                    R.id.col_isha_time,
                    if (arabicLang) "العشاء" else "Isha",
                    data.isha,
                    isNext = snapshot.nextKey == "Isha",
                    isPassed = snapshot.passedKeys.contains("Isha"),
                )
            } else {
                views.setTextViewText(R.id.widget_hijri, if (arabicLang) "سطات · المغرب" else "Settat · Morocco")
                views.setTextViewText(R.id.widget_badge, if (arabicLang) "انقر للتحديث" else "Tap to sync")
            }

            manager.updateAppWidget(widgetId, views)
        }
    }

    fun updateLargeWidgets(context: Context, manager: AppWidgetManager, appWidgetIds: IntArray) {
        val data = SalatWidgetStore.load(context)
        val snapshot = data?.let { SalatWidgetStore.computeSnapshot(it) }
        val colors = resolveThemeColors(data?.widgetTheme ?: SalatWidgetStore.getTheme(context))
        val alpha = ((data?.widgetOpacity ?: SalatWidgetStore.getOpacity(context)).coerceIn(0.4, 1.0) * 255).toInt()
        val arabicLang = (data?.widgetLanguage ?: SalatWidgetStore.getLanguage(context)) == "ar"

        for (widgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.widget_salat_large)
            attachCommonClicks(context, views, SalatLargeWidgetProvider::class.java)
            applyBackgroundAndTint(views, colors, alpha)

            views.setTextViewText(R.id.widget_title, if (arabicLang) "سطات، المغرب" else "Settat, Morocco")
            views.setTextColor(R.id.widget_title, colors.primaryText)
            views.setTextColor(R.id.widget_dates, colors.secondaryText)
            views.setTextColor(R.id.widget_countdown, colors.accentText)

            if (data != null && snapshot != null) {
                val hijriStr = if (arabicLang) data.hijriArabicLabel else data.hijriLabel
                val dates = listOf(data.gregorianLabel, hijriStr)
                    .filter { it.isNotBlank() }
                    .joinToString(" · ")
                views.setTextViewText(R.id.widget_dates, dates.ifBlank { "Morocco · Method 21" })
                views.setTextViewText(
                    R.id.widget_countdown,
                    "${snapshot.displayTitle} ${snapshot.countdownText}",
                )
                views.setProgressBar(R.id.widget_progress, 100, snapshot.progressPercent, false)
                views.setViewVisibility(
                    R.id.widget_ramadan_badge,
                    if (snapshot.isRamadanMode) View.VISIBLE else View.GONE,
                )
                views.setTextViewText(
                    R.id.widget_ramadan_badge,
                    if (arabicLang) "رمضان" else "Ramadan",
                )

                val dhuhrPrimary = if (snapshot.isFriday) {
                    if (arabicLang) "الجمعة" else "Jumu'ah"
                } else {
                    if (arabicLang) "الظهر" else "Dhuhr"
                }
                val dhuhrSub = if (snapshot.isFriday) {
                    if (arabicLang) "Jumu'ah" else "الجمعة"
                } else {
                    if (arabicLang) "Dhuhr" else "الظهر"
                }

                bindLargeRow(
                    views, colors,
                    R.id.row_fajr, R.id.row_fajr_name, R.id.row_fajr_sub, R.id.row_fajr_time,
                    if (arabicLang) "الفجر" else "Fajr",
                    if (arabicLang) "Fajr" else "الفجر",
                    data.fajr, isNext = snapshot.nextKey == "Fajr",
                )
                bindLargeRow(
                    views, colors,
                    R.id.row_sunrise, R.id.row_sunrise_name, R.id.row_sunrise_sub, R.id.row_sunrise_time,
                    if (arabicLang) "الشروق" else "Sunrise",
                    if (arabicLang) "Sunrise" else "الشروق",
                    data.sunrise, isNext = false,
                )
                bindLargeRow(
                    views, colors,
                    R.id.row_dhuhr, R.id.row_dhuhr_name, R.id.row_dhuhr_sub, R.id.row_dhuhr_time,
                    dhuhrPrimary, dhuhrSub,
                    data.dhuhr, isNext = snapshot.nextKey == "Dhuhr",
                )
                bindLargeRow(
                    views, colors,
                    R.id.row_asr, R.id.row_asr_name, R.id.row_asr_sub, R.id.row_asr_time,
                    if (arabicLang) "العصر" else "Asr",
                    if (arabicLang) "Asr" else "العصر",
                    data.asr, isNext = snapshot.nextKey == "Asr",
                )
                bindLargeRow(
                    views, colors,
                    R.id.row_maghrib, R.id.row_maghrib_name, R.id.row_maghrib_sub, R.id.row_maghrib_time,
                    if (arabicLang) "المغرب" else "Maghrib",
                    if (arabicLang) "Maghrib" else "المغرب",
                    data.maghrib, isNext = snapshot.nextKey == "Maghrib",
                )
                bindLargeRow(
                    views, colors,
                    R.id.row_isha, R.id.row_isha_name, R.id.row_isha_sub, R.id.row_isha_time,
                    if (arabicLang) "العشاء" else "Isha",
                    if (arabicLang) "Isha" else "العشاء",
                    data.isha, isNext = snapshot.nextKey == "Isha",
                )

                views.setTextViewText(
                    R.id.widget_imsak,
                    if (arabicLang) "الإمساك: ${data.imsak}" else "Imsak: ${data.imsak}",
                )
                views.setTextViewText(
                    R.id.widget_midnight,
                    if (arabicLang) "منتصف الليل: ${data.midnight}" else "Midnight: ${data.midnight}",
                )
                views.setTextColor(R.id.widget_imsak, if (snapshot.isRamadanMode) colors.accentText else colors.secondaryText)
                views.setTextColor(R.id.widget_midnight, colors.secondaryText)
            } else {
                views.setTextViewText(R.id.widget_dates, if (arabicLang) "انقر لتحديث أوقات سطات" else "Tap to load Settat timings")
                views.setTextViewText(R.id.widget_countdown, "--:--")
                views.setProgressBar(R.id.widget_progress, 100, 0, false)
                views.setViewVisibility(R.id.widget_ramadan_badge, View.GONE)
            }

            manager.updateAppWidget(widgetId, views)
        }
    }

    private fun resolveThemeColors(theme: String): WidgetThemeColors {
        return when (theme) {
            "black" -> WidgetThemeColors(
                bgDrawable = R.drawable.widget_bg_black,
                pillNormal = R.drawable.widget_pill_normal,
                pillNext = R.drawable.widget_pill_next,
                primaryText = Color.WHITE,
                secondaryText = Color.parseColor("#CCFFFFFF"),
                mutedText = Color.parseColor("#88FFFFFF"),
                accentText = Color.parseColor("#FFD4AF37"),
            )
            "white" -> WidgetThemeColors(
                bgDrawable = R.drawable.widget_bg_white,
                pillNormal = R.drawable.widget_pill_normal_light,
                pillNext = R.drawable.widget_pill_next_light,
                primaryText = Color.parseColor("#FF102A1E"),
                secondaryText = Color.parseColor("#FF3E5A4C"),
                mutedText = Color.parseColor("#FF7B8E84"),
                accentText = Color.parseColor("#FF0F5132"),
            )
            "gold" -> WidgetThemeColors(
                bgDrawable = R.drawable.widget_bg_gold,
                pillNormal = R.drawable.widget_pill_normal_light,
                pillNext = R.drawable.widget_pill_next_light,
                primaryText = Color.parseColor("#FF231902"),
                secondaryText = Color.parseColor("#FF4A3806"),
                mutedText = Color.parseColor("#FF735D1E"),
                accentText = Color.parseColor("#FF0B3D2E"),
            )
            else -> WidgetThemeColors(
                bgDrawable = R.drawable.widget_bg_emerald,
                pillNormal = R.drawable.widget_pill_normal,
                pillNext = R.drawable.widget_pill_next,
                primaryText = Color.WHITE,
                secondaryText = Color.parseColor("#CCFFFFFF"),
                mutedText = Color.parseColor("#88FFFFFF"),
                accentText = Color.parseColor("#FFD4AF37"),
            )
        }
    }

    private fun applyBackgroundAndTint(
        views: RemoteViews,
        colors: WidgetThemeColors,
        alpha: Int,
    ) {
        views.setImageViewResource(R.id.widget_bg_image, colors.bgDrawable)
        views.setInt(R.id.widget_bg_image, "setImageAlpha", alpha)
        views.setInt(R.id.widget_refresh, "setColorFilter", colors.primaryText)
    }

    private fun bindMediumColumn(
        views: RemoteViews,
        colors: WidgetThemeColors,
        containerId: Int,
        nameId: Int,
        timeId: Int,
        nameText: String,
        timeText: String,
        isNext: Boolean,
        isPassed: Boolean,
    ) {
        views.setTextViewText(nameId, nameText)
        views.setTextViewText(timeId, timeText)
        views.setInt(
            containerId,
            "setBackgroundResource",
            if (isNext) colors.pillNext else colors.pillNormal,
        )
        val nameColor = when {
            isNext -> colors.accentText
            isPassed -> colors.mutedText
            else -> colors.secondaryText
        }
        val timeColor = when {
            isNext -> colors.accentText
            isPassed -> colors.mutedText
            else -> colors.primaryText
        }
        views.setTextColor(nameId, nameColor)
        views.setTextColor(timeId, timeColor)
    }

    private fun bindLargeRow(
        views: RemoteViews,
        colors: WidgetThemeColors,
        rowId: Int,
        nameId: Int,
        subId: Int,
        timeId: Int,
        nameText: String,
        subText: String,
        timeText: String,
        isNext: Boolean,
    ) {
        views.setTextViewText(nameId, nameText)
        views.setTextViewText(subId, subText)
        views.setTextViewText(timeId, timeText)
        views.setInt(
            rowId,
            "setBackgroundResource",
            if (isNext) colors.pillNext else colors.pillNormal,
        )
        val textColor = if (isNext) colors.accentText else colors.primaryText
        views.setTextColor(nameId, textColor)
        views.setTextColor(subId, colors.secondaryText)
        views.setTextColor(timeId, textColor)
    }

    private fun attachCommonClicks(
        context: Context,
        views: RemoteViews,
        providerClass: Class<*>,
    ) {
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }

        val launchIntent = Intent(context, MainActivity::class.java).apply {
            this.flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val openPending = PendingIntent.getActivity(context, 0, launchIntent, flags)
        views.setOnClickPendingIntent(R.id.widget_root, openPending)

        val refreshIntent = Intent(context, providerClass).apply {
            action = ACTION_REFRESH_WIDGET
        }
        val refreshPending = PendingIntent.getBroadcast(
            context,
            providerClass.name.hashCode(),
            refreshIntent,
            flags,
        )
        views.setOnClickPendingIntent(R.id.widget_refresh, refreshPending)
    }
}

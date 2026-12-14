package com.example.salat

import android.content.Context
import android.content.SharedPreferences
import org.json.JSONObject
import java.io.BufferedReader
import java.io.InputStreamReader
import java.net.HttpURLConnection
import java.net.URL
import java.util.Calendar
import java.util.Locale
import kotlin.math.max

data class SalatWidgetData(
    val dateIso: String,
    val city: String,
    val country: String,
    val timezone: String,
    val methodName: String,
    val gregorianLabel: String,
    val hijriLabel: String,
    val hijriArabicLabel: String,
    val imsak: String,
    val midnight: String,
    val fajr: String,
    val sunrise: String,
    val dhuhr: String,
    val asr: String,
    val maghrib: String,
    val isha: String,
    val ramadanMode: Boolean,
    val isFriday: Boolean,
    val widgetTheme: String,
    val widgetOpacity: Double,
    val widgetLanguage: String,
)

data class SalatWidgetSnapshot(
    val nextKey: String,
    val displayTitle: String,
    val displayArabic: String,
    val displayTime: String,
    val countdownText: String,
    val progressPercent: Int,
    val passedKeys: Set<String>,
    val isRamadanMode: Boolean,
    val isFriday: Boolean,
)

object SalatWidgetStore {
    private const val PREFS_NAME = "salat_widget_prefs"
    private const val KEY_PAYLOAD_JSON = "payload_json"
    private const val KEY_RAMADAN_MODE = "ramadan_mode"
    private const val KEY_THEME = "widget_theme"
    private const val KEY_OPACITY = "widget_opacity"
    private const val KEY_LANGUAGE = "widget_language"

    private val timeRegex = Regex("""(\d{1,2}):(\d{2})""")

    private fun prefs(context: Context): SharedPreferences =
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    fun saveFromMap(context: Context, map: Map<*, *>) {
        val json = JSONObject()
        for ((k, v) in map) {
            if (k != null && v != null) {
                json.put(k.toString(), v)
            }
        }
        val ramadan = json.optBoolean("ramadanMode", getRamadanMode(context))
        val theme = json.optString("widgetTheme", getTheme(context))
        val opacity = json.optDouble("widgetOpacity", getOpacity(context)).coerceIn(0.4, 1.0)
        val language = json.optString("widgetLanguage", getLanguage(context))

        prefs(context).edit()
            .putString(KEY_PAYLOAD_JSON, json.toString())
            .putBoolean(KEY_RAMADAN_MODE, ramadan)
            .putString(KEY_THEME, theme)
            .putFloat(KEY_OPACITY, opacity.toFloat())
            .putString(KEY_LANGUAGE, language)
            .apply()
    }

    fun setRamadanMode(context: Context, enabled: Boolean) {
        val editor = prefs(context).edit().putBoolean(KEY_RAMADAN_MODE, enabled)
        updatePayloadField(context, editor) { json ->
            json.put("ramadanMode", enabled)
        }
        editor.apply()
    }

    fun setCustomization(context: Context, theme: String, opacity: Double, language: String) {
        val clamped = opacity.coerceIn(0.4, 1.0)
        val editor = prefs(context).edit()
            .putString(KEY_THEME, theme)
            .putFloat(KEY_OPACITY, clamped.toFloat())
            .putString(KEY_LANGUAGE, language)
        updatePayloadField(context, editor) { json ->
            json.put("widgetTheme", theme)
            json.put("widgetOpacity", clamped)
            json.put("widgetLanguage", language)
        }
        editor.apply()
    }

    private fun updatePayloadField(
        context: Context,
        editor: SharedPreferences.Editor,
        mutate: (JSONObject) -> Unit,
    ) {
        val raw = prefs(context).getString(KEY_PAYLOAD_JSON, null)
        if (!raw.isNullOrBlank()) {
            try {
                val json = JSONObject(raw)
                mutate(json)
                editor.putString(KEY_PAYLOAD_JSON, json.toString())
            } catch (_: Exception) {
            }
        }
    }

    fun getRamadanMode(context: Context): Boolean =
        prefs(context).getBoolean(KEY_RAMADAN_MODE, false)

    fun getTheme(context: Context): String =
        prefs(context).getString(KEY_THEME, "emerald") ?: "emerald"

    fun getOpacity(context: Context): Double =
        prefs(context).getFloat(KEY_OPACITY, 1.0f).toDouble().coerceIn(0.4, 1.0)

    fun getLanguage(context: Context): String =
        prefs(context).getString(KEY_LANGUAGE, "en") ?: "en"

    fun load(context: Context): SalatWidgetData? {
        val raw = prefs(context).getString(KEY_PAYLOAD_JSON, null) ?: return null
        return try {
            val json = JSONObject(raw)
            val isFriday = json.optBoolean(
                "isFriday",
                Calendar.getInstance().get(Calendar.DAY_OF_WEEK) == Calendar.FRIDAY,
            )
            SalatWidgetData(
                dateIso = json.optString("dateIso", ""),
                city = json.optString("city", "Settat"),
                country = json.optString("country", "Morocco"),
                timezone = json.optString("timezone", "Africa/Casablanca"),
                methodName = json.optString("methodName", "Morocco"),
                gregorianLabel = json.optString("gregorianLabel", ""),
                hijriLabel = json.optString("hijriLabel", ""),
                hijriArabicLabel = json.optString("hijriArabicLabel", ""),
                imsak = json.optString("imsak", "--:--"),
                midnight = json.optString("midnight", "--:--"),
                fajr = json.optString("fajr", "--:--"),
                sunrise = json.optString("sunrise", "--:--"),
                dhuhr = json.optString("dhuhr", "--:--"),
                asr = json.optString("asr", "--:--"),
                maghrib = json.optString("maghrib", "--:--"),
                isha = json.optString("isha", "--:--"),
                ramadanMode = getRamadanMode(context),
                isFriday = isFriday,
                widgetTheme = getTheme(context),
                widgetOpacity = getOpacity(context),
                widgetLanguage = getLanguage(context),
            )
        } catch (_: Exception) {
            null
        }
    }

    fun todayIso(): String {
        val cal = Calendar.getInstance()
        return String.format(
            Locale.US,
            "%04d-%02d-%02d",
            cal.get(Calendar.YEAR),
            cal.get(Calendar.MONTH) + 1,
            cal.get(Calendar.DAY_OF_MONTH),
        )
    }

    fun needsRefresh(context: Context): Boolean {
        val data = load(context) ?: return true
        return data.dateIso != todayIso()
    }

    fun computeSnapshot(data: SalatWidgetData, now: Calendar = Calendar.getInstance()): SalatWidgetSnapshot {
        val friday = data.isFriday || now.get(Calendar.DAY_OF_WEEK) == Calendar.FRIDAY
        val arabicLang = data.widgetLanguage == "ar"

        val dhuhrEn = if (friday) "Jumu'ah" else "Dhuhr"
        val dhuhrAr = if (friday) "الجمعة" else "الظهر"

        val obligatory = listOf(
            Triple("Fajr", "الفجر", data.fajr),
            Triple("Dhuhr", dhuhrAr, data.dhuhr),
            Triple("Asr", "العصر", data.asr),
            Triple("Maghrib", "المغرب", data.maghrib),
            Triple("Isha", "العشاء", data.isha),
        )

        val nowMs = now.timeInMillis
        val passed = mutableSetOf<String>()

        var nextIdx = -1
        for (i in obligatory.indices) {
            val cal = calendarForTime(now, obligatory[i].third)
            if (cal != null && cal.timeInMillis > nowMs) {
                nextIdx = i
                break
            } else {
                passed.add(obligatory[i].first)
            }
        }

        val nextPrayer = if (nextIdx >= 0) obligatory[nextIdx] else obligatory.first()
        val nextEnName = if (nextPrayer.first == "Dhuhr") dhuhrEn else nextPrayer.first
        val targetPrayerCal = if (nextIdx >= 0) {
            calendarForTime(now, nextPrayer.third) ?: now
        } else {
            (calendarForTime(now, obligatory.first().third) ?: now).apply {
                add(Calendar.DAY_OF_MONTH, 1)
            }
        }

        val prevPrayerCal = when {
            nextIdx == 0 -> (calendarForTime(now, obligatory.last().third) ?: now).apply {
                add(Calendar.DAY_OF_MONTH, -1)
            }
            nextIdx > 0 -> calendarForTime(now, obligatory[nextIdx - 1].third) ?: now
            else -> calendarForTime(now, obligatory.last().third) ?: now
        }

        val prayerProgress = elapsedPercent(prevPrayerCal.timeInMillis, targetPrayerCal.timeInMillis, nowMs)
        val prayerCountdown = formatRemaining(targetPrayerCal.timeInMillis - nowMs, arabicLang)

        if (!data.ramadanMode) {
            return SalatWidgetSnapshot(
                nextKey = nextPrayer.first,
                displayTitle = if (arabicLang) nextPrayer.second else nextEnName,
                displayArabic = if (arabicLang) nextEnName else nextPrayer.second,
                displayTime = nextPrayer.third,
                countdownText = prayerCountdown,
                progressPercent = prayerProgress,
                passedKeys = passed,
                isRamadanMode = false,
                isFriday = friday,
            )
        }

        val imsakTimeStr = if (data.imsak == "--:--") data.fajr else data.imsak
        val imsakCal = calendarForTime(now, imsakTimeStr)
        val fajrCal = calendarForTime(now, data.fajr)
        val maghribCal = calendarForTime(now, data.maghrib)

        if (imsakCal != null && fajrCal != null && maghribCal != null) {
            val imsakMs = imsakCal.timeInMillis
            val fajrMs = fajrCal.timeInMillis
            val maghribMs = maghribCal.timeInMillis

            return when {
                nowMs < imsakMs -> {
                    val prevMaghrib = (maghribCal.clone() as Calendar).apply { add(Calendar.DAY_OF_MONTH, -1) }
                    SalatWidgetSnapshot(
                        nextKey = nextPrayer.first,
                        displayTitle = if (arabicLang) "الإمساك" else "Imsak (Suhoor)",
                        displayArabic = if (arabicLang) "Suhoor" else "الإمساك",
                        displayTime = imsakTimeStr,
                        countdownText = formatRemaining(imsakMs - nowMs, arabicLang),
                        progressPercent = elapsedPercent(prevMaghrib.timeInMillis, imsakMs, nowMs),
                        passedKeys = passed,
                        isRamadanMode = true,
                        isFriday = friday,
                    )
                }
                nowMs < fajrMs -> SalatWidgetSnapshot(
                    nextKey = nextPrayer.first,
                    displayTitle = if (arabicLang) "الفجر" else "Fajr Adhan",
                    displayArabic = if (arabicLang) "Fajr" else "الفجر",
                    displayTime = data.fajr,
                    countdownText = formatRemaining(fajrMs - nowMs, arabicLang),
                    progressPercent = elapsedPercent(imsakMs, fajrMs, nowMs),
                    passedKeys = passed,
                    isRamadanMode = true,
                    isFriday = friday,
                )
                nowMs < maghribMs -> SalatWidgetSnapshot(
                    nextKey = nextPrayer.first,
                    displayTitle = if (arabicLang) "الإفطار · المغرب" else "Iftar (Maghrib)",
                    displayArabic = if (arabicLang) "Iftar" else "الإفطار · المغرب",
                    displayTime = data.maghrib,
                    countdownText = formatRemaining(maghribMs - nowMs, arabicLang),
                    progressPercent = elapsedPercent(fajrMs, maghribMs, nowMs),
                    passedKeys = passed,
                    isRamadanMode = true,
                    isFriday = friday,
                )
                else -> {
                    val tomorrowImsak = (imsakCal.clone() as Calendar).apply { add(Calendar.DAY_OF_MONTH, 1) }
                    SalatWidgetSnapshot(
                        nextKey = nextPrayer.first,
                        displayTitle = if (arabicLang) "الإمساك غداً" else "Next Imsak",
                        displayArabic = if (arabicLang) "Next Suhoor" else "الإمساك غداً",
                        displayTime = imsakTimeStr,
                        countdownText = formatRemaining(tomorrowImsak.timeInMillis - nowMs, arabicLang),
                        progressPercent = elapsedPercent(maghribMs, tomorrowImsak.timeInMillis, nowMs),
                        passedKeys = passed,
                        isRamadanMode = true,
                        isFriday = friday,
                    )
                }
            }
        }

        return SalatWidgetSnapshot(
            nextKey = nextPrayer.first,
            displayTitle = if (arabicLang) nextPrayer.second else nextEnName,
            displayArabic = if (arabicLang) nextEnName else nextPrayer.second,
            displayTime = nextPrayer.third,
            countdownText = prayerCountdown,
            progressPercent = prayerProgress,
            passedKeys = passed,
            isRamadanMode = true,
            isFriday = friday,
        )
    }

    fun fetchTodayFromApi(context: Context): SalatWidgetData? {
        val now = Calendar.getInstance()
        val dd = String.format(Locale.US, "%02d", now.get(Calendar.DAY_OF_MONTH))
        val mm = String.format(Locale.US, "%02d", now.get(Calendar.MONTH) + 1)
        val yyyy = String.format(Locale.US, "%04d", now.get(Calendar.YEAR))

        val url = URL("https://api.aladhan.com/v1/timingsByCity/$dd-$mm-$yyyy?city=Settat&country=Morocco&method=21")
        var connection: HttpURLConnection? = null
        return try {
            connection = (url.openConnection() as HttpURLConnection).apply {
                requestMethod = "GET"
                connectTimeout = 10000
                readTimeout = 10000
                setRequestProperty("Accept", "application/json")
            }
            if (connection.responseCode != HttpURLConnection.HTTP_OK) {
                return null
            }
            val body = BufferedReader(InputStreamReader(connection.inputStream, Charsets.UTF_8)).use {
                it.readText()
            }
            val root = JSONObject(body)
            if (root.optInt("code", -1) != 200) return null
            val data = root.optJSONObject("data") ?: return null
            val timings = data.optJSONObject("timings") ?: return null
            val dateObj = data.optJSONObject("date") ?: return null
            val meta = data.optJSONObject("meta")

            val readable = dateObj.optString("readable", "$dd-$mm-$yyyy")
            val weekday = dateObj.optJSONObject("gregorian")
                ?.optJSONObject("weekday")
                ?.optString("en", "")
                .orEmpty()
            val gregorianLabel = if (weekday.isNotEmpty()) "$weekday, $readable" else readable

            val hijriObj = dateObj.optJSONObject("hijri")
            val hijriDay = hijriObj?.optString("day", "").orEmpty()
            val hijriMonthEn = hijriObj?.optJSONObject("month")?.optString("en", "").orEmpty()
            val hijriMonthAr = hijriObj?.optJSONObject("month")?.optString("ar", "").orEmpty()
            val hijriYear = hijriObj?.optString("year", "").orEmpty()
            val hijriAbbr = hijriObj?.optJSONObject("designation")?.optString("abbreviated", "AH") ?: "AH"

            val hijriLabel = listOf(hijriDay, hijriMonthEn, if (hijriYear.isNotEmpty()) "$hijriYear $hijriAbbr" else "")
                .filter { it.isNotBlank() }
                .joinToString(" ")
            val hijriArabicLabel = listOf(hijriDay, hijriMonthAr, hijriYear)
                .filter { it.isNotBlank() }
                .joinToString(" ")

            val ramadanMode = getRamadanMode(context)
            val theme = getTheme(context)
            val opacity = getOpacity(context)
            val language = getLanguage(context)
            val isFriday = now.get(Calendar.DAY_OF_WEEK) == Calendar.FRIDAY

            val parsed = SalatWidgetData(
                dateIso = "$yyyy-$mm-$dd",
                city = "Settat",
                country = "Morocco",
                timezone = meta?.optString("timezone", "Africa/Casablanca") ?: "Africa/Casablanca",
                methodName = meta?.optJSONObject("method")?.optString("name", "Morocco") ?: "Morocco",
                gregorianLabel = gregorianLabel,
                hijriLabel = hijriLabel,
                hijriArabicLabel = hijriArabicLabel,
                imsak = sanitizeTime(timings.optString("Imsak", "")),
                midnight = sanitizeTime(timings.optString("Midnight", "")),
                fajr = sanitizeTime(timings.optString("Fajr", "")),
                sunrise = sanitizeTime(timings.optString("Sunrise", "")),
                dhuhr = sanitizeTime(timings.optString("Dhuhr", "")),
                asr = sanitizeTime(timings.optString("Asr", "")),
                maghrib = sanitizeTime(timings.optString("Maghrib", "")),
                isha = sanitizeTime(timings.optString("Isha", "")),
                ramadanMode = ramadanMode,
                isFriday = isFriday,
                widgetTheme = theme,
                widgetOpacity = opacity,
                widgetLanguage = language,
            )

            val payload = JSONObject().apply {
                put("dateIso", parsed.dateIso)
                put("city", parsed.city)
                put("country", parsed.country)
                put("timezone", parsed.timezone)
                put("methodName", parsed.methodName)
                put("gregorianLabel", parsed.gregorianLabel)
                put("hijriLabel", parsed.hijriLabel)
                put("hijriArabicLabel", parsed.hijriArabicLabel)
                put("imsak", parsed.imsak)
                put("midnight", parsed.midnight)
                put("fajr", parsed.fajr)
                put("sunrise", parsed.sunrise)
                put("dhuhr", parsed.dhuhr)
                put("asr", parsed.asr)
                put("maghrib", parsed.maghrib)
                put("isha", parsed.isha)
                put("ramadanMode", ramadanMode)
                put("isFriday", isFriday)
                put("widgetTheme", theme)
                put("widgetOpacity", opacity)
                put("widgetLanguage", language)
            }
            prefs(context).edit().putString(KEY_PAYLOAD_JSON, payload.toString()).apply()
            parsed
        } catch (_: Exception) {
            null
        } finally {
            connection?.disconnect()
        }
    }

    private fun sanitizeTime(raw: String): String {
        val match = timeRegex.find(raw) ?: return "--:--"
        val h = match.groupValues[1].toIntOrNull() ?: return "--:--"
        val m = match.groupValues[2].toIntOrNull() ?: return "--:--"
        if (h !in 0..23 || m !in 0..59) return "--:--"
        return String.format(Locale.US, "%02d:%02d", h, m)
    }

    private fun calendarForTime(base: Calendar, hhMm: String): Calendar? {
        val match = timeRegex.find(hhMm) ?: return null
        val h = match.groupValues[1].toIntOrNull() ?: return null
        val m = match.groupValues[2].toIntOrNull() ?: return null
        if (h !in 0..23 || m !in 0..59) return null
        return (base.clone() as Calendar).apply {
            set(Calendar.HOUR_OF_DAY, h)
            set(Calendar.MINUTE, m)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }
    }

    private fun elapsedPercent(startMs: Long, endMs: Long, nowMs: Long): Int {
        val total = endMs - startMs
        if (total <= 0L) return 0
        val ratio = ((nowMs - startMs).toDouble() / total.toDouble()).coerceIn(0.0, 1.0)
        return (ratio * 100.0).toInt()
    }

    private fun formatRemaining(diffMs: Long, arabic: Boolean): String {
        val totalMin = max(0L, diffMs / 60000L)
        if (totalMin < 1L) return if (arabic) "الآن" else "Now"
        val hours = totalMin / 60L
        val mins = totalMin % 60L
        return if (arabic) {
            if (hours > 0L) {
                String.format(Locale.US, "بعد %dس %02dد", hours, mins)
            } else {
                String.format(Locale.US, "بعد %dد", mins)
            }
        } else {
            if (hours > 0L) {
                String.format(Locale.US, "in %dh %02dm", hours, mins)
            } else {
                String.format(Locale.US, "in %dm", mins)
            }
        }
    }
}

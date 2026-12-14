import SwiftUI
import WidgetKit

private let appGroupSuite = "group.com.example.salat"
private let payloadKey = "salat_widget_payload"
private let ramadanKey = "salat_ramadan_mode"
private let themeKey = "salat_widget_theme"
private let opacityKey = "salat_widget_opacity"
private let languageKey = "salat_widget_language"

struct SalatPayload: Codable {
    let dateIso: String
    let city: String
    let country: String
    let timezone: String
    let methodName: String
    let gregorianLabel: String
    let hijriLabel: String
    let hijriArabicLabel: String
    let imsak: String
    let midnight: String
    let ramadanMode: Bool
    let isFriday: Bool?
    let widgetTheme: String?
    let widgetOpacity: Double?
    let widgetLanguage: String?
    let fajr: String
    let sunrise: String
    let dhuhr: String
    let asr: String
    let maghrib: String
    let isha: String
}

struct SalatTimelineEntry: TimelineEntry {
    let date: Date
    let payload: SalatPayload?
    let ramadanMode: Bool
    let themeName: String
    let opacity: Double
    let language: String
}

struct SalatTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> SalatTimelineEntry {
        SalatTimelineEntry(
            date: Date(),
            payload: samplePayload(),
            ramadanMode: false,
            themeName: "emerald",
            opacity: 1.0,
            language: "en"
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (SalatTimelineEntry) -> Void) {
        let loaded = loadStoredData()
        completion(
            SalatTimelineEntry(
                date: Date(),
                payload: loaded.payload ?? samplePayload(),
                ramadanMode: loaded.ramadan,
                themeName: loaded.theme,
                opacity: loaded.opacity,
                language: loaded.language
            )
        )
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SalatTimelineEntry>) -> Void) {
        let now = Date()
        let loaded = loadStoredData()
        let payload = loaded.payload ?? samplePayload()

        var entries: [SalatTimelineEntry] = [
            SalatTimelineEntry(
                date: now,
                payload: payload,
                ramadanMode: loaded.ramadan,
                themeName: loaded.theme,
                opacity: loaded.opacity,
                language: loaded.language
            )
        ]

        let transitionTimes = [payload.imsak, payload.fajr, payload.dhuhr, payload.asr, payload.maghrib, payload.isha]
        for timeStr in transitionTimes {
            if let transitionDate = dateForTime(timeStr, relativeTo: now), transitionDate > now {
                entries.append(
                    SalatTimelineEntry(
                        date: transitionDate,
                        payload: payload,
                        ramadanMode: loaded.ramadan,
                        themeName: loaded.theme,
                        opacity: loaded.opacity,
                        language: loaded.language
                    )
                )
            }
        }

        let nextMidnight = Calendar.current.startOfDay(for: now).addingTimeInterval(86400)
        completion(Timeline(entries: entries, policy: .after(nextMidnight)))
    }

    private func loadStoredData() -> (payload: SalatPayload?, ramadan: Bool, theme: String, opacity: Double, language: String) {
        let defaults = UserDefaults(suiteName: appGroupSuite) ?? UserDefaults.standard
        let ramadan = defaults.bool(forKey: ramadanKey)
        let theme = defaults.string(forKey: themeKey) ?? "emerald"
        let storedOpacity = defaults.object(forKey: opacityKey) as? Double ?? 1.0
        let opacity = min(1.0, max(0.4, storedOpacity))
        let language = defaults.string(forKey: languageKey) ?? "en"

        guard let raw = defaults.string(forKey: payloadKey),
              let data = raw.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(SalatPayload.self, from: data) else {
            return (nil, ramadan, theme, opacity, language)
        }
        return (
            decoded,
            ramadan,
            decoded.widgetTheme ?? theme,
            min(1.0, max(0.4, decoded.widgetOpacity ?? opacity)),
            decoded.widgetLanguage ?? language
        )
    }

    private func samplePayload() -> SalatPayload {
        SalatPayload(
            dateIso: "2026-12-12",
            city: "Settat",
            country: "Morocco",
            timezone: "Africa/Casablanca",
            methodName: "Morocco",
            gregorianLabel: "Saturday, 12 Dec 2026",
            hijriLabel: "3 Rajab 1448 AH",
            hijriArabicLabel: "3 رَجَب 1448",
            imsak: "05:41",
            midnight: "00:24",
            ramadanMode: false,
            isFriday: false,
            widgetTheme: "emerald",
            widgetOpacity: 1.0,
            widgetLanguage: "en",
            fajr: "05:51",
            sunrise: "07:24",
            dhuhr: "12:29",
            asr: "15:06",
            maghrib: "17:29",
            isha: "18:48"
        )
    }
}

private struct WidgetPalette {
    let startColor: Color
    let endColor: Color
    let primaryText: Color
    let secondaryText: Color
    let accentText: Color
    let pillBg: Color
    let pillHighlightBg: Color

    static func forTheme(_ name: String, opacity: Double) -> WidgetPalette {
        switch name {
        case "black":
            return WidgetPalette(
                startColor: Color(red: 12 / 255, green: 13 / 255, blue: 16 / 255).opacity(opacity),
                endColor: Color(red: 28 / 255, green: 32 / 255, blue: 38 / 255).opacity(opacity),
                primaryText: .white,
                secondaryText: .white.opacity(0.75),
                accentText: Color(red: 212 / 255, green: 175 / 255, blue: 55 / 255),
                pillBg: Color.white.opacity(0.1),
                pillHighlightBg: Color(red: 212 / 255, green: 175 / 255, blue: 55 / 255).opacity(0.22)
            )
        case "white":
            return WidgetPalette(
                startColor: Color.white.opacity(opacity),
                endColor: Color(red: 243 / 255, green: 239 / 255, blue: 230 / 255).opacity(opacity),
                primaryText: Color(red: 16 / 255, green: 42 / 255, blue: 30 / 255),
                secondaryText: Color(red: 62 / 255, green: 90 / 255, blue: 76 / 255),
                accentText: Color(red: 15 / 255, green: 81 / 255, blue: 50 / 255),
                pillBg: Color(red: 15 / 255, green: 81 / 255, blue: 50 / 255).opacity(0.08),
                pillHighlightBg: Color(red: 15 / 255, green: 81 / 255, blue: 50 / 255).opacity(0.18)
            )
        case "gold":
            return WidgetPalette(
                startColor: Color(red: 245 / 255, green: 215 / 255, blue: 127 / 255).opacity(opacity),
                endColor: Color(red: 212 / 255, green: 175 / 255, blue: 55 / 255).opacity(opacity),
                primaryText: Color(red: 35 / 255, green: 25 / 255, blue: 2 / 255),
                secondaryText: Color(red: 74 / 255, green: 56 / 255, blue: 6 / 255),
                accentText: Color(red: 11 / 255, green: 61 / 255, blue: 46 / 255),
                pillBg: Color(red: 35 / 255, green: 25 / 255, blue: 2 / 255).opacity(0.1),
                pillHighlightBg: Color(red: 11 / 255, green: 61 / 255, blue: 46 / 255).opacity(0.18)
            )
        default:
            return WidgetPalette(
                startColor: Color(red: 11 / 255, green: 61 / 255, blue: 46 / 255).opacity(opacity),
                endColor: Color(red: 20 / 255, green: 108 / 255, blue: 67 / 255).opacity(opacity),
                primaryText: .white,
                secondaryText: .white.opacity(0.75),
                accentText: Color(red: 212 / 255, green: 175 / 255, blue: 55 / 255),
                pillBg: Color.white.opacity(0.1),
                pillHighlightBg: Color(red: 212 / 255, green: 175 / 255, blue: 55 / 255).opacity(0.22)
            )
        }
    }
}

struct SalatWidgetEntryView: View {
    @Environment(\.widgetFamily) var family
    let entry: SalatTimelineEntry

    var body: some View {
        let payload = entry.payload
        let isArabic = entry.language == "ar"
        let palette = WidgetPalette.forTheme(entry.themeName, opacity: entry.opacity)
        let snapshot = computeWidgetSnapshot(
            payload: payload,
            now: entry.date,
            ramadanMode: entry.ramadanMode,
            isArabic: isArabic
        )

        Group {
            switch family {
            case .systemSmall:
                smallView(payload: payload, snapshot: snapshot, palette: palette, isArabic: isArabic)
            case .systemMedium:
                mediumView(payload: payload, snapshot: snapshot, palette: palette, isArabic: isArabic)
            case .systemLarge:
                largeView(payload: payload, snapshot: snapshot, palette: palette, isArabic: isArabic)
            case .accessoryInline:
                Text("\(snapshot.shortTitle) · \(snapshot.displayTime) (\(snapshot.remainingShort))")
            case .accessoryCircular:
                Gauge(value: snapshot.progress) {
                    Image(systemName: "moon.stars.fill")
                } currentValueLabel: {
                    Text(snapshot.displayTime)
                        .font(.system(size: 10, weight: .bold))
                }
                .gaugeStyle(.accessoryCircular)
            default:
                smallView(payload: payload, snapshot: snapshot, palette: palette, isArabic: isArabic)
            }
        }
        .environment(\.layoutDirection, isArabic ? .rightToLeft : .leftToRight)
    }

    @ViewBuilder
    private func smallView(payload: SalatPayload?, snapshot: WidgetSnapshot, palette: WidgetPalette, isArabic: Bool) -> some View {
        ZStack {
            LinearGradient(colors: [palette.startColor, palette.endColor], startPoint: .topLeading, endPoint: .bottomTrailing)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(isArabic ? "سطات" : (payload?.city ?? "Settat"))
                        .font(.caption.bold())
                        .foregroundColor(palette.accentText)
                    Spacer()
                    if entry.ramadanMode {
                        Text(isArabic ? "صيام" : "Fasting")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(palette.accentText)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(palette.pillHighlightBg)
                            .cornerRadius(6)
                    }
                }
                Spacer()
                Text(snapshot.displayTitle)
                    .font(.headline.bold())
                    .foregroundColor(palette.primaryText)
                    .lineLimit(1)
                Text(snapshot.displaySub)
                    .font(.caption)
                    .foregroundColor(palette.secondaryText)
                HStack(alignment: .firstTextBaseline) {
                    Text(snapshot.displayTime)
                        .font(.title3.bold())
                        .foregroundColor(palette.accentText)
                    Spacer()
                    Text(snapshot.remainingShort)
                        .font(.caption2.bold())
                        .foregroundColor(palette.secondaryText)
                }
                ProgressView(value: snapshot.progress)
                    .tint(palette.accentText)
            }
            .padding(14)
        }
    }

    @ViewBuilder
    private func mediumView(payload: SalatPayload?, snapshot: WidgetSnapshot, palette: WidgetPalette, isArabic: Bool) -> some View {
        ZStack {
            LinearGradient(colors: [palette.startColor, palette.endColor], startPoint: .topLeading, endPoint: .bottomTrailing)
            VStack(spacing: 10) {
                HStack {
                    let cityStr = isArabic ? "سطات" : (payload?.city ?? "Settat")
                    let hijriStr = isArabic ? (payload?.hijriArabicLabel ?? "") : (payload?.hijriLabel ?? "")
                    Text("\(cityStr) · \(hijriStr)")
                        .font(.caption.bold())
                        .foregroundColor(palette.primaryText)
                        .lineLimit(1)
                    Spacer()
                    Text("\(snapshot.shortTitle) · \(snapshot.remainingShort)")
                        .font(.caption2.bold())
                        .foregroundColor(palette.accentText)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(palette.pillHighlightBg)
                        .cornerRadius(8)
                }
                HStack(spacing: 6) {
                    ForEach(snapshot.obligatoryList, id: \.0) { item in
                        let isNext = item.0 == snapshot.nextKey
                        VStack(spacing: 3) {
                            Text(item.1)
                                .font(.system(size: 10, weight: isNext ? .bold : .medium))
                                .foregroundColor(isNext ? palette.accentText : palette.secondaryText)
                            Text(item.2)
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(isNext ? palette.accentText : palette.primaryText)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(isNext ? palette.pillHighlightBg : palette.pillBg)
                        .cornerRadius(8)
                    }
                }
            }
            .padding(14)
        }
    }

    @ViewBuilder
    private func largeView(payload: SalatPayload?, snapshot: WidgetSnapshot, palette: WidgetPalette, isArabic: Bool) -> some View {
        ZStack {
            LinearGradient(colors: [palette.startColor, palette.endColor], startPoint: .topLeading, endPoint: .bottomTrailing)
            VStack(spacing: 8) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(isArabic ? "سطات، المغرب" : "\(payload?.city ?? "Settat"), \(payload?.country ?? "Morocco")")
                            .font(.subheadline.bold())
                            .foregroundColor(palette.primaryText)
                        let hijriStr = isArabic ? (payload?.hijriArabicLabel ?? "") : (payload?.hijriLabel ?? "")
                        Text("\(payload?.gregorianLabel ?? "") · \(hijriStr)")
                            .font(.caption2)
                            .foregroundColor(palette.secondaryText)
                            .lineLimit(1)
                    }
                    Spacer()
                    Text("\(snapshot.shortTitle) \(snapshot.remainingShort)")
                        .font(.caption.bold())
                        .foregroundColor(palette.accentText)
                }
                ProgressView(value: snapshot.progress)
                    .tint(palette.accentText)
                ForEach(snapshot.allList, id: \.0) { item in
                    let isNext = item.0 == snapshot.nextKey
                    HStack {
                        Text(item.1)
                            .font(.caption.bold())
                            .foregroundColor(isNext ? palette.accentText : palette.primaryText)
                        Spacer()
                        Text(item.2)
                            .font(.caption)
                            .foregroundColor(palette.secondaryText)
                        Text(item.3)
                            .font(.caption.bold())
                            .foregroundColor(isNext ? palette.accentText : palette.primaryText)
                            .frame(width: 48, alignment: .trailing)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(isNext ? palette.pillHighlightBg : palette.pillBg)
                    .cornerRadius(8)
                }
                HStack {
                    Text(isArabic ? "الإمساك: \(payload?.imsak ?? "--:--")" : "Imsak: \(payload?.imsak ?? "--:--")")
                    Spacer()
                    Text(isArabic ? "منتصف الليل: \(payload?.midnight ?? "--:--")" : "Midnight: \(payload?.midnight ?? "--:--")")
                }
                .font(.caption2)
                .foregroundColor(entry.ramadanMode ? palette.accentText : palette.secondaryText)
            }
            .padding(14)
        }
    }
}

private struct WidgetSnapshot {
    let nextKey: String
    let displayTitle: String
    let shortTitle: String
    let displaySub: String
    let displayTime: String
    let remainingShort: String
    let progress: Double
    let obligatoryList: [(String, String, String)]
    let allList: [(String, String, String, String)]
}

private func computeWidgetSnapshot(payload: SalatPayload?, now: Date, ramadanMode: Bool, isArabic: Bool) -> WidgetSnapshot {
    let fajr = payload?.fajr ?? "05:51"
    let sunrise = payload?.sunrise ?? "07:24"
    let dhuhr = payload?.dhuhr ?? "12:29"
    let asr = payload?.asr ?? "15:06"
    let maghrib = payload?.maghrib ?? "17:29"
    let isha = payload?.isha ?? "18:48"
    let imsak = (payload?.imsak == "--:--" ? nil : payload?.imsak) ?? fajr

    let friday = (payload?.isFriday ?? false) || Calendar.current.component(.weekday, from: now) == 6
    let dhuhrEn = friday ? "Jumu'ah" : "Dhuhr"
    let dhuhrAr = friday ? "الجمعة" : "الظهر"

    let obligatory = [
        ("Fajr", "Fajr", "الفجر", fajr),
        ("Dhuhr", dhuhrEn, dhuhrAr, dhuhr),
        ("Asr", "Asr", "العصر", asr),
        ("Maghrib", "Maghrib", "المغرب", maghrib),
        ("Isha", "Isha", "العشاء", isha),
    ]

    let allList = [
        ("Fajr", isArabic ? "الفجر" : "Fajr", isArabic ? "Fajr" : "الفجر", fajr),
        ("Sunrise", isArabic ? "الشروق" : "Sunrise", isArabic ? "Sunrise" : "الشروق", sunrise),
        ("Dhuhr", isArabic ? dhuhrAr : dhuhrEn, isArabic ? dhuhrEn : dhuhrAr, dhuhr),
        ("Asr", isArabic ? "العصر" : "Asr", isArabic ? "Asr" : "العصر", asr),
        ("Maghrib", isArabic ? "المغرب" : "Maghrib", isArabic ? "Maghrib" : "المغرب", maghrib),
        ("Isha", isArabic ? "العشاء" : "Isha", isArabic ? "Isha" : "العشاء", isha),
    ]

    var nextIndex: Int?
    for (index, item) in obligatory.enumerated() {
        if let candidate = dateForTime(item.3, relativeTo: now), candidate > now {
            nextIndex = index
            break
        }
    }

    let chosen = nextIndex.map { obligatory[$0] } ?? obligatory[0]
    let targetDate = nextIndex.flatMap { dateForTime(obligatory[$0].3, relativeTo: now) }
        ?? dateForTime(obligatory[0].3, relativeTo: now)?.addingTimeInterval(86400)
        ?? now
    let prevDate: Date = {
        if let idx = nextIndex, idx > 0 {
            return dateForTime(obligatory[idx - 1].3, relativeTo: now) ?? now
        } else if nextIndex == 0 {
            return (dateForTime(obligatory.last!.3, relativeTo: now) ?? now).addingTimeInterval(-86400)
        }
        return dateForTime(obligatory.last!.3, relativeTo: now) ?? now
    }()

    var displayTitle = isArabic ? chosen.2 : chosen.1
    var shortTitle = isArabic ? chosen.2 : chosen.1
    var displaySub = isArabic ? chosen.1 : chosen.2
    var displayTime = chosen.3
    var finalTarget = targetDate
    var finalStart = prevDate

    if ramadanMode,
       let imsakDate = dateForTime(imsak, relativeTo: now),
       let fajrDate = dateForTime(fajr, relativeTo: now),
       let maghribDate = dateForTime(maghrib, relativeTo: now) {
        if now < imsakDate {
            displayTitle = isArabic ? "الإمساك" : "Imsak (Suhoor)"
            shortTitle = isArabic ? "الإمساك" : "Imsak"
            displaySub = isArabic ? "Suhoor" : "الإمساك"
            displayTime = imsak
            finalTarget = imsakDate
            finalStart = maghribDate.addingTimeInterval(-86400)
        } else if now < fajrDate {
            displayTitle = isArabic ? "الفجر" : "Fajr Adhan"
            shortTitle = isArabic ? "الفجر" : "Fajr"
            displaySub = isArabic ? "Fajr" : "الفجر"
            displayTime = fajr
            finalTarget = fajrDate
            finalStart = imsakDate
        } else if now < maghribDate {
            displayTitle = isArabic ? "الإفطار · المغرب" : "Iftar (Maghrib)"
            shortTitle = isArabic ? "الإفطار" : "Iftar"
            displaySub = isArabic ? "Iftar" : "الإفطار · المغرب"
            displayTime = maghrib
            finalTarget = maghribDate
            finalStart = fajrDate
        } else {
            displayTitle = isArabic ? "الإمساك غداً" : "Next Imsak"
            shortTitle = isArabic ? "الإمساك" : "Imsak"
            displaySub = isArabic ? "Next Suhoor" : "الإمساك غداً"
            displayTime = imsak
            finalTarget = imsakDate.addingTimeInterval(86400)
            finalStart = maghribDate
        }
    }

    let total = finalTarget.timeIntervalSince(finalStart)
    let progress = total > 0 ? min(1.0, max(0.0, now.timeIntervalSince(finalStart) / total)) : 0.0
    let mins = max(0, Int(finalTarget.timeIntervalSince(now) / 60))
    let remainingShort: String
    if isArabic {
        remainingShort = mins < 1 ? "الآن" : (mins >= 60 ? "بعد \(mins / 60)س \(String(format: "%02d", mins % 60))د" : "بعد \(mins)د")
    } else {
        remainingShort = mins < 1 ? "Now" : (mins >= 60 ? "in \(mins / 60)h \(String(format: "%02d", mins % 60))m" : "in \(mins)m")
    }

    return WidgetSnapshot(
        nextKey: chosen.0,
        displayTitle: displayTitle,
        shortTitle: shortTitle,
        displaySub: displaySub,
        displayTime: displayTime,
        remainingShort: remainingShort,
        progress: progress,
        obligatoryList: obligatory.map { ($0.0, isArabic ? $0.2 : $0.1, $0.3) },
        allList: allList
    )
}

private func dateForTime(_ hhMm: String, relativeTo base: Date) -> Date? {
    let parts = hhMm.split(separator: ":")
    guard parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]) else {
        return nil
    }
    var components = Calendar.current.dateComponents([.year, .month, .day], from: base)
    components.hour = hour
    components.minute = minute
    components.second = 0
    return Calendar.current.date(from: components)
}

@main
struct SalatWidget: Widget {
    let kind: String = "SalatWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SalatTimelineProvider()) { entry in
            SalatWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Salat · Settat")
        .description("Next prayer countdown, daily strip, full schedule, and Ramadan fasting mode for Settat, Morocco.")
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
            .systemLarge,
            .accessoryInline,
            .accessoryCircular,
        ])
    }
}

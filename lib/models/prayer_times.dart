import 'widget_customization.dart';

/// A single prayer or solar marker entry for a day.
class PrayerEntry {
  /// Creates a prayer entry.
  const PrayerEntry({
    required this.key,
    required this.name,
    required this.arabicName,
    required this.time,
    required this.isObligatory,
  });

  /// API field key (e.g. `Fajr`, `Sunrise`).
  final String key;

  /// English display name.
  final String name;

  /// Arabic display name.
  final String arabicName;

  /// Sanitized 24-hour time string in `HH:mm` format.
  final String time;

  /// Whether this entry is one of the five obligatory daily prayers.
  final bool isObligatory;

  /// Combines [date] (year/month/day) with [time] (`HH:mm`) into a [DateTime].
  DateTime dateTimeOn(DateTime date) {
    final parts = time.split(':');
    if (parts.length != 2) {
      throw FormatException('Invalid prayer time format: $time');
    }
    final hour = int.parse(parts[0]);
    final minute = int.parse(parts[1]);
    return DateTime(date.year, date.month, date.day, hour, minute);
  }
}

/// Information about the upcoming obligatory prayer and the currently active one.
class NextPrayerInfo {
  /// Creates next prayer countdown metadata.
  const NextPrayerInfo({
    required this.prayer,
    required this.targetTime,
    required this.isTomorrow,
    required this.currentPrayer,
  });

  /// The next obligatory prayer to be performed.
  final PrayerEntry prayer;

  /// The exact local timestamp when [prayer] begins.
  final DateTime targetTime;

  /// Whether [prayer] falls on the next calendar day (Fajr after Isha).
  final bool isTomorrow;

  /// The most recent obligatory prayer that has already started, if any.
  final PrayerEntry? currentPrayer;

  /// Remaining time until [targetTime] from [now], clamped to [Duration.zero].
  Duration remainingFrom(DateTime now) {
    final diff = targetTime.difference(now);
    return diff.isNegative ? Duration.zero : diff;
  }
}

/// Phase within the daily fasting cycle for Ramadan / Fasting Mode.
enum FastingPhase {
  /// Before Imsak (Suhoor window is still open).
  beforeImsak,

  /// Between Imsak and Fajr Adhan.
  suhoorClosed,

  /// Between Fajr and Maghrib (fasting hours).
  fasting,

  /// After Maghrib (awaiting next day's Imsak).
  afterMaghrib,
}

/// Fasting countdown & progress metadata for Ramadan / Fasting Mode.
class FastingFocusInfo {
  /// Creates a [FastingFocusInfo].
  const FastingFocusInfo({
    required this.phase,
    required this.title,
    required this.arabicTitle,
    required this.timeLabel,
    required this.targetTime,
    required this.progress,
  });

  /// Current phase of the daily fasting cycle.
  final FastingPhase phase;

  /// English milestone title (e.g. `Iftar (Maghrib)`).
  final String title;

  /// Arabic milestone title.
  final String arabicTitle;

  /// Target clock time in `HH:mm`.
  final String timeLabel;

  /// Exact timestamp of the target milestone.
  final DateTime targetTime;

  /// Normalized elapsed progress (`0.0..1.0`) toward [targetTime].
  final double progress;

  /// Remaining time until [targetTime] from [now], clamped to [Duration.zero].
  Duration remainingFrom(DateTime now) {
    final diff = targetTime.difference(now);
    return diff.isNegative ? Duration.zero : diff;
  }
}

class _PrayerDefinition {
  const _PrayerDefinition({
    required this.key,
    required this.name,
    required this.arabicName,
    required this.isObligatory,
  });

  final String key;
  final String name;
  final String arabicName;
  final bool isObligatory;
}

/// Prayer timings and calendar metadata for a single day in a given city.
class PrayerTimesDay {
  /// Creates a [PrayerTimesDay].
  const PrayerTimesDay({
    required this.date,
    required this.city,
    required this.country,
    required this.timezone,
    required this.methodName,
    required this.gregorianLabel,
    required this.hijriLabel,
    required this.hijriArabicLabel,
    required this.imsak,
    required this.midnight,
    required this.prayers,
  });

  static const List<_PrayerDefinition> _prayerDefinitions = [
    _PrayerDefinition(
      key: 'Fajr',
      name: 'Fajr',
      arabicName: 'الفجر',
      isObligatory: true,
    ),
    _PrayerDefinition(
      key: 'Sunrise',
      name: 'Sunrise',
      arabicName: 'الشروق',
      isObligatory: false,
    ),
    _PrayerDefinition(
      key: 'Dhuhr',
      name: 'Dhuhr',
      arabicName: 'الظهر',
      isObligatory: true,
    ),
    _PrayerDefinition(
      key: 'Asr',
      name: 'Asr',
      arabicName: 'العصر',
      isObligatory: true,
    ),
    _PrayerDefinition(
      key: 'Maghrib',
      name: 'Maghrib',
      arabicName: 'المغرب',
      isObligatory: true,
    ),
    _PrayerDefinition(
      key: 'Isha',
      name: 'Isha',
      arabicName: 'العشاء',
      isObligatory: true,
    ),
  ];

  /// Calendar date normalized to year/month/day.
  final DateTime date;

  /// City name (e.g. `Settat`).
  final String city;

  /// Country name (e.g. `Morocco`).
  final String country;

  /// IANA timezone identifier (e.g. `Africa/Casablanca`).
  final String timezone;

  /// Calculation method display name (e.g. `Morocco`).
  final String methodName;

  /// Formatted Gregorian date label.
  final String gregorianLabel;

  /// Formatted Hijri date label in English.
  final String hijriLabel;

  /// Formatted Hijri date label in Arabic.
  final String hijriArabicLabel;

  /// Sanitized Imsak time (`HH:mm` or `--:--`).
  final String imsak;

  /// Sanitized Islamic midnight time (`HH:mm` or `--:--`).
  final String midnight;

  /// Ordered list of the 6 daily entries (Fajr, Sunrise, Dhuhr, Asr, Maghrib, Isha).
  final List<PrayerEntry> prayers;

  /// Whether this date falls on Friday (Yawm al-Jumu'ah).
  bool get isFriday => date.weekday == DateTime.friday;

  /// Display name for [entry], substituting `Jumu'ah` / `الجمعة` for Dhuhr
  /// when [isFriday] is true.
  String displayNameFor(PrayerEntry entry, {bool arabic = false}) {
    if (isFriday && entry.key == 'Dhuhr') {
      return arabic ? 'الجمعة' : "Jumu'ah";
    }
    return arabic ? entry.arabicName : entry.name;
  }

  /// Extracts a clean `HH:mm` string from an AlAdhan timing value such as
  /// `"05:51 (+01)"`.
  static String sanitizeTime(String raw) {
    final match = RegExp(r'(\d{1,2}):(\d{2})').firstMatch(raw);
    if (match == null) {
      throw FormatException('Could not parse time from "$raw".');
    }
    final hour = int.parse(match.group(1)!);
    final minute = int.parse(match.group(2)!);
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) {
      throw FormatException('Out-of-range time in "$raw".');
    }
    return '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
  }

  /// Parses an AlAdhan `timingsByCity` JSON response into [PrayerTimesDay].
  factory PrayerTimesDay.fromAladhanJson(
    Map<String, dynamic> json, {
    required DateTime requestedDate,
    String city = 'Settat',
    String country = 'Morocco',
  }) {
    final Map<String, dynamic> data;
    if (json['data'] is Map<String, dynamic>) {
      data = json['data'] as Map<String, dynamic>;
    } else if (json['timings'] is Map && json['date'] is Map) {
      data = json;
    } else {
      throw const FormatException('Missing "data" object in AlAdhan response.');
    }

    final timingsRaw = data['timings'];
    final dateRaw = data['date'];
    if (timingsRaw is! Map || dateRaw is! Map) {
      throw const FormatException(
        'Missing "timings" or "date" section in AlAdhan response.',
      );
    }
    final timings = Map<String, dynamic>.from(timingsRaw);
    final dateMap = Map<String, dynamic>.from(dateRaw);

    final prayers = <PrayerEntry>[];
    for (final def in _prayerDefinitions) {
      final rawValue = timings[def.key]?.toString();
      if (rawValue == null || rawValue.trim().isEmpty) {
        throw FormatException('Missing "${def.key}" time in AlAdhan response.');
      }
      prayers.add(
        PrayerEntry(
          key: def.key,
          name: def.name,
          arabicName: def.arabicName,
          time: sanitizeTime(rawValue),
          isObligatory: def.isObligatory,
        ),
      );
    }

    final normalizedDate = DateTime(
      requestedDate.year,
      requestedDate.month,
      requestedDate.day,
    );

    final gregorianLabel = _buildGregorianLabel(dateMap, normalizedDate);
    final hijriLabel = _buildHijriLabel(dateMap);
    final hijriArabicLabel = _buildHijriArabicLabel(dateMap);

    final imsak = _trySanitize(timings['Imsak']?.toString());
    final midnight = _trySanitize(timings['Midnight']?.toString());

    final meta = _asMap(data['meta']);
    final timezone = _nonEmptyString(meta?['timezone']) ?? 'Africa/Casablanca';
    final methodMap = _asMap(meta?['method']);
    final methodName = _nonEmptyString(methodMap?['name']) ?? 'Morocco';

    return PrayerTimesDay(
      date: normalizedDate,
      city: city,
      country: country,
      timezone: timezone,
      methodName: methodName,
      gregorianLabel: gregorianLabel,
      hijriLabel: hijriLabel,
      hijriArabicLabel: hijriArabicLabel,
      imsak: imsak,
      midnight: midnight,
      prayers: List.unmodifiable(prayers),
    );
  }

  /// Determines the next obligatory prayer and current active prayer at [now].
  NextPrayerInfo nextPrayerAt(DateTime now) {
    final obligatory = prayers.where((p) => p.isObligatory).toList();
    PrayerEntry? currentPrayer;

    for (final prayer in obligatory) {
      final target = prayer.dateTimeOn(date);
      if (target.isAfter(now)) {
        return NextPrayerInfo(
          prayer: prayer,
          targetTime: target,
          isTomorrow: false,
          currentPrayer: currentPrayer,
        );
      }
      currentPrayer = prayer;
    }

    final fajr = obligatory.first;
    final tomorrowFajr = fajr.dateTimeOn(date).add(const Duration(days: 1));
    return NextPrayerInfo(
      prayer: fajr,
      targetTime: tomorrowFajr,
      isTomorrow: true,
      currentPrayer: obligatory.last,
    );
  }

  /// Computes elapsed fraction (`0.0..1.0`) between the previous obligatory
  /// prayer and the next obligatory prayer at [now].
  double progressAt(DateTime now) {
    final obligatory = prayers.where((p) => p.isObligatory).toList();
    final isha = obligatory.last;
    final nextInfo = nextPrayerAt(now);

    final DateTime startTime;
    if (nextInfo.currentPrayer == null) {
      startTime = isha.dateTimeOn(date).subtract(const Duration(days: 1));
    } else if (nextInfo.isTomorrow) {
      startTime = isha.dateTimeOn(date);
    } else {
      startTime = nextInfo.currentPrayer!.dateTimeOn(date);
    }

    return _elapsedProgress(startTime, nextInfo.targetTime, now);
  }

  /// Computes the active Ramadan / Fasting milestone and progress at [now].
  FastingFocusInfo fastingFocusAt(DateTime now) {
    final fajr = _entryByKey('Fajr');
    final maghrib = _entryByKey('Maghrib');

    final imsakTimeLabel = imsak == '--:--' ? fajr.time : imsak;
    final imsakEntry = PrayerEntry(
      key: 'Imsak',
      name: 'Imsak',
      arabicName: 'الإمساك',
      time: imsakTimeLabel,
      isObligatory: false,
    );

    final imsakToday = imsakEntry.dateTimeOn(date);
    final fajrToday = fajr.dateTimeOn(date);
    final maghribToday = maghrib.dateTimeOn(date);

    if (now.isBefore(imsakToday)) {
      final yesterdayMaghrib = maghribToday.subtract(const Duration(days: 1));
      return FastingFocusInfo(
        phase: FastingPhase.beforeImsak,
        title: 'Suhoor Ends (Imsak)',
        arabicTitle: 'الإمساك',
        timeLabel: imsakTimeLabel,
        targetTime: imsakToday,
        progress: _elapsedProgress(yesterdayMaghrib, imsakToday, now),
      );
    }

    if (now.isBefore(fajrToday)) {
      return FastingFocusInfo(
        phase: FastingPhase.suhoorClosed,
        title: 'Fajr Adhan',
        arabicTitle: 'الفجر',
        timeLabel: fajr.time,
        targetTime: fajrToday,
        progress: _elapsedProgress(imsakToday, fajrToday, now),
      );
    }

    if (now.isBefore(maghribToday)) {
      return FastingFocusInfo(
        phase: FastingPhase.fasting,
        title: 'Iftar (Maghrib)',
        arabicTitle: 'الإفطار · المغرب',
        timeLabel: maghrib.time,
        targetTime: maghribToday,
        progress: _elapsedProgress(fajrToday, maghribToday, now),
      );
    }

    final tomorrowImsak = imsakToday.add(const Duration(days: 1));
    return FastingFocusInfo(
      phase: FastingPhase.afterMaghrib,
      title: 'Next Suhoor (Imsak)',
      arabicTitle: 'الإمساك غداً',
      timeLabel: imsakTimeLabel,
      targetTime: tomorrowImsak,
      progress: _elapsedProgress(maghribToday, tomorrowImsak, now),
    );
  }

  /// Serializes daily prayer timings and widget settings for native widgets.
  Map<String, dynamic> toWidgetPayload({
    bool ramadanMode = false,
    WidgetCustomization customization = const WidgetCustomization(),
  }) {
    final yyyy = date.year.toString().padLeft(4, '0');
    final mm = date.month.toString().padLeft(2, '0');
    final dd = date.day.toString().padLeft(2, '0');

    return <String, dynamic>{
      'dateIso': '$yyyy-$mm-$dd',
      'city': city,
      'country': country,
      'timezone': timezone,
      'methodName': methodName,
      'gregorianLabel': gregorianLabel,
      'hijriLabel': hijriLabel,
      'hijriArabicLabel': hijriArabicLabel,
      'imsak': imsak,
      'midnight': midnight,
      'ramadanMode': ramadanMode,
      'isFriday': isFriday,
      'widgetTheme': customization.theme.name,
      'widgetOpacity': customization.clampedOpacity,
      'widgetLanguage': customization.language.name,
      'fajr': _entryByKey('Fajr').time,
      'sunrise': _entryByKey('Sunrise').time,
      'dhuhr': _entryByKey('Dhuhr').time,
      'asr': _entryByKey('Asr').time,
      'maghrib': _entryByKey('Maghrib').time,
      'isha': _entryByKey('Isha').time,
    };
  }

  /// Serializes this [PrayerTimesDay] for offline monthly calendar storage.
  Map<String, dynamic> toJson() {
    final yyyy = date.year.toString().padLeft(4, '0');
    final mm = date.month.toString().padLeft(2, '0');
    final dd = date.day.toString().padLeft(2, '0');

    return <String, dynamic>{
      'dateIso': '$yyyy-$mm-$dd',
      'city': city,
      'country': country,
      'timezone': timezone,
      'methodName': methodName,
      'gregorianLabel': gregorianLabel,
      'hijriLabel': hijriLabel,
      'hijriArabicLabel': hijriArabicLabel,
      'imsak': imsak,
      'midnight': midnight,
      'prayers': prayers
          .map(
            (p) => <String, dynamic>{
              'key': p.key,
              'name': p.name,
              'arabicName': p.arabicName,
              'time': p.time,
              'isObligatory': p.isObligatory,
            },
          )
          .toList(),
    };
  }

  /// Restores a [PrayerTimesDay] from offline storage JSON written by [toJson].
  factory PrayerTimesDay.fromStoredJson(Map<String, dynamic> json) {
    final dateIso = json['dateIso']?.toString() ?? '';
    final dateParts = dateIso.split('-');
    if (dateParts.length != 3) {
      throw FormatException('Invalid stored dateIso: "$dateIso".');
    }
    final parsedDate = DateTime(
      int.parse(dateParts[0]),
      int.parse(dateParts[1]),
      int.parse(dateParts[2]),
    );

    final rawPrayers = json['prayers'];
    if (rawPrayers is! List || rawPrayers.isEmpty) {
      throw const FormatException('Missing stored prayers list.');
    }

    final prayers = rawPrayers.map((item) {
      final map = Map<String, dynamic>.from(item as Map);
      return PrayerEntry(
        key: map['key'].toString(),
        name: map['name'].toString(),
        arabicName: map['arabicName'].toString(),
        time: sanitizeTime(map['time'].toString()),
        isObligatory: map['isObligatory'] == true,
      );
    }).toList();

    return PrayerTimesDay(
      date: parsedDate,
      city: json['city']?.toString() ?? 'Settat',
      country: json['country']?.toString() ?? 'Morocco',
      timezone: json['timezone']?.toString() ?? 'Africa/Casablanca',
      methodName: json['methodName']?.toString() ?? 'Morocco',
      gregorianLabel: json['gregorianLabel']?.toString() ?? dateIso,
      hijriLabel: json['hijriLabel']?.toString() ?? '',
      hijriArabicLabel: json['hijriArabicLabel']?.toString() ?? '',
      imsak: json['imsak']?.toString() ?? '--:--',
      midnight: json['midnight']?.toString() ?? '--:--',
      prayers: List.unmodifiable(prayers),
    );
  }

  PrayerEntry _entryByKey(String key) {
    return prayers.firstWhere((entry) => entry.key == key);
  }

  static double _elapsedProgress(
    DateTime start,
    DateTime end,
    DateTime now,
  ) {
    final totalMs = end.difference(start).inMilliseconds;
    if (totalMs <= 0) return 0.0;
    final elapsedMs = now.difference(start).inMilliseconds;
    return (elapsedMs / totalMs).clamp(0.0, 1.0);
  }

  static String _trySanitize(String? raw) {
    if (raw == null || raw.trim().isEmpty) return '--:--';
    try {
      return sanitizeTime(raw);
    } on FormatException {
      return '--:--';
    }
  }

  static Map<String, dynamic>? _asMap(Object? value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    return null;
  }

  static String? _nonEmptyString(Object? value) {
    final str = value?.toString().trim();
    if (str == null || str.isEmpty) return null;
    return str;
  }

  static String _buildGregorianLabel(
    Map<String, dynamic> dateMap,
    DateTime fallbackDate,
  ) {
    final readable = _nonEmptyString(dateMap['readable']);
    final gregorian = _asMap(dateMap['gregorian']);
    final weekday = _asMap(gregorian?['weekday']);
    final weekdayName = _nonEmptyString(weekday?['en']);

    if (weekdayName != null && readable != null) {
      return '$weekdayName, $readable';
    }
    if (readable != null) {
      return readable;
    }
    final dd = fallbackDate.day.toString().padLeft(2, '0');
    final mm = fallbackDate.month.toString().padLeft(2, '0');
    return '$dd-$mm-${fallbackDate.year}';
  }

  static String _buildHijriLabel(Map<String, dynamic> dateMap) {
    final hijri = _asMap(dateMap['hijri']);
    if (hijri == null) return '';

    final day = _nonEmptyString(hijri['day']);
    final month = _asMap(hijri['month']);
    final monthEn = _nonEmptyString(month?['en']);
    final year = _nonEmptyString(hijri['year']);
    final designation = _asMap(hijri['designation']);
    final abbr = _nonEmptyString(designation?['abbreviated']) ?? 'AH';

    final parts = [
      ?day,
      ?monthEn,
      if (year != null) '$year $abbr',
    ];
    if (parts.isNotEmpty) {
      return parts.join(' ');
    }
    return _nonEmptyString(hijri['date']) ?? '';
  }

  static String _buildHijriArabicLabel(Map<String, dynamic> dateMap) {
    final hijri = _asMap(dateMap['hijri']);
    if (hijri == null) return '';

    final day = _nonEmptyString(hijri['day']);
    final month = _asMap(hijri['month']);
    final monthAr = _nonEmptyString(month?['ar']);
    final year = _nonEmptyString(hijri['year']);

    final parts = [
      ?day,
      ?monthAr,
      ?year,
    ];
    return parts.join(' ');
  }
}

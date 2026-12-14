import 'prayer_times.dart';

/// A scheduled Adhan or pre-prayer reminder alarm ready for native scheduling.
class ScheduledPrayerAlarm {
  /// Creates a [ScheduledPrayerAlarm].
  const ScheduledPrayerAlarm({
    required this.id,
    required this.prayerKey,
    required this.title,
    required this.arabicTitle,
    required this.body,
    required this.triggerTime,
    required this.isReminder,
    required this.useAdhanAudio,
  });

  /// Stable positive 32-bit alarm identifier.
  final int id;

  /// Prayer key (`Fajr`, `Dhuhr`, `Asr`, `Maghrib`, `Isha`).
  final String prayerKey;

  /// Notification title.
  final String title;

  /// Arabic prayer label.
  final String arabicTitle;

  /// Notification body text.
  final String body;

  /// Local wall-clock trigger timestamp.
  final DateTime triggerTime;

  /// `true` for pre-prayer reminder (5/10/15 min), `false` for Adhan time.
  final bool isReminder;

  /// Whether to play the bundled Adhan chime audio (only on Adhan alarms).
  final bool useAdhanAudio;

  /// Serializes this alarm to pass across a platform MethodChannel.
  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'prayerKey': prayerKey,
      'title': title,
      'arabicTitle': arabicTitle,
      'body': body,
      'triggerAtMillis': triggerTime.millisecondsSinceEpoch,
      'isReminder': isReminder,
      'useAdhanAudio': useAdhanAudio,
    };
  }
}

/// User configuration for Adhan notifications and pre-prayer reminders.
class NotificationSettings {
  /// Creates a [NotificationSettings].
  const NotificationSettings({
    this.enabled = false,
    this.adhanAudio = true,
    this.reminderMinutesBefore = 10,
    Map<String, bool>? enabledPrayers,
  }) : enabledPrayers = enabledPrayers ?? defaultEnabledPrayers;

  /// Supported pre-prayer reminder lead times (0 = off).
  static const List<int> reminderChoices = [0, 5, 10, 15];

  /// Default per-prayer toggle map (all 5 obligatory prayers enabled).
  static const Map<String, bool> defaultEnabledPrayers = <String, bool>{
    'Fajr': true,
    'Dhuhr': true,
    'Asr': true,
    'Maghrib': true,
    'Isha': true,
  };

  /// Master switch for all scheduled prayer notifications.
  final bool enabled;

  /// Whether Adhan-time notifications play bundled Adhan audio.
  final bool adhanAudio;

  /// Minutes before each prayer to fire a reminder (`0`, `5`, `10`, or `15`).
  final int reminderMinutesBefore;

  /// Per-prayer enable flags (`Fajr`, `Dhuhr`, `Asr`, `Maghrib`, `Isha`).
  final Map<String, bool> enabledPrayers;

  /// Whether [prayerKey] is enabled for notifications.
  bool isPrayerEnabled(String prayerKey) => enabledPrayers[prayerKey] ?? true;

  /// Returns a copy with overridden fields.
  NotificationSettings copyWith({
    bool? enabled,
    bool? adhanAudio,
    int? reminderMinutesBefore,
    Map<String, bool>? enabledPrayers,
  }) {
    return NotificationSettings(
      enabled: enabled ?? this.enabled,
      adhanAudio: adhanAudio ?? this.adhanAudio,
      reminderMinutesBefore: reminderChoices.contains(reminderMinutesBefore)
          ? reminderMinutesBefore!
          : this.reminderMinutesBefore,
      enabledPrayers: enabledPrayers ?? Map<String, bool>.from(this.enabledPrayers),
    );
  }

  /// Plans upcoming Adhan & reminder alarms from [days] strictly after [now].
  List<ScheduledPrayerAlarm> buildUpcomingAlarms(
    List<PrayerTimesDay> days,
    DateTime now, {
    int maxDays = 7,
  }) {
    if (!enabled) return const <ScheduledPrayerAlarm>[];

    final sortedDays = List<PrayerTimesDay>.from(days)
      ..sort((a, b) => a.date.compareTo(b.date));
    final today = DateTime(now.year, now.month, now.day);
    final cutoffDay = today.add(Duration(days: maxDays));

    final alarms = <ScheduledPrayerAlarm>[];
    for (final day in sortedDays) {
      if (day.date.isBefore(today) || !day.date.isBefore(cutoffDay)) {
        continue;
      }

      for (final entry in day.prayers) {
        if (!entry.isObligatory || !isPrayerEnabled(entry.key)) {
          continue;
        }

        final adhanTime = entry.dateTimeOn(day.date);
        final displayName = day.displayNameFor(entry);
        final arabicName = day.displayNameFor(entry, arabic: true);

        if (reminderMinutesBefore > 0) {
          final reminderTime =
              adhanTime.subtract(Duration(minutes: reminderMinutesBefore));
          if (reminderTime.isAfter(now)) {
            alarms.add(
              ScheduledPrayerAlarm(
                id: _alarmId(day.date, entry.key, isReminder: true),
                prayerKey: entry.key,
                title: '$displayName in $reminderMinutesBefore min',
                arabicTitle: arabicName,
                body:
                    '$displayName Adhan in ${day.city} is at ${entry.time}.',
                triggerTime: reminderTime,
                isReminder: true,
                useAdhanAudio: false,
              ),
            );
          }
        }

        if (adhanTime.isAfter(now)) {
          alarms.add(
            ScheduledPrayerAlarm(
              id: _alarmId(day.date, entry.key, isReminder: false),
              prayerKey: entry.key,
              title: '$displayName · $arabicName',
              arabicTitle: arabicName,
              body: 'It is time for $displayName prayer in ${day.city} (${entry.time}).',
              triggerTime: adhanTime,
              isReminder: false,
              useAdhanAudio: adhanAudio,
            ),
          );
        }
      }
    }

    alarms.sort((a, b) => a.triggerTime.compareTo(b.triggerTime));
    return alarms;
  }

  /// Serializes preferences to JSON.
  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'enabled': enabled,
      'adhanAudio': adhanAudio,
      'reminderMinutesBefore': reminderMinutesBefore,
      'enabledPrayers': enabledPrayers,
    };
  }

  /// Deserializes preferences from JSON.
  factory NotificationSettings.fromJson(Map<String, dynamic> json) {
    final rawMinutes = json['reminderMinutesBefore'];
    final parsedMinutes = rawMinutes is int && reminderChoices.contains(rawMinutes)
        ? rawMinutes
        : 10;

    final prayers = Map<String, bool>.from(defaultEnabledPrayers);
    final rawMap = json['enabledPrayers'];
    if (rawMap is Map) {
      for (final key in defaultEnabledPrayers.keys) {
        if (rawMap.containsKey(key)) {
          prayers[key] = rawMap[key] == true;
        }
      }
    }

    return NotificationSettings(
      enabled: json['enabled'] == true,
      adhanAudio: json['adhanAudio'] != false,
      reminderMinutesBefore: parsedMinutes,
      enabledPrayers: prayers,
    );
  }

  static int _alarmId(
    DateTime date,
    String key, {
    required bool isReminder,
  }) {
    final prayerIndex = switch (key) {
      'Fajr' => 1,
      'Dhuhr' => 2,
      'Asr' => 3,
      'Maghrib' => 4,
      'Isha' => 5,
      _ => 9,
    };
    final yyyymmdd = date.year * 10000 + date.month * 100 + date.day;
    return yyyymmdd * 100 + prayerIndex * 2 + (isReminder ? 1 : 0);
  }
}

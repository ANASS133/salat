/// Tracks daily completion of the five obligatory prayers and computes streaks.
class PrayerTracker {
  /// Creates a [PrayerTracker].
  PrayerTracker({Map<String, Set<String>>? completedByDate})
      : _completedByDate = completedByDate ?? <String, Set<String>>{};

  /// Obligatory daily prayer keys tracked.
  static const List<String> obligatoryKeys = [
    'Fajr',
    'Dhuhr',
    'Asr',
    'Maghrib',
    'Isha',
  ];

  final Map<String, Set<String>> _completedByDate;

  /// Read-only view of completed keys mapped by `yyyy-MM-dd`.
  Map<String, Set<String>> get completedByDate => Map.unmodifiable(
        _completedByDate.map((k, v) => MapEntry(k, Set<String>.unmodifiable(v))),
      );

  /// Formats [date] as `yyyy-MM-dd`.
  static String dateKey(DateTime date) {
    final yyyy = date.year.toString().padLeft(4, '0');
    final mm = date.month.toString().padLeft(2, '0');
    final dd = date.day.toString().padLeft(2, '0');
    return '$yyyy-$mm-$dd';
  }

  /// Whether [prayerKey] is marked completed on [date].
  bool isCompleted(DateTime date, String prayerKey) {
    return _completedByDate[dateKey(date)]?.contains(prayerKey) ?? false;
  }

  /// Number of obligatory prayers completed on [date] (`0..5`).
  int completedCount(DateTime date) {
    final set = _completedByDate[dateKey(date)];
    if (set == null) return 0;
    return set.where(obligatoryKeys.contains).length;
  }

  /// Returns a new [PrayerTracker] with [prayerKey] toggled for [date].
  PrayerTracker toggle(DateTime date, String prayerKey) {
    final nextMap = <String, Set<String>>{
      for (final entry in _completedByDate.entries)
        entry.key: Set<String>.from(entry.value),
    };
    final key = dateKey(date);
    final daySet = nextMap.putIfAbsent(key, () => <String>{});
    if (!daySet.add(prayerKey)) {
      daySet.remove(prayerKey);
      if (daySet.isEmpty) {
        nextMap.remove(key);
      }
    }
    return PrayerTracker(completedByDate: nextMap);
  }

  /// Computes consecutive days ending at [today] (or yesterday if [today] is
  /// not yet complete) where all 5 obligatory prayers were completed.
  int currentStreak(DateTime today) {
    var cursor = DateTime(today.year, today.month, today.day);
    if (completedCount(cursor) < obligatoryKeys.length) {
      cursor = cursor.subtract(const Duration(days: 1));
    }

    var streak = 0;
    while (completedCount(cursor) >= obligatoryKeys.length) {
      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return streak;
  }

  /// Serializes completion history to a JSON map.
  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      for (final entry in _completedByDate.entries)
        entry.key: entry.value.toList(),
    };
  }

  /// Deserializes completion history from a JSON map.
  factory PrayerTracker.fromJson(Map<String, dynamic> json) {
    final parsed = <String, Set<String>>{};
    for (final entry in json.entries) {
      if (entry.value is List) {
        parsed[entry.key] = (entry.value as List)
            .map((e) => e.toString())
            .where(obligatoryKeys.contains)
            .toSet();
      }
    }
    return PrayerTracker(completedByDate: parsed);
  }
}

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:salat/data/islamic_reminders.dart';
import 'package:salat/models/notification_settings.dart';
import 'package:salat/models/prayer_times.dart';
import 'package:salat/models/prayer_tracker.dart';
import 'package:salat/models/widget_customization.dart';
import 'package:salat/services/salat_api_service.dart';
import 'package:salat/services/salat_local_store.dart';
import 'package:salat/utils/qibla_calculator.dart';

Map<String, dynamic> _dayPayload({
  required String ddMmYyyy,
  required String readable,
  required String weekday,
  required String hijriDay,
  String dhuhr = '12:29',
}) {
  return <String, dynamic>{
    'timings': <String, dynamic>{
      'Fajr': '05:51 (+00)',
      'Sunrise': '07:24 (+00)',
      'Dhuhr': '$dhuhr (+00)',
      'Asr': '15:06 (+00)',
      'Sunset': '17:24 (+00)',
      'Maghrib': '17:29 (+00)',
      'Isha': '18:48 (+00)',
      'Imsak': '05:41 (+00)',
      'Midnight': '00:24 (+00)',
    },
    'date': <String, dynamic>{
      'readable': readable,
      'gregorian': <String, dynamic>{
        'date': ddMmYyyy,
        'weekday': <String, dynamic>{'en': weekday},
      },
      'hijri': <String, dynamic>{
        'day': hijriDay,
        'month': <String, dynamic>{
          'number': 7,
          'en': 'Rajab',
          'ar': 'رَجَب',
        },
        'year': '1448',
        'designation': <String, dynamic>{'abbreviated': 'AH'},
      },
    },
    'meta': <String, dynamic>{
      'timezone': 'Africa/Casablanca',
      'method': <String, dynamic>{'id': 21, 'name': 'Morocco'},
    },
  };
}

void main() {
  group('Offline monthly calendar', () {
    test('fetches monthly calendar, caches offline, and serves daily lookups offline', () async {
      var calls = 0;
      var failNetwork = false;
      final store = SalatLocalStore(inMemoryOnly: true);

      final client = MockClient((request) async {
        calls++;
        if (failNetwork) {
          return http.Response('Offline', 503);
        }
        expect(
          request.url.toString(),
          'https://api.aladhan.com/v1/calendarByCity/2026/12?city=Settat&country=Morocco&method=21',
        );
        return http.Response(
          jsonEncode(<String, dynamic>{
            'code': 200,
            'status': 'OK',
            'data': [
              _dayPayload(
                ddMmYyyy: '11-12-2026',
                readable: '11 Dec 2026',
                weekday: 'Friday',
                hijriDay: '2',
                dhuhr: '12:28',
              ),
              _dayPayload(
                ddMmYyyy: '12-12-2026',
                readable: '12 Dec 2026',
                weekday: 'Saturday',
                hijriDay: '3',
                dhuhr: '12:29',
              ),
            ],
          }),
          200,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final service = SalatApiService(client: client, store: store);
      addTearDown(service.dispose);

      final month = await service.fetchMonthlyCalendar(year: 2026, month: 12);
      expect(month.length, 2);
      expect(month.first.isFriday, isTrue);
      expect(month.first.displayNameFor(month.first.prayers[2]), "Jumu'ah");
      expect(await service.hasCachedMonth(2026, 12), isTrue);
      expect(calls, 1);

      // New service instance sharing the same offline store serves both month & day without network.
      failNetwork = true;
      final offlineService = SalatApiService(client: client, store: store);
      addTearDown(offlineService.dispose);

      final cachedMonth =
          await offlineService.fetchMonthlyCalendar(year: 2026, month: 12);
      expect(cachedMonth.length, 2);
      final day = await offlineService.fetchPrayerTimes(
        date: DateTime(2026, 12, 11),
      );
      expect(day.prayers[2].time, '12:28');
      expect(calls, 1);
    });
  });

  group('NotificationSettings.buildUpcomingAlarms', () {
    test('schedules reminders and Adhan alarms with Friday Jumuah and skips disabled prayers', () {
      final friday = PrayerTimesDay.fromAladhanJson(
        _dayPayload(
          ddMmYyyy: '11-12-2026',
          readable: '11 Dec 2026',
          weekday: 'Friday',
          hijriDay: '2',
        ),
        requestedDate: DateTime(2026, 12, 11),
      );

      const settings = NotificationSettings(
        enabled: true,
        adhanAudio: true,
        reminderMinutesBefore: 10,
        enabledPrayers: <String, bool>{
          'Fajr': false,
          'Dhuhr': true,
          'Asr': true,
          'Maghrib': false,
          'Isha': false,
        },
      );

      final now = DateTime(2026, 12, 11, 11, 0);
      final alarms = settings.buildUpcomingAlarms([friday], now);

      expect(alarms.length, 4);
      expect(alarms[0].title, "Jumu'ah in 10 min");
      expect(alarms[0].isReminder, isTrue);
      expect(alarms[0].useAdhanAudio, isFalse);
      expect(alarms[0].triggerTime, DateTime(2026, 12, 11, 12, 19));

      expect(alarms[1].title, "Jumu'ah · الجمعة");
      expect(alarms[1].isReminder, isFalse);
      expect(alarms[1].useAdhanAudio, isTrue);
      expect(alarms[1].triggerTime, DateTime(2026, 12, 11, 12, 29));

      expect(alarms[2].prayerKey, 'Asr');
      expect(alarms[3].prayerKey, 'Asr');
    });
  });

  group('PrayerTracker', () {
    test('tracks completed counts and computes consecutive day streaks', () {
      var tracker = PrayerTracker();
      final day1 = DateTime(2026, 12, 10);
      final day2 = DateTime(2026, 12, 11);
      final day3 = DateTime(2026, 12, 12);

      for (final key in PrayerTracker.obligatoryKeys) {
        tracker = tracker.toggle(day1, key);
        tracker = tracker.toggle(day2, key);
      }
      tracker = tracker.toggle(day3, 'Fajr');

      expect(tracker.completedCount(day2), 5);
      expect(tracker.completedCount(day3), 1);
      expect(tracker.currentStreak(day3), 2);

      final restored = PrayerTracker.fromJson(tracker.toJson());
      expect(restored.isCompleted(day3, 'Fajr'), isTrue);
      expect(restored.currentStreak(day3), 2);
    });
  });

  group('QiblaCalculator', () {
    test('calculates Settat bearing (~93.4 deg ESE), distance, and alignment', () {
      final bearing = QiblaCalculator.calculateQiblaBearing(
        QiblaCalculator.settatLatitude,
        QiblaCalculator.settatLongitude,
      );
      final distance = QiblaCalculator.calculateDistanceKm(
        QiblaCalculator.settatLatitude,
        QiblaCalculator.settatLongitude,
      );

      expect(bearing, closeTo(93.4, 0.8));
      expect(distance, closeTo(4812, 40));
      expect(QiblaCalculator.cardinalDirection(bearing), 'E');
      expect(QiblaCalculator.isAligned(92.0, bearing), isTrue);
      expect(QiblaCalculator.isAligned(180.0, bearing), isFalse);
    });
  });

  group('IslamicReminders & WidgetCustomization', () {
    test('IslamicReminders.forDate returns deterministic non-empty entries', () {
      final r1 = IslamicReminders.forDate(DateTime(2026, 12, 12));
      final r2 = IslamicReminders.forDate(DateTime(2026, 12, 12), offset: 1);
      expect(r1.arabic, isNotEmpty);
      expect(r1.translation, isNotEmpty);
      expect(r1.source, isNotEmpty);
      expect(r2.source, isNot(r1.source));
    });

    test('WidgetCustomization serializes theme, clamped opacity, and language', () {
      const custom = WidgetCustomization(
        theme: SalatWidgetTheme.gold,
        opacity: 0.7,
        language: SalatWidgetLanguage.ar,
      );
      final restored = WidgetCustomization.fromJson(custom.toJson());
      expect(restored.theme, SalatWidgetTheme.gold);
      expect(restored.clampedOpacity, 0.7);
      expect(restored.language, SalatWidgetLanguage.ar);
    });
  });
}

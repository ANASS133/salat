import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:salat/models/prayer_times.dart';
import 'package:salat/services/salat_api_service.dart';
import 'package:salat/services/salat_widget_bridge.dart';

Map<String, dynamic> _sampleAladhanPayload({
  String fajr = '05:51 (+01)',
  String sunrise = '07:24',
  String dhuhr = '12:29',
  String asr = '15:06',
  String maghrib = '17:29',
  String isha = '18:48',
  String readable = '12 Dec 2026',
  String weekday = 'Saturday',
  String hijriDay = '3',
  String hijriMonthEn = 'Rajab',
  String hijriMonthAr = 'رَجَب',
  String hijriYear = '1448',
}) {
  return <String, dynamic>{
    'code': 200,
    'status': 'OK',
    'data': <String, dynamic>{
      'timings': <String, dynamic>{
        'Fajr': fajr,
        'Sunrise': sunrise,
        'Dhuhr': dhuhr,
        'Asr': asr,
        'Sunset': '17:24',
        'Maghrib': maghrib,
        'Isha': isha,
        'Imsak': '05:41 (+01)',
        'Midnight': '00:24',
      },
      'date': <String, dynamic>{
        'readable': readable,
        'hijri': <String, dynamic>{
          'day': hijriDay,
          'month': <String, dynamic>{
            'number': 7,
            'en': hijriMonthEn,
            'ar': hijriMonthAr,
          },
          'year': hijriYear,
          'designation': <String, dynamic>{
            'abbreviated': 'AH',
          },
        },
        'gregorian': <String, dynamic>{
          'weekday': <String, dynamic>{
            'en': weekday,
          },
        },
      },
      'meta': <String, dynamic>{
        'timezone': 'Africa/Casablanca',
        'method': <String, dynamic>{
          'id': 21,
          'name': 'Morocco',
        },
      },
    },
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SalatApiService', () {
    test('builds exact AlAdhan timingsByCity URI for Settat, Morocco', () {
      final service = SalatApiService(
        client: MockClient((_) async => http.Response('{}', 200)),
      );
      addTearDown(service.dispose);

      final uri = service.buildUri(DateTime(2026, 12, 12));
      expect(
        uri.toString(),
        'https://api.aladhan.com/v1/timingsByCity/12-12-2026?city=Settat&country=Morocco&method=21',
      );
    });

    test('parses all 6 prayers, labels, and sanitizes timezone suffixes', () async {
      late Uri capturedUri;
      final client = MockClient((request) async {
        capturedUri = request.url;
        return http.Response(
          jsonEncode(_sampleAladhanPayload()),
          200,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );
      });
      final service = SalatApiService(client: client);
      addTearDown(service.dispose);

      final day = await service.fetchPrayerTimes(date: DateTime(2026, 12, 12));

      expect(
        capturedUri.toString(),
        'https://api.aladhan.com/v1/timingsByCity/12-12-2026?city=Settat&country=Morocco&method=21',
      );
      expect(day.city, 'Settat');
      expect(day.country, 'Morocco');
      expect(day.timezone, 'Africa/Casablanca');
      expect(day.methodName, 'Morocco');
      expect(day.gregorianLabel, 'Saturday, 12 Dec 2026');
      expect(day.hijriLabel, '3 Rajab 1448 AH');
      expect(day.hijriArabicLabel, '3 رَجَب 1448');
      expect(day.imsak, '05:41');
      expect(day.midnight, '00:24');

      expect(day.prayers.length, 6);
      expect(
        day.prayers.map((p) => '${p.name}:${p.time}:${p.isObligatory}').toList(),
        [
          'Fajr:05:51:true',
          'Sunrise:07:24:false',
          'Dhuhr:12:29:true',
          'Asr:15:06:true',
          'Maghrib:17:29:true',
          'Isha:18:48:true',
        ],
      );
    });

    test('caches responses per date unless forceRefresh is true', () async {
      var callCount = 0;
      final client = MockClient((_) async {
        callCount++;
        return http.Response(
          jsonEncode(_sampleAladhanPayload()),
          200,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );
      });
      final service = SalatApiService(client: client);
      addTearDown(service.dispose);

      final date = DateTime(2026, 12, 12);
      await service.fetchPrayerTimes(date: date);
      await service.fetchPrayerTimes(date: date);
      expect(callCount, 1);

      await service.fetchPrayerTimes(date: date, forceRefresh: true);
      expect(callCount, 2);
    });

    test('throws SalatApiException on HTTP 500 or invalid JSON', () async {
      final serverErrorService = SalatApiService(
        client: MockClient((_) async => http.Response('Server Error', 500)),
      );
      addTearDown(serverErrorService.dispose);

      await expectLater(
        serverErrorService.fetchPrayerTimes(date: DateTime(2026, 12, 12)),
        throwsA(
          isA<SalatApiException>()
              .having((e) => e.statusCode, 'statusCode', 500),
        ),
      );

      final invalidJsonService = SalatApiService(
        client: MockClient((_) async => http.Response('not-json', 200)),
      );
      addTearDown(invalidJsonService.dispose);

      await expectLater(
        invalidJsonService.fetchPrayerTimes(date: DateTime(2026, 12, 12)),
        throwsA(isA<SalatApiException>()),
      );
    });
  });

  group('PrayerTimesDay.nextPrayerAt', () {
    late PrayerTimesDay day;

    setUp(() {
      day = PrayerTimesDay.fromAladhanJson(
        _sampleAladhanPayload(),
        requestedDate: DateTime(2026, 12, 12),
      );
    });

    test('returns Fajr with no current prayer before Fajr', () {
      final info = day.nextPrayerAt(DateTime(2026, 12, 12, 4, 30));
      expect(info.prayer.key, 'Fajr');
      expect(info.isTomorrow, isFalse);
      expect(info.currentPrayer, isNull);
      expect(info.remainingFrom(DateTime(2026, 12, 12, 4, 30)),
          const Duration(hours: 1, minutes: 21));
    });

    test('returns Asr with Dhuhr as current prayer between Dhuhr and Asr', () {
      final now = DateTime(2026, 12, 12, 13, 0);
      final info = day.nextPrayerAt(now);
      expect(info.prayer.key, 'Asr');
      expect(info.isTomorrow, isFalse);
      expect(info.currentPrayer?.key, 'Dhuhr');
      expect(info.remainingFrom(now), const Duration(hours: 2, minutes: 6));
    });

    test('rolls over to tomorrow Fajr after Isha', () {
      final now = DateTime(2026, 12, 12, 22, 0);
      final info = day.nextPrayerAt(now);
      expect(info.prayer.key, 'Fajr');
      expect(info.isTomorrow, isTrue);
      expect(info.currentPrayer?.key, 'Isha');
      expect(info.targetTime, DateTime(2026, 12, 13, 5, 51));
      expect(info.remainingFrom(now), const Duration(hours: 7, minutes: 51));
    });
  });

  group('PrayerTimesDay widget helpers', () {
    late PrayerTimesDay day;

    setUp(() {
      day = PrayerTimesDay.fromAladhanJson(
        _sampleAladhanPayload(),
        requestedDate: DateTime(2026, 12, 12),
      );
    });

    test('progressAt computes elapsed fraction before Fajr, mid-day, and after Isha', () {
      // Before Fajr: 2026-12-11 18:48 -> 2026-12-12 05:51 (11h 03m = 663m).
      final beforeFajr = DateTime(2026, 12, 12, 0, 0);
      final pBefore = day.progressAt(beforeFajr);
      expect(pBefore, closeTo(312 / 663, 0.01));

      // Mid-day between Dhuhr (12:29) and Asr (15:06): 157m total; at 13:47 -> ~78m.
      final midDay = DateTime(2026, 12, 12, 13, 47);
      final pMid = day.progressAt(midDay);
      expect(pMid, closeTo(78 / 157, 0.01));

      // After Isha (18:48) -> tomorrow Fajr (05:51): at 18:48 progress is 0.0.
      final atIsha = DateTime(2026, 12, 12, 18, 48);
      expect(day.progressAt(atIsha), 0.0);
    });

    test('fastingFocusAt covers all 4 Ramadan fasting phases', () {
      final beforeImsak = day.fastingFocusAt(DateTime(2026, 12, 12, 4, 30));
      expect(beforeImsak.phase, FastingPhase.beforeImsak);
      expect(beforeImsak.title, 'Suhoor Ends (Imsak)');
      expect(beforeImsak.timeLabel, '05:41');

      final suhoorClosed = day.fastingFocusAt(DateTime(2026, 12, 12, 5, 45));
      expect(suhoorClosed.phase, FastingPhase.suhoorClosed);
      expect(suhoorClosed.title, 'Fajr Adhan');
      expect(suhoorClosed.timeLabel, '05:51');

      final fasting = day.fastingFocusAt(DateTime(2026, 12, 12, 11, 30));
      expect(fasting.phase, FastingPhase.fasting);
      expect(fasting.title, 'Iftar (Maghrib)');
      expect(fasting.timeLabel, '17:29');

      final afterMaghrib = day.fastingFocusAt(DateTime(2026, 12, 12, 20, 0));
      expect(afterMaghrib.phase, FastingPhase.afterMaghrib);
      expect(afterMaghrib.title, 'Next Suhoor (Imsak)');
      expect(afterMaghrib.targetTime, DateTime(2026, 12, 13, 5, 41));
    });

    test('toWidgetPayload serializes all expected widget fields', () {
      final payload = day.toWidgetPayload(ramadanMode: true);
      expect(payload['dateIso'], '2026-12-12');
      expect(payload['city'], 'Settat');
      expect(payload['country'], 'Morocco');
      expect(payload['ramadanMode'], isTrue);
      expect(payload['fajr'], '05:51');
      expect(payload['sunrise'], '07:24');
      expect(payload['dhuhr'], '12:29');
      expect(payload['asr'], '15:06');
      expect(payload['maghrib'], '17:29');
      expect(payload['isha'], '18:48');
      expect(payload['imsak'], '05:41');
      expect(payload['midnight'], '00:24');
    });
  });

  group('SalatWidgetBridge', () {
    test('invokes method channel and falls back gracefully when missing', () async {
      const channel = MethodChannel('com.example.salat/test_home_widget');
      final recordedCalls = <MethodCall>[];

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        recordedCalls.add(call);
        if (call.method == 'getRamadanMode') return true;
        return true;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      const bridge = SalatWidgetBridge(channel: channel);
      final day = PrayerTimesDay.fromAladhanJson(
        _sampleAladhanPayload(),
        requestedDate: DateTime(2026, 12, 12),
      );

      expect(await bridge.syncPrayerTimes(day, ramadanMode: true), isTrue);
      expect(await bridge.setRamadanMode(true), isTrue);
      expect(await bridge.loadRamadanMode(), isTrue);
      expect(await bridge.requestPinWidget(SalatWidgetSize.medium), isTrue);
      expect(
        recordedCalls.map((c) => c.method).toList(),
        ['updateWidgets', 'setRamadanMode', 'getRamadanMode', 'requestPinWidget'],
      );

      const missingBridge = SalatWidgetBridge(
        channel: MethodChannel('com.example.salat/unregistered'),
      );
      expect(await missingBridge.syncPrayerTimes(day, ramadanMode: false), isFalse);
      expect(await missingBridge.loadRamadanMode(), isFalse);
      expect(await missingBridge.requestPinWidget(SalatWidgetSize.small), isFalse);
    });
  });
}

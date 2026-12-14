import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salat/data/islamic_reminders.dart';
import 'package:salat/main.dart';
import 'package:salat/services/salat_api_service.dart';
import 'package:salat/services/salat_local_store.dart';
import 'package:salat/services/salat_widget_bridge.dart';

String _aladhanResponseForDay({
  required String readable,
  required String weekday,
  required String hijriDay,
  required String dhuhr,
}) {
  return jsonEncode(<String, dynamic>{
    'code': 200,
    'status': 'OK',
    'data': <String, dynamic>{
      'timings': <String, dynamic>{
        'Fajr': '05:51',
        'Sunrise': '07:24',
        'Dhuhr': dhuhr,
        'Asr': '15:06',
        'Sunset': '17:24',
        'Maghrib': '17:29',
        'Isha': '18:48',
        'Imsak': '05:41',
        'Midnight': '00:24',
      },
      'date': <String, dynamic>{
        'readable': readable,
        'hijri': <String, dynamic>{
          'day': hijriDay,
          'month': <String, dynamic>{
            'number': 7,
            'en': 'Rajab',
            'ar': 'رَجَب',
          },
          'year': '1448',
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
  });
}

void main() {
  DateTime fixedClock() => DateTime(2026, 12, 12, 11, 30);

  testWidgets(
    'displays Settat prayer times, Hijri date, and next prayer countdown',
    (WidgetTester tester) async {
      final service = SalatApiService(
        client: MockClient((_) async {
          return http.Response(
            _aladhanResponseForDay(
              readable: '12 Dec 2026',
              weekday: 'Saturday',
              hijriDay: '3',
              dhuhr: '12:29',
            ),
            200,
            headers: const {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );
      addTearDown(service.dispose);

      await tester.pumpWidget(SalatApp(service: service, clock: fixedClock));
      await tester.pumpAndSettle();

      expect(find.text('Settat, Morocco'), findsOneWidget);
      expect(find.text('3 Rajab 1448 AH'), findsOneWidget);
      expect(find.text('05:51'), findsOneWidget);
      expect(find.text('07:24'), findsOneWidget);
      expect(find.text('12:29'), findsOneWidget);
      expect(find.text('15:06'), findsOneWidget);
      expect(find.text('17:29'), findsOneWidget);
      expect(find.text('18:48'), findsOneWidget);
      expect(find.text('Next'), findsAtLeastNWidgets(1));
      expect(find.text('00:59:00'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('shows error state and recovers on Retry tap',
      (WidgetTester tester) async {
    var shouldFail = true;
    final service = SalatApiService(
      client: MockClient((_) async {
        if (shouldFail) {
          return http.Response('Service Unavailable', 503);
        }
        return http.Response(
          _aladhanResponseForDay(
            readable: '12 Dec 2026',
            weekday: 'Saturday',
            hijriDay: '3',
            dhuhr: '12:29',
          ),
          200,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    addTearDown(service.dispose);

    await tester.pumpWidget(SalatApp(service: service, clock: fixedClock));
    await tester.pumpAndSettle();

    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('05:51'), findsNothing);

    shouldFail = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(find.text('Retry'), findsNothing);
    expect(find.text('05:51'), findsOneWidget);
    expect(find.text('12:29'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('navigates to next day and exposes Today reset action',
      (WidgetTester tester) async {
    final requestedPaths = <String>[];
    final service = SalatApiService(
      client: MockClient((request) async {
        requestedPaths.add(request.url.path);
        if (request.url.path.contains('13-12-2026')) {
          return http.Response(
            _aladhanResponseForDay(
              readable: '13 Dec 2026',
              weekday: 'Sunday',
              hijriDay: '4',
              dhuhr: '12:30',
            ),
            200,
            headers: const {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response(
          _aladhanResponseForDay(
            readable: '12 Dec 2026',
            weekday: 'Saturday',
            hijriDay: '3',
            dhuhr: '12:29',
          ),
          200,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    addTearDown(service.dispose);

    await tester.pumpWidget(SalatApp(service: service, clock: fixedClock));
    await tester.pumpAndSettle();

    expect(find.text('Today'), findsNothing);

    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pumpAndSettle();

    expect(requestedPaths.last, '/v1/timingsByCity/13-12-2026');
    expect(find.text('4 Rajab 1448 AH'), findsOneWidget);
    expect(find.text('12:30'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('opens Home Screen Widgets studio and toggles Ramadan mode',
      (WidgetTester tester) async {
    const testChannel = MethodChannel('com.example.salat/widget_studio_test');
    final syncedPayloads = <Map<dynamic, dynamic>>[];

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(testChannel, (call) async {
      if (call.method == 'updateWidgets' && call.arguments is Map) {
        syncedPayloads.add(Map<dynamic, dynamic>.from(call.arguments as Map));
        return true;
      }
      if (call.method == 'getRamadanMode') return false;
      if (call.method == 'setRamadanMode') return true;
      return true;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(testChannel, null);
    });

    final service = SalatApiService(
      client: MockClient((_) async {
        return http.Response(
          _aladhanResponseForDay(
            readable: '12 Dec 2026',
            weekday: 'Saturday',
            hijriDay: '3',
            dhuhr: '12:29',
          ),
          200,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    addTearDown(service.dispose);

    final store = SalatLocalStore(inMemoryOnly: true);
    await tester.pumpWidget(
      SalatApp(
        service: service,
        store: store,
        widgetBridge: SalatWidgetBridge(channel: testChannel, store: store),
        clock: fixedClock,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.widgets_outlined));
    await tester.pumpAndSettle();

    expect(find.text('Home Screen Widgets'), findsOneWidget);
    expect(find.text('1. Small Widget (2×2) — Next Prayer Countdown'), findsOneWidget);
    expect(find.text('2. Medium Widget (4×2) — Daily Prayer Strip'), findsOneWidget);
    expect(find.text('3. Large Widget (4×4) — Full Schedule + Sunnah Times'), findsOneWidget);
    expect(find.text('4. Lock Screen / Accessory Widgets'), findsOneWidget);

    await tester.tap(find.text('Ramadan / Fasting Mode'));
    await tester.pumpAndSettle();

    expect(find.text('Iftar (Maghrib)'), findsAtLeastNWidgets(1));
    expect(syncedPayloads.last['ramadanMode'], isTrue);

    await tester.tap(find.text('Gold'));
    await tester.pumpAndSettle();
    expect(syncedPayloads.last['widgetTheme'], 'gold');

    await tester.tap(find.text('العربية'));
    await tester.pumpAndSettle();
    expect(syncedPayloads.last['widgetLanguage'], 'ar');

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('tracks daily prayer completion and cycles Daily Islamic Reminder',
      (WidgetTester tester) async {
    final store = SalatLocalStore(inMemoryOnly: true);
    final service = SalatApiService(
      store: store,
      client: MockClient((_) async {
        return http.Response(
          _aladhanResponseForDay(
            readable: '12 Dec 2026',
            weekday: 'Saturday',
            hijriDay: '3',
            dhuhr: '12:29',
          ),
          200,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    addTearDown(service.dispose);

    await tester.pumpWidget(
      SalatApp(service: service, store: store, clock: fixedClock),
    );
    await tester.pumpAndSettle();

    expect(find.text('Daily Prayers · 0 / 5 completed'), findsOneWidget);
    await tester.tap(find.byTooltip('Mark Fajr completed'));
    await tester.pumpAndSettle();
    expect(find.text('Daily Prayers · 1 / 5 completed'), findsOneWidget);

    final firstReminder = IslamicReminders.forDate(DateTime(2026, 12, 12));
    final secondReminder =
        IslamicReminders.forDate(DateTime(2026, 12, 12), offset: 1);

    final nextButton = find.widgetWithText(TextButton, 'Next');
    await tester.scrollUntilVisible(nextButton, 300);
    await tester.pumpAndSettle();
    expect(find.text(firstReminder.source), findsOneWidget);
    await tester.tap(nextButton);
    await tester.pumpAndSettle();
    expect(find.text(secondReminder.source), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('shows Friday Jumuah mode and navigates to Qibla, Notifications, and Monthly Calendar',
      (WidgetTester tester) async {
    DateTime fridayClock() => DateTime(2026, 12, 11, 11, 30);
    final store = SalatLocalStore(inMemoryOnly: true);
    final service = SalatApiService(
      store: store,
      client: MockClient((request) async {
        if (request.url.path.contains('calendarByCity')) {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'code': 200,
              'status': 'OK',
              'data': [
                <String, dynamic>{
                  'timings': <String, dynamic>{
                    'Fajr': '05:50',
                    'Sunrise': '07:23',
                    'Dhuhr': '12:28',
                    'Asr': '15:05',
                    'Sunset': '17:23',
                    'Maghrib': '17:28',
                    'Isha': '18:47',
                    'Imsak': '05:40',
                    'Midnight': '00:23',
                  },
                  'date': <String, dynamic>{
                    'readable': '11 Dec 2026',
                    'gregorian': <String, dynamic>{
                      'date': '11-12-2026',
                      'weekday': <String, dynamic>{'en': 'Friday'},
                    },
                    'hijri': <String, dynamic>{
                      'day': '2',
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
                },
              ],
            }),
            200,
            headers: const {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response(
          _aladhanResponseForDay(
            readable: '11 Dec 2026',
            weekday: 'Friday',
            hijriDay: '2',
            dhuhr: '12:28',
          ),
          200,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    addTearDown(service.dispose);

    await tester.pumpWidget(
      SalatApp(service: service, store: store, clock: fridayClock),
    );
    await tester.pumpAndSettle();

    expect(find.text("Jumu'ah"), findsAtLeastNWidgets(1));
    expect(find.text("Jumu'ah Mubarak · جمعة مباركة"), findsOneWidget);

    await tester.tap(find.byIcon(Icons.explore_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Qibla Compass · Settat'), findsOneWidget);
    expect(find.text('Settat → Makkah'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.notifications_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Adhan & Reminders'), findsOneWidget);
    expect(find.text('Pre-Prayer Reminder'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.calendar_month_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Monthly Calendar'), findsOneWidget);
    expect(find.text('December 2026'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/prayer_times.dart';
import 'salat_local_store.dart';

/// Exception thrown when fetching or parsing AlAdhan prayer times fails.
class SalatApiException implements Exception {
  /// Creates a [SalatApiException].
  const SalatApiException(this.message, {this.statusCode});

  /// Human-readable error message.
  final String message;

  /// Optional HTTP status code associated with the failure.
  final int? statusCode;

  @override
  String toString() => statusCode != null
      ? 'SalatApiException($statusCode): $message'
      : 'SalatApiException: $message';
}

/// Client for fetching Settat, Morocco prayer times from the AlAdhan API.
class SalatApiService {
  /// Creates a [SalatApiService].
  ///
  /// When [client] is omitted, an internal [http.Client] is created and closed
  /// by [dispose].
  SalatApiService({
    http.Client? client,
    SalatLocalStore? store,
  })  : _client = client ?? http.Client(),
        _ownsClient = client == null,
        _store = store ?? SalatLocalStore(inMemoryOnly: client != null);

  /// Default city name.
  static const String defaultCity = 'Settat';

  /// Default country name.
  static const String defaultCountry = 'Morocco';

  /// AlAdhan method ID 21 corresponds to the Morocco Ministry of Habous and
  /// Islamic Affairs.
  static const int moroccoMethodId = 21;

  /// AlAdhan API hostname.
  static const String apiHost = 'api.aladhan.com';

  static const Duration _requestTimeout = Duration(seconds: 12);

  final http.Client _client;
  final bool _ownsClient;
  final SalatLocalStore _store;
  final Map<String, PrayerTimesDay> _cache = {};

  /// Builds the AlAdhan `timingsByCity` URI for [date].
  Uri buildUri(
    DateTime date, {
    String city = defaultCity,
    String country = defaultCountry,
    int method = moroccoMethodId,
  }) {
    final dd = date.day.toString().padLeft(2, '0');
    final mm = date.month.toString().padLeft(2, '0');
    final yyyy = date.year.toString().padLeft(4, '0');

    return Uri.https(
      apiHost,
      '/v1/timingsByCity/$dd-$mm-$yyyy',
      <String, String>{
        'city': city,
        'country': country,
        'method': method.toString(),
      },
    );
  }

  /// Builds the AlAdhan `calendarByCity` URI for an entire [year]/[month].
  Uri buildMonthlyCalendarUri(
    int year,
    int month, {
    String city = defaultCity,
    String country = defaultCountry,
    int method = moroccoMethodId,
  }) {
    return Uri.https(
      apiHost,
      '/v1/calendarByCity/$year/$month',
      <String, String>{
        'city': city,
        'country': country,
        'method': method.toString(),
      },
    );
  }

  /// Returns `true` if the offline store already holds [year]/[month].
  Future<bool> hasCachedMonth(
    int year,
    int month, {
    String city = defaultCity,
    String country = defaultCountry,
  }) async {
    final key = SalatLocalStore.calendarKey(city, country, year, month);
    final raw = await _store.readString(key);
    return raw != null && raw.isNotEmpty;
  }

  /// Fetches (or loads from offline storage) an entire month of prayer times.
  Future<List<PrayerTimesDay>> fetchMonthlyCalendar({
    required int year,
    required int month,
    String city = defaultCity,
    String country = defaultCountry,
    bool forceRefresh = false,
  }) async {
    final storageKey = SalatLocalStore.calendarKey(city, country, year, month);

    if (!forceRefresh) {
      final cached = await _readStoredMonth(storageKey);
      if (cached != null && cached.isNotEmpty) {
        for (final day in cached) {
          _cache[_cacheKey(city, country, day.date)] = day;
        }
        return cached;
      }
    }

    final uri = buildMonthlyCalendarUri(
      year,
      month,
      city: city,
      country: country,
    );

    try {
      final response = await _client
          .get(uri, headers: const {'Accept': 'application/json'})
          .timeout(_requestTimeout);

      if (response.statusCode != 200) {
        throw SalatApiException(
          'Unable to load monthly calendar (HTTP ${response.statusCode}).',
          statusCode: response.statusCode,
        );
      }

      final bodyText = utf8.decode(response.bodyBytes);
      final decoded = jsonDecode(bodyText);
      if (decoded is! Map<String, dynamic>) {
        throw const SalatApiException('Unexpected monthly calendar format.');
      }

      final dataList = decoded['data'];
      if (decoded['code'] != 200 || dataList is! List) {
        final statusText = decoded['status']?.toString() ?? 'API error';
        throw SalatApiException(
          'AlAdhan monthly API error: $statusText.',
          statusCode: decoded['code'] is int ? decoded['code'] as int : null,
        );
      }

      final days = <PrayerTimesDay>[];
      for (var i = 0; i < dataList.length; i++) {
        final rawItem = dataList[i];
        if (rawItem is! Map) continue;
        final itemMap = Map<String, dynamic>.from(rawItem);
        final parsedDate = _extractGregorianDate(itemMap, year, month, i + 1);
        final parsedDay = PrayerTimesDay.fromAladhanJson(
          itemMap,
          requestedDate: parsedDate,
          city: city,
          country: country,
        );
        days.add(parsedDay);
        _cache[_cacheKey(city, country, parsedDay.date)] = parsedDay;
      }

      days.sort((a, b) => a.date.compareTo(b.date));
      await _store.writeString(
        storageKey,
        jsonEncode(days.map((d) => d.toJson()).toList()),
      );
      return days;
    } on SalatApiException {
      final fallback = await _readStoredMonth(storageKey);
      if (fallback != null && fallback.isNotEmpty) return fallback;
      rethrow;
    } on TimeoutException {
      final fallback = await _readStoredMonth(storageKey);
      if (fallback != null && fallback.isNotEmpty) return fallback;
      throw const SalatApiException(
        'Monthly calendar request timed out. Please check your connection.',
      );
    } on http.ClientException catch (error) {
      final fallback = await _readStoredMonth(storageKey);
      if (fallback != null && fallback.isNotEmpty) return fallback;
      throw SalatApiException(
        'Network error while fetching monthly calendar: ${error.message}',
      );
    } on FormatException catch (error) {
      final fallback = await _readStoredMonth(storageKey);
      if (fallback != null && fallback.isNotEmpty) return fallback;
      throw SalatApiException(
        'Failed to parse monthly calendar data: ${error.message}',
      );
    } catch (error) {
      final fallback = await _readStoredMonth(storageKey);
      if (fallback != null && fallback.isNotEmpty) return fallback;
      throw SalatApiException('Unexpected error: $error');
    }
  }

  /// Fetches daily prayer timings for [city], [country] on [date].
  Future<PrayerTimesDay> fetchPrayerTimes({
    DateTime? date,
    String city = defaultCity,
    String country = defaultCountry,
    bool forceRefresh = false,
  }) async {
    final targetDate = date ?? DateTime.now();
    final normalizedDate = DateTime(
      targetDate.year,
      targetDate.month,
      targetDate.day,
    );
    final cacheKey = _cacheKey(city, country, normalizedDate);

    if (!forceRefresh && _cache.containsKey(cacheKey)) {
      return _cache[cacheKey]!;
    }

    if (!forceRefresh) {
      final offlineDay = await _findStoredDay(
        normalizedDate,
        city: city,
        country: country,
      );
      if (offlineDay != null) {
        _cache[cacheKey] = offlineDay;
        return offlineDay;
      }
    }

    final uri = buildUri(
      normalizedDate,
      city: city,
      country: country,
    );

    try {
      final response = await _client
          .get(uri, headers: const {'Accept': 'application/json'})
          .timeout(_requestTimeout);

      if (response.statusCode != 200) {
        throw SalatApiException(
          'Unable to load prayer times (HTTP ${response.statusCode}).',
          statusCode: response.statusCode,
        );
      }

      final bodyText = utf8.decode(response.bodyBytes);
      final decoded = jsonDecode(bodyText);
      if (decoded is! Map<String, dynamic>) {
        throw const SalatApiException('Unexpected response format from API.');
      }

      if (decoded['code'] != 200 || decoded['data'] is! Map<String, dynamic>) {
        final statusText = decoded['status']?.toString() ?? 'API error';
        throw SalatApiException(
          'AlAdhan API returned an error: $statusText.',
          statusCode: decoded['code'] is int ? decoded['code'] as int : null,
        );
      }

      final parsed = PrayerTimesDay.fromAladhanJson(
        decoded,
        requestedDate: normalizedDate,
        city: city,
        country: country,
      );
      _cache[cacheKey] = parsed;
      return parsed;
    } on SalatApiException {
      final offlineDay = await _findStoredDay(
        normalizedDate,
        city: city,
        country: country,
      );
      if (offlineDay != null) return offlineDay;
      rethrow;
    } on TimeoutException {
      final offlineDay = await _findStoredDay(
        normalizedDate,
        city: city,
        country: country,
      );
      if (offlineDay != null) return offlineDay;
      throw const SalatApiException(
        'Request timed out. Please check your connection and try again.',
      );
    } on http.ClientException catch (error) {
      final offlineDay = await _findStoredDay(
        normalizedDate,
        city: city,
        country: country,
      );
      if (offlineDay != null) return offlineDay;
      throw SalatApiException(
        'Network error while fetching prayer times: ${error.message}',
      );
    } on FormatException catch (error) {
      final offlineDay = await _findStoredDay(
        normalizedDate,
        city: city,
        country: country,
      );
      if (offlineDay != null) return offlineDay;
      throw SalatApiException(
        'Failed to parse prayer times data: ${error.message}',
      );
    } catch (error) {
      final offlineDay = await _findStoredDay(
        normalizedDate,
        city: city,
        country: country,
      );
      if (offlineDay != null) return offlineDay;
      throw SalatApiException('Unexpected error: $error');
    }
  }

  Future<PrayerTimesDay?> _findStoredDay(
    DateTime date, {
    required String city,
    required String country,
  }) async {
    final key = SalatLocalStore.calendarKey(city, country, date.year, date.month);
    final monthDays = await _readStoredMonth(key);
    if (monthDays == null) return null;
    for (final day in monthDays) {
      if (day.date == date) return day;
    }
    return null;
  }

  Future<List<PrayerTimesDay>?> _readStoredMonth(String storageKey) async {
    final raw = await _store.readString(storageKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return null;
      final days = decoded
          .whereType<Map>()
          .map((item) => PrayerTimesDay.fromStoredJson(Map<String, dynamic>.from(item)))
          .toList();
      return days;
    } on FormatException {
      return null;
    }
  }

  DateTime _extractGregorianDate(
    Map<String, dynamic> itemMap,
    int fallbackYear,
    int fallbackMonth,
    int fallbackDay,
  ) {
    final dateMap = itemMap['date'];
    if (dateMap is Map) {
      final gregorian = dateMap['gregorian'];
      if (gregorian is Map) {
        final dateStr = gregorian['date']?.toString();
        if (dateStr != null) {
          final parts = dateStr.split('-');
          if (parts.length == 3) {
            final dd = int.tryParse(parts[0]);
            final mm = int.tryParse(parts[1]);
            final yyyy = int.tryParse(parts[2]);
            if (dd != null && mm != null && yyyy != null) {
              return DateTime(yyyy, mm, dd);
            }
          }
        }
      }
    }
    return DateTime(fallbackYear, fallbackMonth, fallbackDay);
  }

  /// Clears all cached daily responses.
  void clearCache() => _cache.clear();

  /// Closes the underlying HTTP client if owned by this service.
  void dispose() {
    if (_ownsClient) {
      _client.close();
    }
  }

  String _cacheKey(String city, String country, DateTime date) {
    final yyyy = date.year.toString().padLeft(4, '0');
    final mm = date.month.toString().padLeft(2, '0');
    final dd = date.day.toString().padLeft(2, '0');
    return '$city|$country|$yyyy-$mm-$dd';
  }
}

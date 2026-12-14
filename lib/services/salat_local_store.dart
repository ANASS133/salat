import 'package:flutter/services.dart';

/// Lightweight local key-value store backed by a native SharedPreferences /
/// UserDefaults MethodChannel, with an automatic in-memory fallback.
class SalatLocalStore {
  /// Creates a [SalatLocalStore].
  ///
  /// Set [inMemoryOnly] to `true` in unit/widget tests to avoid platform channel
  /// calls and keep state isolated per store instance.
  SalatLocalStore({
    MethodChannel? channel,
    bool inMemoryOnly = false,
  })  : _channel = channel ?? const MethodChannel(channelName),
        _inMemoryOnly = inMemoryOnly,
        _memory = inMemoryOnly ? <String, String>{} : _sharedFallback;

  /// Native MethodChannel identifier.
  static const String channelName = 'com.example.salat/storage';

  /// Storage key for Adhan & reminder notification preferences.
  static const String notificationSettingsKey = 'notification_settings';

  /// Storage key for widget theme, opacity, and language preferences.
  static const String widgetCustomizationKey = 'widget_customization';

  /// Storage key for daily completed-prayer tracking logs.
  static const String prayerTrackingKey = 'prayer_tracking';

  static final Map<String, String> _sharedFallback = <String, String>{};

  final MethodChannel _channel;
  final bool _inMemoryOnly;
  final Map<String, String> _memory;

  /// Storage key for a cached monthly prayer calendar.
  static String calendarKey(String city, String country, int year, int month) {
    final mm = month.toString().padLeft(2, '0');
    return 'calendar_cache_${city}_${country}_$year-$mm';
  }

  /// Reads a stored string for [key], or `null` if absent.
  Future<String?> readString(String key) async {
    if (_inMemoryOnly) {
      return _memory[key];
    }
    try {
      final result = await _channel.invokeMethod<String>(
        'readString',
        <String, dynamic>{'key': key},
      );
      if (result != null) {
        _memory[key] = result;
      }
      return result;
    } on MissingPluginException {
      return _memory[key];
    } on PlatformException {
      return _memory[key];
    }
  }

  /// Persists [value] under [key].
  Future<void> writeString(String key, String value) async {
    _memory[key] = value;
    if (_inMemoryOnly) return;
    try {
      await _channel.invokeMethod<bool>(
        'writeString',
        <String, dynamic>{'key': key, 'value': value},
      );
    } on MissingPluginException {
      // Fallback already persisted in memory.
    } on PlatformException {
      // Fallback already persisted in memory.
    }
  }

  /// Removes any stored value for [key].
  Future<void> remove(String key) async {
    _memory.remove(key);
    if (_inMemoryOnly) return;
    try {
      await _channel.invokeMethod<bool>(
        'remove',
        <String, dynamic>{'key': key},
      );
    } on MissingPluginException {
      // Fallback already removed from memory.
    } on PlatformException {
      // Fallback already removed from memory.
    }
  }
}

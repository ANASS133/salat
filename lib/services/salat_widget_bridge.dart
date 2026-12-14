import 'dart:convert';

import 'package:flutter/services.dart';

import '../models/prayer_times.dart';
import '../models/widget_customization.dart';
import 'salat_local_store.dart';

/// Supported native home screen widget sizes.
enum SalatWidgetSize {
  /// Compact 2×2 Next Prayer Countdown widget (also supports lock screen).
  small,

  /// Wide 4×2 Daily Prayer Strip widget.
  medium,

  /// Full 4×4 Daily Schedule + Sunnah Times widget.
  large,
}

/// Bridge communicating prayer schedules and widget preferences to native
/// Android (`AppWidgetProvider`) and iOS (`WidgetKit`) widgets.
class SalatWidgetBridge {
  /// Creates a [SalatWidgetBridge].
  const SalatWidgetBridge({
    MethodChannel? channel,
    this.store,
  }) : _channel = channel ?? const MethodChannel(channelName);

  /// Platform method channel name.
  static const String channelName = 'com.example.salat/home_widget';

  final MethodChannel _channel;

  /// Optional local store for widget customization preferences.
  final SalatLocalStore? store;

  /// Persists [day], [ramadanMode], and [customization] for native widgets and
  /// triggers refresh.
  ///
  /// Returns `false` if the platform channel is unavailable (e.g. web/desktop).
  Future<bool> syncPrayerTimes(
    PrayerTimesDay day, {
    required bool ramadanMode,
    WidgetCustomization customization = const WidgetCustomization(),
  }) async {
    try {
      final result = await _channel.invokeMethod<bool>(
        'updateWidgets',
        day.toWidgetPayload(
          ramadanMode: ramadanMode,
          customization: customization,
        ),
      );
      return result ?? true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Persists the Ramadan / Fasting Mode flag and updates native widgets.
  Future<bool> setRamadanMode(bool enabled) async {
    try {
      final result = await _channel.invokeMethod<bool>(
        'setRamadanMode',
        <String, dynamic>{'ramadanMode': enabled},
      );
      return result ?? true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Loads the persisted Ramadan / Fasting Mode flag from native storage.
  Future<bool> loadRamadanMode() async {
    try {
      final result = await _channel.invokeMethod<bool>('getRamadanMode');
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Persists [customization] locally and pushes it to native widgets.
  Future<bool> saveCustomization(WidgetCustomization customization) async {
    final activeStore = store ?? SalatLocalStore();
    await activeStore.writeString(
      SalatLocalStore.widgetCustomizationKey,
      jsonEncode(customization.toJson()),
    );
    try {
      final result = await _channel.invokeMethod<bool>(
        'setCustomization',
        customization.toJson(),
      );
      return result ?? true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Loads persisted [WidgetCustomization] preferences.
  Future<WidgetCustomization> loadCustomization() async {
    final activeStore = store ?? SalatLocalStore();
    final raw =
        await activeStore.readString(SalatLocalStore.widgetCustomizationKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          return WidgetCustomization.fromJson(decoded);
        }
      } on FormatException {
        // Fall through to default customization.
      }
    }
    return const WidgetCustomization();
  }

  /// Requests the OS launcher to pin the widget of [size] to the home screen.
  Future<bool> requestPinWidget(SalatWidgetSize size) async {
    try {
      final result = await _channel.invokeMethod<bool>(
        'requestPinWidget',
        <String, dynamic>{'size': size.name},
      );
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}

import 'package:flutter/services.dart';

import '../models/notification_settings.dart';

/// Bridge for scheduling native Adhan and pre-prayer reminder notifications.
class SalatNotificationService {
  /// Creates a [SalatNotificationService].
  const SalatNotificationService({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel(channelName);

  /// Platform MethodChannel name.
  static const String channelName = 'com.example.salat/notifications';

  final MethodChannel _channel;

  /// Requests OS notification permission (Android 13+ / iOS).
  Future<bool> requestPermission() async {
    try {
      final granted = await _channel.invokeMethod<bool>('requestPermission');
      return granted ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Replaces any existing scheduled alarms with [alarms] and returns the
  /// count scheduled.
  Future<int> scheduleAlarms(List<ScheduledPrayerAlarm> alarms) async {
    try {
      final count = await _channel.invokeMethod<int>(
        'scheduleAlarms',
        <String, dynamic>{
          'alarms': alarms.map((a) => a.toJson()).toList(),
        },
      );
      return count ?? alarms.length;
    } on MissingPluginException {
      return 0;
    } on PlatformException {
      return 0;
    }
  }

  /// Cancels all scheduled prayer notifications.
  Future<bool> cancelAll() async {
    try {
      final ok = await _channel.invokeMethod<bool>('cancelAll');
      return ok ?? true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Triggers an immediate test notification with optional Adhan audio.
  Future<bool> sendTestNotification({required bool adhanAudio}) async {
    try {
      final ok = await _channel.invokeMethod<bool>(
        'testNotification',
        <String, dynamic>{'adhanAudio': adhanAudio},
      );
      return ok ?? true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}

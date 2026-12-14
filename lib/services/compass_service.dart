import 'package:flutter/services.dart';

/// Streams live magnetic compass headings (`0..360°`) from native device
/// sensors, falling back cleanly to an empty stream when unavailable.
class CompassService {
  /// Creates a [CompassService].
  const CompassService({EventChannel? channel})
      : _channel = channel ?? const EventChannel(channelName);

  /// Platform EventChannel name.
  static const String channelName = 'com.example.salat/compass';

  final EventChannel _channel;

  /// Broadcasts device azimuth in degrees (`0.0 <= h < 360.0`).
  Stream<double> headingStream() {
    return _channel
        .receiveBroadcastStream()
        .where((event) => event is num)
        .map((event) => ((event as num).toDouble() % 360.0 + 360.0) % 360.0)
        .handleError(
          (_) {},
          test: (error) =>
              error is MissingPluginException || error is PlatformException,
        );
  }
}

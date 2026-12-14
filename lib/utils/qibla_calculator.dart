import 'dart:math' as math;

/// Pure spherical geometry utilities for computing Qibla bearing and distance
/// toward the Holy Kaaba in Makkah.
class QiblaCalculator {
  const QiblaCalculator._();

  /// Latitude of Settat, Morocco.
  static const double settatLatitude = 33.00103;

  /// Longitude of Settat, Morocco.
  static const double settatLongitude = -7.61662;

  /// Latitude of the Holy Kaaba in Makkah.
  static const double kaabaLatitude = 21.422487;

  /// Longitude of the Holy Kaaba in Makkah.
  static const double kaabaLongitude = 39.826206;

  static const double _earthRadiusKm = 6371.0;

  /// Computes initial great-circle bearing in degrees (`0.0..360.0`) clockwise
  /// from true North toward the Kaaba.
  static double calculateQiblaBearing(double latitude, double longitude) {
    final lat1 = _degToRad(latitude);
    final lat2 = _degToRad(kaabaLatitude);
    final dLon = _degToRad(kaabaLongitude - longitude);

    final y = math.sin(dLon) * math.cos(lat2);
    final x = math.cos(lat1) * math.sin(lat2) -
        math.sin(lat1) * math.cos(lat2) * math.cos(dLon);

    final bearingDeg = _radToDeg(math.atan2(y, x));
    return (bearingDeg + 360.0) % 360.0;
  }

  /// Computes great-circle Haversine distance in kilometers to the Kaaba.
  static double calculateDistanceKm(double latitude, double longitude) {
    final lat1 = _degToRad(latitude);
    final lat2 = _degToRad(kaabaLatitude);
    final dLat = lat2 - lat1;
    final dLon = _degToRad(kaabaLongitude - longitude);

    final a = math.pow(math.sin(dLat / 2), 2) +
        math.cos(lat1) * math.cos(lat2) * math.pow(math.sin(dLon / 2), 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return _earthRadiusKm * c;
  }

  /// Signed relative turn angle in degrees (`-180.0..180.0`) from device
  /// [heading] to [bearing]. Positive means turn right (clockwise).
  static double relativeQiblaAngle(double heading, double bearing) {
    var diff = (bearing - heading) % 360.0;
    if (diff > 180.0) diff -= 360.0;
    if (diff < -180.0) diff += 360.0;
    return diff;
  }

  /// Returns whether [heading] is aligned with [bearing] within
  /// [toleranceDegrees].
  static bool isAligned(
    double heading,
    double bearing, {
    double toleranceDegrees = 5.0,
  }) {
    return relativeQiblaAngle(heading, bearing).abs() <= toleranceDegrees;
  }

  /// Returns a 16-point compass cardinal label (e.g. `E`, `ESE`).
  static String cardinalDirection(double degrees) {
    const directions = [
      'N',
      'NNE',
      'NE',
      'ENE',
      'E',
      'ESE',
      'SE',
      'SSE',
      'S',
      'SSW',
      'SW',
      'WSW',
      'W',
      'WNW',
      'NW',
      'NNW',
    ];
    final normalized = ((degrees % 360.0) + 360.0) % 360.0;
    final index = ((normalized + 11.25) / 22.5).floor() % directions.length;
    return directions[index];
  }

  static double _degToRad(double deg) => deg * math.pi / 180.0;
  static double _radToDeg(double rad) => rad * 180.0 / math.pi;
}

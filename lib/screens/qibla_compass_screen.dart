import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../services/compass_service.dart';
import '../utils/qibla_calculator.dart';

/// Displays the Qibla direction from Settat, Morocco toward the Holy Kaaba,
/// driven by live magnetometer headings or a manual orientation dial fallback.
class QiblaCompassScreen extends StatefulWidget {
  /// Creates a [QiblaCompassScreen].
  const QiblaCompassScreen({
    super.key,
    this.compassService,
  });

  /// Optional injected compass sensor stream service.
  final CompassService? compassService;

  @override
  State<QiblaCompassScreen> createState() => _QiblaCompassScreenState();
}

class _QiblaCompassScreenState extends State<QiblaCompassScreen> {
  static const Color _emeraldDark = Color(0xFF0B3D2E);
  static const Color _emeraldMid = Color(0xFF146C43);
  static const Color _goldAccent = Color(0xFFD4AF37);

  late final CompassService _compassService;
  StreamSubscription<double>? _subscription;
  double _heading = 0.0;
  bool _hasSensorSignal = false;

  @override
  void initState() {
    super.initState();
    _compassService = widget.compassService ?? const CompassService();
    _subscription = _compassService.headingStream().listen((heading) {
      if (!mounted) return;
      setState(() {
        _heading = heading;
        _hasSensorSignal = true;
      });
    });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final bearing = QiblaCalculator.calculateQiblaBearing(
      QiblaCalculator.settatLatitude,
      QiblaCalculator.settatLongitude,
    );
    final distanceKm = QiblaCalculator.calculateDistanceKm(
      QiblaCalculator.settatLatitude,
      QiblaCalculator.settatLongitude,
    );
    final relativeAngle =
        QiblaCalculator.relativeQiblaAngle(_heading, bearing);
    final aligned = QiblaCalculator.isAligned(_heading, bearing);
    final cardinal = QiblaCalculator.cardinalDirection(bearing);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Qibla Compass · Settat'),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [_emeraldDark, _emeraldMid],
                      ),
                      border: Border.all(
                        color: _goldAccent.withValues(alpha: 0.55),
                      ),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Settat → Makkah',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: aligned
                                    ? _goldAccent
                                    : Colors.white.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Text(
                                aligned
                                    ? 'Aligned with Qibla'
                                    : '${relativeAngle >= 0 ? 'Turn right' : 'Turn left'} ${relativeAngle.abs().toStringAsFixed(0)}°',
                                style: TextStyle(
                                  color: aligned ? _emeraldDark : Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          width: 240,
                          height: 240,
                          child: CustomPaint(
                            painter: _QiblaCompassPainter(
                              headingDegrees: _heading,
                              qiblaBearingDegrees: bearing,
                              aligned: aligned,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            _CompassMetric(
                              label: 'Qibla Bearing',
                              value: '${bearing.toStringAsFixed(1)}° $cardinal',
                            ),
                            _CompassMetric(
                              label: 'Heading',
                              value: '${_heading.toStringAsFixed(0)}°',
                            ),
                            _CompassMetric(
                              label: 'Distance',
                              value: '${distanceKm.round()} km',
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Card(
                    elevation: 0,
                    color: colorScheme.surfaceContainerLow,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(color: colorScheme.outlineVariant),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _hasSensorSignal
                                ? 'Live Magnetometer Active'
                                : 'Manual Compass Orientation',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _hasSensorSignal
                                ? 'Hold your device flat and rotate until the golden Kaaba needle aligns with the top marker.'
                                : 'Compass sensor is unavailable on this device. Use the slider below to rotate the dial and preview the Qibla direction from Settat (33.00° N, 7.62° W).',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                          if (!_hasSensorSignal) ...[
                            const SizedBox(height: 12),
                            Slider(
                              value: _heading,
                              min: 0,
                              max: 359,
                              divisions: 359,
                              label: '${_heading.round()}°',
                              onChanged: (value) {
                                setState(() {
                                  _heading = value;
                                });
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CompassMetric extends StatelessWidget {
  const _CompassMetric({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          label,
          style: const TextStyle(color: Colors.white70, fontSize: 11),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            color: Color(0xFFD4AF37),
            fontWeight: FontWeight.bold,
            fontSize: 15,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _QiblaCompassPainter extends CustomPainter {
  const _QiblaCompassPainter({
    required this.headingDegrees,
    required this.qiblaBearingDegrees,
    required this.aligned,
  });

  final double headingDegrees;
  final double qiblaBearingDegrees;
  final bool aligned;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 8;

    final ringPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.25)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawCircle(center, radius, ringPaint);

    // Top device forward marker.
    final topMarkerPaint = Paint()
      ..color = aligned ? const Color(0xFFD4AF37) : Colors.white
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(center.dx, center.dy - radius - 6),
      Offset(center.dx, center.dy - radius + 6),
      topMarkerPaint,
    );

    // Rotating compass dial.
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-headingDegrees * math.pi / 180.0);

    final tickPaint = Paint()
      ..color = Colors.white54
      ..strokeWidth = 1.5;

    for (var deg = 0; deg < 360; deg += 15) {
      final rad = deg * math.pi / 180.0;
      final isMajor = deg % 90 == 0;
      final inner = radius - (isMajor ? 14 : 8);
      final p1 = Offset(math.sin(rad) * inner, -math.cos(rad) * inner);
      final p2 = Offset(math.sin(rad) * radius, -math.cos(rad) * radius);
      canvas.drawLine(p1, p2, tickPaint);
    }

    _drawCardinal(canvas, 'N', 0, radius - 26, Colors.redAccent);
    _drawCardinal(canvas, 'E', 90, radius - 26, Colors.white);
    _drawCardinal(canvas, 'S', 180, radius - 26, Colors.white70);
    _drawCardinal(canvas, 'W', 270, radius - 26, Colors.white70);

    // Qibla needle rotated to qiblaBearingDegrees on the dial.
    canvas.save();
    canvas.rotate(qiblaBearingDegrees * math.pi / 180.0);

    final needlePaint = Paint()
      ..color = const Color(0xFFD4AF37)
      ..style = PaintingStyle.fill;
    final needlePath = Path()
      ..moveTo(0, -radius + 20)
      ..lineTo(-9, 8)
      ..lineTo(0, 0)
      ..lineTo(9, 8)
      ..close();
    canvas.drawPath(needlePath, needlePaint);

    // Kaaba gold square badge near needle tip.
    final kaabaRect = Rect.fromCenter(
      center: Offset(0, -radius + 42),
      width: 14,
      height: 14,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(kaabaRect, const Radius.circular(3)),
      Paint()..color = const Color(0xFF0B3D2E),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(kaabaRect, const Radius.circular(3)),
      Paint()
        ..color = const Color(0xFFD4AF37)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    canvas.restore();
    canvas.restore();

    // Center hub.
    canvas.drawCircle(center, 6, Paint()..color = const Color(0xFFD4AF37));
  }

  void _drawCardinal(
    Canvas canvas,
    String text,
    double deg,
    double distance,
    Color color,
  ) {
    final rad = deg * math.pi / 180.0;
    final offset = Offset(math.sin(rad) * distance, -math.cos(rad) * distance);
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: 13,
          fontWeight: FontWeight.bold,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, offset - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant _QiblaCompassPainter oldDelegate) {
    return oldDelegate.headingDegrees != headingDegrees ||
        oldDelegate.qiblaBearingDegrees != qiblaBearingDegrees ||
        oldDelegate.aligned != aligned;
  }
}

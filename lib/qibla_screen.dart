import 'app_settings.dart';
import 'dart:math' as math;
import 'arabic_format.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_compass/flutter_compass.dart';

class QiblaScreen extends StatefulWidget {
  final double qiblaDirection;
  final String placeName;

  const QiblaScreen({
    super.key,
    required this.qiblaDirection,
    required this.placeName,
  });

  @override
  State<QiblaScreen> createState() => _QiblaScreenState();
}

class _QiblaScreenState extends State<QiblaScreen> {
  double? _smoothedHeading;
  bool _wasAligned = false;

  double _normalizeAngle(double angle) {
    double res = angle % 360;
    if (res < 0) res += 360;
    return res;
  }

  double _shortestAngularDiff(double target, double current) {
    double diff = (target - current + 540) % 360 - 180;
    return diff.abs();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<CompassEvent>(
      stream: FlutterCompass.events,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                tx('تعذر الوصول إلى مستشعر البوصلة في هذا الجهاز.'),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16),
              ),
            ),
          );
        }

        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final rawHeading = snapshot.data!.heading;
        if (rawHeading == null) {
          return Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                tx('مستشعر البوصلة غير معاير حالياً.\nحرّك الهاتف في الهواء على شكل رقم (٨) بعيداً عن المغناطيس أو المعادن.'),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, height: 1.5),
              ),
            ),
          );
        }

        final currentHeading = _normalizeAngle(rawHeading);
        if (_smoothedHeading == null) {
          _smoothedHeading = currentHeading;
        } else {
          double delta = (currentHeading - _smoothedHeading! + 540) % 360 - 180;
          _smoothedHeading = _normalizeAngle(_smoothedHeading! + delta * 0.25);
        }

        final diffToQibla =
            _shortestAngularDiff(widget.qiblaDirection, _smoothedHeading!);
        final isAligned = diffToQibla <= 2.0;

        if (isAligned && !_wasAligned) {
          HapticFeedback.mediumImpact();
        }
        _wasAligned = isAligned;

        final rotationRadians =
            ((widget.qiblaDirection - _smoothedHeading!) * math.pi) / 180;

        final activeColor =
            isAligned ? const Color(0xFF1B7A43) : const Color(0xFFD4AF37);

        return Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                widget.placeName,
                style: TextStyle(fontSize: 15, color: Theme.of(context).colorScheme.onSurfaceVariant),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                '${tr('اتجاه القبلة', 'Qibla direction')}: ${arabicDigits(widget.qiblaDirection.toStringAsFixed(1)).replaceAll('.', '٫')}°',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                isAligned
                    ? tx('أنت الآن مواجِه للقبلة بدقة')
                    : '${tr('الفارق عن القبلة', 'Off by')}: ${arabicDigits(diffToQibla.toStringAsFixed(1)).replaceAll('.', '٫')}°',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: isAligned ? const Color(0xFF1B7A43) : Theme.of(context).colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 32),
              Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    width: 270,
                    height: 270,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isAligned
                          ? const Color(0xFF1B7A43).withValues(alpha: 0.08)
                          : const Color(0xFF0D3B2E).withValues(alpha: 0.04),
                      border: Border.all(
                        color: activeColor,
                        width: isAligned ? 7 : 4,
                      ),
                    ),
                  ),
                  Positioned(
                    top: 12,
                    child: Text(
                      tx('أمام الهاتف'),
                      style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
                    ),
                  ),
                  Transform.rotate(
                    angle: rotationRadians,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.navigation,
                          size: 120,
                          color: activeColor,
                        ),
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0D3B2E),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            tx('الكعبة'),
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 28),
              Text(
                tx('أبقِ الهاتف مستوياً أفقياً وأدره حتى يشير السهم إلى الأعلى.'),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ],
          ),
        );
      },
    );
  }
}

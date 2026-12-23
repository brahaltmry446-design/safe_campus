import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

class LocationService {
  static const Color _primaryGreen = Color(0xFF1A5D3A);
  static const Color _softGreenTint = Color(0xFFEAF3ED);
  static const Color _backgroundLight = Color(0xFFF4F7F5);
  static const Color _textDark = Color(0xFF1A2E22);
  static const Color _textMuted = Color(0xFF6B7C72);
  static const Color _borderColor = Color(0xFFE2E9E4);
  static const Color _dangerRed = Color(0xFFDC2626);

  Future<Position> getCurrentLocation() async {
    // 1. التأكد من أن خدمة الموقع (GPS) مفعّلة في الجهاز
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw Exception('خدمة الموقع (GPS) غير مفعّلة على الجهاز.');
    }

    // 2. فحص وطلب صلاحية الوصول للموقع
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        throw Exception('تم رفض صلاحية الوصول إلى الموقع.');
      }
    }

    if (permission == LocationPermission.deniedForever) {
      throw Exception(
        'صلاحية الموقع مرفوضة بشكل دائم؛ يرجى تفعيلها من إعدادات الجهاز.',
      );
    }

    // 3. جلب الإحداثيات الحالية بدقة عالية
    const locationSettings = LocationSettings(accuracy: LocationAccuracy.high);

    return await Geolocator.getCurrentPosition(
      locationSettings: locationSettings,
    );
  }

  Future<bool> openAppSettingsPage() async {
    return Geolocator.openAppSettings();
  }
}

class MiniLocationMapCard extends StatelessWidget {
  final Position? position;
  final bool isArabic;

  const MiniLocationMapCard({
    super.key,
    required this.position,
    this.isArabic = true,
  });

  String t(String ar, String en) => isArabic ? ar : en;

  @override
  Widget build(BuildContext context) {
    final bool hasPosition = position != null;
    final String coordsText = hasPosition
        ? '${position!.latitude.toStringAsFixed(5)}, ${position!.longitude.toStringAsFixed(5)}'
        : t(
            'اضغط على تحديد الموقع الحالي لعرض الخريطة',
            'Tap Use Current Location to display the map',
          );

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: LocationService._borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: hasPosition
                      ? LocationService._softGreenTint
                      : LocationService._backgroundLight,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.my_location_rounded,
                  color: hasPosition
                      ? LocationService._primaryGreen
                      : LocationService._textMuted,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t('خريطة الموقع الحالية', 'Current Location Map'),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: LocationService._textDark,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      coordsText,
                      style: const TextStyle(
                        fontSize: 12,
                        color: LocationService._textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              height: 90.0 + MediaQuery.textScalerOf(context).scale(10.5) * 3.6,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CustomPaint(
                    painter: _MiniGridMapPainter(
                      gridColor: LocationService._borderColor,
                      roadColor: Colors.white,
                      bgColor: LocationService._backgroundLight,
                    ),
                  ),
                  Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: hasPosition
                                ? LocationService._dangerRed
                                : LocationService._primaryGreen,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.14),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.location_on_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.92),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: LocationService._borderColor,
                            ),
                          ),
                          child: Text(
                            hasPosition
                                ? t('نقطة الموقع المحددة', 'Pinned Location')
                                : t('بانتظار تحديد الموقع', 'Awaiting GPS'),
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                              color: LocationService._textDark,
                            ),
                          ),
                        ),
                      ],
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

class _MiniGridMapPainter extends CustomPainter {
  final Color gridColor;
  final Color roadColor;
  final Color bgColor;

  const _MiniGridMapPainter({
    required this.gridColor,
    required this.roadColor,
    required this.bgColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final bgPaint = Paint()..color = bgColor;
    canvas.drawRect(Offset.zero & size, bgPaint);

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;

    const step = 22.0;
    for (double x = 0; x <= size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = 0; y <= size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final mainRoadPaint = Paint()
      ..color = roadColor
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;

    canvas.drawLine(
      Offset(0, size.height * 0.5),
      Offset(size.width, size.height * 0.5),
      mainRoadPaint,
    );
    canvas.drawLine(
      Offset(size.width * 0.5, 0),
      Offset(size.width * 0.5, size.height),
      mainRoadPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _MiniGridMapPainter oldDelegate) {
    return oldDelegate.gridColor != gridColor ||
        oldDelegate.roadColor != roadColor ||
        oldDelegate.bgColor != bgColor;
  }
}

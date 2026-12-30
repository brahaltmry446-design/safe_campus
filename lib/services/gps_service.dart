
import 'dart:async';

import 'package:geolocator/geolocator.dart';

class GpsService {
  Future<Position> getCurrentLocation() async {
    // التأكد من تفعيل خدمة الموقع
    final serviceEnabled =
        await Geolocator.isLocationServiceEnabled();

    if (!serviceEnabled) {
      throw Exception('خدمة الموقع غير مفعّلة على الجهاز.');
    }

    // فحص صلاحيات الموقع
    var permission = await Geolocator.checkPermission();

    if (permission == LocationPermission.denied ||
        permission == LocationPermission.unableToDetermine) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.denied) {
      throw Exception('تم رفض صلاحية الوصول إلى الموقع.');
    }

    if (permission == LocationPermission.deniedForever) {
      throw Exception(
        'صلاحية الموقع مرفوضة بشكل دائم؛ فعّلها من إعدادات الجهاز.',
      );
    }

    // طلب الموقع بأعلى دقة متاحة
    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.bestForNavigation,
          timeLimit: Duration(seconds: 30),
        ),
      );

      // رفض الموقع إذا كانت دقته ضعيفة جداً
      if (position.accuracy > 100) {
        throw Exception(
          'دقة الموقع ضعيفة حالياً. حاول مرة أخرى في مكان مفتوح.',
        );
      }

      // رفض الموقع إذا كانت بياناته قديمة
      final age = DateTime.now().difference(position.timestamp);

      if (age > const Duration(minutes: 2)) {
        throw Exception(
          'بيانات الموقع قديمة. حاول تحديد موقعك مرة أخرى.',
        );
      }

      return position;
    } on TimeoutException {
      throw Exception(
        'انتهت مهلة تحديد الموقع. تأكد من تفعيل GPS وحاول مرة أخرى.',
      );
    }
  }

  Future<bool> openAppSettingsPage() {
    return Geolocator.openAppSettings();
  }
}

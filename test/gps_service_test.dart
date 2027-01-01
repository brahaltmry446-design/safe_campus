
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';

import '../lib/services/gps_service.dart';
import 'dart:async';

class FakeGeolocatorPlatform extends GeolocatorPlatform {
  bool serviceEnabled = true;
  LocationPermission permission = LocationPermission.whileInUse;
  Position? position;
  bool timeout = false;

  @override
  Future<bool> isLocationServiceEnabled() async => serviceEnabled;

  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<LocationPermission> requestPermission() async => permission;

  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async {
    if (timeout) {
      throw TimeoutException('GPS timeout');
    }
    return position!;
  }
}

Position createPosition({
  double accuracy = 10,
  DateTime? timestamp,
}) {
  return Position(
    longitude: 35.9106,
    latitude: 31.9539,
    timestamp: timestamp ?? DateTime.now(),
    accuracy: accuracy,
    altitude: 800,
    altitudeAccuracy: 1,
    heading: 0,
    headingAccuracy: 1,
    speed: 0,
    speedAccuracy: 0,
  );
}

void main() {
  late FakeGeolocatorPlatform fake;
  late GeolocatorPlatform original;

  setUp(() {
    original = GeolocatorPlatform.instance;
    fake = FakeGeolocatorPlatform();
    GeolocatorPlatform.instance = fake;
  });

  tearDown(() {
    GeolocatorPlatform.instance = original;
  });

  test('returns current location when GPS data is valid', () async {
    fake.position = createPosition();

    final result = await GpsService().getCurrentLocation();

    expect(result.latitude, 31.9539);
    expect(result.longitude, 35.9106);
  });

  test('rejects location when GPS service is disabled', () async {
    fake.serviceEnabled = false;

    expect(
      () => GpsService().getCurrentLocation(),
      throwsException,
    );
  });

  test('rejects location when accuracy is weak', () async {
    fake.position = createPosition(accuracy: 150);

    expect(
      () => GpsService().getCurrentLocation(),
      throwsException,
    );
  });

  test('rejects old location data', () async {
    fake.position = createPosition(
      timestamp: DateTime.now().subtract(
        const Duration(minutes: 3),
      ),
    );

    expect(
      () => GpsService().getCurrentLocation(),
      throwsException,
    );
  });

  test('rejects permanently denied permission', () async {
    fake.permission = LocationPermission.deniedForever;

    expect(
      () => GpsService().getCurrentLocation(),
      throwsException,
    );
  });
}

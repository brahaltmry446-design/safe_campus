
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import 'services/gps_service.dart';
import 'widgets/campus_design.dart';

class LocationService {
  final GpsService _gpsService = GpsService();

  Future<Position> getCurrentLocation() {
    return _gpsService.getCurrentLocation();
  }

  Future<bool> openAppSettingsPage() {
    return _gpsService.openAppSettingsPage();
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

  Future<void> _openDirections(
    BuildContext context,
    Position p,
  ) async {
    final uri = Uri.https(
      'www.google.com',
      '/maps/dir/',
      {
        'api': '1',
        'destination': '${p.latitude},${p.longitude}',
      },
    );

    final opened = await launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
    );

    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            t('تعذر فتح تطبيق الخرائط', 'Could not open Maps'),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = position;

    return CampusCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CampusSectionTitle(
            title: t('خريطة الموقع الحالية', 'Current Location Map'),
            icon: Icons.map_outlined,
            color: campusDark,
          ),

          const SizedBox(height: 9),

          if (p != null)
            Text(
              '${p.latitude.toStringAsFixed(5)}, '
              '${p.longitude.toStringAsFixed(5)}',
              style: const TextStyle(
                fontSize: 12,
                color: campusMuted,
              ),
            )
          else
            Text(
              t(
                'حدد موقعك باستخدام GPS لعرض الخريطة',
                'Use GPS to display your location on the map',
              ),
              style: const TextStyle(
                fontSize: 12,
                color: campusMuted,
              ),
            ),

          const SizedBox(height: 9),

          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              height: 190,
              child: p == null
                  ? Container(
                      color: const Color(0xFFE6EBE7),
                      child: Center(
                        child: Text(
                          t(
                            'بانتظار تحديد الموقع',
                            'Waiting for GPS location',
                          ),
                          style: const TextStyle(
                            color: campusDark,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    )
                  : FlutterMap(
                      options: MapOptions(
                        initialCenter: LatLng(
                          p.latitude,
                          p.longitude,
                        ),
                        initialZoom: 16,
                        onTap: (tapPosition, point) {
                          _openDirections(context, p);
                        },
                      ),
                      children: [
                        TileLayer(
                          urlTemplate:
                              'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName:
                              'com.example.safe_campus',
                        ),

                        MarkerLayer(
                          markers: [
                            Marker(
                              point: LatLng(
                                p.latitude,
                                p.longitude,
                              ),
                              width: 45,
                              height: 45,
                              child: const Icon(
                                Icons.location_on,
                                color: Colors.red,
                                size: 42,
                              ),
                            ),
                          ],
                        ),

                        RichAttributionWidget(
                          attributions: [
                            TextSourceAttribution(
                              '© OpenStreetMap contributors',
                              onTap: () {
                                launchUrl(
                                  Uri.parse(
                                    'https://www.openstreetmap.org/copyright',
                                  ),
                                  mode: LaunchMode.externalApplication,
                                );
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
            ),
          ),

          const SizedBox(height: 8),

          if (p != null)
            Text(
              t(
                'اضغط على الخريطة لفتح الاتجاهات',
                'Tap the map to open directions',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: campusMuted,
                fontSize: 11,
              ),
            ),
        ],
      ),
    );
  }
}

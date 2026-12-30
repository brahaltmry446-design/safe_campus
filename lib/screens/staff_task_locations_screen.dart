import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../widgets/campus_design.dart';

class StaffTaskLocation {
  const StaffTaskLocation({
    required this.title, required this.location, this.latitude, this.longitude,
  });
  final String title;
  final String location;
  final double? latitude;
  final double? longitude;

  bool get hasGps =>
      latitude != null && longitude != null &&
      latitude!.isFinite && longitude!.isFinite &&
      latitude!.abs() <= 90 && longitude!.abs() <= 180 &&
      (latitude != 0 || longitude != 0);

  Uri? get mapUri => !hasGps ? null : Uri.https('www.google.com', '/maps/search/', {
    'api': '1', 'query': '$latitude,$longitude',
  });
}

/// Opens actual report coordinates, only when the technician taps a map action.
/// No placeholder pins or coordinates are generated.
class StaffTaskLocationsScreen extends StatelessWidget {
  const StaffTaskLocationsScreen({
    super.key, required this.isArabic, required this.locations,
  });
  final bool isArabic;
  final List<StaffTaskLocation> locations;
  String t(String ar, String en) => isArabic ? ar : en;

  Future<void> _openMap(BuildContext context, Uri uri) async {
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication,
        webOnlyWindowName: '_blank')) return;
    } catch (_) {}
    if (!context.mounted) return;
    try {
      await Clipboard.setData(ClipboardData(text: uri.toString()));
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
        t('تعذّر فتح الخريطة. تم نسخ رابط الموقع.', 'Could not open maps. Location link copied.'),
      )));
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
        t('تعذّر فتح الخريطة أو نسخ الرابط.', 'Could not open maps or copy the link.'),
      )));
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
    child: Scaffold(
      backgroundColor: campusBg,
      appBar: campusAppBar(context, title: t('مواقع المهام','Task locations'),
        isArabic: isArabic, illustrated: true),
      body: CampusPageScroll(
        child: Center(child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Padding(
            padding: const EdgeInsets.all(13),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (locations.isEmpty)
                CampusCard(child: Text(t('لا توجد مهام نشطة.', 'No active tasks.'))),
              for (final item in locations)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: CampusCard(child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Row(children: [
                        const Icon(Icons.location_on_outlined, color: campusGreen),
                        const SizedBox(width: 8),
                        Expanded(child: Text(item.title, style: const TextStyle(
                          color: campusDark, fontWeight: FontWeight.w800, fontSize: 15))),
                      ]),
                      const SizedBox(height: 7),
                      Text(item.location, style: const TextStyle(color: campusMuted)),
                      const SizedBox(height: 10),
                      if (item.mapUri != null)
                        CampusAction(
                          label: t('فتح الموقع في الخرائط', 'Open location in maps'),
                          icon: Icons.map_outlined, outlined: true,
                          onPressed: () => _openMap(context, item.mapUri!),
                        )
                      else
                        Text(t('إحداثيات GPS غير متوفرة لهذا البلاغ.', 'GPS coordinates unavailable for this report.'),
                          style: const TextStyle(color: campusMuted, fontSize: 12)),
                    ],
                  )),
                ),
            ]),
          ),
        )),
      ),
    ),
  );
}

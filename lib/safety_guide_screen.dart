import 'package:flutter/material.dart';

import 'services/api_service.dart';
import 'widgets/emergency_alert_box.dart';
import 'widgets/campus_design.dart';

class SafetyGuideScreen extends StatelessWidget {
  final bool isArabic;

  final bool embedded;
  final VoidCallback? onVoiceSos;
  final Future<void> Function()? onAlertSent;

  const SafetyGuideScreen({
    super.key, this.isArabic = true, this.embedded = false,
    this.onVoiceSos, this.onAlertSent,
  });

  String t(String ar, String en) => isArabic ? ar : en;

  void _simulateEmergencyCall(
      BuildContext context,
      String title,
      String number,
      ) {
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: AlertDialog(
          scrollable: true,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: const BoxDecoration(
                  color: Color(0xFFFEE2E2),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.phone_in_talk_rounded,
                  color: Color(0xFFDC2626),
                  size: 42,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                t(
                  'عرض تجريبي، لم يتم الاتصال',
                  'Demo only. No call was placed.',
                ),
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1A2E22),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '$title ($number)',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFFDC2626),
                ),
              ),
              const SizedBox(height: 18),
              Container(
                width: double.infinity,
                constraints: const BoxConstraints(minHeight: 44),
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFDC2626),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    t('إغلاق', 'Close'),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final body = SafeArea(
          bottom: false,
          child: CampusPageScroll(
            padding: const EdgeInsets.fromLTRB(12, 9, 12, 14),
            child: Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:620),child:Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (onVoiceSos != null) ...[
                  CampusAction(
                    key: const ValueKey('emergency_voice_sos'),
                    label: t('تسجيل نداء طوارئ SOS', 'Record SOS voice alert'),
                    icon: Icons.mic_rounded,
                    color: const Color(0xFFD31125),
                    onPressed: onVoiceSos,
                  ),
                  const SizedBox(height: 12),
                ],
                // 1. بطاقة التنبيه الطارئ الفوري المربوطة بالموقع
                EmergencyAlertCard(
                  isArabic: isArabic,
                  attachLocation: true,
                  onSendEmergency: (alertType, {latitude, longitude}) async {
                    await ApiService.sendSosAlert(
                      alertType: alertType,
                      latitude: latitude,
                      longitude: longitude,
                    );
                    await onAlertSent?.call();
                  },
                ),

                const SizedBox(height: 18),

                CampusCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      CampusSectionTitle(title: t('أرقام الطوارئ السريعة','Quick Emergency Contacts'), icon: Icons.call_rounded),
                      const SizedBox(height: 6),
                      Text(
                        t('أرقام العرض التجريبي؛ الضغط لا يجري اتصالاً هاتفياً.','Demo contacts — tapping does not place a call.'),
                        style: const TextStyle(color: campusMuted, fontSize: 12),
                      ),
                      const SizedBox(height: 12),
                      _buildEmergencyContactTile(
                        context,
                        title: t('الأمن الجامعي (الطوارئ)', 'Campus Security'),
                        number: '06-5355000',
                        icon: Icons.security_rounded,
                      ),
                      const SizedBox(height: 10),
                      _buildEmergencyContactTile(
                        context,
                        title: t(
                          'العيادة الطبية الجامعية',
                          'Campus Medical Clinic',
                        ),
                        number: '06-5355111',
                        icon: Icons.local_hospital_rounded,
                      ),
                      const SizedBox(height: 10),
                      _buildEmergencyContactTile(
                        context,
                        title: t('الدفاع المدني الموحد', 'Civil Defense'),
                        number: '911',
                        icon: Icons.fire_truck_rounded,
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 24),

                CampusCard(child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    CampusSectionTitle(title:t('إرشادات التصرف في الحالات الطارئة','Emergency Response Guidelines'),icon:Icons.menu_book_rounded),
                    const SizedBox(height: 12),
                _buildGuidelineCard(
                  icon: Icons.local_fire_department_rounded,
                  iconColor: const Color(0xFFDC2626),
                  title: t(
                    'عند اندلاع حريق أو شم رائحة دخان',
                    'In Case of Fire or Smoke',
                  ),
                  steps: isArabic
                      ? [
                    'اضغط على أقرب زر إنذار حريق في الممر فوراً.',
                    'لا تستخدم المصاعد نهائياً، واستخدم سلالم الطوارئ.',
                    'توجه بهدوء إلى أقرب نقطة تجمع خارج المبنى.',
                  ]
                      : [
                    'Activate the nearest fire alarm pull station immediately.',
                    'Never use elevators; use emergency stairwells.',
                    'Proceed calmly to the nearest outdoor assembly point.',
                  ],
                ),

                const SizedBox(height: 12),

                _buildGuidelineCard(
                  icon: Icons.bolt_rounded,
                  iconColor: const Color(0xFFEAB308),
                  title: t(
                    'المخاطر والالتماسات الكهربائية',
                    'Electrical Hazards & Short Circuits',
                  ),
                  steps: isArabic
                      ? [
                    'ابتعد عن الأسلاك المكشوفة أو الأجهزة التي تصدر شراراً.',
                    'لا تلمس أي معدات كهربائية بأيدٍ مبللة أو قرب تجمعات المياه.',
                    'أبلغ فوراً عبر التطبيق وحدد رقم القاعة أو المختبر بدقة.',
                  ]
                      : [
                    'Stay away from exposed wires or sparking equipment.',
                    'Do not touch electrical devices with wet hands or near water.',
                    'Report immediately via the app with exact room details.',
                  ],
                ),

                const SizedBox(height: 12),

                _buildGuidelineCard(
                  icon: Icons.science_rounded,
                  iconColor: const Color(0xFF2563EB),
                  title: t(
                    'السلامة داخل المختبرات العلمية',
                    'Laboratory Safety',
                  ),
                  steps: isArabic
                      ? [
                    'التزم بارتداء المعطف المخبري والنظارات الواقية طوال الوقت.',
                    'تأكد من إغلاق صمامات الغاز والمواد الكيميائية بعد انتهاء التجربة.',
                    'في حال انسكاب مادة كيميائية، أبلغ مشرف المختبر فوراً.',
                  ]
                      : [
                    'Wear lab coats and protective goggles at all times.',
                    'Ensure gas valves and chemicals are sealed after experiments.',
                    'In case of a chemical spill, notify the lab supervisor immediately.',
                  ],
                ),
                  ],
                )),
              ],
            ))),
          ),
        );
    return Directionality(
      textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: embedded
          ? body
          : Scaffold(
              backgroundColor: campusBg,
              appBar: campusAppBar(context,
                title: t('الطوارئ وإرشادات السلامة', 'Emergency & Safety Guide'),
                isArabic: isArabic, illustrated: true),
              body: body,
            ),
    );
  }

  Widget _buildEmergencyContactTile(
      BuildContext context, {
        required String title,
        required String number,
        required IconData icon,
      }) {
    return CampusCard(
      padding: EdgeInsets.zero,
      child: Material(
        color: Colors.transparent, borderRadius: BorderRadius.circular(17),
        child: InkWell(
          borderRadius: BorderRadius.circular(17),
          onTap: () => _simulateEmergencyCall(context, title, number),
          child: Padding(padding: const EdgeInsets.all(9), child: Row(children: [
            Container(padding: const EdgeInsets.all(9), decoration: BoxDecoration(color:const Color(0xFFE6F3EB),borderRadius:BorderRadius.circular(12)),
              child: Icon(icon,color:campusGreen,size:24)),
            const SizedBox(width:10),
            Expanded(child: Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text(title,style:const TextStyle(color:campusDark,fontWeight:FontWeight.w800,fontSize:14)),
              const SizedBox(height:3),
              Text(number,textDirection:TextDirection.ltr,style:const TextStyle(color:campusMuted,fontWeight:FontWeight.w700,fontSize:13)),
            ])),
            const SizedBox(width:7),
            Container(width:1,height:33,color:campusBorder),
            const SizedBox(width:9),
            Container(padding:const EdgeInsets.all(9),decoration:BoxDecoration(color:campusGreen,borderRadius:BorderRadius.circular(10)),child:const Icon(Icons.call_rounded,color:Colors.white,size:20)),
          ])),
        ),
      ),
    );
  }

  Widget _buildGuidelineCard({
    required IconData icon,
    required Color iconColor,
    required String title,
    required List<String> steps,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: campusBorder),
      ),
      child: ExpansionTile(
        shape: const RoundedRectangleBorder(side: BorderSide.none),
        collapsedShape: const RoundedRectangleBorder(side: BorderSide.none),
        iconColor: campusGreen,
        collapsedIconColor: campusGreen,
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: iconColor.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: iconColor, size: 22),
        ),
        title: Text(
          title,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: Color(0xFF1A2E22),
          ),
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: steps
            .map(
              (step) => Padding(
            padding: const EdgeInsets.only(top: 8.0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.check_circle_outline_rounded,
                  size: 18,
                  color: Color(0xFF1A5D3A),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    step,
                    style: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFF4A5D52),
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
        )
            .toList(),
      ),
    );
  }
}

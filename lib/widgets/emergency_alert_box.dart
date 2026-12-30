import 'package:flutter/material.dart';

import '../location_service.dart';
import 'campus_design.dart';
import 'salamtak_motion.dart';

class EmergencyAlertCard extends StatefulWidget {
  final bool isArabic;
  final bool attachLocation;
  final Future<void> Function(
    String alertType, {
    double? latitude,
    double? longitude,
  })?
  onSendEmergency;

  const EmergencyAlertCard({
    super.key,
    this.isArabic = true,
    this.attachLocation = true,
    this.onSendEmergency,
  });

  @override
  State<EmergencyAlertCard> createState() => _EmergencyAlertCardState();
}

class _EmergencyAlertCardState extends State<EmergencyAlertCard> {
  static const Color _dangerRed = Color(0xFFB91C1C);
  static const Color _textDark = Color(0xFF1A2E22);
  static const Color _textMuted = Color(0xFF6B7C72);

  final LocationService _locationService = LocationService();

  String _selectedType = 'medical';
  bool _isSending = false;
  bool _confirming = false;
  DateTime? _lastSentAt;
  bool _lastHadLocation = false;

  String t(String ar, String en) => widget.isArabic ? ar : en;

  Future<void> _confirmAndTriggerAlert() async {
    final send = widget.onSendEmergency;
    if (_isSending || _confirming || send == null) return;
    _confirming = true;
    final alertType = _selectedType;

    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: AlertDialog(
          scrollable: true,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Row(
            children: [
              const Icon(Icons.warning_amber_rounded, color: _dangerRed),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  t('تأكيد إرسال نداء طوارئ', 'Confirm Emergency Alert'),
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: _textDark,
                  ),
                ),
              ),
            ],
          ),
          content: Text(
            t(
              'سيتم إرسال تنبيه طارئ فوري لفريق السلامة داخل الحرم الجامعي. هل تريد المتابعة؟',
              'An immediate emergency alert will be sent to the campus safety team. Do you want to proceed?',
            ),
            style: const TextStyle(fontSize: 13, color: _textMuted),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(
                t('إلغاء', 'Cancel'),
                style: const TextStyle(color: _textMuted),
              ),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: _dangerRed,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(
                t('إرسال الآن', 'Send Now'),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );

    _confirming = false;
    if (confirmed != true || !mounted || _isSending) return;

    setState(() => _isSending = true);

    double? lat;
    double? lng;

    try {
      if (widget.attachLocation) {
        try {
          final position = await _locationService.getCurrentLocation();
          lat = position.latitude;
          lng = position.longitude;
        } catch (_) {
          // نكمل إرسال نداء الطوارئ حتى لو تعذر تحديد الموقع
        }
      }

      await send(alertType, latitude: lat, longitude: lng);

      if (!mounted) return;

      setState(() {
        _lastSentAt = DateTime.now();
        _lastHadLocation = lat != null && lng != null;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: _dangerRed,
          content: Text(
            t(
              'تم إرسال نداء الطوارئ بنجاح.',
              'Emergency alert sent successfully.',
            ),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            t(
              'تعذّر إرسال نداء الطوارئ، حاول مرة أخرى.',
              'Failed to send emergency alert. Please try again.',
            ),
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSending = false);
      }
    }
  }

  Widget _buildTypeChip(String value, String label, IconData icon) {
    final selected = _selectedType == value;
    final tone = selected ? Colors.white : value == 'fire' ? _dangerRed : campusGreen;
    return Expanded(child:Semantics(button:true,selected:selected,
      child:AnimatedContainer(
        duration:salamtakMotionDuration(context,const Duration(milliseconds:150)),
        decoration:BoxDecoration(
          color:selected?campusGreen:Colors.white,borderRadius:BorderRadius.circular(15),
          border:Border.all(color:selected?campusGreen:campusBorder,width:1),
          boxShadow:const [BoxShadow(color:Color(0x140B5032),blurRadius:9,offset:Offset(0,4))],
        ),
        child:Material(color:Colors.transparent, borderRadius:BorderRadius.circular(15),clipBehavior:Clip.antiAlias,
          child:InkWell(
            onTap:_isSending?null:()=>setState(()=>_selectedType=value),
            child:Padding(padding:const EdgeInsets.symmetric(horizontal:5,vertical:12),child:Column(children:[
              Icon(icon,color:tone,size:28),
              const SizedBox(height:6),
              Text(label,textAlign:TextAlign.center,style:TextStyle(fontSize:13,height:1.25,fontWeight:FontWeight.w800,color:selected?Colors.white:campusDark)),
            ])),
          ),
        ),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children:[
      ClipRRect(borderRadius:BorderRadius.circular(18),
        child:DecoratedBox(
          decoration:const BoxDecoration(gradient:LinearGradient(begin:Alignment.centerRight,end:Alignment.centerLeft,colors:[Color(0xFF771518),Color(0xFFAA282F),Color(0xFF5D0A10)])),
          child:Padding(
            padding:const EdgeInsets.all(12),
            child:Row(children:[
              Expanded(flex: 3,child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                Text(t('الإشعارات والتنبيهات الطارئة','Emergency Alerts'),style:const TextStyle(color:Colors.white,fontSize:16,height:1.25,fontWeight:FontWeight.w900)),
                const SizedBox(height:6),
                Text(t('للحالات العاجلة التي تتطلب استجابة سريعة داخل الحرم الجامعي','For urgent situations requiring fast response on campus'),style:const TextStyle(color:Color(0xFFFFE9E9),fontSize:12,height:1.45)),
              ])),
              const SizedBox(width:9),
              Container(width:1,height:67,color:const Color(0x88FFFFFF)),
              const SizedBox(width:8),
              Expanded(flex:2,child:ClipRRect(borderRadius:BorderRadius.circular(12),
                child:AspectRatio(aspectRatio:1.05,child:Image.asset(
                  'assets/images/salamtak_emergency_beacon.jpg',
                  fit:BoxFit.cover,filterQuality:FilterQuality.low,excludeFromSemantics:true,
                  errorBuilder:(_,_,_)=>const Icon(Icons.notifications_active_rounded,size:43,color:Colors.white),
                )),
              )),
            ]),
          ),
        ),
      ),
      const SizedBox(height:13),
      Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
        _buildTypeChip('medical',t('حالة طبية','Medical'),Icons.medical_services_outlined),
        const SizedBox(width:8),
        _buildTypeChip('security',t('أمن / خطر','Security'),Icons.shield_outlined),
        const SizedBox(width:8),
        _buildTypeChip('fire',t('حريق / إخلاء','Fire'),Icons.local_fire_department_rounded),
      ]),
      const SizedBox(height:12),
      CampusAction(
        label:_isSending?t('جاري إرسال التنبيه...','Sending Alert...'):t('إرسال نداء طوارئ فوري','Send Emergency Alert'),
        onPressed:_isSending||widget.onSendEmergency==null?null:_confirmAndTriggerAlert,
        busy:_isSending,icon:Icons.notifications_active_rounded,
        outlined:true,fillColor:const Color(0xFFE1F1E7),radius:26,
      ),
      if (_lastSentAt!=null) ...[
        const SizedBox(height:8),
        Text(t(
          'آخر نداء طوارئ أُرسل الساعة ${_lastSentAt!.hour.toString().padLeft(2,'0')}:${_lastSentAt!.minute.toString().padLeft(2,'0')}${_lastHadLocation?' • مع الموقع':''}',
          'Last alert sent at ${_lastSentAt!.hour.toString().padLeft(2,'0')}:${_lastSentAt!.minute.toString().padLeft(2,'0')}${_lastHadLocation?' • With GPS':''}',
        ),textAlign:TextAlign.center,style:const TextStyle(color:campusGreen,fontSize:12,fontWeight:FontWeight.w600)),
      ],
    ],
  );
}

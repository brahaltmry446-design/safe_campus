import 'package:flutter/material.dart';

import '../location_service.dart';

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
  static const Color _dangerSoftBg = Color(0xFFFEF2F2);
  static const Color _dangerBorder = Color(0xFFFECACA);
  static const Color _textDark = Color(0xFF1A2E22);
  static const Color _textMuted = Color(0xFF6B7C72);

  final LocationService _locationService = LocationService();

  String _selectedType = 'medical';
  bool _isSending = false;
  DateTime? _lastSentAt;
  bool _lastHadLocation = false;

  String t(String ar, String en) => widget.isArabic ? ar : en;

  Future<void> _confirmAndTriggerAlert() async {
    final send = widget.onSendEmergency;
    if (_isSending || send == null) return;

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

    if (confirmed != true || !mounted) return;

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

      await send(_selectedType, latitude: lat, longitude: lng);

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
    final bool selected = _selectedType == value;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _selectedType = value),
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          decoration: BoxDecoration(
            color: selected ? _dangerRed : Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: selected ? _dangerRed : _dangerBorder),
          ),
          child: Column(
            children: [
              Icon(icon, size: 18, color: selected ? Colors.white : _dangerRed),
              const SizedBox(height: 4),
              Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: selected ? Colors.white : _textDark,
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
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _dangerSoftBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _dangerBorder, width: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _dangerRed.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.sos_rounded,
                  color: _dangerRed,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t('الإشعارات والتنبيهات الطارئة', 'Emergency Alerts'),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: _textDark,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      t(
                        'للحالات العاجلة التي تتطلب استجابة سريعة داخل الحرم الجامعي',
                        'For urgent situations requiring fast response on campus',
                      ),
                      style: const TextStyle(fontSize: 12, color: _textMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _buildTypeChip(
                'medical',
                t('حالة طبية', 'Medical'),
                Icons.medical_services_outlined,
              ),
              const SizedBox(width: 8),
              _buildTypeChip(
                'security',
                t('أمن / خطر', 'Security'),
                Icons.shield_outlined,
              ),
              const SizedBox(width: 8),
              _buildTypeChip(
                'fire',
                t('حريق / إخلاء', 'Fire'),
                Icons.local_fire_department_outlined,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            constraints: const BoxConstraints(minHeight: 48),
            child: ElevatedButton.icon(
              onPressed: _isSending || widget.onSendEmergency == null
                  ? null
                  : _confirmAndTriggerAlert,
              style: ElevatedButton.styleFrom(
                backgroundColor: _dangerRed,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: _isSending
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2.2,
                      ),
                    )
                  : const Icon(Icons.notifications_active_rounded),
              label: Text(
                _isSending
                    ? t('جاري إرسال التنبيه...', 'Sending Alert...')
                    : t('إرسال نداء طوارئ فوري', 'Send Emergency Alert'),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          if (_lastSentAt != null) ...[
            const SizedBox(height: 8),
            Text(
              t(
                'آخر نداء طوارئ أُرسل الساعة ${_lastSentAt!.hour.toString().padLeft(2, '0')}:${_lastSentAt!.minute.toString().padLeft(2, '0')}${_lastHadLocation ? ' • مع الموقع' : ''}',
                'Last alert sent at ${_lastSentAt!.hour.toString().padLeft(2, '0')}:${_lastSentAt!.minute.toString().padLeft(2, '0')}${_lastHadLocation ? ' • With GPS' : ''}',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _dangerRed,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

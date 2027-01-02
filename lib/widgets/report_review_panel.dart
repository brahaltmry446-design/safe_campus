import 'package:flutter/material.dart';

/// تقييم المشرف للبلاغ: القرار ودرجة الخطورة، ويؤثران على نقاط المكافآت.
class ReportReviewPanel extends StatefulWidget {
  const ReportReviewPanel({
    super.key,
    required this.isArabic,
    required this.decision,
    required this.severity,
    required this.onSave,
  });

  final bool isArabic;
  final String? decision;

  /// 'low' أو 'medium' أو 'high'.
  final String severity;
  final void Function(String decision, String riskLevel) onSave;

  @override
  State<ReportReviewPanel> createState() => _ReportReviewPanelState();
}

class _ReportReviewPanelState extends State<ReportReviewPanel> {
  late String? _decision = widget.decision;
  late String _severity = widget.severity;
  // بعد الحفظ يُقفل التقييم، ولا يتغير إلا بضغط «تعديل التقييم».
  late bool _editing = widget.decision == null;

  String _t(String ar, String en) => widget.isArabic ? ar : en;

  Widget _chips(Map<String, String> options, String? selected, ValueChanged<String> onSelected) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final option in options.entries)
          ChoiceChip(
            label: Text(option.value),
            selected: selected == option.key,
            onSelected: (_) => setState(() => onSelected(option.key)),
          ),
      ],
    );
  }

  Widget _summary() {
    final decision = {
      'accepted': _t('مقبول', 'Accepted'),
      'duplicate': _t('مكرر', 'Duplicate'),
      'not_worthy': _t('غير مستحق', 'Not worthy'),
      'false': _t('غير صحيح', 'Incorrect'),
    }[widget.decision];
    final severity = {
      'low': _t('منخفضة', 'Low'),
      'medium': _t('متوسطة', 'Medium'),
      'high': _t('عالية', 'High'),
    }[widget.severity];
    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        leading: const Icon(Icons.verified_outlined),
        title: Text('${_t('تم التقييم', 'Reviewed')}: $decision',
            style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text('${_t('الخطورة', 'Severity')}: $severity'),
        trailing: TextButton(
          onPressed: () => setState(() => _editing = true),
          child: Text(_t('تعديل', 'Edit')),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_editing) return _summary();
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(_t('تقييم البلاغ', 'Report review'),
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            _chips({
              'accepted': _t('مقبول', 'Accepted'),
              'duplicate': _t('مكرر', 'Duplicate'),
              'not_worthy': _t('غير مستحق', 'Not worthy'),
              'false': _t('غير صحيح', 'Incorrect'),
            }, _decision, (value) => _decision = value),
            const SizedBox(height: 12),
            Text(_t('درجة الخطورة', 'Severity'),
                style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            _chips({
              'low': _t('منخفضة', 'Low'),
              'medium': _t('متوسطة', 'Medium'),
              'high': _t('عالية', 'High'),
            }, _severity, (value) => _severity = value),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _decision == null
                  ? null
                  : () => widget.onSave(
                        _decision!,
                        '${_severity[0].toUpperCase()}${_severity.substring(1)}',
                      ),
              icon: const Icon(Icons.save_outlined),
              label: Text(_t('حفظ التقييم', 'Save review')),
            ),
          ],
        ),
      ),
    );
  }
}

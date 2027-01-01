import 'package:flutter/material.dart';

import '../services/campus_client.dart' show ApiException;
import '../services/repair_rating_api.dart';
import 'campus_design.dart';

/// Student can submit once; the same component is read-only for supervisors.
/// The server, not the visible UI, determines eligibility and ownership.
class RepairRatingPanel extends StatefulWidget {
  const RepairRatingPanel({
    super.key,
    required this.reportId,
    required this.isArabic,
    required this.readOnly,
    this.gateway = const RepairRatingApi(),
  });

  final String reportId;
  final bool isArabic;
  final bool readOnly;
  final RepairRatingGateway gateway;

  @override
  State<RepairRatingPanel> createState() => _RepairRatingPanelState();
}

class _RepairRatingPanelState extends State<RepairRatingPanel> {
  final _comment = TextEditingController();
  RepairRatingState? _data;
  int _stars = 0;
  bool _loading = true;
  bool _sending = false;
  String? _error;
  int _generation = 0;

  String t(String ar, String en) => widget.isArabic ? ar : en;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant RepairRatingPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reportId != widget.reportId || oldWidget.gateway != widget.gateway ||
        oldWidget.readOnly != widget.readOnly) {
      _stars = 0;
      _comment.clear();
      _sending = false;
      _data = null;
      _load();
    }
  }

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    setState(() { _loading = true; _error = null; });
    try {
      final result = await widget.gateway.load(widget.reportId);
      if (!mounted || generation != _generation) return;
      setState(() { _data = result; _loading = false; });
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        _data = null;
        _error = t('تعذّر تحميل التقييم. أعد المحاولة.', 'Could not load rating. Try again.');
      });
    }
  }

  Future<void> _submit() async {
    if (_sending || _loading || widget.readOnly || _data?.canRate != true ||
        _stars < 1 || _stars > 5) return;
    final generation = ++_generation;
    FocusScope.of(context).unfocus();
    setState(() { _sending = true; _error = null; });
    try {
      final result = await widget.gateway.submit(widget.reportId, _stars, _comment.text);
      if (!mounted || generation != _generation) return;
      setState(() { _data = result; _sending = false; });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() { _sending = false; });
      if (error is ApiException && error.status == 409) {
        final reloadGeneration = _generation + 1;
        await _load();
        if (!mounted || reloadGeneration != _generation ||
            _data?.rating != null || _error != null) return;
        setState(() {
          _error = t('تغيّرت حالة البلاغ. تحقق من التقييم وحاول مجدداً.',
            'The report changed. Check the rating and try again.');
        });
      } else {
        setState(() {
          _error = t('تعذّر حفظ التقييم. يمكنك إعادة المحاولة.',
            'Could not save rating. You can try again.');
        });
      }
    }
  }

  String _label(int stars) => switch (stars) {
    1 => t('ضعيف جداً', 'Very poor'),
    2 => t('ضعيف', 'Poor'),
    3 => t('مقبول', 'Fair'),
    4 => t('جيد', 'Good'),
    5 => t('ممتاز', 'Excellent'),
    _ => t('اختر تقييمك', 'Choose your rating'),
  };

  Widget _starRow(int stars, {required bool editable}) => Wrap(
    alignment: WrapAlignment.center,
    spacing: 0,
    children: [
      for (var value = 1; value <= 5; value++)
        if (editable)
          IconButton(
            key: ValueKey('repair_rating_star_$value'),
            tooltip: '$value / 5 — ${_label(value)}',
            onPressed: _sending ? null : () => setState(() { _stars = value; _error = null; }),
            icon: Icon(value <= stars ? Icons.star_rounded : Icons.star_border_rounded,
              size: 31, color: value <= stars ? const Color(0xFFCF8B12) : campusMuted),
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: Icon(value <= stars ? Icons.star_rounded : Icons.star_border_rounded,
              size: 28, color: value <= stars ? const Color(0xFFCF8B12) : campusMuted),
          ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final rating = _data?.rating;
    final showForm = !widget.readOnly && _data?.canRate == true && rating == null;
    return CampusCard(
      key: const ValueKey('repair_rating_panel'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CampusSectionTitle(title: t('تقييم جودة الإصلاح', 'Repair quality rating'),
            icon: Icons.star_outline_rounded),
          const SizedBox(height: 10),
          if (_loading)
            const Center(child: Padding(padding: EdgeInsets.all(12),
              child: CircularProgressIndicator(color: campusGreen)))
          else if (rating != null) ...[
            _starRow(rating.stars, editable: false),
            Text('${rating.stars} / 5 — ${_label(rating.stars)}',
              textAlign: TextAlign.center,
              style: const TextStyle(color: campusGreen, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            if (rating.comment.isNotEmpty)
              Text(rating.comment, style: const TextStyle(color: campusDark, height: 1.4)),
            if (rating.createdAt != null)
              Text(MaterialLocalizations.of(context).formatCompactDate(rating.createdAt!.toLocal()),
                style: const TextStyle(color: campusMuted, fontSize: 12)),
            if (!widget.readOnly)
              Text(t('تم حفظ تقييمك. شكراً لمساهمتك.', 'Your rating was saved. Thank you.'),
                style: const TextStyle(color: campusGreen, fontSize: 12)),
          ] else if (showForm) ...[
            Text(t('ما مدى رضاك عن جودة الإصلاح؟', 'How satisfied are you with the repair?'),
              style: const TextStyle(color: campusDark)),
            _starRow(_stars, editable: true),
            Text(_label(_stars), textAlign: TextAlign.center,
              style: const TextStyle(color: campusGreen, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('repair_rating_comment'),
              controller: _comment,
              enabled: !_sending,
              maxLength: 1000,
              minLines: 2,
              maxLines: 4,
              decoration: InputDecoration(
                labelText: t('ملاحظة (اختياري)', 'Comment (optional)'),
                border: const OutlineInputBorder(),
              ),
            ),
            Text(t('يُرسل التقييم مرة واحدة فقط.', 'You can submit a rating only once.'),
              style: const TextStyle(fontSize: 12, color: campusMuted)),
            const SizedBox(height: 10),
            CampusAction(key: const ValueKey('repair_rating_submit'),
              label: t('إرسال التقييم', 'Submit rating'), icon: Icons.check_circle_outline,
              busy: _sending, onPressed: _stars == 0 || _sending ? null : _submit),
          ] else if (_data != null)
            Text(_data!.eligible
                ? t('لم يُرسل تقييم لهذا البلاغ بعد.', 'No rating has been submitted yet.')
                : t('التقييم متاح بعد اعتماد الإصلاح من المشرف.', 'Rating is available after the supervisor approves the repair.'),
              style: const TextStyle(color: campusMuted)),
          if (_error != null) ...[
            Text(_error!, style: const TextStyle(color: Colors.red)),
            if (_data == null)
              TextButton(onPressed: _load, child: Text(t('إعادة المحاولة', 'Retry'))),
          ],
        ],
      ),
    );
  }
}

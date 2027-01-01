import 'package:flutter/material.dart';

import '../services/campus_client.dart' show ApiException, Json;
import '../services/supervisor_statistics_api.dart';
import '../widgets/campus_design.dart';
import '../widgets/supervisor_design.dart';

/// Live aggregates only; no fallback or fabricated counts.
class SupervisorStatisticsScreen extends StatefulWidget {
  const SupervisorStatisticsScreen({super.key, required this.isArabic,
    this.gateway = const SupervisorStatisticsApi(), this.active = true, this.onBack});

  final bool isArabic, active;
  final VoidCallback? onBack;
  final SupervisorStatisticsGateway gateway;

  @override
  State<SupervisorStatisticsScreen> createState() => _SupervisorStatisticsScreenState();
}

class _SupervisorStatisticsScreenState extends State<SupervisorStatisticsScreen> {
  int _days = 30;
  int _generation = 0;
  int _technicianLimit = 10;
  bool _loading = true;
  Json? _data;
  String? _error;

  String t(String ar, String en) => widget.isArabic ? ar : en;
  @override
  void initState() {
    super.initState();
    if (widget.active) _load();
  }

  @override
  void didUpdateWidget(covariant SupervisorStatisticsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && (!oldWidget.active || oldWidget.gateway != widget.gateway)) {
      _load();
    }
  }

  Future<void> _load() async {
    final generation = ++_generation;
    setState(() { _loading = true; _data = null; _error = null; });
    try {
      final result = await widget.gateway.load(_days);
      if (!mounted || generation != _generation) return;
      setState(() { _data = result; _loading = false; _technicianLimit = 10; });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        final status = error is ApiException ? error.status : null;
        _error = switch (status) {
          401 => t('انتهت الجلسة أو لم يتم التحقق منها (401). سجل الدخول مجدداً.',
            'Session expired or unverified (401). Sign in again.'),
          403 => t('لا تملك صلاحية عرض الإحصائيات (403).', 'Analytics access denied (403).'),
          404 => t('مسار الإحصائيات غير موجود (404). أعد تشغيل الخادم المحدث.',
            'Statistics endpoint not found (404). Restart the updated server.'),
          422 => t('عدد السجلات كبير. اختر فترة أقصر.', 'Too many records. Choose a shorter period.'),
          500 => t('تعذر تحميل الإحصائيات (500). افحص سجل الخادم.',
            'Statistics could not load (500). Check the server log.'),
          int code => t('تعذر تحميل الإحصائيات من الخادم ($code).',
            'Could not load statistics from the server ($code).'),
          _ => t('تعذر تحميل الإحصائيات من الخادم.', 'Could not load statistics from the server.'),
        };
      });
    }
  }

  Json _map(Object? value) => value is Json ? value : <String, dynamic>{};
  List<Json> _rows(Object? value) => value is List ? value.whereType<Json>().toList() : [];
  int _int(Object? value) => value is num ? value.toInt() : 0;
  String _number(Object? value) => value is num ? value.toStringAsFixed(1) : '—';
  String _percent(Object? value) => value is num ? '${_number(value)}%' : '—';
  String _hours(Object? value) => value is num ? '${_number(value)} ${t('س', 'h')}' : '—';
  double _fraction(int amount, int total) => total > 0
      ? (amount / total).clamp(0.0, 1.0).toDouble() : 0;

  String _label(String value) => switch (value) {
    'Pending' => t('بانتظار المعالجة', 'Pending'),
    'In Progress' => t('قيد المعالجة', 'In progress'),
    'Awaiting Inspection' => t('بانتظار الفحص', 'Awaiting inspection'),
    'Resolved' => t('تم الحل', 'Resolved'),
    'Reopened' => t('أعيد فتحه', 'Reopened'),
    'Other' => t('أخرى', 'Other'),
    'Low' => t('منخفضة', 'Low'),
    'Medium' => t('متوسطة', 'Medium'),
    'High' => t('عالية', 'High'),
    'Critical' => t('حرجة', 'Critical'),
    'Scheduled' => t('مجدولة', 'Scheduled'),
    'Returned' => t('معادة للتفتيش', 'Returned'),
    'Submitted' => t('بانتظار الاعتماد', 'Submitted'),
    'Approved' => t('معتمدة', 'Approved'),
    'Cancelled' => t('ملغاة', 'Cancelled'),
    _ => value,
  };

  Color _barColor(String value) => switch (value) {
    'Resolved' || 'Approved' || 'Low' => campusGreen,
    'Critical' || 'High' || 'Reopened' || 'Returned' => supervisorRed,
    'Pending' || 'Medium' || 'Scheduled' => supervisorAmber,
    'In Progress' || 'Awaiting Inspection' || 'Submitted' => supervisorBlue,
    _ => campusMuted,
  };

  Widget _section(String title, IconData icon, List<Widget> children, {String? caption, Key? key}) =>
      SupervisorPanel(key: key, child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CampusSectionTitle(title: title, icon: icon),
          if (caption != null) ...[
            const SizedBox(height: 6),
            Text(caption, style: const TextStyle(color: campusMuted, fontSize: 12, height: 1.4)),
          ],
          const SizedBox(height: 12),
          ...children,
        ],
      ));

  Widget _empty() => Text(t('لا توجد بيانات خلال هذه الفترة.', 'No data for this period.'),
    style: const TextStyle(color: campusMuted));

  Widget _unavailable() => Text(
    t('تعذر تحميل بيانات هذا القسم حالياً.', 'This section is currently unavailable.'),
    style: const TextStyle(color: supervisorAmber));

  Widget _bar(String label, int count, int total, Color color) => Padding(
    padding: const EdgeInsets.only(bottom: 11),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: Text(label, style: const TextStyle(color: campusDark, fontSize: 13))),
        const SizedBox(width: 8),
        Text('$count', style: TextStyle(fontWeight: FontWeight.w800, color: color)),
      ]),
      const SizedBox(height: 5),
      ClipRRect(borderRadius: BorderRadius.circular(7), child: LinearProgressIndicator(
        value: _fraction(count, total), minHeight: 8,
        color: color, backgroundColor: const Color(0xFFEAF1ED),
      )),
    ]),
  );

  List<Widget> _bars(List<Json> records, int total, {bool translate = true}) {
    if (total <= 0 || records.isEmpty) return [_empty()];
    return records.map((row) {
      final label = (row['label'] ?? '').toString();
      return _bar(translate ? _label(label) : label, _int(row['count']), total,
        translate ? _barColor(label) : campusGreen);
    }).toList();
  }

  Widget _metrics(Json reports, Json quality, Json periodic) {
    final cards = [
      SupervisorStatCard(label: t('إجمالي البلاغات', 'Total reports'),
        value: '${_int(reports['total'])}', icon: Icons.layers_outlined,
        color: campusGreen, tint: supervisorMint),
      SupervisorStatCard(label: t('نسبة الحل', 'Resolution rate'),
        value: _percent(reports['resolutionRate']), icon: Icons.check_circle_outline,
        color: campusGreen, tint: supervisorMint),
      SupervisorStatCard(label: t('بلاغات طارئة', 'Emergency reports'),
        value: '${_int(reports['emergency'])}', icon: Icons.warning_amber_rounded,
        color: supervisorRed, tint: const Color(0xFFFFEAEA)),
      SupervisorStatCard(label: t('متوسط زمن الإصلاح', 'Avg. repair time'),
        value: _hours(reports['averageRepairHours']), icon: Icons.schedule_rounded,
        color: supervisorBlue, tint: supervisorBlueLight),
      SupervisorStatCard(label: t('متوسط التقييم', 'Average rating'),
        value: quality['average'] is num ? '${_number(quality['average'])}/5' : '—',
        icon: Icons.star_outline_rounded, color: supervisorAmber, tint: supervisorAmberLight),
      SupervisorStatCard(label: t('إنجاز التفتيش', 'Inspections approved'),
        value: _percent(periodic['completionRate']), icon: Icons.fact_check_outlined,
        color: campusGreen, tint: supervisorMint),
    ];
    return LayoutBuilder(builder: (context, box) {
      final columns = box.maxWidth > 540 ? 3 : 2;
      final width = (box.maxWidth - (columns - 1) * 10) / columns;
      return Wrap(spacing: 10, runSpacing: 10,
        children: cards.map((card) => SizedBox(width: width, child: card)).toList());
    });
  }

  String _shortDay(Object? value) {
    final s = (value ?? '').toString();
    return s.length == 10 ? s.substring(5) : s;
  }

  Widget _trend(Json reports) {
    final records = _rows(reports['trend']);
    final maximum = records.fold<int>(0, (a, r) => _int(r['count']) > a ? _int(r['count']) : a);
    return _section(t('اتجاه البلاغات', 'Report trend'), Icons.bar_chart_rounded, [
      if (maximum == 0) _empty()
      else ...[
        Wrap(spacing: 12, runSpacing: 4, children: [
          _legend(t('البلاغات الواردة', 'Received'), const Color(0xFF8FC8AC)),
          _legend(t('منها محلولة الآن', 'Now resolved'), campusGreen),
        ]),
        const SizedBox(height: 12),
        for (final row in records) Padding(
          padding: const EdgeInsets.only(bottom: 9),
          child: Row(children: [
            SizedBox(width: 78, child: Text(
              row['start'] == row['end'] ? _shortDay(row['start'])
                  : '${_shortDay(row['start'])} – ${_shortDay(row['end'])}',
              textDirection: TextDirection.ltr, textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 10, color: campusMuted))),
            const SizedBox(width: 6),
            Expanded(child: Stack(children: [
              Container(height: 14, decoration: BoxDecoration(color: const Color(0xFFEEF3EF),
                borderRadius: BorderRadius.circular(5))),
              FractionallySizedBox(widthFactor: _fraction(_int(row['count']), maximum),
                alignment: AlignmentDirectional.centerStart,
                child: Container(height: 14, decoration: BoxDecoration(color: const Color(0xFF8FC8AC),
                  borderRadius: BorderRadius.circular(5)))),
              FractionallySizedBox(widthFactor: _fraction(_int(row['resolved']), maximum),
                alignment: AlignmentDirectional.centerStart,
                child: Container(height: 14, decoration: BoxDecoration(color: campusGreen,
                  borderRadius: BorderRadius.circular(5)))),
            ])),
            const SizedBox(width: 8),
            Text("${_int(row['resolved'])}/${_int(row['count'])}",
              textDirection: TextDirection.ltr,
              style: const TextStyle(color: campusDark, fontWeight: FontWeight.w700, fontSize: 12)),
          ]),
        ),
      ],
    ], key: const ValueKey('statistics_trend'),
      caption: t('حسب تاريخ إرسال البلاغ، وليس تاريخ الإغلاق.', 'Grouped by report submission date, not closure date.'));
  }

  Widget _legend(String label, Color color) => Row(mainAxisSize: MainAxisSize.min, children: [
    Container(width: 11, height: 11, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
    const SizedBox(width: 5), Text(label, style: const TextStyle(color: campusMuted, fontSize: 11)),
  ]);

  Widget _quality(Json quality) {
    final count = _int(quality['count']);
    return _section(t('جودة الإصلاح', 'Repair quality'), Icons.star_outline, [
      if (count == 0) _empty()
      else ...[
        Text('${_number(quality['average'])} / 5',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: campusGreen)),
        Text(t('$count تقييم فعلي', '$count submitted ratings'),
          textAlign: TextAlign.center, style: const TextStyle(color: campusMuted)),
        const SizedBox(height: 14),
        for (final row in _rows(quality['stars']).reversed)
          _bar('${_int(row['stars'])} ★', _int(row['count']), count, supervisorAmber),
      ],
    ], key: const ValueKey('statistics_quality'));
  }

  Widget _technicians(List<Json> technicians) => _section(
    t('أداء الفنيين', 'Technician performance'), Icons.engineering_outlined, [
      if (technicians.isEmpty) _empty()
      else ...[
        for (final tech in technicians.take(_technicianLimit)) Padding(
          padding: const EdgeInsets.only(bottom: 9),
          child: Container(padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(color: const Color(0xFFF0F7F3), borderRadius: BorderRadius.circular(12)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text((tech['name'] ?? '').toString(), style: const TextStyle(color: campusDark, fontWeight: FontWeight.w800)),
              if ((tech['team'] ?? '').toString().isNotEmpty)
                Text((tech['team'] ?? '').toString(), style: const TextStyle(color: campusMuted, fontSize: 12)),
              const SizedBox(height: 8),
              Wrap(spacing: 12, runSpacing: 6, children: [
                Text(t('المهام: ${_int(tech['totalTasks'])}', 'Tasks: ${_int(tech['totalTasks'])}')),
                Text(t('المعتمدة: ${_int(tech['verifiedTasks'])}', 'Verified: ${_int(tech['verifiedTasks'])}'),
                  style: const TextStyle(color: campusGreen, fontWeight: FontWeight.w700)),
                Text(t('بانتظار الفحص: ${_int(tech['awaitingInspection'])}', 'To inspect: ${_int(tech['awaitingInspection'])}')),
                Text(t('التقييم: ${_number(tech['averageRating'])} (${tech['ratings'] is num ? _int(tech['ratings']) : '—'})',
                    'Rating: ${_number(tech['averageRating'])} (${tech['ratings'] is num ? _int(tech['ratings']) : '—'})'),
                  style: const TextStyle(color: supervisorAmber, fontWeight: FontWeight.w700)),
              ]),
            ]),
          ),
        ),
        if (technicians.length > _technicianLimit)
          TextButton(onPressed: () => setState(() => _technicianLimit += 10),
            child: Text(t('عرض المزيد', 'Show more'))),
      ],
    ], caption: t('المهام المرتبطة ببلاغات الفترة. التقييمات حسب المهمة التي تم تقييمها.',
      'Tasks linked to reports in this period. Ratings follow the rated task.'));

  Widget _periodic(Json periodic) {
    final total = _int(periodic['total']);
    return _section(t('التفتيش والصيانة الوقائية', 'Periodic inspections'), Icons.fact_check_outlined, [
      Wrap(spacing: 12, runSpacing: 6, children: [
        Text(t('المجدولة: ${_int(periodic['due'])}', 'Scheduled: ${_int(periodic['due'])}')),
        Text(t('المعتمدة: ${_int(periodic['approved'])}', 'Approved: ${_int(periodic['approved'])}'),
          style: const TextStyle(color: campusGreen, fontWeight: FontWeight.w700)),
        Text(t('متأخرة: ${_int(periodic['overdue'])}', 'Overdue: ${_int(periodic['overdue'])}'),
          style: const TextStyle(color: supervisorRed, fontWeight: FontWeight.w700)),
      ]),
      const SizedBox(height: 12),
      ..._bars(_rows(periodic['statuses']), total),
    ], key: const ValueKey('statistics_periodic'),
      caption: t('مهامك المجدولة في الفترة؛ تُستثنى الملغاة من نسبة الإنجاز.',
        'Your inspections due during the period; cancelled inspections excluded from completion rate.'));
  }

  Widget _content(Json data) {
    final reports = _map(data['reports']), quality = _map(data['quality']);
    final periodic = _map(data['periodic']), period = _map(data['period']);
    final total = _int(reports['total']);
    final availability = _map(data['availability']);
    final repairsAvailable = availability['repairs'] != false;
    final qualityAvailable = availability['quality'] != false;
    final periodicAvailable = availability['periodic'] != false;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text("${period['start']} — ${period['end']}", textAlign: TextAlign.center,
        textDirection: TextDirection.ltr, style: const TextStyle(color: campusMuted, fontSize: 12)),
      const SizedBox(height: 10),
      if (!repairsAvailable || !qualityAvailable || !periodicAvailable) ...[
        SupervisorPanel(child: Text(
          t('بعض المؤشرات غير متاحة حالياً؛ تم عرض البيانات المتاحة فقط.',
            'Some indicators are unavailable; only available data is shown.'),
          style: const TextStyle(color: supervisorAmber))),
        const SizedBox(height: 10),
      ],
      _metrics(reports, quality, periodic),
      const SizedBox(height: 8),
      Text(!repairsAvailable ? t('تعذر تحميل بيانات الإصلاح.', 'Repair data is unavailable.') : t('متوسط زمن الإصلاح من إرسال البلاغ حتى إتمام الفني للإصلاح المعتمد؛ '
          'عدد العينات: ${_int(reports['repairSamples'])}.',
          'Repair time from report submission to technician completion of an approved repair; '
          'samples: ${_int(reports['repairSamples'])}.'),
        style: const TextStyle(color: campusMuted, fontSize: 12, height: 1.4)),
      const SizedBox(height: 14),
      _trend(reports),
      const SizedBox(height: 12),
      _section(t('حالات البلاغات', 'Report status'), Icons.assignment_outlined,
        _bars(_rows(reports['statuses']), total)),
      const SizedBox(height: 12),
      _section(t('مستوى الخطورة', 'Risk levels'), Icons.shield_outlined,
        _bars(_rows(reports['severity']), total)),
      const SizedBox(height: 12),
      _section(t('أكثر المباني تسجيلًا للمخاطر', 'Top reported buildings'), Icons.location_city_outlined,
        _bars(_rows(reports['buildings']), total, translate: false),
        caption: t('لا تُحسب مواقع SOS غير المحددة كمبانٍ.', 'Unspecified SOS locations are not counted as buildings.')),
      const SizedBox(height: 12),
      _section(t('أنواع المخاطر الأكثر شيوعاً', 'Top hazard categories'), Icons.category_outlined,
        _bars(_rows(reports['categories']), total, translate: false)),
      const SizedBox(height: 12),
      if (qualityAvailable) _quality(quality)
      else _section(t('جودة الإصلاح', 'Repair quality'), Icons.star_outline,
        [_unavailable()], key: const ValueKey('statistics_quality')),
      const SizedBox(height: 12),
      if (repairsAvailable) _technicians(_rows(data['technicians']))
      else _section(t('أداء الفنيين', 'Technician performance'),
        Icons.engineering_outlined, [_unavailable()]),
      const SizedBox(height: 12),
      if (periodicAvailable) _periodic(periodic)
      else _section(t('التفتيش والصيانة الوقائية', 'Periodic inspections'),
        Icons.fact_check_outlined, [_unavailable()], key: const ValueKey('statistics_periodic')),
    ]);
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
    child: Scaffold(
      backgroundColor: campusBg,
      appBar: supervisorHeader(context,
        title: t('الإحصائيات والتحليلات', 'Safety analytics'),
        subtitle: t('مؤشرات البلاغات وجودة الإصلاح', 'Reports and repair quality'),
        actions: [
          SupervisorHeaderAction(icon: Icons.arrow_back_rounded,
            label: t('رجوع', 'Back'), onPressed: widget.onBack ?? () => Navigator.maybePop(context)),
          SupervisorHeaderAction(icon: Icons.refresh_rounded,
            label: t('تحديث', 'Refresh'), onPressed: _loading ? null : _load),
        ],
      ),
      body: RefreshIndicator(onRefresh: _load, color: campusGreen,
        child: SupervisorPageScroll(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SupervisorPanel(child: Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 6,
            children: [
              for (final days in [7, 30, 90, 365])
                ChoiceChip(key: ValueKey('statistics_days_$days'),
                  label: Text(t('$days يوم', '$days days')),
                  selected: _days == days, showCheckmark: false,
                  selectedColor: campusGreen, backgroundColor: const Color(0xFFEAF4EE),
                  labelStyle: TextStyle(color: _days == days ? Colors.white : campusDark,
                    fontWeight: FontWeight.w700), side: BorderSide.none,
                  onSelected: (_) { if (_days != days) { setState(() => _days = days); _load(); } }),
            ])),
          const SizedBox(height: 12),
          if (_loading)
            const Padding(padding: EdgeInsets.all(28), child: Center(child: CircularProgressIndicator(color: campusGreen)))
          else if (_error != null)
            SupervisorPanel(child: Column(children: [
              Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: supervisorRed)),
              const SizedBox(height: 10),
              CampusAction(label: t('إعادة المحاولة', 'Retry'), icon: Icons.refresh, onPressed: _load),
            ]))
          else if (_data != null) _content(_data!),
        ])),
      ),
    ),
  );
}

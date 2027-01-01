import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/periodic_inspection.dart';
import '../services/campus_client.dart' show Json;
import '../services/periodic_inspection_api.dart';
import '../widgets/campus_design.dart';
import '../widgets/supervisor_workflow.dart';

String _t(bool ar, String a, String e) => ar ? a : e;
const _amber = Color(0xFF9A5B0B);
const _red = Color(0xFFB42318);

List<Json> _rows(dynamic value) => value is List
    ? value.whereType<Map>().map((v) => Map<String,dynamic>.from(v)).toList()
    : <Json>[];

String _locationLabel(Json row) =>
    ['BuildingName', 'FloorLevel', 'RoomOrDetails']
        .map((key) => (row[key] ?? '').toString())
        .where((v) => v.trim().isNotEmpty).join(' • ');

class _PeriodicPage extends StatelessWidget {
  const _PeriodicPage({required this.ar, required this.title, required this.child,
    this.subtitle, this.refresh, this.busy = false, this.onBack});
  final bool ar, busy;
  final String title;
  final String? subtitle;
  final Widget child;
  final Future<void> Function()? refresh;
  final VoidCallback? onBack;
  @override
  Widget build(BuildContext context) {
    final scroll = CampusPageScroll(
      physics: const AlwaysScrollableScrollPhysics(),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      child: Center(child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: Padding(padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
          child: child),
      )),
    );
    return Directionality(
      textDirection: ar ? TextDirection.rtl : TextDirection.ltr,
      child: PopScope(
        canPop: !busy,
        child: Scaffold(
          backgroundColor: campusBg,
          appBar: campusAppBar(context, title: title, subtitle: subtitle,
            isArabic: ar, illustrated: true, onBack: onBack),
          body: SafeArea(bottom: false, child: refresh == null ? scroll :
            RefreshIndicator(onRefresh: refresh!, color: campusGreen, child: scroll)),
        ),
      ),
    );
  }
}

class _PeriodicError extends StatelessWidget {
  const _PeriodicError(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => CampusCard(
    color: const Color(0xFFFFEFEF),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Icon(Icons.error_outline, color: _red), const SizedBox(width: 8),
      Expanded(child: Text(text, style: const TextStyle(color: _red, fontSize: 13))),
    ]),
  );
}

class PeriodicInspectionsScreen extends StatefulWidget {
  const PeriodicInspectionsScreen({super.key, required this.isArabic,
    required this.isSupervisor, this.gateway = const PeriodicInspectionApi(),
    this.onBack, this.active = true});
  final bool isArabic, isSupervisor, active;
  final VoidCallback? onBack;
  final PeriodicInspectionApi gateway;
  @override
  State<PeriodicInspectionsScreen> createState() => _PeriodicInspectionsScreenState();
}

class _PeriodicInspectionsScreenState extends State<PeriodicInspectionsScreen> {
  List<PeriodicInspection> _items = [];
  String _frequency = 'all', _filter = 'open';
  bool _loading = true;
  String? _error;
  int _request = 0;
  bool get ar => widget.isArabic;
  String t(String a, String e) => _t(ar, a, e);

  @override
  void initState() { super.initState(); if (widget.active) _load(); }

  @override
  void didUpdateWidget(covariant PeriodicInspectionsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && (!oldWidget.active || oldWidget.gateway != widget.gateway)) {
      _load();
    }
  }

  Future<void> _load() async {
    final request = ++_request;
    setState(() { _loading = true; _error = null; });
    try {
      final data = await widget.gateway.list();
      if (!mounted || request != _request) return;
      setState(() { _items = data; _loading = false; });
    } catch (e) {
      if (!mounted || request != _request) return;
      setState(() {
        _loading = false; _items = [];
        _error = t('تعذر تحميل التفتيشات: ', 'Could not load inspections: ') + e.toString();
      });
    }
  }

  Future<void> _open(Widget page) async {
    final changed = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => page));
    if (mounted && changed == true) await _load();
  }

  bool _matches(PeriodicInspection item) {
    if (_frequency != 'all' && item.frequency != _frequency) return false;
    return switch (_filter) {
      'open' => !item.isArchived,
      'review' => item.status == 'Submitted',
      'overdue' => item.overdue,
      'archive' => item.isArchived,
      _ => true,
    };
  }

  Widget _stat(String label, int count, Color color) => CampusCard(
    padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 5),
    child: Column(children: [
      Text(_error != null || _loading ? '—' : '$count',
        style: TextStyle(color: color, fontSize: 23, fontWeight: FontWeight.w900)),
      const SizedBox(height: 3),
      Text(label, textAlign: TextAlign.center,
        style: const TextStyle(color: campusMuted, fontSize: 11.5, fontWeight: FontWeight.w600)),
    ]),
  );

  Widget _chip(String label, bool selected, VoidCallback onTap, {Key? key}) =>
    ChoiceChip(key: key, label: Text(label), selected: selected,
      selectedColor: const Color(0xFFD5EEE0), labelStyle: TextStyle(
        color: selected ? campusGreen : campusDark, fontWeight: FontWeight.w700),
      onSelected: (_) => onTap());

  @override
  Widget build(BuildContext context) {
    final rows = _items.where(_matches).toList()
      ..sort((a, b) => _filter == 'archive' ? b.due.compareTo(a.due) : a.due.compareTo(b.due));
    return _PeriodicPage(ar: ar, title: t('التفتيش الدوري', 'Periodic inspections'),
      subtitle: t('الصيانة الوقائية والسلامة', 'Preventive maintenance & safety'),
      refresh: _load, onBack: widget.onBack,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: _stat(t('مفتوحة','Open'), _items.where((i) => i.isOpen).length, campusGreen)),
          const SizedBox(width: 7),
          Expanded(child: _stat(t('بانتظار الاعتماد','Review'), _items.where((i) => i.status == 'Submitted').length, _amber)),
          const SizedBox(width: 7),
          Expanded(child: _stat(t('معتمدة','Approved'), _items.where((i) => i.status == 'Approved').length, campusGreen)),
        ]),
        if (widget.isSupervisor) ...[
          const SizedBox(height: 12),
          CampusAction(key: const ValueKey('periodic_create'), label: t('إنشاء مهمة تفتيش','New inspection'),
            icon: Icons.add_circle_outline, onPressed: () => _open(
              _PeriodicCreatePage(ar: ar, gateway: widget.gateway))),
        ],
        const SizedBox(height: 12),
        CampusCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CampusSectionTitle(title: t('نوع الدورية','Frequency'), icon: Icons.calendar_month_outlined),
          const SizedBox(height: 5),
          Wrap(spacing: 6, runSpacing: 2, children: [
            _chip(t('كل الدوريات','All frequencies'), _frequency == 'all', () => setState(() => _frequency = 'all')),
            for (final frequency in periodicFrequencies)
              _chip(periodicFrequencyLabel(frequency, ar), _frequency == frequency,
                () => setState(() => _frequency = frequency), key: ValueKey('periodic_filter_$frequency')),
          ]),
          const Divider(color: campusBorder),
          Wrap(spacing: 6, runSpacing: 2, children: [
            for (final filter in [
              ('open',t('المفتوحة','Open')),
              ('review',t('بانتظار الاعتماد','Review')),
              ('overdue',t('متأخرة','Overdue')),
              ('archive',t('الأرشيف','Archive')),
              ('all',t('كل الحالات','All statuses')),
            ]) _chip(filter.$2, _filter == filter.$1, () => setState(() => _filter = filter.$1),
              key: ValueKey('periodic_status_${filter.$1}')),
          ]),
        ])),
        const SizedBox(height: 12),
        if (_loading) const Center(child: CircularProgressIndicator(color: campusGreen))
        else if (_error != null) ...[
          _PeriodicError(_error!), const SizedBox(height: 10),
          CampusAction(label: t('إعادة المحاولة','Retry'), icon: Icons.refresh, onPressed: _load),
        ] else if (rows.isEmpty)
          CampusCard(child: Center(child: Padding(padding: const EdgeInsets.all(12),
            child: Text(t('لا توجد مهام تفتيش في هذا التصنيف','No inspections in this filter'),
              textAlign: TextAlign.center, style: const TextStyle(color: campusMuted)))))
        else for (final item in rows) ...[
          CampusCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: Text(item.title, style: const TextStyle(color: campusDark,
                fontWeight: FontWeight.w900, fontSize: 17))),
              const SizedBox(width: 8),
              Icon(Icons.fact_check_outlined, color: campusGreen, size: 26),
            ]),
            const SizedBox(height: 7),
            Wrap(spacing: 6, runSpacing: 5, children: [
              _PeriodicPill(periodicFrequencyLabel(item.frequency, ar), campusGreen),
              _PeriodicPill(periodicStatusLabel(item.status, ar), item.isArchived ? campusGreen : _amber),
              if (item.overdue) _PeriodicPill(t('متأخرة','Overdue'), _red),
              if (item.isOpen && item.employeeId == null)
                _PeriodicPill(t('بحاجة لإسناد','Needs assignment'), _amber),
              if (item.failures > 0)
                _PeriodicPill(t('غير مطابق: ${item.failures}','Findings: ${item.failures}'), _red),
            ]),
            const SizedBox(height: 8),
            _PeriodicLine(Icons.location_on_outlined, item.location),
            _PeriodicLine(Icons.event_outlined, periodicDateText(item.due)),
            _PeriodicLine(Icons.engineering_outlined, [
              if (item.team.isNotEmpty) item.team,
              if (item.technician.isNotEmpty) item.technician,
              if (item.technician.isEmpty) t('غير مسند','Unassigned'),
            ].join(' • ')),
            const SizedBox(height: 8),
            CampusAction(key: ValueKey('periodic_open_${item.id}'),
              label: t('عرض المهمة','View inspection'), icon: Icons.fact_check_outlined,
              outlined: true, onPressed: () => _open(_PeriodicDetailPage(
                ar: ar, supervisor: widget.isSupervisor, item: item, gateway: widget.gateway))),
          ])),
          const SizedBox(height: 10),
        ],
      ]),
    );
  }
}

class _PeriodicPill extends StatelessWidget {
  const _PeriodicPill(this.label, this.color);
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(color: color.withValues(alpha: .11),
      borderRadius: BorderRadius.circular(20)),
    child: Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12)),
  );
}

class _PeriodicLine extends StatelessWidget {
  const _PeriodicLine(this.icon, this.text);
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, color: campusGreen, size: 19),
      const SizedBox(width: 7),
      Expanded(child: Text(text.isEmpty ? '—' : text,
        style: const TextStyle(color: campusMuted, fontSize: 13, height: 1.4))),
    ]),
  );
}

class _PeriodicCreatePage extends StatefulWidget {
  const _PeriodicCreatePage({required this.ar, required this.gateway});
  final bool ar;
  final PeriodicInspectionApi gateway;
  @override
  State<_PeriodicCreatePage> createState() => _PeriodicCreatePageState();
}

class _PeriodicCreatePageState extends State<_PeriodicCreatePage> {
  final _title = TextEditingController();
  final _building = TextEditingController(), _floor = TextEditingController(), _room = TextEditingController();
  final _criteria = <TextEditingController>[TextEditingController()];
  List<Json> _locations = [];
  List<SupervisorWorkerOption> _workers = [];
  String _frequency = 'Weekly';
  int? _locationId;
  String? _department, _employee;
  bool _newLocation = false, _loading = true, _busy = false;
  String? _error;
  DateTime _date = DateTime.now();
  String t(String a, String e) => _t(widget.ar, a, e);

  @override
  void initState() { super.initState(); _load(); }
  @override
  void dispose() {
    _title.dispose(); _building.dispose(); _floor.dispose(); _room.dispose();
    for (final field in _criteria) { field.dispose(); }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final result = await widget.gateway.options();
      if (!mounted) return;
      setState(() {
        _locations = _rows(result['locations']);
        _workers = _rows(result['technicians']).map(SupervisorWorkerOption.fromApiJson)
          .whereType<SupervisorWorkerOption>().toList();
        _newLocation = _locations.isEmpty;
        _loading = false;
      });
    } catch (e) {
      if (mounted) setState(() { _loading = false; _error = t('تعذر جلب بيانات الإسناد: ', 'Could not load assignment options: ') + e.toString(); });
    }
  }

  Future<void> _chooseDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final date = await showDatePicker(context: context,
      initialDate: _date.isBefore(today) ? today : _date,
      firstDate: today, lastDate: DateTime(today.year + 10, today.month, today.day));
    if (date != null && mounted) setState(() => _date = date);
  }

  Future<void> _save() async {
    if (_busy || _loading) return;
    final workers = _workers.where((w) => w.employeeId == _employee && w.teamKey == _department);
    final teamId = workers.isEmpty ? null : int.tryParse(workers.first.teamId ?? '');
    final criteria = _criteria.map((c) => c.text.trim()).toList();
    final hasLocation = _newLocation
      ? [_building, _floor, _room].every((c) => c.text.trim().isNotEmpty)
      : _locationId != null;
    if (_title.text.trim().isEmpty || !hasLocation || teamId == null ||
        criteria.any((c) => c.isEmpty)) {
      setState(() => _error = t('أكمل العنوان والموقع والقسم والفني وجميع نقاط الفحص.',
        'Complete the title, location, team, technician and every checklist item.'));
      return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      await widget.gateway.create({
        'inspectionTitle': _title.text.trim(), 'frequencyType': _frequency,
        'scheduledDate': periodicDateText(_date), 'teamId': teamId, 'employeeId': _employee,
        if (_newLocation) 'newLocation': {
          'buildingName': _building.text.trim(), 'floorLevel': _floor.text.trim(),
          'roomOrDetails': _room.text.trim(),
        } else 'locationId': _locationId,
        'checklistItems': [for (final value in criteria) {'criteriaName': value}],
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = t('تعذر حفظ المهمة: ', 'Could not save: ') + e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(TextEditingController controller, String label, {int max = 200, int lines = 1}) =>
    TextField(controller: controller, enabled: !_busy, maxLength: max, maxLines: lines,
      decoration: workflowInputDecoration(label: label).copyWith(counterText: ''));

  @override
  Widget build(BuildContext context) => _PeriodicPage(ar: widget.ar,
    title: t('إنشاء مهمة تفتيش','New periodic inspection'), busy: _busy,
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_loading) const Center(child: CircularProgressIndicator(color: campusGreen))
      else ...[
        if (_workers.isEmpty) ...[
          _PeriodicError(t('لا يوجد فنيون متاحون للإسناد.','No technicians available for assignment.')),
          const SizedBox(height: 8),
          CampusAction(label: t('تحديث البيانات','Refresh options'), icon: Icons.refresh, onPressed: _load),
          const SizedBox(height: 8),
        ],
        CampusCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          CampusSectionTitle(title: t('بيانات المهمة','Inspection details'), icon: Icons.event_note_outlined),
          const SizedBox(height: 10),
          _field(_title, t('عنوان المهمة','Inspection title')),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            key: const ValueKey('periodic_frequency'),
            initialValue: _frequency, isExpanded: true,
            decoration: workflowInputDecoration(label: t('نوع الدورية','Frequency')),
            items: [for (final f in periodicFrequencies) DropdownMenuItem(value: f, child: Text(periodicFrequencyLabel(f, widget.ar)))],
            onChanged: _busy ? null : (value) { if (value != null) setState(() => _frequency = value); },
          ),
          const SizedBox(height: 12),
          CampusAction(label: '${t('أول موعد','First due date')}: ${periodicDateText(_date)}',
            icon: Icons.event_outlined, outlined: true, onPressed: _busy ? null : _chooseDate),
          const SizedBox(height: 8),
          Text(t('يُنشأ الموعد القادم تلقائياً بعد الاعتماد حسب الدورية المحددة.',
            'The next occurrence is scheduled automatically after approval.'),
            style: const TextStyle(color: campusMuted, fontSize: 12)),
        ])),
        const SizedBox(height: 10),
        CampusCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          CampusSectionTitle(title: t('الموقع','Location'), icon: Icons.location_on_outlined),
          SwitchListTile(contentPadding: EdgeInsets.zero, value: _newLocation,
            title: Text(t('إدخال موقع جديد','Enter new location')),
            onChanged: _busy || _locations.isEmpty ? null : (value) => setState(() {
              _newLocation = value; _locationId = null;
            })),
          if (_newLocation) ...[
            _field(_building, t('المبنى / الكلية','Building / faculty')),
            const SizedBox(height: 9),
            _field(_floor, t('الطابق','Floor'), max: 100),
            const SizedBox(height: 9),
            _field(_room, t('الغرفة / تفاصيل الموقع','Room / location details')),
          ] else DropdownButtonFormField<int>(
            key: const ValueKey('periodic_location'), initialValue: _locationId,
            isExpanded: true, itemHeight: null,
            decoration: workflowInputDecoration(label: t('اختر موقعاً','Choose location')),
            items: [for (final row in _locations)
              DropdownMenuItem(value: (row['LocationID'] as num).toInt(),
                child: Text('${_locationLabel(row)} (#${row['LocationID']})', maxLines: 2, overflow: TextOverflow.ellipsis))],
            onChanged: _busy ? null : (value) => setState(() => _locationId = value),
          ),
        ])),
        const SizedBox(height: 10),
        CampusCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          CampusSectionTitle(title: t('إسناد المهمة','Assignment'), icon: Icons.engineering_outlined),
          const SizedBox(height: 10),
          SupervisorTechnicianPicker(workers: _workers, isArabic: widget.ar,
            department: _department, employeeId: _employee, enabled: !_busy,
            onDepartmentChanged: (value) => setState(() { _department = value; _employee = null; }),
            onEmployeeChanged: (value) => setState(() => _employee = value)),
        ])),
        const SizedBox(height: 10),
        CampusCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          CampusSectionTitle(title: t('قائمة التحقق','Checklist'), icon: Icons.fact_check_outlined),
          const SizedBox(height: 9),
          for (var i = 0; i < _criteria.length; i++) ...[
            Row(key: ObjectKey(_criteria[i]), children: [
              Expanded(child: _field(_criteria[i], '${t('نقطة الفحص','Check')} ${i+1}', max: 500, lines: 2)),
              IconButton(tooltip: t('حذف','Remove'), icon: const Icon(Icons.delete_outline, color: _red),
                onPressed: _busy || _criteria.length == 1 ? null : () {
                  final removed = _criteria[i];
                  setState(() => _criteria.removeAt(i));
                  WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
                }),
            ]),
            const SizedBox(height: 8),
          ],
          CampusAction(label: t('إضافة نقطة تحقق','Add check'), icon: Icons.add, outlined: true,
            onPressed: _busy || _criteria.length >= 30 ? null : () => setState(() => _criteria.add(TextEditingController()))),
        ])),
        if (_error != null) ...[const SizedBox(height: 10), _PeriodicError(_error!)],
        const SizedBox(height: 10),
        CampusAction(key: const ValueKey('periodic_save'), label: t('حفظ وجدولة المهمة','Save and schedule'),
          icon: Icons.check_circle_outline, busy: _busy,
          onPressed: _workers.isEmpty ? null : _save),
      ],
    ]),
  );
}

class _PeriodicDetailPage extends StatefulWidget {
  const _PeriodicDetailPage({required this.ar, required this.supervisor,
    required this.item, required this.gateway});
  final bool ar, supervisor;
  final PeriodicInspection item;
  final PeriodicInspectionApi gateway;
  @override
  State<_PeriodicDetailPage> createState() => _PeriodicDetailPageState();
}

class _PeriodicDetailPageState extends State<_PeriodicDetailPage> {
  final _results = <int,String>{};
  final _findings = <int,TextEditingController>{};
  final _notes = TextEditingController();
  final _review = TextEditingController();
  Uint8List? _photo;
  String? _mime, _error;
  bool _busy = false, _capturing = false, _loadingPhoto = false;

  PeriodicInspection get item => widget.item;
  bool get executes => !widget.supervisor && item.canExecute;
  bool get reviews => widget.supervisor && item.status == 'Submitted';
  String t(String a, String e) => _t(widget.ar, a, e);

  @override
  void initState() {
    super.initState();
    for (final check in item.items) {
      _findings[check.id] = TextEditingController();
    }
  }
  @override
  void dispose() {
    for (final c in _findings.values) { c.dispose(); }
    _notes.dispose(); _review.dispose();
    super.dispose();
  }

  Future<void> _capture() async {
    if (_busy || _capturing) return;
    setState(() { _capturing = true; _error = null; });
    try {
      final file = await ImagePicker().pickImage(source: ImageSource.camera,
        preferredCameraDevice: CameraDevice.rear, maxWidth: 1280, maxHeight: 1280, imageQuality: 70);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      final jpeg = bytes.length >= 16 && bytes[0] == 255 && bytes[1] == 216 && bytes[2] == 255 &&
        bytes[bytes.length-2] == 255 && bytes[bytes.length-1] == 217;
      final png = bytes.length >= 16 &&
        List.generate(8, (i) => bytes[i]).join(',') == '137,80,78,71,13,10,26,10';
      if (bytes.length > 768000 || (!jpeg && !png)) {
        setState(() => _error = t('حجم أو نوع الصورة غير مدعوم، أعد التصوير.',
          'Unsupported or oversized photo. Retake it.'));
        return;
      }
      setState(() { _photo = bytes; _mime = jpeg ? 'image/jpeg' : 'image/png'; });
    } catch (e) {
      if (mounted) setState(() => _error = t('تعذر فتح الكاميرا: ', 'Could not open camera: ') + e.toString());
    } finally {
      if (mounted) setState(() => _capturing = false);
    }
  }

  Future<void> _viewPhoto() async {
    if (_loadingPhoto || _busy) return;
    setState(() { _loadingPhoto = true; _error = null; });
    try {
      final image = await widget.gateway.photo(item.id);
      if (!mounted) return;
      await showDialog<void>(context: context, builder: (ctx) => Dialog(
        child: Padding(padding: const EdgeInsets.all(12), child: Column(
          mainAxisSize: MainAxisSize.min, children: [
            Flexible(child: InteractiveViewer(child: Image.memory(image, fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => Text(t('تعذر عرض الصورة','Could not display photo'))))),
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(t('إغلاق','Close'))),
          ],
        )),
      ));
    } catch (e) {
      if (mounted) setState(() => _error = t('تعذر تحميل الصورة: ', 'Could not load evidence: ') + e.toString());
    } finally {
      if (mounted) setState(() => _loadingPhoto = false);
    }
  }

  Future<void> _perform(Future<void> Function() action) async {
    if (_busy) return;
    setState(() { _busy = true; _error = null; });
    try {
      await action();
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = t('تعذر حفظ التحديث: ', 'Could not save update: ') + e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() async {
    if (_capturing || _busy) return;
    if (item.items.any((c) => _results[c.id] == null)) {
      setState(() => _error = t('حدد نتيجة جميع نقاط التحقق.', 'Select a result for every check.'));
      return;
    }
    if (item.items.any((c) => _results[c.id] == 'Fail' && _findings[c.id]!.text.trim().isEmpty)) {
      setState(() => _error = t('اكتب ملاحظة لكل نقطة غير مطابقة.', 'Describe every failed check.'));
      return;
    }
    final photo = _photo;
    if (photo == null || _mime == null) {
      setState(() => _error = t('التقط صورة حديثة من الموقع.', 'Capture a new site photo.'));
      return;
    }
    await _perform(() => widget.gateway.submit(item.id, {
      'results': [for (final c in item.items) {
        'itemId': c.id, 'result': _results[c.id], 'notes': _findings[c.id]!.text.trim(),
      }],
      'executionNotes': _notes.text.trim(),
      'evidence': {'mimeType': _mime, 'base64': base64Encode(photo)},
    }));
  }

  Future<void> _reviewAction(String decision) async {
    if (_busy) return;
    final notes = _review.text.trim();
    if (decision != 'Approved' && notes.isEmpty) {
      setState(() => _error = t('أدخل السبب أولاً.', 'Enter the reason first.'));
      return;
    }
    final approval = decision == 'Approved';
    final message = approval
      ? t('سيتم حفظ نتيجة التفتيش وإنشاء الموعد القادم. الاعتماد يوثق الفحص ولا يعني أن الموقع خالٍ من المخاطر.',
          'Save the inspection result and schedule the next occurrence. Approval records the inspection; it does not certify that the site is hazard-free.')
      : decision == 'Cancelled'
        ? t('سيتم إلغاء هذه المهمة وإيقاف إنشاء دورات لاحقة لها.', 'Cancel this task and stop its future occurrences.')
        : t('ستعود المهمة للفني لإعادة التفتيش.', 'Return the task to the technician for another inspection.');
    final confirmed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: Text(approval ? t('اعتماد نتيجة التفتيش','Approve inspection')
        : decision == 'Cancelled' ? t('إلغاء المهمة','Cancel inspection') : t('إعادة التفتيش','Return inspection')),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t('رجوع','Back'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(t('تأكيد','Confirm'))),
      ],
    ));
    if (!mounted || confirmed != true) return;
    await _perform(() => decision == 'Cancelled' ? widget.gateway.cancel(item.id, notes)
      : widget.gateway.review(item.id, decision, notes));
  }

  Future<void> _assignment() async {
    final changed = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) =>
      _PeriodicAssignmentPage(ar: widget.ar, item: item, gateway: widget.gateway)));
    if (mounted && changed == true) Navigator.pop(context, true);
  }

  Widget _editableCheck(PeriodicInspectionItem check) => CampusCard(
    padding: const EdgeInsets.all(10),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(check.name, style: const TextStyle(color: campusDark, fontWeight: FontWeight.w800)),
      const SizedBox(height: 5),
      Wrap(spacing: 8, children: [
        for (final result in ['Pass','Fail']) ChoiceChip(
          key: ValueKey('periodic_check_${check.id}_$result'),
          label: Text(result == 'Pass' ? t('مطابق','Pass') : t('غير مطابق','Fail')),
          selected: _results[check.id] == result,
          selectedColor: result == 'Pass' ? const Color(0xFFD5EEE0) : const Color(0xFFFFE3E3),
          onSelected: _busy ? null : (_) => setState(() => _results[check.id] = result),
        ),
      ]),
      TextField(controller: _findings[check.id], maxLength: 2000, maxLines: 2,
        enabled: !_busy, decoration: workflowInputDecoration(
          label: _results[check.id] == 'Fail'
            ? t('وصف الخلل (مطلوب)','Describe finding (required)')
            : t('ملاحظات (اختياري)','Notes (optional)'))),
    ]),
  );

  Widget _readOnlyCheck(PeriodicInspectionItem check) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Text(check.name, style: const TextStyle(color: campusDark, fontWeight: FontWeight.w700))),
        const SizedBox(width: 6),
        _PeriodicPill(check.result == 'Pass' ? t('مطابق','Pass')
          : check.result == 'Fail' ? t('غير مطابق','Fail') : t('بانتظار الفحص','Pending'),
          check.result == 'Pass' ? campusGreen : check.result == 'Fail' ? _red : _amber),
      ]),
      if (check.notes.isNotEmpty)
        Padding(padding: const EdgeInsets.only(top: 4), child: Text(check.notes,
          style: const TextStyle(color: campusMuted, height: 1.4))),
    ]),
  );

  @override
  Widget build(BuildContext context) => _PeriodicPage(ar: widget.ar,
    title: executes ? t('تنفيذ التفتيش','Perform inspection') : t('تفاصيل التفتيش','Inspection details'),
    busy: _busy,
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      CampusCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('#PI-${item.id}', style: const TextStyle(color: campusMuted, fontSize: 12)),
        const SizedBox(height: 5),
        Text(item.title, style: const TextStyle(color: campusDark, fontWeight: FontWeight.w900, fontSize: 18)),
        const SizedBox(height: 7),
        Wrap(spacing: 6, runSpacing: 4, children: [
          _PeriodicPill(periodicFrequencyLabel(item.frequency, widget.ar), campusGreen),
          _PeriodicPill(periodicStatusLabel(item.status, widget.ar), _amber),
          if (item.overdue) _PeriodicPill(t('متأخرة','Overdue'), _red),
        ]),
        const SizedBox(height: 9),
        _PeriodicLine(Icons.location_on_outlined, item.location),
        _PeriodicLine(Icons.calendar_month_outlined, '${t('الموعد','Due')}: ${periodicDateText(item.due)}'),
        _PeriodicLine(Icons.layers_outlined, item.team.isNotEmpty ? item.team : t('قسم غير محدد','No team')),
        _PeriodicLine(Icons.engineering_outlined, item.technician.isNotEmpty ? item.technician : t('غير مسند','Unassigned')),
        _PeriodicLine(Icons.person_outline, '${t('المشرف','Supervisor')}: ${item.supervisor}'),
        if (item.submitted != null) _PeriodicLine(Icons.send_outlined,
          '${t('تاريخ الإرسال','Submitted')}: ${periodicDateText(item.submitted!.toLocal())}'),
        if (item.approved != null) _PeriodicLine(Icons.verified_outlined,
          '${t('تاريخ الاعتماد','Approved')}: ${periodicDateText(item.approved!.toLocal())}'),
        if (item.nextDue != null) _PeriodicLine(Icons.update_outlined,
          '${t('الموعد التالي','Next due')}: ${periodicDateText(item.nextDue!)}'),
        if (item.reviewNotes.isNotEmpty) ...[
          const Divider(color: campusBorder),
          Text('${t('ملاحظات المشرف','Supervisor notes')}: ${item.reviewNotes}',
            style: const TextStyle(color: campusDark, height: 1.4)),
        ],
      ])),
      if (widget.supervisor && item.canAssign) ...[
        const SizedBox(height: 10),
        CampusAction(label: item.employeeId == null ? t('إسناد الفني','Assign technician')
          : t('تعديل الإسناد','Change assignment'), icon: Icons.engineering_outlined,
          outlined: true, onPressed: _busy ? null : _assignment),
      ],
      const SizedBox(height: 12),
      CampusCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        CampusSectionTitle(title: t('قائمة التحقق','Checklist'), icon: Icons.fact_check_outlined),
        const SizedBox(height: 8),
        if (item.items.isEmpty) Text(t('لا توجد نقاط تحقق مسجلة','No checklist items recorded'))
        else if (executes)
          for (final check in item.items) ...[_editableCheck(check), const SizedBox(height: 7)]
        else
          for (final check in item.items) ...[_readOnlyCheck(check), const Divider(height: 2, color: campusBorder)],
        if (!executes && item.notes.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text('${t('ملاحظات التنفيذ','Execution notes')}: ${item.notes}',
            style: const TextStyle(color: campusDark, height: 1.4)),
        ],
        if (item.hasPhoto && !executes) ...[
          const SizedBox(height: 10),
          CampusAction(label: t('عرض صورة التفتيش','View site photo'), icon: Icons.image_outlined,
            outlined: true, busy: _loadingPhoto, onPressed: _viewPhoto),
        ],
      ])),
      if (executes) ...[
        const SizedBox(height: 10),
        CampusCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          CampusSectionTitle(title: t('توثيق التفتيش','Inspection evidence'), icon: Icons.camera_alt_outlined),
          const SizedBox(height: 10),
          TextField(controller: _notes, enabled: !_busy, maxLength: 2000, maxLines: 3,
            decoration: workflowInputDecoration(label: t('ملاحظات عامة (اختياري)','General notes (optional)'))),
          if (_photo != null) ...[
            ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.memory(_photo!,
              height: 160, width: double.infinity, fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => Text(t('تعذر عرض الصورة','Could not display photo')))),
            const SizedBox(height: 8),
          ],
          CampusAction(key: const ValueKey('periodic_capture'),
            label: _photo == null ? t('التقاط صورة من الموقع','Capture site photo') : t('إعادة التقاط الصورة','Retake photo'),
            icon: Icons.add_a_photo_outlined, outlined: true, busy: _capturing,
            onPressed: _busy ? null : _capture),
        ])),
        const SizedBox(height: 10),
        CampusAction(key: const ValueKey('periodic_submit'), label: t('إرسال نتيجة التفتيش للمشرف','Submit inspection'),
          icon: Icons.send_outlined, busy: _busy, onPressed: _capturing ? null : _submit),
      ],
      if (reviews || (widget.supervisor && item.isOpen)) ...[
        const SizedBox(height: 12),
        CampusCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          CampusSectionTitle(title: reviews ? t('مراجعة النتيجة','Review result') : t('إدارة المهمة','Manage inspection'),
            icon: Icons.verified_outlined),
          if (reviews && item.failures > 0) ...[
            const SizedBox(height: 8),
            _PeriodicError(t('توجد نقاط غير مطابقة: ${item.failures}. راجعها واتخذ إجراء المتابعة. الاعتماد لا يؤكد سلامة الموقع.',
              'There are ${item.failures} failed checks. Review and arrange follow-up. Approval does not certify site safety.')),
          ],
          const SizedBox(height: 8),
          TextField(controller: _review, enabled: !_busy, maxLength: 2000, maxLines: 3,
            decoration: workflowInputDecoration(label: t('ملاحظات / سبب الإعادة أو الإلغاء','Notes / return or cancellation reason'))),
          if (reviews) ...[
            CampusAction(key: const ValueKey('periodic_approve'), label: t('اعتماد نتيجة التفتيش','Approve inspection result'),
              icon: Icons.check_circle_outline, busy: _busy, onPressed: () => _reviewAction('Approved')),
            const SizedBox(height: 8),
            CampusAction(label: t('إعادة للفني','Return to technician'), icon: Icons.undo,
              color: _amber, outlined: true, busy: _busy, onPressed: () => _reviewAction('Returned')),
          ] else CampusAction(label: t('إلغاء المهمة وإيقاف الدورية','Cancel and stop recurrence'),
            icon: Icons.cancel_outlined, color: _red, outlined: true, busy: _busy,
            onPressed: () => _reviewAction('Cancelled')),
        ])),
      ],
      if (_error != null) ...[const SizedBox(height: 12), _PeriodicError(_error!)],
    ]),
  );
}

class _PeriodicAssignmentPage extends StatefulWidget {
  const _PeriodicAssignmentPage({required this.ar, required this.item, required this.gateway});
  final bool ar;
  final PeriodicInspection item;
  final PeriodicInspectionApi gateway;
  @override
  State<_PeriodicAssignmentPage> createState() => _PeriodicAssignmentPageState();
}

class _PeriodicAssignmentPageState extends State<_PeriodicAssignmentPage> {
  List<SupervisorWorkerOption> _workers = [];
  String? _department, _employee, _error;
  bool _loading = true, _busy = false;
  String t(String a, String e) => _t(widget.ar, a, e);
  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final data = await widget.gateway.options();
      if (!mounted) return;
      setState(() {
        _workers = _rows(data['technicians']).map(SupervisorWorkerOption.fromApiJson)
          .whereType<SupervisorWorkerOption>().toList();
        final selected = _workers.where((w) => w.employeeId == widget.item.employeeId);
        if (selected.isNotEmpty) { _employee = selected.first.employeeId; _department = selected.first.teamKey; }
        _loading = false;
      });
    } catch (e) {
      if (mounted) setState(() { _loading = false; _error = e.toString(); });
    }
  }

  Future<void> _save() async {
    if (_busy) return;
    final selected = _workers.where((w) => w.employeeId == _employee && w.teamKey == _department);
    final teamId = selected.isEmpty ? null : int.tryParse(selected.first.teamId ?? '');
    if (teamId == null || _employee == null) {
      setState(() => _error = t('اختر القسم والفني.','Select team and technician.'));
      return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      await widget.gateway.assign(widget.item.id, teamId, _employee!);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => _PeriodicPage(ar: widget.ar,
    title: t('إسناد التفتيش','Assign inspection'), busy: _busy,
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_loading) const Center(child: CircularProgressIndicator(color: campusGreen))
      else ...[
        CampusCard(child: SupervisorTechnicianPicker(workers: _workers, isArabic: widget.ar,
          department: _department, employeeId: _employee, enabled: !_busy,
          onDepartmentChanged: (value) => setState(() { _department = value; _employee = null; }),
          onEmployeeChanged: (value) => setState(() => _employee = value))),
        const SizedBox(height: 12),
        CampusAction(label: t('حفظ الإسناد','Save assignment'), icon: Icons.check_circle_outline,
          busy: _busy, onPressed: _employee == null ? null : _save),
        if (_workers.isEmpty) ...[
          const SizedBox(height: 8),
          CampusAction(label: t('تحديث البيانات','Refresh options'), icon: Icons.refresh, onPressed: _load),
        ],
      ],
      if (_error != null) ...[const SizedBox(height: 8), _PeriodicError(_error!)],
    ]),
  );
}

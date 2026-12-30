import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:flutter/material.dart';

import 'services/session.dart';
import 'supervisor_incident_report_screen.dart';
import 'services/api_service.dart';
import 'services/incident_report_pdf_service.dart';
import 'staff_dashboard_screen.dart' show TechSignaturePadBox;

class SupervisorWorkerOption {
  final String employeeId;
  final String labelAr;
  final String labelEn;
  final String teamName; // فئة الصيانة (كهرباء، تكييف، أمن...)

  const SupervisorWorkerOption({
    required this.employeeId,
    required this.labelAr,
    required this.labelEn,
    this.teamName = '',
  });
}

/// اختيار الفني على خطوتين: فئة الصيانة ثم الشخص.
class TechnicianPicker extends StatefulWidget {
  const TechnicianPicker({
    super.key,
    required this.workers,
    required this.value,
    required this.isArabic,
    required this.enabled,
    required this.label,
    required this.onChanged,
  });

  final List<SupervisorWorkerOption> workers;
  final String? value;
  final bool isArabic;
  final bool enabled;
  final String label;
  final ValueChanged<String?> onChanged;

  @override
  State<TechnicianPicker> createState() => _TechnicianPickerState();
}

class _TechnicianPickerState extends State<TechnicianPicker> {
  String? _team;

  String t(String ar, String en) => widget.isArabic ? ar : en;

  String _teamOf(SupervisorWorkerOption w) =>
      w.teamName.isEmpty ? t('غير مصنف', 'Uncategorized') : w.teamName;

  @override
  void initState() {
    super.initState();
    // عند التعديل نبدأ بفئة الفني الحالي.
    for (final w in widget.workers) {
      if (w.employeeId == widget.value) _team = _teamOf(w);
    }
  }

  @override
  Widget build(BuildContext context) {
    final teams = widget.workers.map(_teamOf).toSet().toList()..sort();
    final members =
    widget.workers.where((w) => _teamOf(w) == _team).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<String>(
          initialValue: _team,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: t('فئة الصيانة', 'Maintenance category'),
            border: const OutlineInputBorder(),
          ),
          items: [
            for (final team in teams)
              DropdownMenuItem(
                value: team,
                child: Text(
                  team,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: widget.enabled
              ? (team) {
            if (team == _team) return;
            setState(() => _team = team);
            // تغيير الفئة يلغي اختيار الشخص السابق.
            widget.onChanged(null);
          }
              : null,
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          key: ValueKey(_team),
          initialValue: members.any((w) => w.employeeId == widget.value)
              ? widget.value
              : null,
          isExpanded: true,
          itemHeight: null,
          decoration: InputDecoration(
            labelText: widget.label,
            border: const OutlineInputBorder(),
          ),
          hint: Text(
            _team == null
                ? t('اختر الفئة أولاً', 'Choose a category first')
                : t('اختر الفني', 'Choose a technician'),
          ),
          disabledHint: Text(t('اختر الفئة أولاً', 'Choose a category first')),
          items: [
            for (final w in members)
              DropdownMenuItem(
                value: w.employeeId,
                child: Text(
                  widget.isArabic ? w.labelAr : w.labelEn,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: widget.enabled && _team != null ? widget.onChanged : null,
        ),
      ],
    );
  }
}

class SupervisorReport {
  final String id;
  final String backendReportId;
  final String titleAr;
  final String titleEn;
  final String locationAr;
  final String locationEn;
  final String reporterName;
  final String? reporterPhone;
  final String severity; // 'low', 'medium', 'high'
  String status;
  final String? taskId;
  final String? taskStatus;
  final String? deadline;
  final String? assignmentNotes;
  final bool noPartsUsed;
  final String? submissionDate;
  final List<Map<String, dynamic>> inspectionHistory;

  bool get canAssign =>
      taskId == null &&
          assignedEmployeeId == null &&
          status != 'resolved' &&
          status != 'awaiting_inspection';
  bool get canEditAssignment =>
      taskId != null &&
          ['assigned', 'reassigned'].contains(taskStatus);
  bool get canInspect => taskId != null && taskStatus == 'completed';
  String? assignedWorker; // الفني المسؤول عن البلاغ
  String? assignedEmployeeId;
  List<String>? consumedParts; // القطع المستهلكة المرفوعة من الصيانة
  String? maintenanceNote; // سبب وملاحظات الاستخدام
  String? afterRepairPhoto; // صورة بعد الإصلاح
  String? hazardPhoto;

  SupervisorReport({
    required this.id,
    required this.backendReportId,
    required this.titleAr,
    required this.titleEn,
    required this.locationAr,
    required this.locationEn,
    required this.reporterName,
    this.reporterPhone,
    required this.severity,
    required this.status,
    this.taskId,
    this.taskStatus,
    this.deadline,
    this.assignmentNotes,
    this.noPartsUsed = false,
    this.submissionDate,
    this.inspectionHistory = const [],
    this.assignedWorker,
    this.assignedEmployeeId,
    this.consumedParts,
    this.maintenanceNote,
    this.afterRepairPhoto,
    this.hazardPhoto,
  });

  String displayTitle(bool isArabic) {
    final base = isArabic ? titleAr : titleEn;
    final phone = reporterPhone?.trim();
    if (phone == null || phone.isEmpty || base.contains(phone)) {
      return base;
    }
    return isArabic ? '$base (هاتف: $phone)' : '$base (Phone: $phone)';
  }

  factory SupervisorReport.fromApiJson(Map<String, dynamic> json) {
    final loc = json['location'] is Map
        ? Map<String, dynamic>.from(json['location'] as Map)
        : <String, dynamic>{};
    final student = json['student'] is Map
        ? Map<String, dynamic>.from(json['student'] as Map)
        : <String, dynamic>{};
    final cat = json['category'] is Map
        ? Map<String, dynamic>.from(json['category'] as Map)
        : <String, dynamic>{};

    final rawId = (json['ReportID'] ?? json['reportId'] ?? json['id'] ?? 'RPT')
        .toString();
    final cleanId = rawId.replaceFirst('#', '');

    final rawStatus = (json['CurrentStatus'] ?? json['status'] ?? 'pending')
        .toString()
        .trim()
        .toLowerCase()
        .replaceAll('_', ' ');
    var normalizedStatus = switch (rawStatus) {
      'assigned' || 'in progress' => 'in_progress',
      'awaiting inspection' || 'completed' => 'awaiting_inspection',
      'reopened' => 'reassigned',
      'resolved' || 'closed' => 'resolved',
      _ => 'pending',
    };

    final rawSeverity =
    (json['RiskLevel'] ?? json['riskLevel'] ?? json['severity'] ?? 'medium')
        .toString()
        .toLowerCase();
    var normalizedSeverity = 'medium';
    if (rawSeverity.contains('high') || rawSeverity.contains('emerg')) {
      normalizedSeverity = 'high';
    } else if (rawSeverity.contains('low')) {
      normalizedSeverity = 'low';
    }

    final desc =
    (json['ProblemDescription'] ??
        json['problemDescription'] ??
        cat['CategoryName'] ??
        'بلاغ سلامة')
        .toString();

    final building = (loc['BuildingName'] ?? loc['buildingName'] ?? '')
        .toString();
    final floor = (loc['FloorLevel'] ?? loc['floorLevel'] ?? '').toString();
    final room = (loc['RoomOrDetails'] ?? loc['roomOrDetails'] ?? '')
        .toString();
    final locText = {
      building,
      floor,
      room,
    }.where((e) => e.trim().isNotEmpty).join(' - ');

    final phone =
    (json['ReporterPhone'] ??
        json['reporterPhone'] ??
        json['phone'] ??
        student['Phone'] ??
        student['phone'])
        ?.toString();

    final rawTasks = json['maintenanceTasks'] ?? json['tasks'];
    final tasks = rawTasks is List
        ? rawTasks
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList()
        : <Map<String, dynamic>>[];
    String normalizeTask(Map<String, dynamic> row) =>
        (row['TaskStatus'] ?? row['status'] ?? '')
            .toString()
            .trim()
            .toLowerCase()
            .replaceAll('_', ' ');
    final activeTasks = tasks.where(
          (row) => [
        'assigned',
        'in progress',
        'reassigned',
        'completed',
      ].contains(normalizeTask(row)),
    );
    final currentTask = activeTasks.isNotEmpty
        ? activeTasks.first
        : tasks.isNotEmpty
        ? tasks.first
        : null;
    String? workerName;
    String? workerId;
    List<String>? parsedParts;
    String? note;
    String? taskId;
    String? taskStatus;
    String? deadline;
    String? assignmentNotes;
    bool noPartsUsed = false;
    final inspectionHistory = <Map<String, dynamic>>[];

    if (currentTask != null) {
      final tMap = currentTask;
      taskId = (tMap['TaskID'] ?? tMap['taskId'] ?? tMap['id'])?.toString();
      taskStatus = normalizeTask(tMap);
      deadline = tMap['Deadline']?.toString();
      assignmentNotes = tMap['AssignmentNotes']?.toString();
      noPartsUsed = tMap['NoPartsUsed'] == true;
      normalizedStatus = switch (taskStatus) {
        'assigned' || 'in progress' => 'in_progress',
        'completed' => 'awaiting_inspection',
        'reassigned' => 'reassigned',
        'verified' => 'resolved',
        _ => normalizedStatus,
      };
      if (tMap['inspections'] is List) {
        inspectionHistory.addAll(
          (tMap['inspections'] as List).whereType<Map>().map(
                (e) => Map<String, dynamic>.from(e),
          ),
        );
        inspectionHistory.sort(
              (a, b) => (b['InspectionDate'] ?? '').toString().compareTo(
            (a['InspectionDate'] ?? '').toString(),
          ),
        );
      }
      workerId = (tMap['EmployeeID'] ?? tMap['employeeId'])?.toString();
      final tech = tMap['technician'] is Map
          ? Map<String, dynamic>.from(tMap['technician'] as Map)
          : <String, dynamic>{};
      final team = tech['team'] is Map
          ? Map<String, dynamic>.from(tech['team'] as Map)
          : <String, dynamic>{};
      final tName = (tech['FullName'] ?? tech['fullName'] ?? workerId)
          ?.toString();
      final teamName = (team['TeamName'] ?? team['teamName'])?.toString();
      workerName = (tName != null && teamName != null && teamName.isNotEmpty)
          ? '$tName ($teamName)'
          : tName;

      note = (tMap['MaintenanceNotes'] ?? tMap['maintenanceNotes'])?.toString();
      if (tMap['consumedParts'] is List) {
        parsedParts = (tMap['consumedParts'] as List)
            .map((p) {
          if (p is Map) {
            final pName = (p['PartName'] ?? p['partName'] ?? '').toString();
            final qty = (p['Quantity'] ?? p['quantity'] ?? 1).toString();
            return pName.isEmpty ? '' : '$pName ($qty)';
          }
          return p.toString();
        })
            .where((e) => e.trim().isNotEmpty)
            .toList();
      }
    }

    final rawParts = json['consumedParts'];
    if ((parsedParts == null || parsedParts.isEmpty) && rawParts is List) {
      parsedParts = rawParts
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }

    String? extractPhotoUrl(dynamic raw) {
      if (raw is! List || raw.isEmpty) return null;

      final photo = raw.first;

      if (photo is Map) {
        return (photo['ImageURL'] ??
            photo['imageUrl'] ??
            photo['url'])
            ?.toString();
      }

      return photo?.toString();
    }

    final hazardPhoto = extractPhotoUrl(
      json['photos'] ?? json['imageUrls'],
    );

    final taskPhotos = currentTask?['taskPhotos'] ?? json['taskPhotos'];

    final afterRepairPhoto =
        json['afterRepairPhoto']?.toString() ??
            extractPhotoUrl(taskPhotos);

    return SupervisorReport(
      id: '#$cleanId',
      backendReportId: cleanId,
      titleAr: desc,
      titleEn: desc,
      locationAr: locText.isEmpty ? 'الموقع الجامعي المحدد' : locText,
      locationEn: locText.isEmpty ? 'Specified Campus Location' : locText,
      reporterName:
      (student['FullName'] ??
          student['fullName'] ??
          json['reporterName'] ??
          'مُبلّغ جامعي')
          .toString(),
      reporterPhone: phone,
      severity: normalizedSeverity,
      status: normalizedStatus,
      taskId: taskId,
      taskStatus: taskStatus,
      deadline: deadline,
      assignmentNotes: assignmentNotes,
      noPartsUsed: noPartsUsed,
      submissionDate: json['SubmissionDate']?.toString(),
      inspectionHistory: inspectionHistory,
      assignedWorker: workerName,
      assignedEmployeeId: workerId,
      consumedParts: parsedParts,
      maintenanceNote: note ?? json['maintenanceNotes']?.toString(),
      afterRepairPhoto: afterRepairPhoto,
      hazardPhoto: hazardPhoto,
    );
  }
}

class SupervisorDashboardScreen extends StatefulWidget {
  final String userName;
  final String? supervisorId;
  final bool isArabic;
  final VoidCallback? onLogout;

  const SupervisorDashboardScreen({
    super.key,
    required this.userName,
    this.supervisorId,
    this.isArabic = true,
    this.onLogout,
  });

  @override
  State<SupervisorDashboardScreen> createState() =>
      _SupervisorDashboardScreenState();
}

class _SupervisorDashboardScreenState extends State<SupervisorDashboardScreen> {
  late bool _isAr;
  String _filterStatus = 'all';
  bool _isLoading = false;
  bool _isUsingFallback = false;
  bool _isLoggingOut = false;
  bool _isExportingPdf = false;
  bool _pollingReports = false;
  Future<void>? _pollFuture;
  Timer? _refreshTimer;
  String? _backendNotice;

  final List<SupervisorWorkerOption> _workersList = [];

  final List<SupervisorReport> _reports = [];

  @override
  void initState() {
    super.initState();
    _isAr = widget.isArabic;
    _loadDashboardData();
    _refreshTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted &&
          !_isLoading &&
          !_pollingReports &&
          !_isLoggingOut &&
          ModalRoute.of(context)?.isCurrent == true) {
        _pollFuture = _pollReports();
      }
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _pollReports() async {
    if (_pollingReports || _isLoading || !mounted) return;
    _pollingReports = true;
    try {
      await _loadReportsFromApi(silent: true);
    } finally {
      _pollingReports = false;
    }
  }

  String t(String ar, String en) => _isAr ? ar : en;

  String get _effectiveSupervisorId =>
      (widget.supervisorId != null && widget.supervisorId!.trim().isNotEmpty)
          ? widget.supervisorId!.trim()
          : api.user!.id;

  static List<dynamic> _extractReportList(dynamic res) {
    if (res is List) return res;
    if (res is Map) {
      for (final key in ['reports', 'data', 'items', 'tasks']) {
        final val = res[key];
        if (val is List) return val;
      }
    }
    return const [];
  }

  Future<void> _loadDashboardData() async {
    if (!mounted) return;
    if (_pollingReports) await _pollFuture;
    if (!mounted || _isLoading) return;
    setState(() {
      _isLoading = true;
      _backendNotice = null;
    });

    try {
      if (!ApiService.usesCatalog) await _loadWorkersFromTasksApi();
      if (mounted) await _loadReportsFromApi();
    } finally {
      if (mounted && _isLoading) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _loadWorkersFromTasksApi() async {
    try {
      final dynamic res = await ApiService.getMaintenanceWorkers();
      final tasks = _extractReportList(res);
      if (!mounted) return;

      final Map<String, SupervisorWorkerOption> discovered = {};

      for (final raw in tasks) {
        if (raw is! Map) continue;
        final tMap = Map<String, dynamic>.from(raw);
        final empId = (tMap['EmployeeID'] ?? tMap['employeeId'])
            ?.toString()
            .trim();
        if (empId == null || empId.isEmpty) continue;

        final tech = tMap['technician'] is Map
            ? Map<String, dynamic>.from(tMap['technician'] as Map)
            : tMap;
        final team = tech['team'] is Map
            ? Map<String, dynamic>.from(tech['team'] as Map)
            : <String, dynamic>{};
        final fullName = (tech['FullName'] ?? tech['fullName'] ?? empId)
            .toString();
        final teamName =
            (team['TeamName'] ?? team['teamName'])?.toString() ?? '';
        final label = fullName;

        discovered[empId] = SupervisorWorkerOption(
          employeeId: empId,
          labelAr: label,
          labelEn: label,
          teamName: teamName.trim(),
        );
      }

      setState(() {
        _workersList
          ..clear()
          ..addAll(discovered.values);
      });
    } catch (_) {
      // الإبقاء على القائمة الافتراضية عند تعذر جلب المهام
    }
  }

  Future<void> _loadReportsFromApi({bool silent = false}) async {
    try {
      final dynamic res = await ApiService.getDashboardReports();
      final List rawList = _extractReportList(res);
      if (!mounted || (silent && ModalRoute.of(context)?.isCurrent != true))
        return;

      final seenIds = <String>{};
      final parsed = <SupervisorReport>[];
      final discoveredWorkers = <String, SupervisorWorkerOption>{
        for (final w in _workersList) w.employeeId: w,
      };

      for (final e in rawList) {
        if (e is Map) {
          final report = SupervisorReport.fromApiJson(
            Map<String, dynamic>.from(e),
          );
          if (seenIds.add(report.backendReportId)) {
            parsed.add(report);
          }
          if (report.assignedEmployeeId != null &&
              report.assignedEmployeeId!.isNotEmpty) {
            final id = report.assignedEmployeeId!;
            final name = report.assignedWorker ?? id;
            discoveredWorkers.putIfAbsent(
              id,
                  () => SupervisorWorkerOption(
                employeeId: id,
                labelAr: name,
                labelEn: name,
              ),
            );
          }
        }
      }

      setState(() {
        _workersList
          ..clear()
          ..addAll(discoveredWorkers.values);
        _reports
          ..clear()
          ..addAll(parsed);
        _isUsingFallback = false;
        _isLoading = false;
        _backendNotice = parsed.isEmpty
            ? t(
          'لا توجد بلاغات مسجلة في قاعدة البيانات حالياً.',
          'No hazard reports in database yet.',
        )
            : null;
      });
    } catch (e) {
      if (!mounted || silent) return;
      final errMsg = e.toString().replaceFirst('Exception: ', '');
      setState(() {
        _reports.clear();
        _isUsingFallback = true;
        _isLoading = false;
        _backendNotice = t(
          'تعذر جلب البلاغات من الخادم ($errMsg).',
          'Failed to fetch reports ($errMsg).',
        );
      });
    }
  }

  List<SupervisorReport> get _filteredList {
    if (_filterStatus == 'all') return _reports;
    if (_filterStatus == 'pending')
      return _reports.where((r) => r.canAssign).toList();
    return _reports
        .where((r) => !r.canAssign && r.status == _filterStatus)
        .toList();
  }

  String _statusLabel(SupervisorReport report) => report.canAssign
      ? t('بانتظار الإسناد', 'Unassigned')
      : switch (report.status) {
    'in_progress' =>
    report.taskStatus == 'assigned'
        ? t(
      'تم الإسناد – بانتظار قبول الفني',
      'Assigned – awaiting acceptance',
    )
        : t('جاري الإصلاح', 'In repair'),
    'awaiting_inspection' => t(
      'تم الإصلاح – بانتظار الفحص',
      'Repaired – awaiting inspection',
    ),
    'reassigned' => t('أعيدت للصيانة', 'Returned to maintenance'),
    'resolved' => t('مغلقة ومعتمدة', 'Verified and closed'),
    _ => t('بانتظار الإسناد', 'Unassigned'),
  };

  Future<void> _assignWorkerDialog(
      SupervisorReport report, {
        bool edit = false,
      }) async {
    if (_isUsingFallback ||
        (edit ? !report.canEditAssignment : !report.canAssign))
      return;
    if (edit && ApiService.usesCatalog) {
      _showMessage(
        t(
          'تعديل الإسناد غير متاح على هذا الخادم',
          'Assignment editing is unavailable',
        ),
        error: true,
      );
      return;
    }
    final workers = List<SupervisorWorkerOption>.from(_workersList);
    if (workers.isEmpty) {
      _showMessage(
        t(
          'تعذر جلب الفنيين. حدّث الشاشة وحاول مجدداً.',
          'No technicians available. Refresh and retry.',
        ),
        error: true,
      );
      return;
    }
    String? employeeId =
    workers.any((w) => w.employeeId == report.assignedEmployeeId)
        ? report.assignedEmployeeId
        : null;
    final notes = TextEditingController(
      text: edit ? report.assignmentNotes ?? '' : '',
    );
    var selectedDate =
        (edit ? DateTime.tryParse(report.deadline ?? '')?.toLocal() : null) ??
            DateTime.now().add(const Duration(days: 2));
    if (DateUtils.dateOnly(selectedDate)
        .isBefore(DateUtils.dateOnly(DateTime.now()))) {
      selectedDate = DateTime.now().add(const Duration(days: 2));
    }
    bool busy = false;
    String? errorText;
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => Directionality(
          textDirection: _isAr ? TextDirection.rtl : TextDirection.ltr,
          child: AlertDialog(
            title: Text(
              edit
                  ? t('تعديل الإسناد', 'Edit assignment')
                  : t('إسناد الفني', 'Assign technician'),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(report.displayTitle(_isAr)),
                  const SizedBox(height: 14),
                  TechnicianPicker(
                    workers: workers,
                    value: employeeId,
                    isArabic: _isAr,
                    enabled: !busy,
                    label: t('الفني المسؤول', 'Technician'),
                    onChanged: (value) => setDialogState(() => employeeId = value),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.event),
                    label: Text(
                      '${t('الموعد النهائي', 'Deadline')}: ${_dateText(selectedDate)}',
                    ),
                    onPressed: busy
                        ? null
                        : () async {
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: DateUtils.dateOnly(selectedDate),
                        firstDate: DateUtils.dateOnly(DateTime.now()),
                        lastDate:
                        selectedDate.isAfter(
                          DateTime.now().add(
                            const Duration(days: 3650),
                          ),
                        )
                            ? selectedDate.add(const Duration(days: 365))
                            : DateTime.now().add(
                          const Duration(days: 3650),
                        ),
                      );
                      if (picked != null && ctx.mounted)
                        setDialogState(() => selectedDate = picked);
                    },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: notes,
                    enabled: !busy,
                    maxLines: 3,
                    maxLength: 5000,
                    decoration: InputDecoration(
                      labelText: t('ملاحظات الإسناد', 'Assignment notes'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  if (edit)
                    Text(
                      t(
                        'تبقى بيانات وقطع الإصلاح السابقة محفوظة عند تغيير الفني.',
                        'Previous repair notes and parts are retained when the technician changes.',
                      ),
                      style: const TextStyle(fontSize: 12),
                    ),
                  if (errorText != null)
                    Text(errorText!, style: const TextStyle(color: Colors.red)),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: busy ? null : () => Navigator.pop(ctx, false),
                child: Text(t('إلغاء', 'Cancel')),
              ),
              ElevatedButton(
                onPressed: busy || employeeId == null
                    ? null
                    : () async {
                  setDialogState(() {
                    busy = true;
                    errorText = null;
                  });
                  try {
                    final due = _deadlineIso(selectedDate);
                    if (edit) {
                      await ApiService.editMaintenanceAssignment(
                        taskId: report.taskId!,
                        employeeId: employeeId!,
                        deadlineIso: due,
                        assignmentNotes: notes.text.trim(),
                      );
                    } else {
                      await ApiService.assignMaintenanceTask(
                        reportId: report.backendReportId,
                        employeeId: employeeId!,
                        supervisorId: _effectiveSupervisorId,
                        deadlineIso: due,
                        maintenanceNotes: notes.text.trim(),
                      );
                    }
                    if (ctx.mounted) Navigator.pop(ctx, true);
                  } catch (e) {
                    if (ctx.mounted)
                      setDialogState(() {
                        busy = false;
                        errorText = e.toString();
                      });
                  }
                },
                child: Text(
                  busy ? t('جاري الحفظ...', 'Saving...') : t('حفظ', 'Save'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => notes.dispose());
    if (!mounted) return;
    if (saved == true) {
      _showMessage(
        edit
            ? t('تم تحديث الإسناد', 'Assignment updated')
            : t('تم الإسناد بنجاح', 'Assignment saved'),
      );
      await _loadDashboardData();
    }
  }

  void _showMessage(String message, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: error ? Colors.red.shade700 : const Color(0xFF1A5D3A),
      ),
    );
  }

  Future<void> _openInspection(SupervisorReport report) async {
    if (!report.canInspect || _isUsingFallback) return;
    if (ApiService.usesCatalog) {
      _showMessage(
        t(
          'الفحص بالصور غير مدعوم على هذا الخادم',
          'Evidence inspection is unavailable',
        ),
        error: true,
      );
      return;
    }
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => _SupervisorInspectionPage(
          report: report,
          workers: List.of(_workersList),
          supervisorId: _effectiveSupervisorId,
          isArabic: _isAr,
        ),
      ),
    );
    if (!mounted) return;
    if (result == true) {
      _showMessage(t('تم تسجيل نتيجة الفحص بنجاح', 'Inspection recorded'));
      await _loadDashboardData();
    }
  }

  Future<void> _showInspectionPhoto(String taskId, int inspectionId) async {
    try {
      final data = await ApiService.getInspectionPhoto(
        taskId: taskId,
        inspectionId: inspectionId,
      );
      final bytes = base64Decode(data['base64'] as String);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(t('صورة الفحص', 'Inspection photo')),
          content: Image.memory(bytes, fit: BoxFit.contain),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(t('إغلاق', 'Close')),
            ),
          ],
        ),
      );
    } catch (e) {
      _showMessage(
        t('تعذر فتح الصورة: $e', 'Could not open photo: $e'),
        error: true,
      );
    }
  }

  Future<void> _openDetails(SupervisorReport report) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => Directionality(
        textDirection: _isAr ? TextDirection.rtl : TextDirection.ltr,
        child: SizedBox(
          height: MediaQuery.sizeOf(ctx).height * .76,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            children: [
              Text(
                report.displayTitle(_isAr),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              SelectableText(
                report.id,
                textDirection: TextDirection.ltr,
                textAlign: _isAr ? TextAlign.right : TextAlign.left,
              ),
              Text(
                _statusLabel(report),
                style: const TextStyle(
                  color: Color(0xFF176B3A),
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Divider(height: 28),
              Text(
                '${t('الموقع', 'Location')}: ${_isAr ? report.locationAr : report.locationEn}',
              ),
              Text(
                '${t('الفني', 'Technician')}: ${report.assignedWorker ?? t('غير مسند', 'Unassigned')}',
              ),
              if (report.deadline != null)
                Text(
                  '${t('الموعد النهائي', 'Deadline')}: ${DateTime.tryParse(report.deadline!) == null ? report.deadline : _dateText(DateTime.parse(report.deadline!).toLocal())}',
                ),
              if ((report.assignmentNotes ?? '').isNotEmpty)
                Text(
                  '${t('ملاحظات الإسناد', 'Assignment notes')}: ${report.assignmentNotes}',
                ),
              if ((report.maintenanceNote ?? '').isNotEmpty)
                Text(
                  '${t('ملاحظات الإصلاح', 'Repair notes')}: ${report.maintenanceNote}',
                ),

              if ((report.hazardPhoto ?? '').isNotEmpty) ...[
                Text(
                  t('صورة البلاغ الأصلية', 'Original report photo'),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.network(
                    report.hazardPhoto!,
                    height: 200,
                    width: double.infinity,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => Text(
                      t('تعذر تحميل صورة البلاغ', 'Failed to load report photo'),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              if ((report.afterRepairPhoto ?? '').isNotEmpty) ...[
                Text(
                  t('صورة ما بعد الإصلاح', 'After-repair photo'),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.network(
                    report.afterRepairPhoto!,
                    height: 200,
                    width: double.infinity,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => Text(
                      t('تعذر تحميل صورة الإصلاح', 'Failed to load repair photo'),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],

              const SizedBox(height: 12),
              Text(
                t('القطع المستهلكة', 'Consumed parts'),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              if (report.noPartsUsed)
                Text(t('لم تستخدم قطع', 'No parts used'))
              else if (report.consumedParts?.isNotEmpty == true)
                for (final part in report.consumedParts!) Text('• $part')
              else
                Text(t('لا توجد قطع مسجلة', 'No logged parts')),
              const SizedBox(height: 12),
              if (report.canEditAssignment)
                ElevatedButton.icon(
                  onPressed: () => Navigator.pop(ctx, 'edit'),
                  icon: const Icon(Icons.edit),
                  label: Text(t('تعديل الإسناد', 'Edit assignment')),
                ),
              if (report.canInspect)
                ElevatedButton.icon(
                  onPressed: () => Navigator.pop(ctx, 'inspect'),
                  icon: const Icon(Icons.fact_check_outlined),
                  label: Text(t('بدء الفحص الميداني', 'Start inspection')),
                ),
              if (report.inspectionHistory.isNotEmpty) ...[
                const Divider(height: 28),
                Text(
                  t('سجل الفحوصات', 'Inspection history'),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                for (final inspection in report.inspectionHistory)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            inspection['FinalDecision'] == 'Approved'
                                ? t('تم الاعتماد', 'Approved')
                                : t('تم الرفض', 'Rejected'),
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          Text((inspection['InspectionDate'] ?? '').toString()),
                          if (inspection['RejectionNotes'] != null)
                            Text(inspection['RejectionNotes'].toString()),
                          if (inspection['InspectionNotes'] != null)
                            Text(inspection['InspectionNotes'].toString()),
                          if (inspection['InspectedEmployeeID'] != null)
                            Text(
                              '${t('الفني الذي تم فحص عمله', 'Inspected technician')}: ${inspection['InspectedEmployeeID']}',
                            ),
                          if (inspection['ReassignedEmployeeID'] != null)
                            Text(
                              '${t('أعيد الإسناد إلى', 'Reassigned to')}: ${inspection['ReassignedEmployeeID']}',
                            ),
                          if (inspection['EvidenceMime'] != null &&
                              report.taskId != null &&
                              inspection['InspectionID'] is int)
                            TextButton.icon(
                              onPressed: () => _showInspectionPhoto(
                                report.taskId!,
                                inspection['InspectionID'] as int,
                              ),
                              icon: const Icon(Icons.photo_outlined),
                              label: Text(
                                t('عرض صورة الفحص', 'View inspection photo'),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'edit') await _assignWorkerDialog(report, edit: true);
    if (action == 'inspect') await _openInspection(report);
  }

  // PDF لأي بلاغ بحالته الحالية، مع التواقيع المحفوظة فقط.
  Future<void> _exportReportPdf(SupervisorReport report) async {
    if (_isExportingPdf) return;
    _isExportingPdf = true;
    try {
      bool sameReport(Map row) =>
          row['ReportID']?.toString() == report.backendReportId;
      final tasks = (await ApiService.getMaintenanceTasks())
          .where(sameReport)
          .toList();
      final incidents = (await ApiService.getIncidentReports())
          .where(sameReport)
          .toList();

      Map? task;
      for (final row in tasks) {
        if (task == null || row['TaskID']?.toString() == report.taskId) {
          task = row;
        }
      }
      final Map? incident = incidents.isEmpty ? null : incidents.first;

      Map? approval;
      final inspections = task?['inspections'];
      if (inspections is List) {
        for (final row in inspections) {
          if (row is Map && row['FinalDecision'] == 'Approved') {
            approval = row;
            break;
          }
        }
      }

      String date(Object? value) {
        final parsed = DateTime.tryParse((value ?? '').toString());
        return parsed == null ? '-' : _dateText(parsed.toLocal());
      }

      final parts = <String>[];
      final taskParts = task?['consumedParts'];
      if (taskParts is List) {
        for (final p in taskParts) {
          if (p is Map) parts.add('${p['PartName']} (x${p['Quantity']})');
        }
      }
      final latestInspection =
      inspections is List && inspections.isNotEmpty ? inspections.first : null;
      // بيانات البلاغ نفسه (الوصف والخطورة والصور).
      final reportRows =
      (await ApiService.getReports()).where(sameReport).toList();
      final Map? source = reportRows.isEmpty
          ? task == null
          ? null
          : task['report'] as Map?
          : reportRows.first;
      final category = source?['category'];

      final photos = IncidentReportPdfService.photosOf(source, task);
      if (task != null && latestInspection is Map) {
        try {
          final evidence = await ApiService.getInspectionPhoto(
            taskId: task['TaskID'].toString(),
            inspectionId:
            int.parse(latestInspection['InspectionID'].toString()),
          );
          photos['صورة الفحص الميداني'] = evidence['base64'].toString();
        } catch (_) {
          // التقرير يصدر حتى لو تعذّرت صورة الفحص.
        }
      }

      var supervisorName = '-';
      final incidentSupervisor = incident?['supervisor'];
      if (approval != null) {
        final id = approval['SupervisorID']?.toString() ?? '-';
        supervisorName = id == _effectiveSupervisorId ? widget.userName : id;
      } else if (incidentSupervisor is Map) {
        supervisorName = (incidentSupervisor['FullName'] ?? '-').toString();
      }

      final status = _statusLabel(report);
      await IncidentReportPdfService.exportReport(
        context: context,
        title: 'تقرير بلاغ - نظام السلامة الجامعية',
        summary: {
          'رقم البلاغ': report.id,
          'الحالة': status,
          'نوع الخطر': category is Map
              ? (category['CategoryName'] ?? '-').toString()
              : '-',
          'مستوى الخطورة': (source?['RiskLevel'] ?? '-').toString(),
          'الفني': report.assignedWorker ?? '-',
          'الموقع': report.locationAr,
          'المُبلّغ': report.reporterName,
          'تاريخ البلاغ': date(report.submissionDate),
          'تاريخ الإصلاح': date(task?['CompletionDate']),
        },
        incidents: [
          {
            'date': date(report.submissionDate),
            'location': report.locationAr,
            'category': '-',
            'status': status,
          },
        ],
        problemDescription:
        (source?['ProblemDescription'] ?? '').toString(),
        photos: photos,
        inspectionSummary: latestInspection is Map
            ? IncidentReportPdfService.describeInspection(latestInspection)
            : '',
        rootCause: (incident?['RootCause'] ?? '').toString(),
        actionsTaken: (incident?['ActionsTaken'] ?? '').toString(),
        impactAssessment: (incident?['ImpactAssessment'] ?? '').toString(),
        preventiveRecommendations:
        (incident?['PreventiveRecommendations'] ?? '').toString(),
        consumedParts: parts,
        maintenanceNotes: (task?['MaintenanceNotes'] ?? '').toString(),
        technicianName: report.assignedWorker ?? '-',
        supervisorName: supervisorName,
        technicianSignatureBase64: task?['TechnicianSignature']?.toString(),
        supervisorSignatureBase64: approval?['SupervisorSignature']?.toString(),
        fileName: 'report_${report.backendReportId}.pdf',
      );
    } catch (e) {
      _showMessage(
        t('تعذر تصدير التقرير: $e', 'Failed to export report: $e'),
        error: true,
      );
    } finally {
      _isExportingPdf = false;
    }
  }

  Future<void> _logout() async {
    if (_isLoggingOut) return;
    setState(() => _isLoggingOut = true);

    try {
      if (widget.onLogout != null) {
        widget.onLogout!();
        return;
      }

      await signOut();
    } finally {
      if (mounted) {
        setState(() => _isLoggingOut = false);
      }
    }
  }

  void _openIncidentModule(int initialTabIndex, {SupervisorReport? report}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => SupervisorIncidentReportMainScreen(
          userName: widget.userName,
          supervisorId: _effectiveSupervisorId,
          isArabic: _isAr,
          initialTabIndex: initialTabIndex,
          initialReport: report,
          onLogout: () {
            if (!_isLoggingOut) _logout();
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final totalCount = _reports.length;
    final pendingCount = _reports.where((r) => r.canAssign).length;
    final progressCount = _reports
        .where((r) => ['in_progress', 'reassigned'].contains(r.status))
        .length;
    final inspectionCount = _reports.where((r) => r.canInspect).length;

    return Directionality(
      textDirection: _isAr ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: const Color(0xFFF4F7F5),
        appBar: AppBar(
          backgroundColor: const Color(0xFF0E4228),
          elevation: 0,
          centerTitle: true,
          leading: IconButton(
            tooltip: t('تغيير اللغة', 'Language'),
            icon: const Icon(Icons.language, color: Colors.white),
            onPressed: () => setState(() => _isAr = !_isAr),
          ),
          title: Text(
            t('لوحة إشراف السلامة العامة', 'Safety Supervisor Dashboard'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15.5,
              fontWeight: FontWeight.bold,
            ),
          ),
          actions: [
            IconButton(
              tooltip: t('تحديث', 'Refresh'),
              icon: const Icon(Icons.refresh_rounded, color: Colors.white),
              onPressed: _loadDashboardData,
            ),
            IconButton(
              tooltip: t('تسجيل الخروج', 'Logout'),
              icon: const Icon(Icons.logout_rounded, color: Colors.white),
              onPressed: _isLoggingOut ? null : () => _logout(),
            ),
          ],
        ),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => Column(
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: constraints.maxHeight * 0.65,
                  ),
                  child: SingleChildScrollView(
                    primary: false,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          color: const Color(0xFF0E4228),
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                          child: Row(
                            children: [
                              _statBox(
                                t('إجمالي البلاغات', 'Total'),
                                totalCount.toString(),
                                Colors.white,
                              ),
                              const SizedBox(width: 10),
                              _statBox(
                                t('بانتظار الإسناد', 'Unassigned'),
                                pendingCount.toString(),
                                const Color(0xFFFBBF24),
                              ),
                              const SizedBox(width: 10),
                              _statBox(
                                t('قيد المعالجة', 'In Progress'),
                                progressCount.toString(),
                                const Color(0xFF60A5FA),
                              ),
                            ],
                          ),
                        ),
                        if (_backendNotice != null)
                          Container(
                            width: double.infinity,
                            margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: _isUsingFallback
                                  ? const Color(0xFFFEF3C7)
                                  : const Color(0xFFECFDF5),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: _isUsingFallback
                                    ? const Color(0xFFFDE68A)
                                    : const Color(0xFFA7F3D0),
                              ),
                            ),
                            child: Text(
                              _backendNotice!,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                                color: _isUsingFallback
                                    ? const Color(0xFFB45309)
                                    : const Color(0xFF047857),
                              ),
                            ),
                          ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                          child: Row(
                            children: [
                              Expanded(
                                child: Container(
                                  constraints: const BoxConstraints(
                                    minHeight: 44,
                                  ),
                                  child: ElevatedButton.icon(
                                    onPressed: () => _openIncidentModule(0),
                                    icon: const Icon(
                                      Icons.note_add_rounded,
                                      size: 18,
                                    ),
                                    label: Text(
                                      t('نموذج تقرير حادث', 'Incident Report'),
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF1A5D3A),
                                      foregroundColor: Colors.white,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Container(
                                  constraints: const BoxConstraints(
                                    minHeight: 44,
                                  ),
                                  child: OutlinedButton.icon(
                                    onPressed: () => _openIncidentModule(2),
                                    icon: const Icon(
                                      Icons.picture_as_pdf_outlined,
                                      size: 18,
                                    ),
                                    label: Text(
                                      t(
                                        'أرشيف التقارير (PDF)',
                                        'Reports Archive',
                                      ),
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: const Color(0xFF1A5D3A),
                                      side: const BorderSide(
                                        color: Color(0xFF1A5D3A),
                                        width: 1.2,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                _filterBtn('all', t('الكل', 'All')),
                                const SizedBox(width: 8),
                                _filterBtn(
                                  'pending',
                                  t('بانتظار الإسناد', 'Pending'),
                                ),
                                const SizedBox(width: 8),
                                _filterBtn(
                                  'in_progress',
                                  t('قيد العمل', 'In Progress'),
                                ),
                                const SizedBox(width: 8),
                                _filterBtn(
                                  'awaiting_inspection',
                                  t(
                                    'بانتظار الفحص ($inspectionCount)',
                                    'To inspect ($inspectionCount)',
                                  ),
                                ),
                                const SizedBox(width: 8),
                                _filterBtn(
                                  'reassigned',
                                  t('أعيدت للصيانة', 'Returned'),
                                ),
                                const SizedBox(width: 8),
                                _filterBtn(
                                  'resolved',
                                  t('المعتمدة', 'Verified'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: _loadDashboardData,
                    color: const Color(0xFF1A5D3A),
                    child: _isLoading
                        ? const Center(
                      child: CircularProgressIndicator(
                        color: Color(0xFF1A5D3A),
                      ),
                    )
                        : ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: _filteredList.length,
                      itemBuilder: (context, index) {
                        final item = _filteredList[index];
                        return Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: const Color(0xFFE5ECE8),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    flex: 3,
                                    child: Text(
                                      item.id,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textDirection: TextDirection.ltr,
                                      textAlign: _isAr
                                          ? TextAlign.right
                                          : TextAlign.left,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF6B7C72),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: _buildSeverityBadge(
                                      item.severity,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                item.displayTitle(_isAr),
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF1A2E22),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${_isAr ? item.locationAr : item.locationEn} • ${t('المُبلّغ:', 'By:')} ${item.reporterName}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF6B7C72),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                _statusLabel(item),
                                style: TextStyle(
                                  color: item.canInspect
                                      ? const Color(0xFFB45309)
                                      : const Color(0xFF176B3A),
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: item.assignedWorker != null
                                      ? const Color(0xFFE6F4EA)
                                      : const Color(0xFFFEF3C7),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      item.assignedWorker != null
                                          ? Icons.engineering
                                          : Icons.warning_amber_rounded,
                                      size: 16,
                                      color: item.assignedWorker != null
                                          ? const Color(0xFF135233)
                                          : const Color(0xFFD97706),
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        item.assignedWorker != null
                                            ? '${t('الفني المسؤول:', 'Assigned to:')} ${item.assignedWorker}'
                                            : t(
                                          'لم يتم إسناد الفني بعد',
                                          'Not assigned to any technician yet',
                                        ),
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                          color:
                                          item.assignedWorker != null
                                              ? const Color(0xFF135233)
                                              : const Color(0xFFD97706),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (item.consumedParts != null &&
                                  item.consumedParts!.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF4F7F5),
                                    borderRadius: BorderRadius.circular(
                                      10,
                                    ),
                                    border: Border.all(
                                      color: const Color(0xFFE5ECE8),
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          const Icon(
                                            Icons.build_circle_outlined,
                                            size: 16,
                                            color: Color(0xFF1A5D3A),
                                          ),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: Text(
                                              t(
                                                'القطع المستهلكة الموثقة من الفني:',
                                                'Consumed Parts from Worker:',
                                              ),
                                              style: const TextStyle(
                                                fontSize: 12,
                                                fontWeight:
                                                FontWeight.bold,
                                                color: Color(0xFF1A2E22),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      ...item.consumedParts!.map(
                                            (part) => Padding(
                                          padding: const EdgeInsets.only(
                                            right: 22,
                                            top: 2,
                                          ),
                                          child: Text(
                                            '• $part',
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              color: Color(0xFF15803D),
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ),
                                      if (item.maintenanceNote !=
                                          null) ...[
                                        const SizedBox(height: 4),
                                        Text(
                                          '${t('ملاحظات الصيانة والسبب:', 'Reason & Notes:')} ${item.maintenanceNote}',
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: Color(0xFF6B7C72),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  OutlinedButton.icon(
                                    onPressed: () => _openDetails(item),
                                    icon: const Icon(
                                      Icons.info_outline,
                                      size: 16,
                                    ),
                                    label: Text(
                                      t(
                                        'بيانات البلاغ',
                                        'Report details',
                                      ),
                                    ),
                                  ),
                                  if (item.canAssign)
                                    ElevatedButton.icon(
                                      onPressed: () =>
                                          _assignWorkerDialog(item),
                                      icon: const Icon(
                                        Icons.assignment_ind_rounded,
                                        size: 16,
                                      ),
                                      label: Text(
                                        t(
                                          'إسناد الفني',
                                          'Assign technician',
                                        ),
                                      ),
                                    ),
                                  if (item.canInspect)
                                    ElevatedButton.icon(
                                      onPressed: () =>
                                          _openInspection(item),
                                      icon: const Icon(
                                        Icons.fact_check_outlined,
                                        size: 16,
                                      ),
                                      label: Text(
                                        t(
                                          'فحص الإصلاح',
                                          'Inspect repair',
                                        ),
                                      ),
                                    ),
                                  OutlinedButton.icon(
                                    onPressed: () =>
                                        _exportReportPdf(item),
                                    icon: const Icon(
                                      Icons.picture_as_pdf_outlined,
                                      size: 16,
                                    ),
                                    label: Text(t('عرض PDF', 'View PDF')),
                                  ),
                                  if (item.status == 'resolved')
                                    OutlinedButton.icon(
                                      onPressed: () =>
                                          _openIncidentModule(
                                            0,
                                            report: item,
                                          ),
                                      icon: const Icon(
                                        Icons.description_outlined,
                                        size: 16,
                                      ),
                                      label: Text(
                                        t(
                                          'تقرير الحادث',
                                          'Incident report',
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _statBox(String label, String count, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Text(
              count,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(fontSize: 11, color: Colors.white70),
            ),
          ],
        ),
      ),
    );
  }

  Widget _filterBtn(String value, String label) {
    final active = _filterStatus == value;
    return GestureDetector(
      onTap: () => setState(() => _filterStatus = value),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: active ? const Color(0xFF1A5D3A) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: active ? const Color(0xFF1A5D3A) : const Color(0xFFE5ECE8),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: active ? Colors.white : const Color(0xFF4A5D52),
          ),
        ),
      ),
    );
  }

  Widget _buildSeverityBadge(String severity) {
    if (severity == 'high') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: const Color(0xFFFEE2E2),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          t('خطورة عالية', 'High'),
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: Color(0xFFDC2626),
          ),
        ),
      );
    }
    if (severity == 'low') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: const Color(0xFFDCFCE7),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          t('منخفضة', 'Low'),
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: Color(0xFF15803D),
          ),
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF3C7),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        t('متوسطة', 'Medium'),
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: Color(0xFFD97706),
        ),
      ),
    );
  }
}

String _dateText(DateTime value) =>
    '${value.year}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

String _deadlineIso(DateTime value) => DateTime(
  value.year,
  value.month,
  value.day,
  23,
  59,
  59,
).toUtc().toIso8601String();

class _SupervisorInspectionPage extends StatefulWidget {
  final SupervisorReport report;
  final List<SupervisorWorkerOption> workers;
  final String supervisorId;
  final bool isArabic;

  const _SupervisorInspectionPage({
    required this.report,
    required this.workers,
    required this.supervisorId,
    required this.isArabic,
  });

  @override
  State<_SupervisorInspectionPage> createState() =>
      _SupervisorInspectionPageState();
}

class _SupervisorInspectionPageState extends State<_SupervisorInspectionPage> {
  final _checks = List<bool>.filled(5, false);
  final _notes = TextEditingController();
  final _reason = TextEditingController();
  final _picker = ImagePicker();
  Uint8List? _photo;
  String? _mime;
  String? _signature;
  String _decision = 'Approved';
  String? _employee;
  DateTime _deadline = DateTime.now().add(const Duration(days: 2));
  bool _busy = false;
  bool _capturing = false;
  String? _error;

  String t(String ar, String en) => widget.isArabic ? ar : en;

  @override
  void initState() {
    super.initState();
    if (widget.workers.any(
          (w) => w.employeeId == widget.report.assignedEmployeeId,
    )) {
      _employee = widget.report.assignedEmployeeId;
    }
  }

  @override
  void dispose() {
    _notes.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _takePhoto() async {
    if (_capturing || _busy) return;
    setState(() {
      _capturing = true;
      _error = null;
    });
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.camera,
        preferredCameraDevice: CameraDevice.rear,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 70,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      final isJpeg =
          bytes.length > 4 &&
              bytes[0] == 255 &&
              bytes[1] == 216 &&
              bytes[2] == 255 &&
              bytes[bytes.length - 2] == 255 &&
              bytes[bytes.length - 1] == 217;
      final isPng =
          bytes.length > 16 &&
              bytes[0] == 137 &&
              bytes[1] == 80 &&
              bytes[2] == 78 &&
              bytes[3] == 71 &&
              bytes[4] == 13 &&
              bytes[5] == 10 &&
              bytes[6] == 26 &&
              bytes[7] == 10;
      if (bytes.length > 768000 || (!isJpeg && !isPng)) {
        setState(
              () => _error = t(
            'الصورة غير مدعومة أو كبيرة جداً. أعد التصوير.',
            'Unsupported or oversized photo. Retake it.',
          ),
        );
        return;
      }
      setState(() {
        _photo = bytes;
        _mime = isJpeg ? 'image/jpeg' : 'image/png';
        _checks[3] = false;
      });
    } catch (e) {
      if (mounted)
        setState(
              () => _error = t(
            'تعذر التقاط الصورة: $e',
            'Could not capture photo: $e',
          ),
        );
    } finally {
      if (mounted) setState(() => _capturing = false);
    }
  }

  Future<void> _submit() async {
    if (_busy || _capturing) return;
    final photo = _photo;
    if (photo == null || _mime == null) {
      setState(
            () => _error = t(
          'التقط صورة من الموقع أولاً.',
          'Take a site photo first.',
        ),
      );
      return;
    }
    final approved = _decision == 'Approved';
    if (approved && !_checks.every((v) => v)) {
      setState(
            () => _error = t(
          'يجب تأكيد جميع نقاط الفحص قبل الاعتماد.',
          'All checks must pass before approval.',
        ),
      );
      return;
    }
    if (approved && _signature == null) {
      setState(
            () => _error = t(
          'وقّع قبل اعتماد الإصلاح.',
          'Sign before approving the repair.',
        ),
      );
      return;
    }
    if (!approved && (_reason.text.trim().isEmpty || _employee == null)) {
      setState(
            () => _error = t(
          'اكتب سبب الرفض واختر الفني لإعادة الإسناد.',
          'Enter a rejection reason and choose a technician.',
        ),
      );
      return;
    }
    if (_notes.text.length > 5000 || _reason.text.length > 5000) {
      setState(
            () => _error = t('الملاحظات طويلة جداً.', 'Notes are too long.'),
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ApiService.inspectMaintenanceTask(
        taskId: widget.report.taskId!,
        supervisorId: widget.supervisorId,
        finalDecision: _decision,
        isSiteSafe: _checks[0],
        isFullyRepaired: _checks[1],
        noRemainingHazards: _checks[2],
        photosMatch: _checks[3],
        partsVerified: _checks[4],
        evidenceBase64: base64Encode(photo),
        evidenceMime: _mime!,
        supervisorSignature: approved ? _signature : null,
        inspectionNotes: _notes.text.trim(),
        rejectionNotes: approved ? null : _reason.text.trim(),
        reassignEmployeeId: approved ? null : _employee,
        reassignmentDeadline: approved ? null : _deadlineIso(_deadline),
      );
      if (!mounted) return;
      setState(() => _busy = false);
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = t('تعذر حفظ الفحص: $e', 'Inspection failed: $e');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final report = widget.report;
    final labels = [
      t('الموقع آمن', 'The site is safe'),
      t('تم الإصلاح بالكامل', 'Repair is complete'),
      t('لا توجد مخاطر متبقية', 'No remaining hazards'),
      t(
        'صورة الفحص تطابق الحالة الفعلية للموقع',
        'The photo matches the actual site',
      ),
      t(
        'تم التحقق من القطع أو تأكيد عدم استخدامها',
        'Parts verified or no parts used confirmed',
      ),
    ];
    return Directionality(
      textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: PopScope(
        canPop: !_busy,
        child: Scaffold(
          backgroundColor: const Color(0xFFF4F7F5),
          appBar: AppBar(
            backgroundColor: const Color(0xFF0E4228),
            foregroundColor: Colors.white,
            title: Text(
              t('الفحص الميداني للإصلاح', 'On-site repair inspection'),
            ),
          ),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _section([
                    Text(
                      report.displayTitle(widget.isArabic),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(widget.isArabic ? report.locationAr : report.locationEn),
                    Text(
                      '${t('الفني', 'Technician')}: ${report.assignedWorker ?? ''}',
                    ),
                    if ((report.maintenanceNote ?? '').isNotEmpty)
                      Text(
                        '${t('ملاحظات الفني', 'Technician notes')}: ${report.maintenanceNote}',
                      ),
                    const Divider(),
                    Text(
                      t('القطع المستخدمة', 'Consumed parts'),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    if (report.noPartsUsed)
                      Text(t('لم تستخدم قطع', 'No parts used'))
                    else if (report.consumedParts?.isNotEmpty == true)
                      for (final part in report.consumedParts!) Text('• $part')
                    else
                      Text(t('لا توجد قطع مسجلة', 'No logged parts')),
                  ]),
                  const SizedBox(height: 12),
                  _section([
                    Text(
                      t('صورة الفحص (مطلوبة)', 'Inspection photo (required)'),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (_photo != null)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.memory(
                          _photo!,
                          height: 205,
                          width: double.infinity,
                          fit: BoxFit.contain,
                        ),
                      ),
                    OutlinedButton.icon(
                      onPressed: _busy || _capturing ? null : _takePhoto,
                      icon: const Icon(Icons.camera_alt_outlined),
                      label: Text(
                        _capturing
                            ? t('جاري فتح الكاميرا...', 'Opening camera...')
                            : _photo == null
                            ? t('التقاط صورة من الموقع', 'Capture site photo')
                            : t('إعادة التصوير', 'Retake photo'),
                      ),
                    ),
                    if (_photo != null)
                      TextButton(
                        onPressed: _busy || _capturing
                            ? null
                            : () => setState(() {
                          _photo = null;
                          _mime = null;
                          _checks[3] = false;
                        }),
                        child: Text(t('حذف الصورة', 'Remove photo')),
                      ),
                  ]),
                  const SizedBox(height: 12),
                  _section([
                    Text(
                      t('قائمة التحقق', 'Inspection checklist'),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    for (var i = 0; i < labels.length; i++)
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        activeColor: const Color(0xFF176B3A),
                        title: Text(labels[i]),
                        value: _checks[i],
                        onChanged: _busy
                            ? null
                            : (value) =>
                            setState(() => _checks[i] = value ?? false),
                      ),
                    TextField(
                      controller: _notes,
                      enabled: !_busy,
                      maxLines: 3,
                      maxLength: 5000,
                      decoration: InputDecoration(
                        labelText: t(
                          'ملاحظات الفحص (اختياري)',
                          'Inspection notes (optional)',
                        ),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 12),
                  _section([
                    Text(
                      t('نتيجة الفحص', 'Inspection decision'),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        ChoiceChip(
                          label: Text(t('اعتماد الإصلاح', 'Approve')),
                          selected: _decision == 'Approved',
                          onSelected: _busy
                              ? null
                              : (_) => setState(() => _decision = 'Approved'),
                        ),
                        ChoiceChip(
                          label: Text(
                            t('رفض وإعادة الإسناد', 'Reject & reassign'),
                          ),
                          selected: _decision == 'Rejected',
                          onSelected: _busy
                              ? null
                              : (_) => setState(() => _decision = 'Rejected'),
                        ),
                      ],
                    ),
                    if (_decision == 'Rejected') ...[
                      const SizedBox(height: 12),
                      TextField(
                        controller: _reason,
                        enabled: !_busy,
                        maxLines: 3,
                        maxLength: 5000,
                        decoration: InputDecoration(
                          labelText: t(
                            'سبب الرفض (مطلوب)',
                            'Rejection reason (required)',
                          ),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TechnicianPicker(
                        workers: widget.workers,
                        value: _employee,
                        isArabic: widget.isArabic,
                        enabled: !_busy,
                        label: t('الفني لإعادة الإسناد', 'Reassign technician'),
                        onChanged: (value) => setState(() => _employee = value),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.event),
                        label: Text(
                          '${t('موعد الإصلاح الجديد', 'New deadline')}: ${_dateText(_deadline)}',
                        ),
                        onPressed: _busy
                            ? null
                            : () async {
                          final date = await showDatePicker(
                            context: context,
                            initialDate: DateUtils.dateOnly(_deadline),
                            firstDate: DateUtils.dateOnly(DateTime.now()),
                            lastDate: DateTime.now().add(
                              const Duration(days: 3650),
                            ),
                          );
                          if (date != null && mounted)
                            setState(() => _deadline = date);
                        },
                      ),
                    ],
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          _error!,
                          style: const TextStyle(color: Color(0xFFB91C1C)),
                        ),
                      ),
                    if (_decision == 'Approved') ...[
                      const SizedBox(height: 12),
                      TechSignaturePadBox(
                        title: t('توقيع المشرف', 'Supervisor signature'),
                        initialBase64: _signature,
                        onChanged: (value) => setState(() => _signature = value),
                      ),
                    ],
                    const SizedBox(height: 8),
                    ElevatedButton(
                      onPressed: _busy || _capturing ? null : _submit,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _decision == 'Approved'
                            ? const Color(0xFF176B3A)
                            : const Color(0xFFB91C1C),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      child: Text(
                        _busy
                            ? t('جاري حفظ الفحص...', 'Saving inspection...')
                            : _decision == 'Approved'
                            ? t(
                          'اعتماد الفحص وإغلاق البلاغ',
                          'Approve and close report',
                        )
                            : t(
                          'رفض الفحص وإعادة الإسناد',
                          'Reject and reassign',
                        ),
                      ),
                    ),
                  ]),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _section(List<Widget> children) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: const Color(0xFFE5ECE8)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}
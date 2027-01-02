import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:flutter/material.dart';

import 'services/session.dart';
import 'supervisor_incident_report_screen.dart';
import 'services/api_service.dart';
import 'staff_dashboard_screen.dart' show TechSignaturePadBox;
import 'widgets/campus_design.dart';
import 'widgets/report_review_panel.dart';
import 'widgets/supervisor_design.dart';

import 'widgets/supervisor_workflow.dart';
import 'widgets/repair_rating_panel.dart';
import 'screens/campus_notifications_screen.dart';
import 'screens/admin_dashboard_screen.dart';
export 'widgets/supervisor_workflow.dart' show SupervisorWorkerOption;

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
  final String? categoryName;
  final bool isEmergency;
  final String? assignedTeamId, assignedTeamName;
  final List<Map<String, dynamic>> inspectionHistory;
  final List<Map<String, dynamic>> linkedReports;

  int get submissionCount => 1 + linkedReports.length;

  bool get isRejected =>
      const ['duplicate', 'not_worthy', 'false'].contains(reviewDecision);

  /// بلاغ رفضه المشرف قبل الإسناد: لا يُسند ويظهر في قسم «مستبعدة».
  bool get isExcluded =>
      isRejected && taskId == null && assignedEmployeeId == null && status != 'resolved';

  bool get canAssign =>
      !isRejected &&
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
    this.categoryName,
    this.isEmergency = false,
    this.assignedTeamId,
    this.assignedTeamName,
    this.inspectionHistory = const [],
    this.linkedReports = const [],
    this.assignedWorker,
    this.assignedEmployeeId,
    this.consumedParts,
    this.maintenanceNote,
    this.afterRepairPhoto,
    this.hazardPhoto,
    this.reviewDecision,
  });

  /// تقييم المشرف: accepted / duplicate / not_worthy / false أو null قبل التقييم.
  final String? reviewDecision;

  String displayTitle(bool isArabic) {
    final base = isArabic ? titleAr : titleEn;
    final phone = reporterPhone?.trim();
    if (phone == null || phone.isEmpty || base.contains(phone)) {
      return base;
    }
    return isArabic ? '$base (هاتف: $phone)' : '$base (Phone: $phone)';
  }

  /// عنوان مختصر للبطاقة: نوع البلاغ فقط دون التفاصيل أو الهاتف.
  String shortTitle(bool isArabic) {
    final base = (isArabic ? titleAr : titleEn)
        .replaceFirst(RegExp(r'^\s*\[[^\]]*\]\s*'), '')
        .replaceAll(RegExp(r'\((?:هاتف|Phone)\s*:[^)]*\)'), '');
    return base.split(RegExp(r'\s+[-–—]\s+|:\s|\n')).first.trim();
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
    final floor = (json['FloorLevel'] ?? loc['FloorLevel'] ?? loc['floorLevel'] ?? '').toString();
    final room = (json['RoomOrDetails'] ?? loc['RoomOrDetails'] ?? loc['roomOrDetails'] ?? '')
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
    SupervisorWorkerOption? workerOption;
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
      workerOption = SupervisorWorkerOption.fromApiJson(tMap);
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
      workerId = workerOption?.employeeId ?? (tMap['EmployeeID'] ?? tMap['employeeId'])?.toString();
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
      reviewDecision: json['ReviewDecision']?.toString(),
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
      submissionDate: (json['SubmissionDate'] ?? json['submissionDate'])?.toString(),
      categoryName: (cat['CategoryName'] ?? cat['categoryName'] ?? json['categoryName'])?.toString(),
      isEmergency: json['IsEmergency'] == true || json['isEmergency'] == true ||
          cleanId.toUpperCase().startsWith('SOS-'),
      assignedTeamId: workerOption?.teamId,
      assignedTeamName: workerOption?.teamName,
      inspectionHistory: inspectionHistory,
      linkedReports: json['duplicateReports'] is List
          ? [for (final item in json['duplicateReports'] as List)
              if (item is Map && item['ReportID'] is String)
                Map<String, dynamic>.from(item)]
          : const [],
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
  final Future<List<Map<String, dynamic>>> Function()? loadReports;
  final Future<List<Map<String, dynamic>>> Function()? loadWorkers;
  final Future<void> Function(String primaryId, String childId)? separateLinkedReport;

  const SupervisorDashboardScreen({
    super.key,
    required this.userName,
    this.supervisorId,
    this.isArabic = true,
    this.onLogout,
    this.loadReports,
    this.loadWorkers,
    this.separateLinkedReport,
  });

  @override
  State<SupervisorDashboardScreen> createState() =>
      _SupervisorDashboardScreenState();
}

class _SupervisorDashboardScreenState extends State<SupervisorDashboardScreen> {
  late bool _isAr;
  final _workspaceKey = GlobalKey<SupervisorIncidentReportMainScreenState>();
  int _activeTab = 0;
  String _filterStatus = 'all';
  bool _showClosed = false; // قسم البلاغات المغلقة مطوي افتراضياً
  bool _showExcluded = false;
  bool _isLoading = false;
  bool _isUsingFallback = false;
  bool _isLoggingOut = false;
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
          _activeTab == 0 &&
          !_isLoading &&
          !_pollingReports &&
          !_isLoggingOut &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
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

  bool get _usesWorkerDirectory => widget.loadWorkers != null ||
      (widget.loadReports == null && !ApiService.usesCatalog);

  Future<void> _loadDashboardData() async {
    if (!mounted) return;
    if (_pollingReports) await _pollFuture;
    if (!mounted || _isLoading) return;
    setState(() {
      _isLoading = true;
      _backendNotice = null;
    });

    try {
      final workersReady = _usesWorkerDirectory
          ? _loadWorkersFromTasksApi()
          : Future<void>.value();
      // Both calls are read-only. Fetch in parallel but merge in the same
      // order as before so assigned technicians keep their full labels.
      await _loadReportsFromApi(workersReady: workersReady);
      await workersReady;
    } finally {
      if (mounted && _isLoading) {
        setState(() => _isLoading = false);
      }
    }
  }

  // Use the team's shorter technician labels in both assignment flows.
  // Retain the employee ID in the label only when names collide within a
  // department, so the supervisor cannot inadvertently choose the wrong person.
  List<SupervisorWorkerOption> _workersForPicker() {
    final counts = <(String, String, String), int>{};
    for (final worker in _workersList) {
      final ar = worker.displayName ?? worker.labelAr;
      final en = worker.displayName ?? worker.labelEn;
      final key = (worker.teamKey, ar, en);
      counts.update(key, (n) => n + 1, ifAbsent: () => 1);
    }
    return [
      for (final worker in _workersList)
        _pickerOption(worker, counts),
    ];
  }

  SupervisorWorkerOption _pickerOption(
      SupervisorWorkerOption worker,
      Map<(String, String, String), int> counts,
      ) {
    final ar = worker.displayName ?? worker.labelAr;
    final en = worker.displayName ?? worker.labelEn;
    final duplicate = (counts[(worker.teamKey, ar, en)] ?? 0) > 1;
    return SupervisorWorkerOption(
      employeeId: worker.employeeId,
      labelAr: duplicate ? '$ar (${worker.employeeId})' : ar,
      labelEn: duplicate ? '$en (${worker.employeeId})' : en,
      teamId: worker.teamId,
      teamName: worker.teamName,
    );
  }

  Set<String> _busyEmployeeIds({String? excludeReportId}) {
    final busy = <String>{};
    for (final r in _reports) {
      if (excludeReportId != null && r.backendReportId == excludeReportId) {
        continue;
      }
      final id = r.assignedEmployeeId?.trim();
      if (id == null || id.isEmpty) continue;
      if (r.status == 'in_progress' ||
          r.status == 'reassigned' ||
          r.status == 'awaiting_inspection') {
        busy.add(id);
      }
    }
    return busy;
  }

  Future<void> _loadWorkersFromTasksApi() async {
    try {
      final dynamic res = await (widget.loadWorkers?.call() ?? ApiService.getMaintenanceWorkers());
      final discovered = <String, SupervisorWorkerOption>{};
      for (final raw in _extractReportList(res)) {
        if (raw is! Map) continue;
        final worker = SupervisorWorkerOption.fromApiJson(Map<String, dynamic>.from(raw));
        if (worker != null) discovered[worker.employeeId] = worker;
      }
      if (!mounted) return;
      setState(() {
        _workersList
          ..clear()
          ..addAll(discovered.values);
      });
    } catch (_) {
      if (mounted) setState(() => _workersList.clear());
    }
  }

  Future<void> _loadReportsFromApi({
    bool silent = false,
    Future<void>? workersReady,
  }) async {
    try {
      final dynamic res = await (widget.loadReports?.call() ?? ApiService.getDashboardReports());
      if (workersReady != null) await workersReady;
      final List rawList = _extractReportList(res);
      if (!mounted ||
          (silent && (_activeTab != 0 || ModalRoute.of(context)?.isCurrent != true))) {
        return;
      }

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
          if (!_usesWorkerDirectory && report.assignedEmployeeId != null &&
              report.assignedEmployeeId!.isNotEmpty) {
            final id = report.assignedEmployeeId!;
            final name = report.assignedWorker ?? id;
            discoveredWorkers.putIfAbsent(
              id,
                  () => SupervisorWorkerOption(
                employeeId: id,
                labelAr: name,
                labelEn: name,
                teamId: report.assignedTeamId,
                teamName: report.assignedTeamName,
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

  String _reviewLabel(String? decision) => switch (decision) {
    'accepted' => t('مقبول', 'Accepted'),
    'duplicate' => t('مكرر', 'Duplicate'),
    'not_worthy' => t('غير مستحق', 'Not worthy'),
    'false' => t('غير صحيح', 'Incorrect'),
    _ => '',
  };

  String _statusLabel(SupervisorReport report) => report.isExcluded
      ? t('مستبعد – لا يحتاج إسناد', 'Excluded – no assignment')
      : report.canAssign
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
    if (edit && widget.loadReports == null && ApiService.usesCatalog) {
      _showMessage(
        t(
          'تعديل الإسناد غير متاح على هذا الخادم',
          'Assignment editing is unavailable',
        ),
        error: true,
      );
      return;
    }
    final workers = _workersForPicker();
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
    String? department = SupervisorTechnicianPicker.departmentFor(workers, employeeId);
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
    final busyIds = _busyEmployeeIds(
      excludeReportId: edit ? report.backendReportId : null,
    );
    bool busy = false;
    String? errorText;
    ModalRoute<bool>? assignmentRoute;
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        assignmentRoute = ModalRoute.of<bool>(ctx);
        return StatefulBuilder(
          builder: (ctx, setDialogState) => Directionality(
            textDirection: _isAr ? TextDirection.rtl : TextDirection.ltr,
            child: PopScope(
              canPop: !busy,
              child: Dialog(
                backgroundColor: Colors.white,
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
                constraints: const BoxConstraints(maxWidth: 500),
                child: SingleChildScrollView(
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    WorkflowDialogBanner(
                      title: edit ? t('تعديل الإسناد', 'Edit assignment') : t('إسناد الفني', 'Assign technician'),
                      subtitle: report.displayTitle(_isAr),
                      onClose: busy ? null : () => Navigator.pop(ctx, false),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 9, 16, 18),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        SupervisorTechnicianPicker(
                          workers: workers, isArabic: _isAr, department: department,
                          employeeId: employeeId, busyEmployeeIds: busyIds, enabled: !busy,
                          onDepartmentChanged: (value) => setDialogState(() {
                            department = value;
                            employeeId = null;
                          }),
                          onEmployeeChanged: (value) => setDialogState(() => employeeId = value),
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: campusGreen,
                            minimumSize: const Size(0, 52),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                            side: const BorderSide(color: Color(0xFFB6D5C4)),
                          ),
                          icon: const Icon(Icons.event_outlined),
                          label: Text('${t('الموعد النهائي', 'Deadline')}: ${_dateText(selectedDate)}',
                              textAlign: TextAlign.center),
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
                        WorkflowHeading(label: t('ملاحظات الإسناد', 'Assignment notes'), icon: Icons.edit_outlined),
                        const SizedBox(height: 8),
                        TextField(
                          controller: notes, enabled: !busy, maxLines: 3, maxLength: 5000,
                          decoration: workflowInputDecoration(hint: t('أدخل ملاحظات الإسناد...', 'Enter assignment notes...')),
                        ),
                        if (edit)
                          Text(t('تبقى بيانات وقطع الإصلاح السابقة محفوظة عند تغيير الفني.',
                              'Previous repair notes and parts are retained when the technician changes.'),
                              style: const TextStyle(fontSize: 12, color: campusMuted)),
                        if (errorText != null)
                          Text(errorText!, style: const TextStyle(color: supervisorRed)),
                        const SizedBox(height: 12),
                        Row(children: [
                          Expanded(child: ElevatedButton.icon(
                            key: const ValueKey('supervisor_assignment_save'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: campusGreen, foregroundColor: Colors.white,
                              minimumSize: const Size(0, 48),
                              disabledBackgroundColor: campusBorder,
                              shape: const StadiumBorder(),
                            ),
                            icon: const Icon(Icons.check_circle_outline),
                            label: Text(busy ? t('جاري الحفظ...', 'Saving...') : t('حفظ', 'Save')),
                            onPressed: busy || employeeId == null || department == null ||
                                SupervisorTechnicianPicker.departmentFor(workers, employeeId) != department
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

                          )),
                          const SizedBox(width: 10),
                          Expanded(child: OutlinedButton(
                            key: const ValueKey('supervisor_assignment_cancel'),
                            style: OutlinedButton.styleFrom(foregroundColor: campusGreen,
                                minimumSize: const Size(0, 48), shape: const StadiumBorder()),
                            onPressed: busy ? null : () => Navigator.pop(ctx, false),
                            child: Text(t('إلغاء', 'Cancel')),
                          )),
                        ]),
                      ]),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        );
      },
    );
    await assignmentRoute?.completed;
    notes.dispose();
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
    if (widget.loadReports == null && ApiService.usesCatalog) {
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
          workers: _workersForPicker(),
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

  String _reportDepartment(SupervisorReport report) {
    for (final worker in _workersList) {
      if (worker.employeeId == report.assignedEmployeeId) {
        return worker.departmentLabel(_isAr);
      }
    }
    final name = report.assignedTeamName;
    if (name != null && name.isNotEmpty) return name;
    if (report.assignedTeamId != null) return '${t('قسم', 'Team')} #${report.assignedTeamId}';
    return t('غير محدد', 'Not specified');
  }

  String _reportDate(String? raw) {
    if (raw == null || raw.isEmpty) return '—';
    final date = DateTime.tryParse(raw);
    return date == null ? raw : _dateText(date.toLocal());
  }

  String _reportType(SupervisorReport report) => report.isEmergency
      ? t('طوارئ', 'Emergency')
      : (report.categoryName ?? t('بلاغ سلامة', 'Safety report'));

  /// نوع البلاغ على البطاقة، مع تحديد نوع الطوارئ إن عُرف.
  String _cardType(SupervisorReport report) {
    final type = _reportType(report);
    if (!report.isEmergency) return type;
    final text = report.titleEn.toLowerCase();
    if (text.contains('fire') || text.contains('حريق')) return '$type - ${t('حريق', 'Fire')}';
    if (text.contains('medical') || text.contains('طبي')) return '$type - ${t('طبية', 'Medical')}';
    if (text.contains('security') || text.contains('أمن')) return '$type - ${t('أمنية', 'Security')}';
    return type;
  }

  IconData _reportIcon(SupervisorReport report) {
    final title = report.titleEn.toLowerCase();
    if (report.isEmergency && (title.contains('medical') || title.contains('طبي'))) {
      return Icons.medical_services_outlined;
    }
    if (report.isEmergency && title.contains('voice')) return Icons.record_voice_over_outlined;
    return Icons.warning_amber_rounded;
  }

  Widget _basicReportInfo(BuildContext context, SupervisorReport report) {
    final date = DateTime.tryParse(report.submissionDate ?? '')?.toLocal();
    final time = date == null ? '—' : MaterialLocalizations.of(context)
        .formatTimeOfDay(TimeOfDay.fromDateTime(date));
    final entries = <(IconData, String, String)>[
      (Icons.event_outlined, t('تاريخ البلاغ', 'Report date'), _reportDate(report.submissionDate)),
      (Icons.notifications_active_outlined, t('نوع البلاغ', 'Report type'), _reportType(report)),
      (Icons.warning_amber_rounded, t('الأولوية', 'Priority'),
      report.severity == 'high' ? t('عالية', 'High') : report.severity == 'low' ? t('منخفضة', 'Low') : t('متوسطة', 'Medium')),
      (Icons.person_outline, t('الفني', 'Technician'), report.assignedWorker ?? t('غير مسند', 'Unassigned')),
      (Icons.layers_outlined, t('القسم', 'Department'), _reportDepartment(report)),
      (Icons.schedule, t('وقت البلاغ', 'Report time'), time),
    ];
    return SupervisorPanel(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      WorkflowHeading(label: t('المعلومات الأساسية', 'Basic information'), icon: Icons.info_outline),
      const SizedBox(height: 12),
      LayoutBuilder(builder: (context, c) {
        final scaled = MediaQuery.textScalerOf(context).scale(14);
        final columns = c.maxWidth >= 285 && scaled <= 16 ? 3 : c.maxWidth >= 180 && scaled <= 21 ? 2 : 1;
        final width = (c.maxWidth - (columns - 1) * 6) / columns;
        return Wrap(spacing: 6, runSpacing: 6, children: [
          for (var i=0; i<entries.length; i++)
            SizedBox(width: width, child: Container(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 5),
              decoration: BoxDecoration(
                  color: i == 2 && report.severity == 'high' ? const Color(0xFFFFE8E8) : const Color(0xFFF1F8F4),
                  borderRadius: BorderRadius.circular(11)),
              child: Column(children: [
                Icon(entries[i].$1, color: i == 2 && report.severity == 'high' ? supervisorRed : campusGreen, size: 22),
                const SizedBox(height: 4),
                Text(entries[i].$2, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: campusMuted)),
                const SizedBox(height: 3),
                Text(entries[i].$3, textAlign: TextAlign.center,
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13,
                        color: i == 2 && report.severity == 'high' ? supervisorRed : campusDark)),
              ]),
            )),
        ]);
      }),
    ]));
  }

  Widget _linkedReportsPanel(BuildContext sheetContext, SupervisorReport report) {
    return SupervisorPanel(
      key: const ValueKey('supervisor_linked_reports_panel'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        WorkflowHeading(label: t('البلاغات المرتبطة', 'Linked submissions'), icon: Icons.link_outlined),
        const SizedBox(height: 8),
        Text(t('${report.submissionCount} بلاغات عن هذه المشكلة • مهمة صيانة واحدة',
          '${report.submissionCount} submissions about this issue • one repair'),
          style: const TextStyle(color: campusGreen, fontWeight: FontWeight.w700)),
        const SizedBox(height: 7),
        Text(t('راجع البلاغات المرتبطة. افصل أي بلاغ إذا تبيّن أنه يتعلق بمشكلة مختلفة.',
          'Review linked submissions. Separate any report if it concerns a different issue.'),
          style: const TextStyle(color: campusMuted, fontSize: 12)),
        for (final row in report.linkedReports) ...[
          const Divider(height: 18),
          Material(
            type: MaterialType.transparency,
            child: ExpansionTile(
              key: ValueKey('linked_report_${row['ReportID']}'),
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 8),
              title: Text(
                row['student'] is Map
                    ? ((row['student'] as Map)['FullName'] ?? t('مُبلّغ جامعي', 'Campus reporter')).toString()
                    : t('مُبلّغ جامعي', 'Campus reporter'),
                style: const TextStyle(color: campusDark, fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                (row['ProblemDescription'] ?? '').toString(),
                maxLines: 2, overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: campusMuted, fontSize: 12),
              ),
              expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SelectableText('#${row['ReportID']}', textDirection: TextDirection.ltr,
                  style: const TextStyle(fontSize: 11, color: campusMuted)),
                const SizedBox(height: 6),
                Text((row['ProblemDescription'] ?? '').toString(),
                  style: const TextStyle(color: campusDark, fontSize: 13)),
                const SizedBox(height: 6),
                Text(_reportDate(row['SubmissionDate']?.toString()),
                  style: const TextStyle(color: campusMuted, fontSize: 12)),
                Text(row['DuplicateMatchMethod'] == 'GEMINI'
                  ? t('مطابقة دلالية بالذكاء الاصطناعي', 'AI semantic match')
                  : t('مطابقة وصف البلاغ والموقع', 'Matching report description and location'),
                  style: const TextStyle(color: campusGreen, fontSize: 12)),
                if (row['photos'] is List)
                  for (final photo in row['photos'] as List)
                    if (photo is Map && photo['ImageURL'] is String && (photo['ImageURL'] as String).isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.network(photo['ImageURL'] as String,
                            height: 140, fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => Text(t('تعذر تحميل صورة البلاغ', 'Failed to load report photo'),
                              style: const TextStyle(color: campusMuted))),
                        ),
                      ),
                TextButton.icon(
                  key: ValueKey('separate_linked_${row['ReportID']}'),
                  style: TextButton.styleFrom(foregroundColor: supervisorRed),
                  icon: const Icon(Icons.link_off_outlined),
                  label: Text(t('فصل البلاغ', 'Separate report')),
                  onPressed: () async {
                    final confirmed = await showDialog<bool>(
                      context: sheetContext,
                      builder: (dialogContext) => AlertDialog(
                        title: Text(t('فصل البلاغ؟', 'Separate this report?')),
                        content: Text(t('سيظهر البلاغ مستقلاً بانتظار المراجعة، ولن تُحذف بياناته أو صوره.',
                          'The submission will appear as a separate pending report. Its data and photos will be retained.')),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(t('إلغاء', 'Cancel'))),
                          FilledButton(
                            key: const ValueKey('confirm_separate_report'),
                            onPressed: () => Navigator.pop(dialogContext, true),
                            child: Text(t('تأكيد الفصل', 'Confirm separation'))),
                        ],
                      ),
                    );
                    if (confirmed == true && sheetContext.mounted) {
                      Navigator.pop(sheetContext, 'separate:${row['ReportID']}');
                    }
                  },
                ),
              ],
            ),
          ),
        ],
      ]),
    );
  }

  Future<void> _openDetails(SupervisorReport report) async {
    final assigned = report.assignedEmployeeId != null || report.taskId != null;
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: campusBg,
      constraints: const BoxConstraints(maxWidth: 700),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(25))),
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => Directionality(
        textDirection: _isAr ? TextDirection.rtl : TextDirection.ltr,
        child: SizedBox(
          height: MediaQuery.sizeOf(ctx).height * .76,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 28),
            children: [
              SupervisorPanel(
                corner: true,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(child: SelectableText(report.id, textDirection: TextDirection.ltr,
                        textAlign: _isAr ? TextAlign.right : TextAlign.left,
                        style: const TextStyle(fontSize: 12, color: campusMuted, fontWeight: FontWeight.w600))),
                    const SizedBox(width: 8),
                    Flexible(child: SupervisorPill(
                        label: _statusLabel(report),
                        color: report.status == 'resolved' ? campusGreen : supervisorRed,
                        background: report.status == 'resolved' ? supervisorMint : const Color(0xFFFFE2E2),
                        icon: report.status == 'resolved' ? Icons.check_circle_outline : Icons.handyman_outlined)),
                  ]),
                  const SizedBox(height: 17),
                  Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                    Container(width: 56, height: 56, decoration: BoxDecoration(color: supervisorMint,
                        borderRadius: BorderRadius.circular(17)),
                        child: Icon(_reportIcon(report), color: campusGreen, size: 32)),
                    const SizedBox(width: 10),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(report.displayTitle(_isAr), style: const TextStyle(fontSize: 19,
                          fontWeight: FontWeight.w900, color: campusDark, height: 1.25)),
                      const SizedBox(height: 4),
                      Text(_reportType(report), style: const TextStyle(color: campusMuted)),
                    ])),
                  ]),
                  const SizedBox(height: 10),
                ]),
              ),
              const SizedBox(height: 12),
              if (isSupervisor) ...[
                ReportReviewPanel(
                  isArabic: _isAr,
                  decision: report.reviewDecision,
                  severity: report.isEmergency && report.reviewDecision == null
                      ? 'high'
                      : report.severity,
                  onSave: (decision, level) => Navigator.pop(ctx, 'review:$decision:$level'),
                ),
                const SizedBox(height: 12),
              ],
              if (report.linkedReports.isNotEmpty) ...[
                _linkedReportsPanel(ctx, report),
                const SizedBox(height: 12),
              ],
              if (!assigned) ...[
                _basicReportInfo(ctx, report),
                const SizedBox(height: 12),
                SupervisorPanel(child: WorkflowValueRow(label: t('الموقع', 'Location'),
                    value: _isAr ? report.locationAr : report.locationEn, icon: Icons.location_on_outlined, tinted: true, stack: true)),
                const SizedBox(height: 12),
                SupervisorPanel(child: WorkflowValueRow(label: t('القطع المستهلكة', 'Consumed parts'),
                    value: _partsText(report, _isAr), icon: Icons.inventory_2_outlined, tinted: true, stack: true)),
              ] else ...[
                SupervisorPanel(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  WorkflowHeading(label: t('تفاصيل البلاغ', 'Report details'), icon: Icons.info_outline),
                  const Divider(height: 20),
                  WorkflowValueRow(label: t('الموقع', 'Location'), value: _isAr ? report.locationAr : report.locationEn, icon: Icons.location_on_outlined),
                  const Divider(height: 1),
                  WorkflowValueRow(label: t('الفني المسؤول', 'Responsible technician'), value: report.assignedWorker ?? t('غير مسند', 'Unassigned'), icon: Icons.people_outline),
                  const Divider(height: 1),
                  WorkflowValueRow(label: t('القسم', 'Department'), value: _reportDepartment(report), icon: Icons.layers_outlined),
                  const Divider(height: 1),
                  WorkflowValueRow(label: t('الموعد النهائي', 'Deadline'), value: _reportDate(report.deadline), icon: Icons.event_outlined),
                  const Divider(height: 1),
                  WorkflowValueRow(label: t('القطع المستهلكة', 'Consumed parts'), value: _partsText(report, _isAr), icon: Icons.inventory_2_outlined),
                ])),
              ],
              if ((report.assignmentNotes ?? '').trim().isNotEmpty || (report.maintenanceNote ?? '').trim().isNotEmpty) ...[
                const SizedBox(height: 12),
                SupervisorPanel(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if ((report.assignmentNotes ?? '').trim().isNotEmpty)
                    WorkflowValueRow(label: t('ملاحظات الإسناد', 'Assignment notes'), value: report.assignmentNotes!,
                        icon: Icons.edit_note, stack: true),
                  if ((report.maintenanceNote ?? '').trim().isNotEmpty)
                    WorkflowValueRow(label: t('ملاحظات الإصلاح', 'Repair notes'), value: report.maintenanceNote!,
                        icon: Icons.handyman_outlined, stack: true),
                ])),
              ],
              const SizedBox(height: 12),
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


              if (report.status == 'resolved' && isSupervisor) ...[
                RepairRatingPanel(
                  reportId: report.backendReportId,
                  isArabic: widget.isArabic,
                  readOnly: true,
                ),
                const SizedBox(height: 16),
              ],
              if (report.canEditAssignment)
                SupervisorButton(label: t('تعديل الإسناد', 'Edit assignment'),
                    icon: Icons.edit_outlined, onPressed: () => Navigator.pop(ctx, 'edit')),
              if (report.canInspect)
                SupervisorButton(label: t('بدء الفحص الميداني', 'Start inspection'),
                    icon: Icons.fact_check_outlined, onPressed: () => Navigator.pop(ctx, 'inspect')),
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
    if (action != null && action.startsWith('review:')) {
      final parts = action.split(':');
      try {
        await ApiService.reviewReport(report.backendReportId, parts[1], parts[2]);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:
          Text(t('تم حفظ تقييم البلاغ', 'Report review saved'))));
      } catch (_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:
          Text(t('تعذر حفظ التقييم. حاول مرة أخرى.', 'Unable to save the review. Try again.'))));
      }
      if (mounted) await _loadDashboardData();
    }
    if (action != null && action.startsWith('separate:')) {
      try {
        final separate = widget.separateLinkedReport ?? ApiService.separateLinkedReport;
        await separate(report.backendReportId, action.substring('separate:'.length));
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:
          Text(t('تم فصل البلاغ بنجاح', 'Report separated successfully'))));
      } catch (_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:
          Text(t('تعذر فصل البلاغ. حدّث البيانات وحاول مرة أخرى.', 'Unable to separate the report. Refresh and try again.'))));
      }
      if (mounted) await _loadDashboardData();
    }
  }

  Future<void> _logout() async {
    if (_isLoggingOut) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('تسجيل الخروج', 'Sign out')),
        content: Text(t('هل تريد تسجيل الخروج من الحساب؟', 'Sign out of this account?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(t('إلغاء', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(t('خروج', 'Sign out')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || _isLoggingOut) return;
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

  void _openIncidentModule(int tabIndex, {SupervisorReport? report}) {
    _workspaceKey.currentState?.openTab(
      tabIndex,
      reportId: report?.backendReportId,
    );
  }

  @override
  Widget build(BuildContext context) {
    return SupervisorIncidentReportMainScreen(
      key: _workspaceKey,
      userName: widget.userName,
      supervisorId: _effectiveSupervisorId,
      isArabic: _isAr,
      dashboard: _buildDashboard(context),
      onTabChanged: (index) {
        _activeTab = index;
        if (index == 0 && mounted && !_isLoggingOut) {
          _loadDashboardData();
        }
      },
      onLogout: () {
        if (!_isLoggingOut) _logout();
      },
    );
  }

  /// في «الكل» تُقسم البلاغات حسب الأولوية، والأحدث أولاً داخل كل قسم.
  List<Object> _dashboardRows(List<SupervisorReport> reports) {
    final sorted = [...reports]..sort(
        (a, b) => (b.submissionDate ?? '').compareTo(a.submissionDate ?? ''));
    if (_filterStatus != 'all') return sorted;
    int group(SupervisorReport r) {
      if (r.isExcluded) return 5;
      if (r.status == 'resolved') return 4;
      if (r.isEmergency || r.backendReportId.startsWith('SOS-')) return 0;
      if (r.canInspect) return 1;
      if (r.canAssign) return 2;
      return 3;
    }

    final titles = [
      t('طوارئ نشطة', 'Active emergencies'),
      t('بانتظار الفحص', 'Awaiting inspection'),
      t('بانتظار الإسناد', 'Awaiting assignment'),
      t('قيد العمل', 'In progress'),
      t('مغلقة ومعتمدة', 'Closed'),
      t('مستبعدة', 'Excluded'),
    ];
    final rows = <Object>[];
    for (var i = 0; i < titles.length; i++) {
      final items = sorted.where((r) => group(r) == i).toList();
      if (items.isEmpty) continue;
      rows.add(_SectionRow(titles[i], items.length,
          i == 0 ? supervisorRed : campusGreen,
          collapsible: i >= 4, expanded: i == 4 ? _showClosed : _showExcluded,
          excluded: i == 5));
      if (i < 4 || (i == 4 ? _showClosed : _showExcluded)) rows.addAll(items);
    }
    return rows;
  }

  Widget _sectionHeader(_SectionRow section) => InkWell(
    onTap: section.collapsible
        ? () => setState(() {
              if (section.excluded) {
                _showExcluded = !_showExcluded;
              } else {
                _showClosed = !_showClosed;
              }
            })
        : null,
    borderRadius: BorderRadius.circular(12),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      child: Row(children: [
        Container(width: 5, height: 22,
            decoration: BoxDecoration(color: section.color,
                borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 8),
        Expanded(child: Text('${section.title} (${section.count})',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: section.color))),
        if (section.collapsible) ...[
          Text(section.expanded ? t('إخفاء', 'Hide') : t('عرض', 'Show'),
              style: const TextStyle(fontSize: 13, color: campusMuted)),
          Icon(section.expanded ? Icons.expand_less : Icons.expand_more, color: campusMuted),
        ],
      ]),
    ),
  );

  Widget _buildDashboard(BuildContext context) {
    final totalCount = _reports.length;
    final pendingCount = _reports.where((r) => r.canAssign).length;
    final progressCount = _reports
        .where((r) => ['in_progress', 'reassigned'].contains(r.status))
        .length;
    final inspectionCount = _reports.where((r) => r.canInspect).length;
    final reports = _filteredList;
    final rows = _dashboardRows(reports);
    return Directionality(
      textDirection: _isAr ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: campusBg,
        appBar: supervisorHeader(context,
          title: t('لوحة إشراف السلامة العامة', 'Safety Supervisor Dashboard'),
          subtitle: t('متابعة البلاغات وإدارة السلامة', 'Monitor reports and campus safety'),
          actions: [
            CampusNotificationBell(
              receiverId: widget.supervisorId ?? activeUser?.id ?? '',
              receiverRole: 'supervisor', compact: true, color: Colors.white,
              label: t('الإشعارات', 'Notifications'),
              onOpen: () => Navigator.push(context, MaterialPageRoute(
                builder: (_) => CampusNotificationsScreen(isArabic: _isAr,
                    receiverId: widget.supervisorId ?? activeUser?.id ?? '',
                    receiverRole: 'supervisor'),
              )),
            ),
            if (canAccessAdminDashboard)
              SupervisorHeaderAction(
                icon: Icons.admin_panel_settings_rounded,
                label: t('لوحة الإدارة', 'Admin Dashboard'),
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => AdminDashboardScreen(isArabic: _isAr),
                    ),
                  );
                },
              ),
            SupervisorHeaderAction(icon: Icons.language_rounded,
                label: t('تغيير اللغة', 'Language'),
                onPressed: () => setState(() => _isAr = !_isAr)),
            SupervisorHeaderAction(icon: Icons.refresh_rounded,
                label: t('تحديث', 'Refresh'),
                onPressed: _isLoading ? null : _loadDashboardData),
            SupervisorHeaderAction(icon: Icons.logout_rounded,
                label: t('تسجيل الخروج', 'Logout'),
                onPressed: _isLoggingOut ? null : _logout),
          ],
        ),
        body: LayoutBuilder(builder: (context, constraints) {
          final gutter = supervisorGutter(constraints.maxWidth);
          return RefreshIndicator(
            onRefresh: _loadDashboardData,
            color: campusGreen,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(gutter, 7, gutter, 13),
                  sliver: SliverToBoxAdapter(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Expanded(child: SupervisorStatCard(
                            label: t('إجمالي البلاغات', 'Total'), value: '$totalCount',
                            icon: Icons.layers_outlined, color: campusGreen, tint: supervisorMint,
                          )),
                          const SizedBox(width: 8),
                          Expanded(child: SupervisorStatCard(
                            label: t('بانتظار الإسناد', 'Unassigned'), value: '$pendingCount',
                            icon: Icons.hourglass_empty_rounded, color: supervisorAmber, tint: supervisorAmberLight,
                          )),
                          const SizedBox(width: 8),
                          Expanded(child: SupervisorStatCard(
                            label: t('قيد المعالجة', 'In Progress'), value: '$progressCount',
                            icon: Icons.handyman_outlined, color: supervisorBlue, tint: supervisorMint,
                          )),
                        ]),
                        if (_backendNotice != null) ...[
                          const SizedBox(height: 10),
                          SupervisorPanel(color: _isUsingFallback ? supervisorAmberLight : supervisorMint,
                              child: Text(_backendNotice!, style: TextStyle(
                                  fontSize: 12, color: _isUsingFallback ? supervisorAmber : campusGreen))),
                        ],
                        const SizedBox(height: 14),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          clipBehavior: Clip.hardEdge,
                          child: Row(children: [
                            _filterBtn('all', t('الكل', 'All')),
                            _filterBtn('pending', t('بانتظار الإسناد', 'Pending')),
                            _filterBtn('in_progress', t('قيد العمل', 'In Progress')),
                            _filterBtn('awaiting_inspection',
                                t('بانتظار الفحص ($inspectionCount)', 'To inspect ($inspectionCount)')),
                            _filterBtn('reassigned', t('أعيدت للصيانة', 'Returned')),
                            _filterBtn('resolved', t('المعتمدة', 'Verified')),
                          ]),
                        ),
                      ],
                    ),
                  ),
                ),
                if (_isLoading && reports.isEmpty)
                  const SliverToBoxAdapter(child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 32),
                    child: Center(child: CircularProgressIndicator(color: campusGreen)),
                  ))
                else if (reports.isEmpty)
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 12),
                    sliver: SliverToBoxAdapter(child: SupervisorPanel(
                      child: Column(children: [
                        const Icon(Icons.inbox_outlined, size: 34, color: campusGreen),
                        const SizedBox(height: 8),
                        Text(t('لا توجد بلاغات في هذا التصنيف', 'No reports in this filter'),
                            textAlign: TextAlign.center, style: const TextStyle(color: campusMuted)),
                        if (_isUsingFallback) ...[
                          const SizedBox(height: 10),
                          SupervisorButton(label: t('إعادة المحاولة', 'Retry'),
                              icon: Icons.refresh_rounded, onPressed: _loadDashboardData),
                        ],
                      ]),
                    )),
                  )
                else
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 12),
                    sliver: SliverList(delegate: SliverChildBuilderDelegate(
                          (context, index) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: switch (rows[index]) {
                          final SupervisorReport report => _reportCard(report),
                          final _SectionRow section => _sectionHeader(section),
                          _ => const SizedBox.shrink(),
                        },
                      ),
                      childCount: rows.length,
                    )),
                  ),
                const SupervisorFooterSliver(),
              ],
            ),
          );
        }),
      ),
    );
  }

  Widget _reportCard(SupervisorReport item) {
    final waiting = item.canAssign || item.canInspect;
    final statusColor = waiting ? supervisorAmber : campusGreen;
    final statusTint = waiting ? supervisorAmberLight : supervisorMint;
    final statusIcon = item.canInspect ? Icons.fact_check_outlined
        : item.canAssign ? Icons.hourglass_empty_rounded
        : item.status == 'resolved' ? Icons.check_circle_outline : Icons.handyman_outlined;
    final hasWorker = item.assignedWorker != null;
    final workerColor = hasWorker ? campusGreen : supervisorAmber;
    final isSos = item.isEmergency || item.backendReportId.startsWith('SOS-');
    final title = _isAr ? item.titleAr : item.titleEn;
    final isFire = title.contains('حريق') || title.toLowerCase().contains('fire');
    final actions = <Widget>[
      SupervisorButton(key: ValueKey('supervisor_details_${item.backendReportId}'),
          label: t('بيانات البلاغ', 'Report details'), icon: Icons.info_outline,
          onPressed: () => _openDetails(item), outlined: true, color: supervisorPurple),
      if (item.canAssign)
        SupervisorButton(key: ValueKey('supervisor_assign_${item.backendReportId}'), label: t('إسناد الفني', 'Assign technician'),
            icon: Icons.assignment_ind_rounded, onPressed: () => _assignWorkerDialog(item)),
      if (item.canInspect)
        SupervisorButton(label: t('فحص الإصلاح', 'Inspect repair'),
            icon: Icons.fact_check_outlined, onPressed: () => _openInspection(item)),
      if (item.status == 'resolved' && !isSos)
        SupervisorButton(label: t('تقرير الحادث', 'Incident report'), icon: Icons.description_outlined,
            outlined: true, onPressed: () => _openIncidentModule(1, report: item)),
      if (isSos && item.status == 'resolved')
        SupervisorButton(label: t('عرض PDF', 'View PDF'), icon: Icons.picture_as_pdf_outlined,
            outlined: true, color: supervisorPurple,
            onPressed: () => _openIncidentModule(1, report: item)),
    ];
    final card = SupervisorPanel(
      key: ValueKey('supervisor_report_${item.backendReportId}'),
      accent: campusGreen,
      corner: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (isSos) ...[
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: SupervisorPill(label: t('خطورة طارئة', 'Emergency'),
                color: Colors.white, background: supervisorRed, icon: Icons.emergency_rounded),
          ),
          const SizedBox(height: 10),
          Row(children: [
            Container(
              width: 52, height: 52,
              decoration: BoxDecoration(color: const Color(0xFFFDE6E6),
                  borderRadius: BorderRadius.circular(14)),
              child: Icon(isFire ? Icons.local_fire_department_rounded : _reportIcon(item),
                  color: supervisorRed, size: 32),
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(item.shortTitle(_isAr),
                maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(
                fontSize: 18, height: 1.3, fontWeight: FontWeight.w900, color: supervisorRed))),
          ]),
        ] else ...[
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: _buildSeverityBadge(item.severity),
          ),
          const SizedBox(height: 8),
          Text(item.shortTitle(_isAr), maxLines: 2, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 17, height: 1.3, fontWeight: FontWeight.w900, color: campusDark)),
        ],
        const SizedBox(height: 8),
        Row(children: [
          const Icon(Icons.category_outlined, size: 18, color: campusMuted),
          const SizedBox(width: 6),
          Expanded(child: Text('${t('نوع البلاغ:', 'Report type:')} ${_cardType(item)}',
              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: campusDark))),
        ]),
        if (item.linkedReports.isNotEmpty) ...[
          const SizedBox(height: 8),
          SupervisorPill(
            label: t('${item.submissionCount} بلاغات عن نفس المشكلة', '${item.submissionCount} submissions for the same issue'),
            color: campusGreen, background: supervisorMint, icon: Icons.link_outlined),
        ],
        const SizedBox(height: 9),
        SupervisorPill(label: _statusLabel(item), color: statusColor,
            background: statusTint, icon: statusIcon),
        if (item.reviewDecision != null) ...[
          const SizedBox(height: 8),
          SupervisorPill(
            label: '${t('التقييم:', 'Review:')} ${_reviewLabel(item.reviewDecision)}',
            color: item.isRejected ? supervisorRed : campusGreen,
            background: item.isRejected ? const Color(0xFFFDE6E6) : supervisorMint,
            icon: item.isRejected ? Icons.block : Icons.verified_outlined),
        ],
        const SizedBox(height: 9),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 10),
          decoration: BoxDecoration(
            color: hasWorker ? supervisorMint : supervisorAmberLight,
            borderRadius: BorderRadius.circular(11),
          ),
          child: Row(children: [
            Icon(hasWorker ? Icons.engineering_rounded : Icons.warning_amber_rounded,
                color: workerColor, size: 23),
            const SizedBox(width: 7),
            Expanded(child: Text(
                hasWorker
                    ? '${t('الفني المسؤول:', 'Assigned to:')} ${item.assignedWorker}'
                    : t('لم يتم إسناد الفني بعد', 'Not assigned to any technician yet'),
                style: TextStyle(fontSize: 12.5, height: 1.3, fontWeight: FontWeight.w800, color: workerColor))),
          ]),
        ),
        if (item.consumedParts != null && item.consumedParts!.isNotEmpty) ...[
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: campusBg, borderRadius: BorderRadius.circular(10)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Icon(Icons.inventory_2_outlined, color: campusGreen, size: 18),
                const SizedBox(width: 6),
                Expanded(child: Text(t('القطع المستهلكة الموثقة من الفني:', 'Consumed Parts from Worker:'),
                    style: const TextStyle(fontSize: 12, color: campusDark, fontWeight: FontWeight.w800))),
              ]),
              for (final part in item.consumedParts!)
                Padding(padding: const EdgeInsetsDirectional.only(start: 24, top: 4),
                    child: Text('• $part', style: const TextStyle(fontSize: 12, color: campusGreen))),
              if (item.maintenanceNote != null)
                Padding(padding: const EdgeInsets.only(top: 5),
                    child: Text('${t('ملاحظات الصيانة والسبب:', 'Reason & Notes:')} ${item.maintenanceNote}',
                        style: const TextStyle(fontSize: 11.5, color: campusMuted))),
            ]),
          ),
        ],
        const SizedBox(height: 12),
        if (actions.length == 1)
          SizedBox(width: double.infinity, child: actions.single)
        else
          SupervisorActions(children: actions),
      ]),
    );
    if (!isSos || item.isExcluded) return card;
    // بلاغ الطوارئ: إطار أحمر يومض.
    // بعد الإغلاق يتوقف الوميض ويبقى إطار أحمر ثابت.
    if (item.status == 'resolved') {
      return DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: supervisorRed, width: 2),
        ),
        child: card,
      );
    }
    return _BlinkingAlert(child: card);
  }

  Widget _filterBtn(String value, String label) {
    final active = _filterStatus == value;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 7),
      child: Semantics(selected: active, button: true,
        child: Material(
          borderRadius: BorderRadius.circular(24),
          color: active ? campusGreen : Colors.white,
          elevation: 1,
          shadowColor: const Color(0x25074F35),
          child: InkWell(
            key: ValueKey('supervisor_filter_$value'),
            borderRadius: BorderRadius.circular(24),
            onTap: () => setState(() => _filterStatus = value),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              child: Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800,
                  color: active ? Colors.white : campusDark)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSeverityBadge(String severity) {
    if (severity == 'high') {
      return SupervisorPill(label: t('خطورة عالية', 'High'),
          color: supervisorRed, background: const Color(0xFFFDE6E6),
          icon: Icons.warning_amber_rounded);
    }
    if (severity == 'low') {
      return SupervisorPill(label: t('منخفضة', 'Low'), color: campusGreen,
          background: supervisorMint, icon: Icons.check_circle_outline);
    }
    return SupervisorPill(label: t('متوسطة', 'Medium'), color: supervisorAmber,
        background: supervisorAmberLight, icon: Icons.warning_amber_rounded);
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

String _partsText(SupervisorReport report, bool arabic) {
  if (report.noPartsUsed) return arabic ? 'لم تستخدم قطع' : 'No parts used';
  if (report.consumedParts?.isNotEmpty == true) {
    return report.consumedParts!.map((part) => '• $part').join('\n');
  }
  return arabic ? 'لا توجد قطع مسجلة' : 'No logged parts';
}

/// وميض أحمر حول بطاقة بلاغ الطوارئ.
class _BlinkingAlert extends StatefulWidget {
  final Widget child;

  const _BlinkingAlert({required this.child});

  @override
  State<_BlinkingAlert> createState() => _BlinkingAlertState();
}

class _BlinkingAlertState extends State<_BlinkingAlert>
    with SingleTickerProviderStateMixin {
  late final AnimationController _blink = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 600),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _blink.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _blink,
    child: RepaintBoundary(child: widget.child),
    builder: (context, child) {
      final v = _blink.value;
      return DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: supervisorRed.withValues(alpha: 0.15 + 0.75 * v),
              blurRadius: 6 + 18 * v,
              spreadRadius: 4 * v,
            ),
          ],
        ),
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: supervisorRed.withValues(alpha: 0.25 + 0.75 * v),
              width: 3,
            ),
          ),
          child: child,
        ),
      );
    },
  );
}

/// عنوان قسم في قائمة البلاغات.
class _SectionRow {
  final String title;
  final int count;
  final Color color;
  final bool collapsible;
  final bool expanded;
  final bool excluded;

  const _SectionRow(this.title, this.count, this.color,
      {required this.collapsible, this.expanded = false, this.excluded = false});
}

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
  String? _employee, _department;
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
      _department = SupervisorTechnicianPicker.departmentFor(widget.workers, _employee);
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

    const checkIcons = [
      Icons.shield_outlined, Icons.check_circle_outline, Icons.warning_amber_rounded,
      Icons.photo_outlined, Icons.inventory_2_outlined,
    ];
    return Directionality(
      textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: PopScope(
        canPop: !_busy,
        child: Scaffold(
          backgroundColor: campusBg,
          appBar: supervisorHeader(context,
              title: t('الفحص الميداني للإصلاح', 'On-site repair inspection'),
              actions: [
                SupervisorHeaderAction(icon: Icons.arrow_back_rounded,
                    label: t('رجوع', 'Back'),
                    onPressed: _busy ? null : () => Navigator.maybePop(context)),
              ]),
          body: SafeArea(
            top: false,
            child: SupervisorPageScroll(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _section([
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Container(width: 54, height: 54, decoration: BoxDecoration(color: supervisorMint,
                        borderRadius: BorderRadius.circular(15)),
                        child: const Icon(Icons.handyman_rounded, size: 30, color: campusGreen)),
                    const SizedBox(width: 10),
                    Expanded(child: Text(report.displayTitle(widget.isArabic),
                        style: const TextStyle(color: campusDark, fontSize: 17, fontWeight: FontWeight.w900, height: 1.35))),
                  ]),
                  const SizedBox(height: 8),
                  WorkflowValueRow(label: t('الموقع', 'Location'),
                      value: widget.isArabic ? report.locationAr : report.locationEn, icon: Icons.location_on_outlined, stack: true),
                  const Divider(height: 1),
                  WorkflowValueRow(label: t('الفني المسؤول', 'Responsible technician'),
                      value: report.assignedWorker ?? t('غير مسند', 'Unassigned'), icon: Icons.person_outline, stack: true),
                  const Divider(height: 1),
                  WorkflowValueRow(label: t('ملاحظات الفني', 'Technician notes'),
                      value: (report.maintenanceNote ?? '').trim().isEmpty ? '—' : report.maintenanceNote!,
                      icon: Icons.notes_rounded, stack: true),
                  const SizedBox(height: 8),
                  WorkflowValueRow(label: t('القطع المستخدمة', 'Consumed parts'), value: _partsText(report, widget.isArabic),
                      icon: Icons.inventory_2_outlined, tinted: true, stack: true),
                ]),
                const SizedBox(height: 12),
                _section([
                  WorkflowHeading(label: t('صورة الفحص (مطلوبة)', 'Inspection photo (required)'), icon: Icons.camera_alt_outlined),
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

                  WorkflowCaptureButton(
                    label: _capturing ? t('جاري فتح الكاميرا...', 'Opening camera...')
                        : _photo == null ? t('التقاط صورة من الموقع', 'Capture site photo')
                        : t('إعادة التصوير', 'Retake photo'),
                    onPressed: _busy || _capturing ? null : _takePhoto,
                  ),

                  if (_photo != null)
                    TextButton(
                      onPressed: _busy || _capturing ? null : () => setState(() {
                        _photo = null;
                        _mime = null;
                        _checks[3] = false;
                      }),
                      child: Text(t('حذف الصورة', 'Remove photo')),
                    ),
                ]),
                const SizedBox(height: 12),
                _section([
                  WorkflowHeading(label: t('قائمة التحقق', 'Inspection checklist'), icon: Icons.fact_check_outlined),
                  const SizedBox(height: 8),
                  for (var i = 0; i < labels.length; i++) ...[
                    CheckboxListTile(
                      key: ValueKey('supervisor_inspection_check_$i'),
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      activeColor: campusGreen,
                      title: Row(children: [
                        Icon(checkIcons[i], color: campusGreen, size: 22),
                        const SizedBox(width: 8),
                        Expanded(child: Text(labels[i], style: const TextStyle(fontSize: 14, height: 1.35))),
                      ]),
                      value: _checks[i],
                      onChanged: _busy ? null : (value) => setState(() => _checks[i] = value ?? false),
                    ),
                    if (i < labels.length - 1) const Divider(height: 1),
                  ],
                ]),
                const SizedBox(height: 12),
                _section([
                  WorkflowHeading(label: t('ملاحظات الفحص (اختياري)', 'Inspection notes (optional)'), icon: Icons.edit_note_rounded),
                  const SizedBox(height: 9),
                  TextField(controller: _notes, enabled: !_busy, maxLines: 3, maxLength: 5000,
                      decoration: workflowInputDecoration(hint: t('أدخل ملاحظات الفحص هنا...', 'Enter inspection notes...'))),
                ]),
                const SizedBox(height: 12),
                _section([
                  WorkflowHeading(label: t('نتيجة الفحص', 'Inspection decision'), icon: Icons.verified_outlined),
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
                      decoration: workflowInputDecoration(label: t(
                          'سبب الرفض (مطلوب)', 'Rejection reason (required)')),
                    ),
                    const SizedBox(height: 8),
                    SupervisorTechnicianPicker(
                      workers: widget.workers, isArabic: widget.isArabic,
                      department: _department, employeeId: _employee,
                      reassignment: true, enabled: !_busy,
                      onDepartmentChanged: (value) => setState(() {
                        _department = value; _employee = null;
                      }),
                      onEmployeeChanged: (value) => setState(() => _employee = value),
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
                  if (_decision == 'Approved') ...[
                    const SizedBox(height: 12),
                    AbsorbPointer(absorbing: _busy, child: TechSignaturePadBox(
                      title: t('توقيع المشرف', 'Supervisor signature'),
                      initialBase64: _signature,
                      onChanged: (value) => setState(() => _signature = value),
                    )),
                  ],

                  if (_error != null)
                    Padding(padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Text(_error!, style: const TextStyle(color: supervisorRed))),
                ]),
                const SizedBox(height: 12),
                SupervisorButton(
                  key: const ValueKey('supervisor_inspection_submit'),
                  label: _busy ? t('جاري حفظ الفحص...', 'Saving inspection...')
                      : _decision == 'Approved' ? t('اعتماد الفحص وإغلاق البلاغ', 'Approve and close report')
                      : t('رفض الفحص وإعادة الإسناد', 'Reject and reassign'),
                  icon: _decision == 'Approved' ? Icons.check_circle_outline : Icons.assignment_return_outlined,
                  color: _decision == 'Approved' ? campusGreen : supervisorRed,
                  onPressed: _busy || _capturing ? null : _submit,
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _section(List<Widget> children) => SupervisorPanel(
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
  );
}

import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'services/api_service.dart';
import 'services/incident_report_pdf_service.dart';
import 'services/session.dart';
import 'widgets/campus_design.dart';
import 'widgets/supervisor_design.dart';
import 'widgets/repair_rating_panel.dart';
import 'screens/periodic_inspections_screen.dart';
import 'screens/statistics_screen.dart';
import 'services/periodic_inspection_api.dart';
import 'services/supervisor_statistics_api.dart';

class IncidentReportData {
  String id;
  String backendId;
  String hazardType;
  String reporterName;
  String location;
  String closingDate;
  String rootCause;
  String summaryActions;
  String impactAssessment;
  String preventiveRecommendations;
  String assignedWorker;
  String approvingSupervisor;
  String reportDate;
  String status; // 'approved' (معتمد) or 'draft' (مسودة)
  String hazardStatus; // actual hazard/maintenance workflow, separate from report approval
  List<String> consumedPartsList;
  String maintenanceReasonNotes;
  String repairPhotoUrl;
  String problemDescription;
  String inspectionSummary;
  String? technicianSignatureBase64;
  String? supervisorSignatureBase64;

  IncidentReportData({
    required this.id,
    this.backendId = '',
    required this.hazardType,
    this.reporterName = '',
    required this.location,
    required this.closingDate,
    required this.rootCause,
    required this.summaryActions,
    required this.impactAssessment,
    required this.preventiveRecommendations,
    required this.assignedWorker,
    required this.approvingSupervisor,
    required this.reportDate,
    required this.status,
    this.hazardStatus = 'unknown',
    this.consumedPartsList = const <String>[],
    this.maintenanceReasonNotes = '',
    this.repairPhotoUrl = '',
    this.problemDescription = '',
    this.inspectionSummary = '',
    this.technicianSignatureBase64,
    this.supervisorSignatureBase64,
  });

  static String _formatDateOnly(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed == '—' || trimmed == '-') return '—';
    final isoPart = trimmed.split('T').first.split(' ').first;
    return isoPart.isEmpty ? '—' : isoPart;
  }

  factory IncidentReportData.fromApiJson(
      Map<String, dynamic> json, {
        String fallbackSupervisor = 'مشرف السلامة العامة',
      }) {
    final incList = json['incidentReports'] is List
        ? (json['incidentReports'] as List)
        : const <dynamic>[];
    final incFromList = incList.isNotEmpty && incList.first is Map
        ? Map<String, dynamic>.from(incList.first as Map)
        : <String, dynamic>{};

    final inc = json['incident'] is Map
        ? Map<String, dynamic>.from(json['incident'] as Map)
        : incFromList;
    final rep = json['report'] is Map
        ? Map<String, dynamic>.from(json['report'] as Map)
        : <String, dynamic>{};

    final locSource = json['location'] is Map
        ? json['location']
        : (rep['location'] is Map ? rep['location'] : null);
    final loc = locSource is Map
        ? Map<String, dynamic>.from(locSource)
        : <String, dynamic>{};

    final catSource = json['category'] is Map
        ? json['category']
        : (rep['category'] is Map ? rep['category'] : null);
    final cat = catSource is Map
        ? Map<String, dynamic>.from(catSource)
        : <String, dynamic>{};

    final rawId = (json['ReportID'] ??
        json['reportId'] ??
        rep['ReportID'] ??
        json['id'] ??
        'INC-0')
        .toString();
    final cleanId = rawId.replaceFirst('#', '');

    final building =
    (loc['BuildingName'] ?? loc['buildingName'] ?? '').toString();
    final floor = (rep['FloorLevel'] ?? json['FloorLevel'] ?? loc['FloorLevel'] ?? '').toString();
    final room = (rep['RoomOrDetails'] ?? json['RoomOrDetails'] ?? loc['RoomOrDetails'] ?? loc['roomOrDetails'] ?? '').toString();
    final locText =
    {building, floor, room}.where((e) => e.trim().isNotEmpty).join(' - ');

    final rawStatus = (inc['ReportStatus'] ??
        json['ReportStatus'] ??
        json['reportStatus'] ??
        json['status'] ??
        json['CurrentStatus'] ??
        'draft')
        .toString()
        .toLowerCase();
    final normalizedStatus =
    (rawStatus.contains('approv') || rawStatus.contains('resolv'))
        ? 'approved'
        : 'draft';

    final partsRaw = json['consumedPartsList'] ?? json['consumedParts'];
    final parts = <String>[];
    if (partsRaw is List) {
      for (final e in partsRaw) {
        if (e is Map) {
          final name = (e['PartName'] ?? e['partName'] ?? '').toString().trim();
          final qty = (e['Quantity'] ?? e['quantity'] ?? '').toString().trim();
          if (name.isNotEmpty) {
            parts.add(qty.isNotEmpty ? '$name (x$qty)' : name);
          }
        } else if (e.toString().trim().isNotEmpty) {
          parts.add(e.toString().trim());
        }
      }
    }

    String assignedWorker = (json['assignedWorker'] ?? '').toString().trim();
    String maintenanceNotes =
    (json['maintenanceReasonNotes'] ?? json['maintenanceNotes'] ?? '')
        .toString()
        .trim();
    String? taskTechSig;
    String? taskCompletionDate;

    final tasksRaw = json['maintenanceTasks'] ?? rep['maintenanceTasks'];
    if (tasksRaw is List && tasksRaw.isNotEmpty && tasksRaw.first is Map) {
      final t0 = Map<String, dynamic>.from(tasksRaw.first as Map);
      if (assignedWorker.isEmpty) {
        assignedWorker = (t0['technician']?['FullName'] ?? '').toString().trim();
      }
      if (maintenanceNotes.isEmpty) {
        maintenanceNotes = (t0['MaintenanceNotes'] ?? '').toString().trim();
      }
      taskTechSig = (t0['TechnicianSignature'] ?? '').toString().trim();
      taskCompletionDate = (t0['CompletionDate'] ?? '').toString().trim();

      if (parts.isEmpty && t0['consumedParts'] is List) {
        for (final p in (t0['consumedParts'] as List)) {
          if (p is Map) {
            final name = (p['PartName'] ?? '').toString().trim();
            final qty = (p['Quantity'] ?? '').toString().trim();
            if (name.isNotEmpty) {
              parts.add(qty.isNotEmpty ? '$name (x$qty)' : name);
            }
          }
        }
      }
    }

    final rawHazardType = (cat['CategoryName'] ??
        cat['categoryName'] ??
        json['CategoryName'] ??
        json['categoryName'] ??
        rep['CategoryName'] ??
        json['hazardCategory'] ??
        json['HazardType'] ??
        json['hazardType'] ??
        json['ProblemDescription'] ??
        'بلاغ سلامة')
        .toString()
        .trim();

    final rawReportDate = (json['reportDate'] ??
        json['SubmissionDate'] ??
        rep['SubmissionDate'] ??
        json['createdAt'] ??
        '—')
        .toString();

    final rawClosingDate = (normalizedStatus == 'approved'
        ? (inc['ApprovedAt'] ?? taskCompletionDate ?? '—')
        : (taskCompletionDate ?? '—'))
        .toString();

    final techSig = (inc['TechnicianSignature'] ??
        json['TechnicianSignature'] ??
        json['technicianSignature'] ??
        taskTechSig ??
        '')
        .toString()
        .trim();
    final supSig = (inc['SupervisorSignature'] ??
        json['SupervisorSignature'] ??
        json['supervisorSignature'] ??
        '')
        .toString()
        .trim();

    return IncidentReportData(
      id: '#$cleanId',
      backendId: cleanId,
      hazardType: rawHazardType.isEmpty ? 'بلاغ سلامة' : rawHazardType,
      reporterName: _reporterNameOf(json, rep),
      location: locText.isEmpty ? 'الموقع الجامعي' : locText,
      closingDate: _formatDateOnly(rawClosingDate),
      rootCause: (inc['RootCause'] ??
          json['RootCause'] ??
          json['rootCause'] ??
          '')
          .toString(),
      summaryActions: (inc['ActionsTaken'] ??
          json['ActionsTaken'] ??
          json['actionsTaken'] ??
          json['summaryActions'] ??
          '')
          .toString(),
      impactAssessment: (inc['ImpactAssessment'] ??
          json['ImpactAssessment'] ??
          json['impactAssessment'] ??
          '')
          .toString(),
      preventiveRecommendations: (inc['PreventiveRecommendations'] ??
          json['PreventiveRecommendations'] ??
          json['preventiveRecommendations'] ??
          '')
          .toString(),
      assignedWorker: assignedWorker.isEmpty ? 'غير محدد' : assignedWorker,
      approvingSupervisor: (inc['supervisor']?['FullName'] ??
          json['approvingSupervisor'] ??
          fallbackSupervisor)
          .toString(),
      reportDate: _formatDateOnly(rawReportDate),
      status: normalizedStatus,
      hazardStatus: _resolveHazardStatus(json, rep),
      consumedPartsList: parts.isEmpty ? const <String>[] : parts,
      maintenanceReasonNotes: maintenanceNotes,
      repairPhotoUrl:
      (json['repairPhotoUrl'] ?? json['afterRepairPhoto'] ?? '').toString(),
      technicianSignatureBase64: techSig.isEmpty ? null : techSig,
      supervisorSignatureBase64: supSig.isEmpty ? null : supSig,
    );
  }

  static String _reporterNameOf(
    Map<String, dynamic> json, Map<String, dynamic> report,
  ) {
    final student = report['student'] ?? json['student'];
    return student is Map ? (student['FullName'] ?? '').toString().trim() : '';
  }

  static String _resolveHazardStatus(
    Map<String, dynamic> json, Map<String, dynamic> report,
  ) {
    String clean(Object? value) => (value ?? '').toString().trim()
        .toLowerCase().replaceAll('_', ' ').replaceAll('-', ' ');
    String statusOf(Object? value) => switch (clean(value)) {
      'pending' || 'unassigned' => 'pending',
      'assigned' || 'in progress' => 'in_progress',
      'completed' || 'awaiting inspection' => 'awaiting_inspection',
      'reopened' || 'reassigned' => 'reassigned',
      'verified' || 'resolved' || 'closed' => 'resolved',
      _ => 'unknown',
    };
    final fallback = statusOf(report['CurrentStatus'] ??
        json['CurrentStatus'] ?? report['currentStatus'] ??
        json['currentStatus'] ?? report['status'] ?? json['status']);
    final rawTasks = json['maintenanceTasks'] ?? json['tasks'] ??
        report['maintenanceTasks'] ?? report['tasks'];
    if (rawTasks is! List) return fallback;
    final tasks = rawTasks.whereType<Map>().toList();
    if (tasks.isEmpty) return fallback;
    String taskStatus(Map row) => clean(row['TaskStatus'] ?? row['status']);
    final current = tasks.firstWhere(
      (row) => ['assigned', 'in progress', 'completed', 'reassigned']
          .contains(taskStatus(row)),
      orElse: () => tasks.first,
    );
    final fromTask = statusOf(taskStatus(current));
    return fromTask == 'unknown' ? fallback : fromTask;
  }

  Map<String, dynamic> toApiJson(String supervisorId) {
    final cleanStatus =
    status.toLowerCase() == 'approved' ? 'Approved' : 'Draft';

    return {
      'reportId': backendId.isNotEmpty ? backendId : id.replaceFirst('#', ''),
      'rootCause': rootCause.trim(),
      'actionsTaken': summaryActions.trim(),
      'impactAssessment': impactAssessment.trim(),
      'preventiveRecommendations': preventiveRecommendations.trim(),
      'reportStatus': cleanStatus,
      if (technicianSignatureBase64 != null &&
          technicianSignatureBase64!.trim().isNotEmpty)
        'technicianSignature': technicianSignatureBase64!.trim(),
      if (supervisorSignatureBase64 != null &&
          supervisorSignatureBase64!.trim().isNotEmpty)
        'supervisorSignature': supervisorSignatureBase64!.trim(),
    };
  }
}

class _IncidentReportsApiBridge {
  static Future<List<IncidentReportData>> fetchArchive(
      String supervisorId, String fallbackSupervisor) async {
    final rows = await ApiService.getIncidentReports(supervisorId: supervisorId);
    return rows
        .map((e) => IncidentReportData.fromApiJson(e,
        fallbackSupervisor: fallbackSupervisor))
        .toList();
  }

  static Future<void> saveReport(
      IncidentReportData data, String supervisorId) async {
    await ApiService.saveIncidentReport(payload: data.toApiJson(supervisorId));
  }

  static Future<void> approveReport(
      IncidentReportData data, String supervisorId) async {
    await ApiService.approveIncidentReport(
        reportId: data.backendId, supervisorId: supervisorId);
  }
}

/// The supervisor's single navigation shell. Hazard management stays in
/// the existing dashboard; incident form, archive and profile share its bar.
class SupervisorIncidentReportMainScreen extends StatefulWidget {
  final String userName;
  final String? supervisorId;
  final bool isArabic;
  final Widget dashboard;
  final ValueChanged<int>? onTabChanged;
  final VoidCallback? onLogout;

  // Optional read-only loaders let widget tests exercise navigation without
  // reaching the configured university database.
  final Future<List<IncidentReportData>> Function()? loadArchive;
  final Future<List<Map<String, dynamic>>> Function()? loadReports;
  final Future<List<Map<String, dynamic>>> Function()? loadTasks;
  final PeriodicInspectionApi periodicGateway;
  final SupervisorStatisticsGateway statisticsGateway;

  const SupervisorIncidentReportMainScreen({
    super.key,
    required this.userName,
    required this.dashboard,
    this.supervisorId,
    this.isArabic = true,
    this.onTabChanged,
    this.onLogout,
    this.loadArchive,
    this.loadReports,
    this.loadTasks,
    this.periodicGateway = const PeriodicInspectionApi(),
    this.statisticsGateway = const SupervisorStatisticsApi(),
  });

  @override
  State<SupervisorIncidentReportMainScreen> createState() =>
      SupervisorIncidentReportMainScreenState();
}

class SupervisorIncidentReportMainScreenState
    extends State<SupervisorIncidentReportMainScreen> {
  int _currentIndex = 0;
  final Set<int> _visitedModules = {};
  bool get _isAr => widget.isArabic;
  bool _isLoadingArchive = false;
  bool _hasRequestedArchive = false;
  bool _hasLoadedArchive = false;
  bool _archiveError = false;
  String? _activeReportId;

  final List<IncidentReportData> _reportsArchive = [];
  // بلاغات ما إلها تقرير بعد، ليختار المشرف منها.
  final List<IncidentReportData> _drafts = [];

  String _keyOf(IncidentReportData r) =>
      (r.backendId.isNotEmpty ? r.backendId : r.id).replaceFirst('#', '').trim();

  List<IncidentReportData> get _allReports => [..._reportsArchive, ..._drafts];

  Future<void> _loadDrafts() async {
    try {
      final rows = await (widget.loadReports?.call() ??
          ApiService.getReports());
      if (!mounted) return;
      final known = <String, IncidentReportData>{
        for (final saved in _reportsArchive) _keyOf(saved): saved,
      };
      _drafts.clear();
      for (final row in rows) {
        final draft = IncidentReportData.fromApiJson(
          {...row, 'reportStatus': 'draft'},
          fallbackSupervisor: widget.userName,
        );
        draft.problemDescription =
            (row['ProblemDescription'] ?? row['problemDescription'] ?? '').toString().trim();
        final key = _keyOf(draft);
        final saved = known[key];
        if (saved != null) {
          if (draft.hazardStatus != 'unknown') {
            saved.hazardStatus = draft.hazardStatus;
          }
          if (saved.reporterName.isEmpty) {
            saved.reporterName = draft.reporterName;
          }
          if (saved.problemDescription.isEmpty) {
            saved.problemDescription = draft.problemDescription;
          }
        } else {
          known[key] = draft;
          _drafts.add(draft);
        }
      }
    } catch (_) {
      // تبقى التقارير المحفوظة متاحة.
    }
  }

  String get _effectiveSupervisorId =>
      (widget.supervisorId != null && widget.supervisorId!.trim().isNotEmpty)
          ? widget.supervisorId!.trim()
          : api.user!.id;

  /// Card shortcuts select a real report ID. Never fall back silently to a
  /// different incident when that ID is not in the loaded data.
  void openTab(int index, {String? reportId}) {
    if (!mounted || index < 0 || index > 5) return;
    final selected = reportId?.replaceFirst('#', '').trim();
    if (_currentIndex == index &&
        (selected == null || selected == _activeReportId)) {
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _currentIndex = index;
      if (index >= 4) _visitedModules.add(index);
      if (index == 1 && selected != null && selected.isNotEmpty) {
        _activeReportId = selected;
      }
    });
    widget.onTabChanged?.call(index);
    if (index >= 1 && index <= 3 &&
        (!_hasRequestedArchive ||
            (index == 1 && selected != null && _activeReport == null))) {
      _loadArchiveFromApi();
    }
  }

  String _todayIsoDate() {
    final now = DateTime.now();
    final y = now.year.toString().padLeft(4, '0');
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  List<IncidentReportData> _dedupeReports(List<IncidentReportData> items) {
    final map = <String, IncidentReportData>{};
    for (final r in items) {
      final key = (r.backendId.isNotEmpty ? r.backendId : r.id)
          .replaceFirst('#', '')
          .trim();
      if (key.isEmpty) continue;
      final existing = map[key];
      if (existing == null) {
        map[key] = r;
        continue;
      }
      final existingApproved = existing.status == 'approved';
      final currentApproved = r.status == 'approved';
      if (currentApproved && !existingApproved) {
        r.technicianSignatureBase64 ??= existing.technicianSignatureBase64;
        r.supervisorSignatureBase64 ??= existing.supervisorSignatureBase64;
        map[key] = r;
      } else {
        existing.technicianSignatureBase64 ??= r.technicianSignatureBase64;
        existing.supervisorSignatureBase64 ??= r.supervisorSignatureBase64;
      }
    }
    return map.values.toList();
  }

  Future<void> _loadArchiveFromApi() async {
    if (!mounted || _isLoadingArchive) return;
    setState(() {
      _hasRequestedArchive = true;
      _isLoadingArchive = true;
      _archiveError = false;
    });
    try {
      final remote = await (widget.loadArchive?.call() ??
          _IncidentReportsApiBridge.fetchArchive(
            _effectiveSupervisorId,
            widget.userName,
          ));
      if (!mounted) return;
      final deduped = _dedupeReports([...remote, ..._reportsArchive]);
      _reportsArchive
        ..clear()
        ..addAll(deduped);
      await _loadDrafts();
      await _fillFromTasks();
      if (mounted) {
        _hasLoadedArchive = true;
        final active = _activeReport;
        if (_activeReportId == null && active != null) {
          _activeReportId = _keyOf(active);
        }
      }
    } catch (_) {
      if (mounted) _archiveError = true;
    } finally {
      if (mounted) setState(() => _isLoadingArchive = false);
    }
  }

  // يعبّي بيانات التقرير من مهمة الصيانة والفحص الميداني الفعليين.
  Future<void> _fillFromTasks() async {
    try {
      final tasks = await (widget.loadTasks?.call() ??
          ApiService.getMaintenanceTasks());
      if (!mounted) return;
      for (final report in _allReports) {
        for (final task in tasks) {
          if (task['ReportID']?.toString() != report.backendId) continue;

          final source = task['report'];
          if (source is Map) {
            report.problemDescription =
                (source['ProblemDescription'] ?? '').toString().trim();
          }
          final technician = task['technician'];
          if (technician is Map && technician['FullName'] != null) {
            report.assignedWorker = technician['FullName'].toString();
          }
          final completed = (task['CompletionDate'] ?? '').toString();
          if (completed.isNotEmpty) {
            report.closingDate = IncidentReportData._formatDateOnly(completed);
          }
          final notes = (task['MaintenanceNotes'] ?? '').toString().trim();
          if (notes.isNotEmpty) report.maintenanceReasonNotes = notes;
          final parts = task['consumedParts'];
          if (parts is List && parts.isNotEmpty) {
            report.consumedPartsList = [
              for (final p in parts)
                if (p is Map) '${p['PartName']} (x${p['Quantity']})',
            ];
          }
          final history = task['inspections'];
          if (history is List && history.isNotEmpty && history.first is Map) {
            report.inspectionSummary =
                IncidentReportPdfService.describeInspection(
                    history.first as Map);
          }

          // اقتراح أولي للمشرف، ويقدر يعدّله قبل الحفظ.
          if (report.status != 'approved') {
            if (report.rootCause.trim().isEmpty) {
              report.rootCause = report.problemDescription;
            }
            if (report.summaryActions.trim().isEmpty && notes.isNotEmpty) {
              report.summaryActions = notes;
            }
          }

          report.technicianSignatureBase64 ??=
              task['TechnicianSignature']?.toString();
          final inspections = task['inspections'];
          if (inspections is! List) continue;
          for (final row in inspections) {
            if (row is Map && row['FinalDecision'] == 'Approved') {
              report.supervisorSignatureBase64 ??=
                  row['SupervisorSignature']?.toString();
              break;
            }
          }
        }
      }
    } catch (_) {
      // يبقى الأرشيف ظاهراً حتى لو تعذّر جلب المهام.
    }
  }

  IncidentReportData? get _activeReport {
    final all = _allReports;
    if ((_activeReportId ?? '').isNotEmpty) {
      final match = all.where((r) => _keyOf(r) == _activeReportId);
      return match.isEmpty ? null : match.first;
    }
    if (all.isEmpty) return null;
    return all.firstWhere(
      (r) => r.status != 'approved',
      orElse: () => all.first,
    );
  }

  Future<void> _approveAndPersist(IncidentReportData report) async {
    try {
      if (report.status != 'approved') {
        await _IncidentReportsApiBridge.saveReport(
          report,
          _effectiveSupervisorId,
        );
        await _IncidentReportsApiBridge.approveReport(
          report,
          _effectiveSupervisorId,
        );
      }
      if (!mounted) return;
      setState(() {
        report.status = 'approved';
        if (report.closingDate == '—' || report.closingDate == '-') {
          report.closingDate = _todayIsoDate();
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(t(
            'تم اعتماد التقرير وتحديث حالته في قاعدة البيانات',
            'Report approved and synced with database',
          )),
          backgroundColor: const Color(0xFF1A5D3A),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(t('تعذر مزامنة الاعتماد: $e', 'Sync failed: $e')),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    }
  }

  String t(String ar, String en) => _isAr ? ar : en;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: _isAr ? TextDirection.rtl : TextDirection.ltr,
      child: PopScope(
        canPop: _currentIndex == 0,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && _currentIndex != 0) openTab(0);
        },
        child: Scaffold(
          backgroundColor: campusBg,
          body: IndexedStack(
            index: _currentIndex,
            children: [
              for (final entry in <Widget>[
                widget.dashboard,
                _buildIncidentTab(),
                _buildArchiveTab(),
                _buildProfileTab(),
                if (_visitedModules.contains(4))
                  PeriodicInspectionsScreen(
                    isArabic: _isAr, isSupervisor: true,
                    active: _currentIndex == 4,
                    gateway: widget.periodicGateway,
                    onBack: () => openTab(0),
                  )
                else
                  const SizedBox.shrink(),
                if (_visitedModules.contains(5))
                  SupervisorStatisticsScreen(
                    isArabic: _isAr,
                    active: _currentIndex == 5,
                    gateway: widget.statisticsGateway,
                    onBack: () => openTab(0),
                  )
                else
                  const SizedBox.shrink(),
              ].asMap().entries)
                TickerMode(
                  enabled: entry.key == _currentIndex,
                  child: PrimaryScrollController.none(child: entry.value),
                ),
            ],
          ),
          bottomNavigationBar: SupervisorNavigationBar(
            key: const ValueKey('supervisor_navigation'),
            index: _currentIndex,
            isArabic: _isAr,
            onSelected: (index) => openTab(index),
          ),
        ),
      ),
    );
  }

  Widget _buildIncidentTab() {
    final activeReport = _activeReport;
    if (activeReport == null || (_isLoadingArchive && !_hasLoadedArchive)) {
      return Scaffold(
        backgroundColor: campusBg,
        appBar: supervisorHeader(context,
          title: t('إنشاء تقرير حادث', 'Create Incident Report'),
          actions: [
            SupervisorHeaderAction(icon: Icons.arrow_back_ios_new_rounded,
              label: t('رجوع', 'Back'), onPressed: () => openTab(0)),
            SupervisorHeaderAction(icon: Icons.refresh_rounded,
              label: t('تحديث', 'Refresh'),
              onPressed: _isLoadingArchive ? null : _loadArchiveFromApi),
          ]),
        body: SupervisorPageScroll(
          child: Center(child: Padding(
            padding: const EdgeInsets.all(20),
            child: _isLoadingArchive
                ? const CircularProgressIndicator()
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _archiveError
                            ? t('تعذّر تحميل التقارير', 'Unable to load reports')
                            : _allReports.isEmpty
                                ? t('لا توجد بلاغات حالياً', 'No reports yet')
                                : t('البلاغ المحدد غير متاح', 'Selected report is unavailable'),
                        textAlign: TextAlign.center,
                      ),
                      TextButton(
                        onPressed: _loadArchiveFromApi,
                        child: Text(t('تحديث', 'Refresh')),
                      ),
                      if (_allReports.isNotEmpty)
                        TextButton(
                          onPressed: () => setState(() {
                            _activeReportId = _allReports.isEmpty
                                ? null
                                : _keyOf(_allReports.first);
                          }),
                          child: Text(t('اختيار بلاغ آخر', 'Choose another report')),
                        ),
                    ],
                  ),
          )),
        ),
      );
    }
    return CreateIncidentReportScreen(
      key: ValueKey(_keyOf(activeReport)),
      reportData: activeReport,
      options: _allReports,
      onSelect: (id) => setState(() => _activeReportId = id),
      isArabic: _isAr,
      onBack: () => openTab(0),
      onRefresh: _loadArchiveFromApi,
      onPreview: _reportsArchive.any((r) => _keyOf(r) == _keyOf(activeReport))
          ? () => _showPreview(activeReport, openArchiveOnApproval: true)
          : null,
      onReportSaved: (updatedData) async {
        final savedId = _keyOf(updatedData);
        await _IncidentReportsApiBridge.saveReport(
          updatedData,
          _effectiveSupervisorId,
        );
        if (!mounted) return;
        setState(() {
          final idx = _reportsArchive.indexWhere((r) => _keyOf(r) == savedId);
          _drafts.removeWhere((r) => _keyOf(r) == savedId);
          if (idx >= 0) {
            _reportsArchive[idx] = updatedData;
          } else {
            _reportsArchive.insert(0, updatedData);
          }
        });
        // Saving a report must not hijack the supervisor's new tab or
        // replace the different report they selected while the API was busy.
        if (_currentIndex == 1 && _activeReportId == savedId) {
          _showPreview(updatedData, openArchiveOnApproval: true);
        }
      },
    );
  }

  void _showPreview(
    IncidentReportData report, {
    bool openArchiveOnApproval = false,
    bool fromArchive = false,
  }) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (previewContext) => PreviewIncidentReportScreen(
          reportData: report,
          isArabic: _isAr,
          allowPdfExport: fromArchive,
          onApproved: () async {
            await _approveAndPersist(report);
            if (mounted &&
                previewContext.mounted &&
                ModalRoute.of(previewContext)?.isCurrent == true &&
                openArchiveOnApproval &&
                report.status == 'approved' &&
                _currentIndex == 1) {
              openTab(2);
              Navigator.of(previewContext).pop();
            }
          },
        ),
      ),
    );
  }

  Widget _buildArchiveTab() {
    return ReportsArchiveScreen(
      archive: _reportsArchive,
      isLoading: _isLoadingArchive,
      onRefresh: _loadArchiveFromApi,
      isArabic: _isAr,
      onBack: () => openTab(0),
      hasError: _archiveError,
      onViewReport: (report) => _showPreview(report, fromArchive: true),
    );
  }

  Widget _buildProfileTab() {
    final all = _allReports;
    final approved = all.where((r) => r.status == 'approved').length;
    String count(int n) => _hasLoadedArchive ? '$n' : '—';

    Widget info(IconData icon, String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: supervisorMint,
            borderRadius: BorderRadius.circular(13)),
          child: Icon(icon, color: campusGreen, size: 23),
        ),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(fontSize: 13, color: campusMuted)),
          const SizedBox(height: 3),
          Text(value, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: campusDark)),
        ])),
      ]),
    );

    return Scaffold(
      backgroundColor: campusBg,
      appBar: supervisorHeader(context,
        title: t('الملف الشخصي', 'Profile'),
        subtitle: t('بيانات المستخدم والمعلومات الوظيفية', 'User and employment information'),
        actions: [
          SupervisorHeaderAction(icon: Icons.refresh_rounded,
            label: t('تحديث', 'Refresh'),
            onPressed: _isLoadingArchive ? null : _loadArchiveFromApi),
        ]),
      body: SupervisorPageScroll(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Center(child: Container(
            width: 104, height: 104,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFFC8E8D6),
              border: Border.all(color: Colors.white, width: 4),
              boxShadow: const [BoxShadow(color: Color(0x21074F35),
                blurRadius: 16, offset: Offset(0, 6))],
            ),
            alignment: Alignment.center,
            child: FittedBox(fit: BoxFit.scaleDown, child: Text(
              widget.userName.trim().isEmpty ? '؟' : widget.userName.trim().characters.first,
              style: const TextStyle(fontSize: 46, fontWeight: FontWeight.w800, color: campusGreen))),
          )),
          const SizedBox(height: 12),
          Text(widget.userName, textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w900, color: campusDark)),
          const SizedBox(height: 9),
          Center(child: SupervisorPill(
            label: t('مشرف السلامة العامة', 'Safety Supervisor'),
            color: campusGreen, background: const Color(0xFFD0ECDD),
            icon: Icons.verified_user_outlined)),
          const SizedBox(height: 22),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: SupervisorStatCard(label: t('البلاغات', 'Reports'),
              value: count(all.length), icon: Icons.layers_outlined,
              color: supervisorBlue, tint: supervisorBlueLight)),
            const SizedBox(width: 8),
            Expanded(child: SupervisorStatCard(label: t('معتمدة', 'Approved'),
              value: count(approved), icon: Icons.check_circle_outline, color: campusGreen, tint: supervisorMint)),
            const SizedBox(width: 8),
            Expanded(child: SupervisorStatCard(label: t('غير معتمدة', 'Pending'),
              value: count(all.length-approved), icon: Icons.schedule,
              color: supervisorAmber, tint: supervisorAmberLight)),
          ]),
          const SizedBox(height: 16),
          SupervisorPanel(child: Column(children: [
            info(Icons.badge_outlined, t('الرقم الوظيفي', 'Employee ID'), _effectiveSupervisorId),
            const Divider(color: campusBorder, height: 1),
            info(Icons.shield_outlined, t('القسم', 'Department'), t('السلامة العامة', 'General Safety')),
            const Divider(color: campusBorder, height: 1),
            info(Icons.school_outlined, t('النظام', 'System'), 'Safe Campus'),
          ])),
          if (widget.onLogout != null) ...[
            const SizedBox(height: 18),
            SupervisorButton(label: t('تسجيل الخروج', 'Log out'), icon: Icons.logout_rounded,
              onPressed: widget.onLogout, color: supervisorRed,
              fill: const Color(0xFFFDEAEA), outlined: true),
          ],
        ]),
      ),
    );
  }
}

class CreateIncidentReportScreen extends StatefulWidget {
  final IncidentReportData reportData;
  final bool isArabic;
  final Future<void> Function(IncidentReportData) onReportSaved;
  final List<IncidentReportData> options;
  final ValueChanged<String> onSelect;
  final VoidCallback? onBack;
  final Future<void> Function()? onRefresh;
  final VoidCallback? onPreview;

  const CreateIncidentReportScreen({
    super.key,
    required this.options,
    required this.onSelect,
    required this.reportData,
    required this.isArabic,
    required this.onReportSaved,
    this.onBack,
    this.onRefresh,
    this.onPreview,
  });

  @override
  State<CreateIncidentReportScreen> createState() =>
      _CreateIncidentReportScreenState();
}

class _CreateIncidentReportScreenState
    extends State<CreateIncidentReportScreen> {
  late TextEditingController _rootCauseController;
  late TextEditingController _summaryActionsController;
  late TextEditingController _impactController;
  late TextEditingController _recommendationsController;
  bool _isSaving = false;

  bool get _isApproved => widget.reportData.status == 'approved';

  @override
  void initState() {
    super.initState();
    _syncFromReport();
  }

  @override
  void didUpdateWidget(covariant CreateIncidentReportScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reportData.backendId != widget.reportData.backendId ||
        oldWidget.reportData.id != widget.reportData.id) {
      _syncFromReport();
    }
  }

  void _syncFromReport() {
    _rootCauseController =
        TextEditingController(text: widget.reportData.rootCause);
    _summaryActionsController =
        TextEditingController(text: widget.reportData.summaryActions);
    _impactController =
        TextEditingController(text: widget.reportData.impactAssessment);
    _recommendationsController = TextEditingController(
        text: widget.reportData.preventiveRecommendations);
  }

  @override
  void dispose() {
    _rootCauseController.dispose();
    _summaryActionsController.dispose();
    _impactController.dispose();
    _recommendationsController.dispose();
    super.dispose();
  }

  String t(String ar, String en) => widget.isArabic ? ar : en;

  @override
  Widget build(BuildContext context) {
    final r = widget.reportData;
    return Scaffold(
      backgroundColor: campusBg,
      appBar: supervisorHeader(context,
        title: t('إنشاء تقرير حادث', 'Create Incident Report'),
        actions: [
          SupervisorHeaderAction(icon: Icons.arrow_back_ios_new_rounded,
            label: t('رجوع', 'Back'),
            onPressed: widget.onBack ?? () {
              if (Navigator.canPop(context)) Navigator.pop(context);
            }),
          if (widget.onRefresh != null)
            SupervisorHeaderAction(icon: Icons.refresh_rounded,
              label: t('تحديث', 'Refresh'),
              onPressed: _isSaving ? null : widget.onRefresh),
          if (widget.onPreview != null)
            SupervisorHeaderAction(icon: Icons.visibility_outlined,
              label: t('معاينة التقرير المحفوظ', 'Preview saved report'),
              onPressed: _isSaving ? null : widget.onPreview),
        ]),
      body: SupervisorPageScroll(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          CampusSectionTitle(title: t('بيانات البلاغ (تعبئة تلقائية)', 'Report Data (Auto-filled)'),
            icon: Icons.filter_alt_outlined),
          const SizedBox(height: 10),
          _buildReportPicker(),
          SupervisorPanel(
            color: supervisorMint, accent: campusGreen,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SupervisorInfoRow(icon: Icons.description_outlined, label: t('رقم البلاغ:', 'Report ID:'), value: r.id, strong: true),
              SupervisorInfoRow(icon: Icons.warning_amber_rounded, label: t('نوع البلاغ:', 'Report Type:'), value: r.hazardType),
              SupervisorInfoRow(icon: Icons.person_outline_rounded, label: t('المبلّغ:', 'Reporter:'),
                  value: r.reporterName.isEmpty ? '—' : r.reporterName),
              SupervisorInfoRow(icon: Icons.location_on_outlined, label: t('الموقع:', 'Location:'), value: r.location),
              SupervisorInfoRow(icon: Icons.calendar_month_outlined, label: t('تاريخ البلاغ:', 'Report Date:'), value: r.reportDate),
              SupervisorInfoRow(icon: Icons.check_circle_outline, label: t('تاريخ الإغلاق:', 'Closing Date:'), value: r.closingDate),
              SupervisorInfoRow(icon: Icons.engineering_outlined, label: t('الفني:', 'Technician:'), value: r.assignedWorker),
              if (r.problemDescription.isNotEmpty)
                SupervisorInfoRow(icon: Icons.article_outlined, label: t('وصف البلاغ:', 'Description:'), value: r.problemDescription),
              if (r.inspectionSummary.isNotEmpty)
                SupervisorInfoRow(icon: Icons.fact_check_outlined, label: t('الفحص:', 'Inspection:'), value: r.inspectionSummary),
            ]),
          ),
          const SizedBox(height: 18),
          CampusSectionTitle(
            title: t('القطع والمواد المستهلكة (المرفوعة من فريق الصيانة)', 'Consumed Parts and Materials (from Maintenance)'),
            icon: Icons.settings_outlined),
          const SizedBox(height: 10),
          SupervisorPanel(color: supervisorMint, child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (r.consumedPartsList.isEmpty) ...[
                const Icon(Icons.inventory_2_outlined, color: campusGreen, size: 30),
                const SizedBox(height: 5),
                Text(t('لا توجد قطع مسجلة', 'No parts recorded'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: campusMuted, fontSize: 14)),
              ] else
                for (final part in r.consumedPartsList)
                  Padding(padding: const EdgeInsets.only(bottom: 5),
                    child: Row(children: [
                      const Icon(Icons.check_circle_outline, color: campusGreen, size: 18),
                      const SizedBox(width: 8),
                      Expanded(child: Text(part, style: const TextStyle(color: campusDark, fontWeight: FontWeight.w700))),
                    ])),
              const SizedBox(height: 6),
              Text('${t('ملاحظات وسيناريو الاستخدام من الصيانة:', 'Maintenance notes:')} ${r.maintenanceReasonNotes.isEmpty ? '—' : r.maintenanceReasonNotes}',
                textAlign: TextAlign.center, style: const TextStyle(color: campusMuted, fontSize: 12.5)),
            ],
          )),
          const SizedBox(height: 20),
          CampusSectionTitle(title: t('تفاصيل تقرير الحادث', 'Incident Report Details'), icon: Icons.assignment_outlined),
          const SizedBox(height: 10),
          _fieldCard(t('السبب الجذر للحادث', 'Root Cause of Incident'),
            _rootCauseController, t('أدخل السبب الجذري...', 'Enter root cause...')),
          const SizedBox(height: 10),
          _fieldCard(t('ملخص الإجراءات المتخذة', 'Summary of Actions Taken'),
            _summaryActionsController, t('أدخل الإجراءات المتخذة...', 'Enter actions taken...')),
          const SizedBox(height: 10),
          _fieldCard(t('تقييم الأثر والضرر', 'Impact & Damage Assessment'),
            _impactController, t('أدخل تقييم الضرر والأثر...', 'Enter impact assessment...')),
          const SizedBox(height: 10),
          _fieldCard(t('التوصيات الوقائية', 'Preventive Recommendations'),
            _recommendationsController, t('أدخل التوصيات لتفادي التكرار...', 'Enter recommendations...')),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: (_isSaving || _isApproved)
                      ? null
                      : () async {
                    final rootCause = _rootCauseController.text.trim();
                    final summaryActions =
                    _summaryActionsController.text.trim();
                    final impact = _impactController.text.trim();
                    final recommendations =
                    _recommendationsController.text.trim();

                    if (rootCause.isEmpty ||
                        summaryActions.isEmpty ||
                        impact.isEmpty ||
                        recommendations.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            t(
                              'يرجى تعبئة جميع حقول تقرير الحادث قبل الحفظ',
                              'Please fill all incident report fields before saving',
                            ),
                          ),
                        ),
                      );
                      return;
                    }

                    setState(() => _isSaving = true);
                    final updated = IncidentReportData(
                      id: widget.reportData.id,
                      backendId: widget.reportData.backendId,
                      hazardType: widget.reportData.hazardType,
                      reporterName: widget.reportData.reporterName,
                      location: widget.reportData.location,
                      closingDate: widget.reportData.closingDate,
                      rootCause: rootCause,
                      summaryActions: summaryActions,
                      impactAssessment: impact,
                      preventiveRecommendations: recommendations,
                      assignedWorker: widget.reportData.assignedWorker,
                      approvingSupervisor:
                      widget.reportData.approvingSupervisor,
                      reportDate: widget.reportData.reportDate,
                      status: widget.reportData.status,
                      hazardStatus: widget.reportData.hazardStatus,
                      consumedPartsList:
                      widget.reportData.consumedPartsList,
                      maintenanceReasonNotes:
                      widget.reportData.maintenanceReasonNotes,
                      repairPhotoUrl: widget.reportData.repairPhotoUrl,
                      problemDescription: widget.reportData.problemDescription,
                      inspectionSummary: widget.reportData.inspectionSummary,
                      technicianSignatureBase64:
                      widget.reportData.technicianSignatureBase64,
                      supervisorSignatureBase64:
                      widget.reportData.supervisorSignatureBase64,
                    );
                    try {
                      await widget.onReportSaved(updated);
                    } catch (e) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              t('تعذر حفظ التقرير: $e', 'Save failed: $e'),
                            ),
                          ),
                        );
                      }
                    } finally {
                      if (mounted) setState(() => _isSaving = false);
                    }
                  },
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(0, 50),
              backgroundColor: campusGreen, foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              elevation: 2),
            child: _isSaving
              ? const SizedBox.square(dimension: 22, child: CircularProgressIndicator(
                  color: Colors.white, strokeWidth: 2))
              : Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                const Icon(Icons.check_circle_outline, size: 23),
                const SizedBox(width: 8),
                Flexible(child: Text(_isApproved
                  ? t('التقرير معتمد (للقراءة فقط)', 'Report Approved (Read-only)')
                  : t('حفظ ومعاينة التقرير', 'Save & Preview Report'),
                  textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800))),
              ]),
          ),
        ]),
      ),
    );
  }

  Widget _fieldCard(String label, TextEditingController controller, String hint) =>
    SupervisorPanel(padding: const EdgeInsets.all(10), child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _buildFieldLabel(label),
        const SizedBox(height: 6),
        _buildMultilineInput(controller, hint),
      ],
    ));

  Widget _buildReportPicker() {
    final current = widget.reportData;
    Future<void> openPicker() async {
      if (_isSaving) return;
      FocusManager.instance.primaryFocus?.unfocus();
      final selected = await showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        backgroundColor: campusBg,
        constraints: const BoxConstraints(maxWidth: 600),
        builder: (_) => IncidentReportFilterSheet(
          reports: widget.options,
          currentId: _incidentKey(current),
          isArabic: widget.isArabic,
        ),
      );
      if (!mounted || selected == null || selected == _incidentKey(current)) return;
      // Only an explicit choice changes which report the form edits.
      if (widget.options.any((report) => _incidentKey(report) == selected)) {
        widget.onSelect(selected);
      }
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Expanded(child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            key: const ValueKey('supervisor_incident_report_picker'),
            onTap: _isSaving ? null : openPicker,
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
              child: Row(children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t('البلاغ المحدد', 'Selected report'),
                    style: const TextStyle(color: campusMuted, fontSize: 11)),
                  const SizedBox(height: 4),
                  Text('${current.hazardType} - ${current.location}',
                    maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: campusDark, fontSize: 14, fontWeight: FontWeight.w700)),
                  Text(current.id, maxLines: 1, overflow: TextOverflow.ellipsis,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(color: campusMuted, fontSize: 11)),
                ])),
                const SizedBox(width: 5),
                const Icon(Icons.keyboard_arrow_down_rounded, color: campusGreen),
              ]),
            ),
          ),
        )),
        const SizedBox(width: 8),
        Material(
          color: campusGreen, borderRadius: BorderRadius.circular(14),
          child: IconButton(
            key: const ValueKey('supervisor_incident_filter'),
            tooltip: t('تصفية البلاغات', 'Filter hazard reports'),
            onPressed: _isSaving ? null : openPicker,
            color: Colors.white,
            padding: const EdgeInsets.all(13),
            icon: const Icon(Icons.filter_alt_outlined, size: 25),
          ),
        ),
      ]),
    );
  }

  Widget _buildFieldLabel(String label) {
    return Text(
      label,
      style: const TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.bold,
          color: Color(0xFF1A2E22)),
    );
  }

  Widget _buildMultilineInput(TextEditingController controller, String hint) {
    return TextField(
      controller: controller,
      enabled: !_isApproved,
      minLines: 1,
      maxLines: 4,
      style: const TextStyle(fontSize: 16, color: campusDark),
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: const Icon(Icons.edit_outlined, color: campusGreen, size: 20),
        hintStyle: const TextStyle(fontSize: 12.5, color: Color(0xFF9CA3AF)),
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.all(12),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFE5ECE8)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFF1A5D3A), width: 1.5),
        ),
      ),
    );
  }
}

String _incidentKey(IncidentReportData report) =>
    (report.backendId.isNotEmpty ? report.backendId : report.id)
        .replaceFirst('#', '').trim();

/// The filter is only a chooser. It never changes the open form until the
/// supervisor explicitly selects a result.
class IncidentReportFilterSheet extends StatefulWidget {
  const IncidentReportFilterSheet({
    super.key,
    required this.reports,
    required this.currentId,
    required this.isArabic,
  });
  final List<IncidentReportData> reports;
  final String currentId;
  final bool isArabic;

  @override
  State<IncidentReportFilterSheet> createState() => _IncidentReportFilterSheetState();
}

class _IncidentReportFilterSheetState extends State<IncidentReportFilterSheet> {
  final _search = TextEditingController();
  String _filter = 'all';

  String t(String ar, String en) => widget.isArabic ? ar : en;

  String _hazardLabel(String status) => switch (status) {
    'pending' => t('بانتظار الإسناد', 'Unassigned'),
    'in_progress' => t('قيد العمل', 'In progress'),
    'awaiting_inspection' => t('بانتظار الفحص', 'Awaiting inspection'),
    'reassigned' => t('أعيدت للصيانة', 'Returned to maintenance'),
    'resolved' => t('مغلقة', 'Closed'),
    _ => t('حالة البلاغ غير محددة', 'Unknown hazard status'),
  };

  Map<String, String> get _filters => {
    'all': t('كل البلاغات', 'All hazard reports'),
    for (final status in ['pending', 'in_progress', 'awaiting_inspection', 'reassigned', 'resolved'])
      status: _hazardLabel(status),
    'approved': t('تقارير الحوادث المعتمدة', 'Approved incident reports'),
    'not_approved': t('تقارير الحوادث غير المعتمدة', 'Unapproved incident reports'),
  };

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _matches(IncidentReportData report) {
    final matchesStatus = switch (_filter) {
      'all' => true,
      'approved' => report.status == 'approved',
      'not_approved' => report.status != 'approved',
      _ => report.hazardStatus == _filter,
    };
    final query = _search.text.trim().toLowerCase();
    final text = [
      report.id, report.backendId, report.hazardType, report.location,
      report.problemDescription, report.assignedWorker, report.reportDate,
    ].join(' ').toLowerCase();
    return matchesStatus && (query.isEmpty || query.split(RegExp(r'\s+')).every((token) => text.contains(token)));
  }

  @override
  Widget build(BuildContext context) {
    final unique = <String, IncidentReportData>{
      for (final report in widget.reports)
        if (_incidentKey(report).isNotEmpty) _incidentKey(report): report,
    };
    final list = unique.values.where(_matches).toList();
    return Directionality(
      textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: FractionallySizedBox(
          heightFactor: .84,
          child: SafeArea(
            top: false,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(t('اختيار البلاغ', 'Select hazard report'),
                    style: const TextStyle(color: campusDark, fontSize: 19, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(child: TextField(
                      key: const ValueKey('supervisor_incident_search'),
                      controller: _search,
                      onChanged: (_) => setState(() {}),
                      style: const TextStyle(fontSize: 16, color: campusDark),
                      decoration: InputDecoration(
                        hintText: t('بحث برقم البلاغ أو الخطر أو الموقع', 'Search ID, hazard or location'),
                        hintStyle: const TextStyle(fontSize: 12, color: campusMuted),
                        prefixIcon: const Icon(Icons.search_rounded, color: campusGreen),
                        suffixIcon: _search.text.isEmpty ? null : IconButton(
                          tooltip: t('مسح البحث', 'Clear search'),
                          onPressed: () => setState(_search.clear),
                          icon: const Icon(Icons.close_rounded),
                        ),
                        filled: true, fillColor: Colors.white,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(color: campusBorder)),
                      ),
                    )),
                    const SizedBox(width: 8),
                    Material(
                      color: campusGreen, borderRadius: BorderRadius.circular(14),
                      child: PopupMenuButton<String>(
                        key: const ValueKey('supervisor_incident_status_filter'),
                        tooltip: t('حالة البلاغ', 'Report status'),
                        initialValue: _filter,
                        icon: const Icon(Icons.filter_alt_outlined, color: Colors.white),
                        onSelected: (value) => setState(() => _filter = value),
                        itemBuilder: (_) => [
                          for (final entry in _filters.entries)
                            PopupMenuItem(value: entry.key, child: Text(entry.value)),
                        ],
                      ),
                    ),
                  ]),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(child: Text(_filters[_filter]!,
                      style: const TextStyle(color: campusGreen, fontSize: 12, fontWeight: FontWeight.w800))),
                    Text(t('${list.length} بلاغ', '${list.length} reports'),
                      style: const TextStyle(color: campusMuted, fontSize: 12)),
                    if (_filter != 'all' || _search.text.isNotEmpty)
                      IconButton(
                        key: const ValueKey('supervisor_incident_clear_filters'),
                        tooltip: t('مسح الفلاتر', 'Clear filters'),
                        onPressed: () => setState(() {
                          _search.clear();
                          _filter = 'all';
                        }),
                        icon: const Icon(Icons.refresh_rounded, color: campusGreen, size: 20),
                      ),
                  ]),
                ]),
              ),
              Expanded(child: list.isEmpty
                ? Center(child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Text(t('لا توجد بلاغات مطابقة للبحث', 'No matching hazard reports'),
                      textAlign: TextAlign.center, style: const TextStyle(color: campusMuted)),
                  ))
                : ListView.separated(
                    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    itemCount: list.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final report = list[index];
                      final id = _incidentKey(report);
                      final selected = id == widget.currentId;
                      final approved = report.status == 'approved';
                      return Material(
                        color: selected ? supervisorMint : Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(color: selected ? campusGreen : campusBorder),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          key: ValueKey('supervisor_incident_result_$id'),
                          onTap: () => Navigator.pop(context, id),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Icon(selected ? Icons.check_circle_rounded : Icons.description_outlined,
                                color: campusGreen, size: 24),
                              const SizedBox(width: 9),
                              Expanded(child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(report.problemDescription.isEmpty ? report.hazardType : report.problemDescription,
                                    maxLines: 2, overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: campusDark, fontSize: 14, fontWeight: FontWeight.w800)),
                                  const SizedBox(height: 4),
                                  Text('${report.hazardType} • ${report.location}',
                                    maxLines: 2, overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: campusMuted, fontSize: 12)),
                                  Text(report.id, textDirection: TextDirection.ltr, maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: campusMuted, fontSize: 11)),
                                  const SizedBox(height: 7),
                                  Wrap(spacing: 6, runSpacing: 5, children: [
                                    SupervisorPill(label: _hazardLabel(report.hazardStatus),
                                      background: supervisorMint, color: campusGreen),
                                    SupervisorPill(label: approved ? t('تقرير معتمد', 'Approved report') : t('تقرير غير معتمد', 'Unapproved report'),
                                      background: approved ? supervisorMint : supervisorAmberLight,
                                      color: approved ? campusGreen : supervisorAmber),
                                  ]),
                                ],
                              )),
                            ]),
                          ),
                        ),
                      );
                    },
                  ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class PreviewIncidentReportScreen extends StatefulWidget {
  final IncidentReportData reportData;
  final bool isArabic;
  final Future<void> Function() onApproved;
  final bool allowPdfExport;

  const PreviewIncidentReportScreen({
    super.key,
    required this.reportData,
    required this.isArabic,
    required this.onApproved,
    this.allowPdfExport = false,
  });

  @override
  State<PreviewIncidentReportScreen> createState() =>
      _PreviewIncidentReportScreenState();
}

class _PreviewIncidentReportScreenState
    extends State<PreviewIncidentReportScreen> {
  bool _isExporting = false;
  bool _isApproving = false;

  String t(String ar, String en) => widget.isArabic ? ar : en;

  String _todayIsoDate() {
    final now = DateTime.now();
    final y = now.year.toString().padLeft(4, '0');
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  String _formatReportId(String raw) {
    final clean = raw.trim();
    if (clean.isEmpty) return '-';
    return clean.startsWith('#') ? clean : '#$clean';
  }

  String _resolveClosingDate(
      IncidentReportData data, {
        required bool isApproved,
      }) {
    final clean = IncidentReportData._formatDateOnly(data.closingDate);
    if (clean != '—') return clean;
    if (isApproved) return _todayIsoDate();
    final reportDate = IncidentReportData._formatDateOnly(data.reportDate);
    return reportDate == '—' ? '-' : reportDate;
  }

  String _displayValue(String value) =>
      value.trim().isEmpty ? '—' : value.trim();

  Widget _signaturePreviewBox(
    String label, String name, String? base64Sig, String key,
  ) {
    Uint8List? bytes;
    final hasSignature = base64Sig?.trim().isNotEmpty ?? false;
    if (hasSignature) {
      var clean = base64Sig!.trim();
      final idx = clean.indexOf(',');
      if (clean.startsWith('data:image') && idx != -1) {
        clean = clean.substring(idx + 1);
      }
      try {
        bytes = base64Decode(clean);
      } catch (_) {}
    }

    Widget unavailable() => Text(
      t('تعذر عرض التوقيع', 'Signature unavailable'),
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 12, color: campusMuted),
    );

    return SupervisorPanel(
      key: ValueKey(key),
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label, textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800,
              color: campusGreen)),
          const SizedBox(height: 3),
          Text(_displayValue(name), textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: campusDark)),
          const SizedBox(height: 8),
          Container(
            constraints: const BoxConstraints(minHeight: 74),
            padding: const EdgeInsets.all(8),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: const Color(0xFFF8FBF9),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: campusBorder),
            ),
            child: bytes != null && bytes.isNotEmpty
                ? Image.memory(bytes, height: 62, fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => unavailable())
                : hasSignature
                    ? unavailable()
                    : Text(t('غير موقّع', 'Unsigned'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 12, color: campusMuted)),
          ),
        ],
      ),
    );
  }

  Future<void> _approveOnly() async {
    if (!isSupervisor || _isApproving || _isExporting ||
        widget.reportData.status == 'approved') return;
    setState(() => _isApproving = true);
    try {
      await widget.onApproved();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(t('تعذر اعتماد التقرير: $e', 'Approval failed: $e'))),
        );
      }
    } finally {
      if (mounted) setState(() => _isApproving = false);
    }
  }

  Future<void> _exportPdf() async {
    if (!isSupervisor || !widget.allowPdfExport ||
        widget.reportData.status != 'approved' ||
        _isExporting || _isApproving) return;
    setState(() => _isExporting = true);
    final data = widget.reportData;
    try {
      final closingDate = _resolveClosingDate(data, isApproved: true);
      final reportDate = IncidentReportData._formatDateOnly(data.reportDate);
      final effectiveDate = closingDate != '-'
          ? closingDate
          : (reportDate == '—' ? _todayIsoDate() : reportDate);
      const statusLabel = 'معتمد';
      final hazardLabel = data.hazardType.trim().isEmpty
          ? 'بلاغ سلامة'
          : data.hazardType.trim();

      final summary = <String, dynamic>{
        'رقم البلاغ': _formatReportId(data.id),
        'نوع البلاغ': hazardLabel,
        if (data.reporterName.isNotEmpty) 'المُبلّغ': data.reporterName,
        'الموقع': data.location.trim().isEmpty ? '-' : data.location,
        'تاريخ البلاغ': reportDate == '—' ? effectiveDate : reportDate,
        'تاريخ الإغلاق': closingDate,
        'المشرف المعتمد': data.approvingSupervisor.trim().isEmpty
            ? '-'
            : data.approvingSupervisor,
      };

      final incidents = [
        {
          'status': statusLabel,
          'category': hazardLabel,
          'location': data.location,
          'date': effectiveDate,
        },
      ];

      var photos = <String, String>{};
      var inspectionSummary = data.inspectionSummary;
      try {
        bool same(Map row) => row['ReportID']?.toString() == data.backendId;
        final reports = (await ApiService.getReports()).where(same).toList();
        final tasks = (await ApiService.getMaintenanceTasks()).where(same).toList();
        final source = reports.isEmpty ? null : reports.first;
        final task = tasks.isEmpty ? null : tasks.firstWhere(
          (row) => (row['TaskStatus'] ?? '').toString().toLowerCase() == 'verified',
          orElse: () => tasks.first,
        );
        photos = IncidentReportPdfService.photosOf(source, task);
        final priority = source?['RiskLevel']?.toString().trim() ?? '';
        if (priority.isNotEmpty) summary['مستوى الخطورة'] = priority;
        final student = source?['student'];
        if (student is Map) {
          final name = (student['FullName'] ?? '').toString().trim();
          if (name.isNotEmpty) summary['المُبلّغ'] = name;
        }
        final history = task?['inspections'];
        if (history is List && history.isNotEmpty && history.first is Map) {
          final latest = history.first as Map;
          if (inspectionSummary.trim().isEmpty) {
            inspectionSummary = IncidentReportPdfService.describeInspection(latest);
          }
          final inspectionId = int.tryParse((latest['InspectionID'] ?? '').toString());
          final taskId = task?['TaskID']?.toString();
          if (inspectionId != null && taskId != null && taskId.isNotEmpty) {
            try {
              final evidence = await ApiService.getInspectionPhoto(
                taskId: taskId, inspectionId: inspectionId,
              );
              final image = evidence['base64']?.toString() ?? '';
              if (image.isNotEmpty) photos['صورة الفحص الميداني'] = image;
            } catch (_) {
              // Preserve the other report evidence if the field photo is unavailable.
            }
          }
        }
      } catch (_) {
        // Preserve the approved PDF even if supplemental evidence is unavailable.
      }

      if (!mounted || !isSupervisor || !widget.allowPdfExport ||
          data.status != 'approved') return;

      await IncidentReportPdfService.exportReport(
        context: context,
        photos: photos,
        title: t(
          'تقرير حادث رسمي - نظام السلامة الجامعية',
          'Official Incident Report',
        ),
        summary: summary,
        incidents: incidents,
        problemDescription: data.problemDescription,
        inspectionSummary: inspectionSummary,
        rootCause: data.rootCause,
        actionsTaken: data.summaryActions,
        impactAssessment: data.impactAssessment,
        preventiveRecommendations: data.preventiveRecommendations,
        consumedParts: data.consumedPartsList,
        maintenanceNotes: data.maintenanceReasonNotes,
        technicianName: data.assignedWorker,
        supervisorName: data.approvingSupervisor,
        technicianSignatureBase64: data.technicianSignatureBase64,
        supervisorSignatureBase64: data.supervisorSignatureBase64,
        fileName:
        'incident_report_${data.backendId.isEmpty ? "draft" : data.backendId}.pdf',
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            t('تعذر تصدير التقرير: $e', 'Failed to export report: $e'),
          ),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isExporting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final report = widget.reportData;
    final approved = report.status == 'approved';
    final showAction = isSupervisor && (!approved || widget.allowPdfExport);
    final hazard = report.hazardType.trim().isEmpty
        ? t('بلاغ سلامة', 'Safety report')
        : report.hazardType.trim();

    return Directionality(
      textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: campusBg,
        appBar: supervisorHeader(
          context,
          title: t('معاينة التقرير', 'Preview Report'),
          actions: [
            SupervisorHeaderAction(
              icon: Icons.arrow_back_ios_new_rounded,
              label: t('رجوع', 'Back'),
              onPressed: () {
                if (Navigator.canPop(context)) Navigator.pop(context);
              },
            ),
          ],
        ),
        body: SafeArea(
          bottom: !showAction,
          child: LayoutBuilder(builder: (context, constraints) {
            final gutter = supervisorGutter(constraints.maxWidth);
            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(gutter, 10, gutter, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _titleCard(approved),
                  const SizedBox(height: 10),
                  _previewCard(
                    title: t('معلومات البلاغ', 'Report information'),
                    icon: Icons.info_outline_rounded,
                    child: Column(children: [
                      _infoRow(t('رقم البلاغ', 'Report ID'),
                        _formatReportId(report.id), Icons.description_outlined,
                        ltr: true, strong: true),
                      _line(),
                      _infoRow(t('نوع البلاغ', 'Report type'), hazard,
                        Icons.warning_amber_rounded),
                      if (report.reporterName.isNotEmpty) ...[
                        _line(),
                        _infoRow(t('المبلّغ', 'Reporter'), report.reporterName,
                          Icons.person_outline_rounded),
                      ],
                      _line(),
                      _infoRow(t('الموقع', 'Location'), report.location,
                        Icons.location_on_outlined),
                      _line(),
                      _dates(report),
                      _line(),
                      _infoRow(t('المشرف المعتمد', 'Supervisor'),
                        report.approvingSupervisor, Icons.person_outline_rounded,
                        strong: true),
                    ]),
                  ),
                  if (report.problemDescription.trim().isNotEmpty &&
                      report.problemDescription.trim() != report.rootCause.trim())
                    _sectionCard(t('وصف البلاغ', 'Report description'),
                      report.problemDescription, Icons.description_outlined),
                  _sectionCard(t('السبب الجذري', 'Root cause'),
                    report.rootCause, Icons.adjust_rounded),
                  _sectionCard(t('ملخص الإجراءات المتخذة', 'Actions taken'),
                    report.summaryActions, Icons.check_circle_outline_rounded),
                  _sectionCard(t('تقييم الأثر والضرر', 'Impact assessment'),
                    report.impactAssessment, Icons.shield_outlined),
                  _sectionCard(t('التوصيات الوقائية', 'Preventive recommendations'),
                    report.preventiveRecommendations, Icons.lightbulb_outline_rounded),
                  if (report.inspectionSummary.trim().isNotEmpty)
                    _sectionCard(t('ملخص الفحص الميداني', 'Field inspection summary'),
                      report.inspectionSummary, Icons.fact_check_outlined),
                  const SizedBox(height: 10),
                  _partsCard(report),
                  if (approved && isSupervisor && report.backendId.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    RepairRatingPanel(
                      reportId: report.backendId,
                      isArabic: widget.isArabic,
                      readOnly: true,
                    ),
                  ],
                  const SizedBox(height: 10),
                  _signatures(report),
                ],
              ),
            );
          }),
        ),
        bottomNavigationBar: showAction ? _actionBar(approved) : null,
      ),
    );
  }

  Widget _titleCard(bool approved) {
    final badge = SupervisorPill(
      label: approved ? t('معتمد', 'Approved') : t('مسودة', 'Draft'),
      color: approved ? campusGreen : supervisorAmber,
      background: approved ? supervisorMint : supervisorAmberLight,
      icon: approved ? Icons.check_circle_rounded : Icons.edit_note_rounded,
    );
    final heading = Row(children: [
      Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: supervisorMint, borderRadius: BorderRadius.circular(13),
        ),
        child: const Icon(Icons.assignment_outlined, size: 27, color: campusGreen),
      ),
      const SizedBox(width: 10),
      Expanded(child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t('تقرير حادث رسمي', 'Official Incident Report'),
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900,
              color: campusDark)),
          const SizedBox(height: 3),
          Text(t('نظام السلامة الجامعية', 'Campus Safety System'),
            style: const TextStyle(fontSize: 12, color: campusMuted)),
        ],
      )),
    ]);
    return SupervisorPanel(
      padding: const EdgeInsets.all(11),
      child: LayoutBuilder(builder: (context, constraints) {
        final stacked = constraints.maxWidth < 260 ||
            MediaQuery.textScalerOf(context).scale(14) > 18;
        if (stacked) {
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            heading, const SizedBox(height: 8), badge,
          ]);
        }
        return Row(children: [
          Expanded(flex: 5, child: heading),
          const SizedBox(width: 7),
          Flexible(flex: 2, child: Align(
            alignment: AlignmentDirectional.centerEnd,
            widthFactor: 1,
            child: badge,
          )),
        ]);
      }),
    );
  }

  Widget _previewCard({
    required String title, required IconData icon, required Widget child,
  }) => SupervisorPanel(
    padding: EdgeInsets.zero,
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ColoredBox(
        color: const Color(0xFFDDEFE4),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(children: [
            Icon(icon, size: 20, color: campusGreen),
            const SizedBox(width: 8),
            Expanded(child: Text(title,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800,
                color: campusGreen))),
          ]),
        ),
      ),
      Padding(padding: const EdgeInsets.fromLTRB(12, 6, 12, 9), child: child),
    ]),
  );

  Widget _line() => const Divider(height: 1, thickness: .7, color: campusBorder);

  Widget _infoRow(String label, String value, IconData icon, {
    bool ltr = false, bool strong = false,
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: LayoutBuilder(builder: (context, constraints) {
      final title = Row(children: [
        Icon(icon, color: campusGreen, size: 19),
        const SizedBox(width: 7),
        Expanded(child: Text(label, style: const TextStyle(
          color: campusMuted, fontSize: 12.5, fontWeight: FontWeight.w600))),
      ]);
      final content = Text(
        _displayValue(value),
        textDirection: ltr ? TextDirection.ltr : null,
        textAlign: ltr ? TextAlign.left : TextAlign.start,
        softWrap: true,
        style: TextStyle(color: campusDark, fontSize: ltr ? 12 : 13,
          height: 1.4, fontWeight: strong ? FontWeight.w700 : FontWeight.w500),
      );
      if (constraints.maxWidth < 240 ||
          MediaQuery.textScalerOf(context).scale(13) > 17) {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          title, const SizedBox(height: 4), content,
        ]);
      }
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(flex: 2, child: title),
        const SizedBox(width: 8),
        Expanded(flex: 3, child: content),
      ]);
    }),
  );

  Widget _dateCell(String label, String date) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
    child: Column(children: [
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        const Icon(Icons.calendar_today_outlined, size: 17, color: campusGreen),
        const SizedBox(width: 6),
        Flexible(child: Text(label, textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12, color: campusMuted))),
      ]),
      const SizedBox(height: 4),
      Text(IncidentReportData._formatDateOnly(date), textDirection: TextDirection.ltr,
        textAlign: TextAlign.center, style: const TextStyle(fontSize: 13,
          color: campusDark, fontWeight: FontWeight.w700)),
    ]),
  );

  Widget _dates(IncidentReportData report) => LayoutBuilder(
    builder: (context, constraints) {
      final date = _dateCell(t('تاريخ البلاغ', 'Report date'), report.reportDate);
      final closing = _dateCell(t('تاريخ الإغلاق', 'Closing date'), report.closingDate);
      if (constraints.maxWidth < 220 ||
          MediaQuery.textScalerOf(context).scale(13) > 17) {
        return Column(children: [date, _line(), closing]);
      }
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: date),
        const SizedBox(width: 1, height: 46, child: ColoredBox(color: campusBorder)),
        Expanded(child: closing),
      ]);
    },
  );

  Widget _sectionCard(String title, String body, IconData icon) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: _previewCard(title: title, icon: icon,
      child: Text(
        body.trim().isEmpty ? t('غير محدد', 'Not specified') : body.trim(),
        style: const TextStyle(color: campusDark, fontSize: 13, height: 1.5),
      )),
  );

  Widget _partsCard(IncidentReportData report) => _previewCard(
    title: t('القطع والمواد المستهلكة الموثقة', 'Documented consumed materials'),
    icon: Icons.inventory_2_outlined,
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (report.consumedPartsList.isEmpty)
        Container(
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: supervisorMint, borderRadius: BorderRadius.circular(10),
          ),
          child: Column(children: [
            const Icon(Icons.inventory_2_outlined, size: 23, color: campusGreen),
            const SizedBox(height: 4),
            Text(t('لا توجد قطع مسجلة', 'No parts recorded'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12.5, color: campusGreen)),
          ]),
        )
      else
        for (final part in report.consumedPartsList)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Icons.inventory_2_outlined, size: 18, color: campusGreen),
              const SizedBox(width: 8),
              Expanded(child: Text(part,
                style: const TextStyle(fontSize: 13, color: campusDark, height: 1.4))),
            ]),
          ),
      if (report.maintenanceReasonNotes.trim().isNotEmpty) ...[
        const SizedBox(height: 8),
        Text('${t('ملاحظات الصيانة:', 'Maintenance notes:')} ${report.maintenanceReasonNotes.trim()}',
          style: const TextStyle(fontSize: 12.5, color: campusMuted, height: 1.4)),
      ],
    ]),
  );

  Widget _signatures(IncidentReportData report) => LayoutBuilder(
    builder: (context, constraints) {
      final technician = _signaturePreviewBox(
        t('توقيع الفني', 'Technician signature'), report.assignedWorker,
        report.technicianSignatureBase64, 'supervisor_preview_signature_technician');
      final supervisor = _signaturePreviewBox(
        t('توقيع المشرف', 'Supervisor signature'), report.approvingSupervisor,
        report.supervisorSignatureBase64, 'supervisor_preview_signature_supervisor');
      if (constraints.maxWidth < 280 ||
          MediaQuery.textScalerOf(context).scale(13) > 17) {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          technician, const SizedBox(height: 10), supervisor,
        ]);
      }
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: technician), const SizedBox(width: 10),
        Expanded(child: supervisor),
      ]);
    },
  );

  Widget _actionBar(bool approved) => DecoratedBox(
    decoration: const BoxDecoration(
      color: campusBg,
      border: Border(top: BorderSide(color: campusBorder)),
    ),
    child: SafeArea(
      top: false,
      child: LayoutBuilder(builder: (context, constraints) {
        final gutter = supervisorGutter(constraints.maxWidth);
        return Padding(
          padding: EdgeInsets.fromLTRB(gutter, 9, gutter, 10),
          child: ElevatedButton.icon(
            key: ValueKey(approved ? 'supervisor_archive_pdf' : 'supervisor_preview_approve'),
            onPressed: _isExporting || _isApproving
                ? null : approved ? _exportPdf : _approveOnly,
            icon: _isExporting || _isApproving
                ? const SizedBox(width: 18, height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : Icon(approved ? Icons.picture_as_pdf_rounded : Icons.check_circle_outline,
                    size: 22),
            label: Text(
              _isApproving ? t('جاري الاعتماد...', 'Approving...')
                  : _isExporting ? t('جاري التحضير...', 'Preparing...')
                  : approved ? t('عرض التقرير PDF', 'View PDF')
                  : t('اعتماد التقرير', 'Approve report'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
            ),
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(double.infinity, 52),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              backgroundColor: campusGreen, foregroundColor: Colors.white,
              elevation: 2,
              shape: const StadiumBorder(),
            ),
          ),
        );
      }),
    ),
  );
}

class ReportsArchiveScreen extends StatefulWidget {
  final List<IncidentReportData> archive;
  final bool isLoading;
  final Future<void> Function() onRefresh;
  final bool isArabic;
  final Function(IncidentReportData) onViewReport;
  final VoidCallback? onBack;
  final bool hasError;

  const ReportsArchiveScreen({
    super.key,
    required this.archive,
    required this.isLoading,
    required this.onRefresh,
    required this.isArabic,
    required this.onViewReport,
    this.onBack,
    this.hasError = false,
  });

  @override
  State<ReportsArchiveScreen> createState() => _ReportsArchiveScreenState();
}

class _ReportsArchiveScreenState extends State<ReportsArchiveScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _archiveFilter = 'all';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String t(String ar, String en) => widget.isArabic ? ar : en;

  @override
  Widget build(BuildContext context) {
    final q = _searchController.text.trim().toLowerCase();
    final list = widget.archive.where((r) {
      final matchesStatus = _archiveFilter == 'all' ||
          (_archiveFilter == 'approved' ? r.status == 'approved' : r.status != 'approved');
      final matchesQuery = q.isEmpty || r.hazardType.toLowerCase().contains(q) ||
          r.location.toLowerCase().contains(q) || r.id.toLowerCase().contains(q);
      return matchesStatus && matchesQuery;
    }).toList();

    return Scaffold(
      backgroundColor: campusBg,
      appBar: supervisorHeader(context,
        title: t('أرشيف التقارير', 'Reports Archive'),
        subtitle: t('استعراض التقارير السابقة والمعتمدة', 'Previous and approved reports'),
        actions: [
          SupervisorHeaderAction(icon: Icons.arrow_back_ios_new_rounded,
            label: t('رجوع', 'Back'), onPressed: widget.onBack ?? () {
              if (Navigator.canPop(context)) Navigator.pop(context);
            }),
          SupervisorHeaderAction(icon: Icons.refresh_rounded,
            label: t('تحديث', 'Refresh'), onPressed: widget.isLoading ? null : widget.onRefresh),
        ]),
      body: LayoutBuilder(builder: (context, constraints) {
        final gutter = supervisorGutter(constraints.maxWidth);
        return RefreshIndicator(
          color: campusGreen, onRefresh: widget.onRefresh,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              SliverPadding(padding: EdgeInsets.fromLTRB(gutter, 10, gutter, 18),
                sliver: SliverToBoxAdapter(child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
                      Expanded(child: TextField(
                        controller: _searchController,
                        onChanged: (_) => setState(() {}),
                        style: const TextStyle(fontSize: 16, color: campusDark),
                        decoration: InputDecoration(
                          hintText: t('البحث في التقارير...', 'Search reports...'),
                          prefixIcon: const Icon(Icons.search_rounded, color: campusGreen),
                          suffixIcon: q.isEmpty ? null : IconButton(
                            tooltip: t('مسح البحث', 'Clear search'),
                            onPressed: () => setState(_searchController.clear),
                            icon: const Icon(Icons.close)),
                          filled: true, fillColor: Colors.white,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 15),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14),
                            borderSide: const BorderSide(color: campusGreen)),
                        ),
                      )),
                      const SizedBox(width: 10),
                      Material(
                        color: campusGreen, borderRadius: BorderRadius.circular(14),
                        child: PopupMenuButton<String>(
                          key: const ValueKey('supervisor_archive_filter'),
                          tooltip: t('تصفية التقارير', 'Filter reports'),
                          color: Colors.white,
                          initialValue: _archiveFilter,
                          onSelected: (value) => setState(() => _archiveFilter = value),
                          icon: const Icon(Icons.filter_alt_outlined, color: Colors.white, size: 25),
                          itemBuilder: (context) => [
                            PopupMenuItem(value: 'all', child: Text(t('الكل', 'All'))),
                            PopupMenuItem(value: 'approved', child: Text(t('معتمدة', 'Approved'))),
                            PopupMenuItem(value: 'draft', child: Text(t('مسودات', 'Drafts'))),
                          ],
                        ),
                      ),
                    ]),
                    if (_archiveFilter != 'all') ...[
                      const SizedBox(height: 8),
                      Align(alignment: AlignmentDirectional.centerStart, child: SupervisorPill(
                        label: _archiveFilter == 'approved' ? t('معتمدة', 'Approved') : t('مسودات', 'Drafts'),
                        color: campusGreen, background: supervisorMint, icon: Icons.filter_alt_outlined)),
                    ],
                    if (widget.hasError)
                      TextButton(onPressed: widget.onRefresh,
                        child: Text(t('تعذّر تحميل الأرشيف. إعادة المحاولة', 'Archive unavailable. Retry'))),
                  ],
                ))),
              if (widget.isLoading)
                const SliverToBoxAdapter(child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 30),
                  child: Center(child: CircularProgressIndicator(color: campusGreen)),
                ))
              else if (list.isEmpty)
                SliverPadding(padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 18),
                  sliver: SliverToBoxAdapter(child: SupervisorPanel(
                    child: Column(children: [
                      const Icon(Icons.folder_open_outlined, color: campusGreen, size: 34),
                      const SizedBox(height: 8),
                      Text(t('لا توجد تقارير في الأرشيف حالياً', 'No reports found in archive'),
                        textAlign: TextAlign.center, style: const TextStyle(color: campusMuted)),
                    ]),
                  )))
              else
                SliverPadding(padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 12),
                  sliver: SliverList(delegate: SliverChildBuilderDelegate(
                    (context, index) => Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: _archiveCard(list[index]),
                    ),
                    childCount: list.length,
                  ))),
              const SupervisorFooterSliver(),
            ],
          ),
        );
      }),
    );
  }

  Widget _archiveCard(IncidentReportData item) {
    final isApproved = item.status == 'approved';
    return SupervisorPanel(
      key: ValueKey('archive_report_${item.backendId}'),
      corner: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: supervisorMint, borderRadius: BorderRadius.circular(11)),
            child: const Icon(Icons.description_outlined, color: campusGreen, size: 24),
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(
            '${item.hazardType} - ${item.location.split('-').first.trim()}',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, height: 1.3, color: campusDark))),
          const SizedBox(width: 5),
          Flexible(child: SupervisorPill(
            label: isApproved ? t('معتمد', 'Approved') : t('مسودة', 'Draft'),
            color: isApproved ? campusGreen : supervisorAmber,
            background: isApproved ? supervisorMint : supervisorAmberLight,
            icon: isApproved ? Icons.check_circle : Icons.edit_note)),
        ]),
        const SizedBox(height: 7),
        SupervisorInfoRow(icon: Icons.calendar_month_outlined,
          label: t('تاريخ التقرير:', 'Report Date:'), value: item.reportDate),
        const SizedBox(height: 10),
        SupervisorButton(
          label: t('عرض التقرير', 'View Report'), icon: Icons.visibility_outlined,
          color: campusGreen, fill: supervisorMint, outlined: true,
          onPressed: () => widget.onViewReport(item)),
      ]),
    );
  }
}

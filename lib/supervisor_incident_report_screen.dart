import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'services/api_service.dart';
import 'services/incident_report_pdf_service.dart';
import 'services/session.dart';

class IncidentReportData {
  String id;
  String backendId;
  String hazardType;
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
    final room = (loc['RoomOrDetails'] ?? loc['roomOrDetails'] ?? '').toString();
    final locText =
    [building, room].where((e) => e.trim().isNotEmpty).join(' - ');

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
      consumedPartsList: parts.isEmpty ? const <String>[] : parts,
      maintenanceReasonNotes: maintenanceNotes,
      repairPhotoUrl:
      (json['repairPhotoUrl'] ?? json['afterRepairPhoto'] ?? '').toString(),
      technicianSignatureBase64: techSig.isEmpty ? null : techSig,
      supervisorSignatureBase64: supSig.isEmpty ? null : supSig,
    );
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

class SupervisorIncidentReportMainScreen extends StatefulWidget {
  final String userName;
  final String? supervisorId;
  final String? selectedReportId;
  final bool isArabic;
  final int initialTabIndex;
  final dynamic initialReport;
  final VoidCallback? onLogout;

  const SupervisorIncidentReportMainScreen({
    super.key,
    required this.userName,
    this.supervisorId,
    this.selectedReportId,
    this.isArabic = true,
    this.initialTabIndex = 0,
    this.initialReport,
    this.onLogout,
  });

  @override
  State<SupervisorIncidentReportMainScreen> createState() =>
      _SupervisorIncidentReportMainScreenState();
}

class _SupervisorIncidentReportMainScreenState
    extends State<SupervisorIncidentReportMainScreen> {
  late int _currentIndex;
  late bool _isAr;
  bool _isLoadingArchive = false;
  String? _activeReportId;

  final List<IncidentReportData> _reportsArchive = [];
  // بلاغات ما إلها تقرير بعد، ليختار المشرف منها.
  final List<IncidentReportData> _drafts = [];

  String _keyOf(IncidentReportData r) =>
      (r.backendId.isNotEmpty ? r.backendId : r.id).replaceFirst('#', '').trim();

  List<IncidentReportData> get _allReports => [..._reportsArchive, ..._drafts];

  Future<void> _loadDrafts() async {
    try {
      final rows = await ApiService.getReports();
      final known = _reportsArchive.map(_keyOf).toSet();
      _drafts.clear();
      for (final row in rows) {
        final draft = IncidentReportData.fromApiJson(
          {...row, 'reportStatus': 'draft'},
          fallbackSupervisor: widget.userName,
        );
        draft.problemDescription =
            (row['ProblemDescription'] ?? '').toString().trim();
        if (known.add(_keyOf(draft))) _drafts.add(draft);
      }
    } catch (_) {
      // تبقى التقارير المحفوظة متاحة.
    }
  }
  bool _archiveError = false;

  String get _effectiveSupervisorId =>
      (widget.supervisorId != null && widget.supervisorId!.trim().isNotEmpty)
          ? widget.supervisorId!.trim()
          : api.user!.id;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialTabIndex;
    _isAr = widget.isArabic;
    _activeReportId = widget.selectedReportId?.replaceFirst('#', '').trim();
    _hydrateInitialReport();
    _loadArchiveFromApi();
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

  void _hydrateInitialReport() {
    final init = widget.initialReport;
    if (init == null) return;
    try {
      final dynamic d = init;
      final categoryText = (d.categoryNameAr ??
          d.categoryName ??
          d.hazardType ??
          (_isAr ? d.titleAr : d.titleEn) ??
          'بلاغ سلامة')
          .toString()
          .trim();
      final rawDate = (d.date ?? d.createdAt ?? d.reportDate ?? '').toString();
      final backendId = (d.backendReportId ?? '').toString().trim();
      if ((_activeReportId ?? '').isEmpty && backendId.isNotEmpty) {
        _activeReportId = backendId;
      }
      final mapped = IncidentReportData(
        id: (d.id ?? '#RPT').toString(),
        backendId: backendId,
        hazardType: categoryText.isEmpty ? 'بلاغ سلامة' : categoryText,
        location: (_isAr ? d.locationAr : d.locationEn).toString(),
        closingDate: '—',
        rootCause: '',
        summaryActions: '',
        impactAssessment: '',
        preventiveRecommendations: '',
        assignedWorker: (d.assignedWorker ?? 'غير محدد').toString(),
        approvingSupervisor: widget.userName,
        reportDate: IncidentReportData._formatDateOnly(rawDate),
        status: 'draft',
        consumedPartsList: (d.consumedParts is List<String> &&
            (d.consumedParts as List<String>).isNotEmpty)
            ? List<String>.from(d.consumedParts as List<String>)
            : const <String>[],
        maintenanceReasonNotes: (d.maintenanceNote ?? '').toString(),
        repairPhotoUrl: (d.afterRepairPhoto ?? '').toString(),
      );
      _reportsArchive.insert(0, mapped);
    } catch (_) {}
  }

  Future<void> _loadArchiveFromApi() async {
    setState(() {
      _isLoadingArchive = true;
      _archiveError = false;
    });
    try {
      final remote = await _IncidentReportsApiBridge.fetchArchive(
          _effectiveSupervisorId, widget.userName);
      if (!mounted) return;
      final deduped = _dedupeReports([...remote, ..._reportsArchive]);
      _reportsArchive
        ..clear()
        ..addAll(deduped);
      await _loadDrafts();
      await _fillFromTasks();
    } catch (_) {
      _archiveError = true;
    } finally {
      if (mounted) setState(() => _isLoadingArchive = false);
    }
  }

  // يعبّي بيانات التقرير من مهمة الصيانة والفحص الميداني الفعليين.
  Future<void> _fillFromTasks() async {
    try {
      final tasks = await ApiService.getMaintenanceTasks();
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

  IncidentReportData get _activeReport {
    if ((_activeReportId ?? '').isNotEmpty) {
      final match = _allReports.where((r) => _keyOf(r) == _activeReportId);
      if (match.isNotEmpty) return match.first;
    }
    return _allReports.firstWhere(
          (r) => r.status != 'approved',
      orElse: () => _allReports.first,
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
    if (_isLoadingArchive || _allReports.isEmpty || _archiveError) {
      return Scaffold(
        appBar: AppBar(title: Text(t('تقارير الحوادث', 'Incident reports'))),
        body: Center(
          child: _isLoadingArchive
              ? const CircularProgressIndicator()
              : TextButton(
            onPressed: _loadArchiveFromApi,
            child: Text(
              _archiveError
                  ? t('تعذّر تحميل التقارير. إعادة المحاولة',
                  'Unable to load reports. Retry')
                  : t('لا توجد بلاغات. تحديث', 'No reports. Refresh'),
            ),
          ),
        ),
      );
    }
    final activeReport = _activeReport;

    return Directionality(
      textDirection: _isAr ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: const Color(0xFFF4F7F5),
        body: IndexedStack(
          index: _currentIndex,
          children: [
            CreateIncidentReportScreen(
              key: ValueKey(_keyOf(activeReport)),
              reportData: activeReport,
              options: _allReports,
              onSelect: (id) => setState(() => _activeReportId = id),
              isArabic: _isAr,
              onReportSaved: (updatedData) async {
                await _IncidentReportsApiBridge.saveReport(
                  updatedData,
                  _effectiveSupervisorId,
                );
                if (!mounted) return;
                setState(() {
                  _activeReportId = (updatedData.backendId.isNotEmpty
                      ? updatedData.backendId
                      : updatedData.id)
                      .replaceFirst('#', '')
                      .trim();
                  final idx = _reportsArchive.indexWhere((r) =>
                  (r.backendId.isNotEmpty ? r.backendId : r.id)
                      .replaceFirst('#', '')
                      .trim() ==
                      _activeReportId);
                  _drafts.removeWhere((r) => _keyOf(r) == _activeReportId);
                  if (idx >= 0) {
                    _reportsArchive[idx] = updatedData;
                  } else {
                    _reportsArchive.insert(0, updatedData);
                  }
                });
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => PreviewIncidentReportScreen(
                      reportData: updatedData,
                      isArabic: _isAr,
                      onApproved: () async {
                        await _approveAndPersist(updatedData);
                        if (mounted) setState(() => _currentIndex = 2);
                      },
                    ),
                  ),
                );
              },
            ),
            PreviewIncidentReportScreen(
              reportData: activeReport,
              isArabic: _isAr,
              onApproved: () async {
                await _approveAndPersist(activeReport);
                if (mounted) setState(() => _currentIndex = 2);
              },
            ),
            ReportsArchiveScreen(
              archive: _reportsArchive,
              isLoading: _isLoadingArchive,
              onRefresh: _loadArchiveFromApi,
              isArabic: _isAr,
              onViewReport: (report) {
                setState(() {
                  _activeReportId = (report.backendId.isNotEmpty
                      ? report.backendId
                      : report.id)
                      .replaceFirst('#', '')
                      .trim();
                });
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => PreviewIncidentReportScreen(
                      reportData: report,
                      isArabic: _isAr,
                      onApproved: () => _approveAndPersist(report),
                    ),
                  ),
                );
              },
            ),
            _buildProfileTab(),
          ],
        ),
        bottomNavigationBar: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.06),
                blurRadius: 10,
                offset: const Offset(0, -3),
              ),
            ],
          ),
          child: BottomNavigationBar(
            currentIndex: _currentIndex,
            onTap: (index) => setState(() => _currentIndex = index),
            selectedItemColor: const Color(0xFF1A5D3A),
            unselectedItemColor: const Color(0xFF8B9B90),
            backgroundColor: Colors.white,
            elevation: 0,
            type: BottomNavigationBarType.fixed,
            selectedFontSize: 12,
            unselectedFontSize: 12,
            items: [
              BottomNavigationBarItem(
                icon: const Icon(Icons.home_outlined),
                activeIcon: const Icon(Icons.home_rounded),
                label: t('الرئيسية', 'Home'),
              ),
              BottomNavigationBarItem(
                icon: const Icon(Icons.assignment_outlined),
                activeIcon: const Icon(Icons.assignment_rounded),
                label: t('البلاغات', 'Reports'),
              ),
              BottomNavigationBarItem(
                icon: const Icon(Icons.folder_outlined),
                activeIcon: const Icon(Icons.folder_rounded),
                label: t('الأرشيف', 'Archive'),
              ),
              BottomNavigationBarItem(
                icon: const Icon(Icons.person_outline),
                activeIcon: const Icon(Icons.person_rounded),
                label: t('الملف الشخصي', 'Profile'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProfileTab() {
    const green = Color(0xFF1A5D3A);
    const dark = Color(0xFF1A2E22);
    const muted = Color(0xFF6B7C72);
    final all = _allReports;
    final approved = all.where((r) => r.status == 'approved').length;

    BoxDecoration card() => BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: const Color(0xFFE1EAE4)),
    );

    Widget stat(String label, int value, Color color) => Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: card(),
        child: Column(
          children: [
            Text(
              '$value',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(label, style: const TextStyle(fontSize: 12, color: muted)),
          ],
        ),
      ),
    );

    Widget info(IconData icon, String label, String value) => ListTile(
      leading: CircleAvatar(
        backgroundColor: const Color(0xFFE3ECE6),
        child: Icon(icon, color: green, size: 20),
      ),
      title: Text(label, style: const TextStyle(fontSize: 12, color: muted)),
      subtitle: Text(
        value,
        style: const TextStyle(
          fontSize: 14.5,
          fontWeight: FontWeight.bold,
          color: dark,
        ),
      ),
    );

    return Scaffold(
      backgroundColor: const Color(0xFFF4F7F5),
      appBar: AppBar(
        backgroundColor: green,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(
          t('الملف الشخصي', 'Profile'),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
      ),
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [green, Color(0xFF0F3D26)],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
            ),
            child: Column(
              children: [
                CircleAvatar(
                  radius: 46,
                  backgroundColor: Colors.white,
                  child: Text(
                    widget.userName.trim().isEmpty
                        ? '؟'
                        : widget.userName.trim().characters.first,
                    style: const TextStyle(
                      fontSize: 36,
                      fontWeight: FontWeight.bold,
                      color: green,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  widget.userName,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    t('مشرف السلامة العامة', 'Safety Supervisor'),
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    stat(t('البلاغات', 'Reports'), all.length, dark),
                    const SizedBox(width: 10),
                    stat(t('معتمدة', 'Approved'), approved, green),
                    const SizedBox(width: 10),
                    stat(
                      t('غير معتمدة', 'Pending'),
                      all.length - approved,
                      const Color(0xFFB45309),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  decoration: card(),
                  child: Material(
                    type: MaterialType.transparency,
                    child: Column(
                      children: [
                        info(
                          Icons.badge_outlined,
                          t('الرقم الوظيفي', 'Employee ID'),
                          _effectiveSupervisorId,
                        ),
                        const Divider(height: 1),
                        info(
                          Icons.shield_outlined,
                          t('القسم', 'Department'),
                          t('السلامة العامة', 'General Safety'),
                        ),
                        const Divider(height: 1),
                        info(
                          Icons.school_outlined,
                          t('النظام', 'System'),
                          'Safe Campus',
                        ),
                      ],
                    ),
                  ),
                ),
                if (widget.onLogout != null) ...[
                  const SizedBox(height: 18),
                  OutlinedButton.icon(
                    onPressed: widget.onLogout,
                    icon: const Icon(Icons.logout_rounded),
                    label: Text(t('تسجيل الخروج', 'Log out')),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFDC2626),
                      side: const BorderSide(color: Color(0xFFFECACA)),
                      minimumSize: const Size.fromHeight(50),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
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

  const CreateIncidentReportScreen({
    super.key,
    required this.options,
    required this.onSelect,
    required this.reportData,
    required this.isArabic,
    required this.onReportSaved,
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
    return Scaffold(
      backgroundColor: const Color(0xFFF4F7F5),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1A5D3A),
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              color: Colors.white, size: 20),
          onPressed: () =>
          Navigator.canPop(context) ? Navigator.pop(context) : null,
        ),
        title: Text(
          t('إنشاء تقرير حادث', 'Create Incident Report'),
          style: const TextStyle(
              color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(18.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                t('بيانات البلاغ (تعبئة تلقائية)', 'Report Data (Auto-filled)'),
                style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1A2E22)),
              ),
              const SizedBox(height: 10),
              _buildReportPicker(),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFFE9EFEA),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFD3E0D7)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${t('رقم البلاغ:', 'Report ID:')} ${widget.reportData.id}',
                      style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1A2E22)),
                    ),
                    const SizedBox(height: 6),
                    Text(
                        '${t('نوع الخطر:', 'Hazard Type:')} ${widget.reportData.hazardType}',
                        style: const TextStyle(
                            fontSize: 13, color: Color(0xFF4A5D52))),
                    const SizedBox(height: 4),
                    Text(
                        '${t('الموقع:', 'Location:')} ${widget.reportData.location}',
                        style: const TextStyle(
                            fontSize: 13, color: Color(0xFF4A5D52))),
                    const SizedBox(height: 4),
                    Text(
                        '${t('تاريخ البلاغ:', 'Report Date:')} ${widget.reportData.reportDate}',
                        style: const TextStyle(
                            fontSize: 13, color: Color(0xFF4A5D52))),
                    const SizedBox(height: 4),
                    Text(
                        '${t('تاريخ الإغلاق:', 'Closing Date:')} ${widget.reportData.closingDate}',
                        style: const TextStyle(
                            fontSize: 13, color: Color(0xFF4A5D52))),
                    const SizedBox(height: 4),
                    Text(
                        '${t('الفني:', 'Technician:')} ${widget.reportData.assignedWorker}',
                        style: const TextStyle(
                            fontSize: 13, color: Color(0xFF4A5D52))),
                    if (widget.reportData.problemDescription.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                          '${t('وصف البلاغ:', 'Description:')} ${widget.reportData.problemDescription}',
                          style: const TextStyle(
                              fontSize: 13, color: Color(0xFF4A5D52))),
                    ],
                    if (widget.reportData.inspectionSummary.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(widget.reportData.inspectionSummary,
                          style: const TextStyle(
                              fontSize: 13, color: Color(0xFF4A5D52))),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Text(
                t('القطع والمواد المستهلكة (المرفوعة من فريق الصيانة)',
                    'Consumed Parts & Materials (From Maintenance)'),
                style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1A2E22)),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFE5ECE8)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (widget.reportData.consumedPartsList.isEmpty)
                      Text(
                        t('لا توجد قطع مسجلة', 'No parts recorded'),
                        style: const TextStyle(
                            fontSize: 12.5, color: Color(0xFF6B7C72)),
                      )
                    else
                      ...widget.reportData.consumedPartsList.map(
                            (part) => Padding(
                          padding: const EdgeInsets.only(bottom: 4.0),
                          child: Row(
                            children: [
                              const Icon(Icons.check_circle_outline,
                                  size: 16, color: Color(0xFF15803D)),
                              const SizedBox(width: 6),
                              Text(part,
                                  style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF1A2E22))),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(height: 6),
                    Text(
                      '${t('ملاحظات وسيناريو الاستخدام من الصيانة:', 'Maintenance notes:')} ${widget.reportData.maintenanceReasonNotes.isEmpty ? '—' : widget.reportData.maintenanceReasonNotes}',
                      style: const TextStyle(
                          fontSize: 12, color: Color(0xFF6B7C72)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Text(
                t('تفاصيل تقرير الحادث', 'Incident Report Details'),
                style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1A2E22)),
              ),
              const SizedBox(height: 12),
              _buildFieldLabel(t('السبب الجذر للحادث', 'Root Cause of Incident')),
              const SizedBox(height: 6),
              _buildMultilineInput(_rootCauseController,
                  t('أدخل السبب الجذري...', 'Enter root cause...')),
              const SizedBox(height: 14),
              _buildFieldLabel(
                  t('ملخص الإجراءات المتخذة', 'Summary of Actions Taken')),
              const SizedBox(height: 6),
              _buildMultilineInput(_summaryActionsController,
                  t('أدخل الإجراءات المتخذة...', 'Enter actions taken...')),
              const SizedBox(height: 14),
              _buildFieldLabel(
                  t('تقييم الأثر والضرر', 'Impact & Damage Assessment')),
              const SizedBox(height: 6),
              _buildMultilineInput(_impactController,
                  t('أدخل تقييم الضرر والأثر...', 'Enter impact assessment...')),
              const SizedBox(height: 14),
              _buildFieldLabel(
                  t('التوصيات الوقائية', 'Preventive Recommendations')),
              const SizedBox(height: 6),
              _buildMultilineInput(_recommendationsController,
                  t('أدخل التوصيات لتفادي التكرار...', 'Enter recommendations...')),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFECFDF5),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFA7F3D0)),
                ),
                child: Text(
                  t(
                    'يتم توثيق توقيع الفني في بوابته بعد إتمام الإصلاح، ويتم اعتماد المشرف بعد الفحص الميداني في شاشة المعاينة.',
                    'Technician signature is recorded in their portal after repair; supervisor approval happens after inspection in preview.',
                  ),
                  style: const TextStyle(
                      fontSize: 12.5, color: Color(0xFF047857)),
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                height: 52,
                child: ElevatedButton(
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
                    backgroundColor: const Color(0xFF1A5D3A),
                    foregroundColor: Colors.white,
                    elevation: 1,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                  child: _isSaving
                      ? const CircularProgressIndicator(color: Colors.white)
                      : Text(
                    _isApproved
                        ? t('التقرير معتمد (للقراءة فقط)',
                        'Report Approved (Read-only)')
                        : t('حفظ ومعاينة التقرير',
                        'Save & Preview Report'),
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildReportPicker() {
    String keyOf(IncidentReportData r) =>
        (r.backendId.isNotEmpty ? r.backendId : r.id)
            .replaceFirst('#', '')
            .trim();
    final items = <String, IncidentReportData>{
      for (final r in widget.options) keyOf(r): r,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF1A5D3A)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          isExpanded: true,
          value: keyOf(widget.reportData),
          hint: Text(t('اختر البلاغ', 'Select report')),
          items: [
            for (final entry in items.entries)
              DropdownMenuItem(
                value: entry.key,
                child: Text(
                  '${entry.value.hazardType} - ${entry.value.location}'
                      ' (${entry.value.reportDate})'
                      '${entry.value.status == 'approved' ? t(' - معتمد', ' - approved') : ''}',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13),
                ),
              ),
          ],
          onChanged: (id) {
            if (id != null) widget.onSelect(id);
          },
        ),
      ),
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
      maxLines: 3,
      style: const TextStyle(fontSize: 13.5, color: Color(0xFF1A2E22)),
      decoration: InputDecoration(
        hintText: hint,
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

class PreviewIncidentReportScreen extends StatefulWidget {
  final IncidentReportData reportData;
  final bool isArabic;
  final Future<void> Function() onApproved;

  const PreviewIncidentReportScreen({
    super.key,
    required this.reportData,
    required this.isArabic,
    required this.onApproved,
  });

  @override
  State<PreviewIncidentReportScreen> createState() =>
      _PreviewIncidentReportScreenState();
}

class _PreviewIncidentReportScreenState
    extends State<PreviewIncidentReportScreen> {
  static const Color _primaryGreen = Color(0xFF1A5D3A);
  static const Color _bgSoft = Color(0xFFF4F7F5);
  static const Color _surfaceCard = Color(0xFFF9FBFA);
  static const Color _borderSoft = Color(0xFFE1EAE4);
  static const Color _textDark = Color(0xFF1A2E22);
  static const Color _textMuted = Color(0xFF5D6F65);

  bool _isExporting = false;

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

  Widget _signaturePreviewBox(String label, String name, String? base64Sig) {
    Uint8List? bytes;
    if (base64Sig != null && base64Sig.trim().isNotEmpty) {
      var clean = base64Sig.trim();
      final idx = clean.indexOf(',');
      if (clean.startsWith('data:image') && idx != -1) {
        clean = clean.substring(idx + 1);
      }
      try {
        bytes = base64Decode(clean);
      } catch (_) {}
    }

    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: _surfaceCard,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _borderSoft),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: _primaryGreen,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              name.trim().isEmpty ? '-' : name.trim(),
              style: const TextStyle(fontSize: 11.5, color: _textMuted),
            ),
            const SizedBox(height: 8),
            Container(
              height: 70,
              width: double.infinity,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _borderSoft),
              ),
              child: bytes != null && bytes.isNotEmpty
                  ? Image.memory(bytes, fit: BoxFit.contain)
                  : Text(
                t('غير موقّع', 'Unsigned'),
                style: const TextStyle(fontSize: 12, color: _textMuted),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _approveAndExportPdf() async {
    if (!isSupervisor || _isExporting) return;
    setState(() => _isExporting = true);

    final data = widget.reportData;
    final wasApproved = data.status == 'approved';

    if (!wasApproved) {
      try {
        await widget.onApproved();
      } catch (_) {}
    }

    try {
      final isNowApproved = wasApproved || data.status == 'approved';
      final closingDate = _resolveClosingDate(data, isApproved: isNowApproved);
      final reportDate = IncidentReportData._formatDateOnly(data.reportDate);
      final effectiveDate = closingDate != '-'
          ? closingDate
          : (reportDate == '—' ? _todayIsoDate() : reportDate);
      final statusLabel = isNowApproved ? 'معتمد' : 'مسودة';
      final hazardLabel = data.hazardType.trim().isEmpty
          ? 'بلاغ سلامة'
          : data.hazardType.trim();

      final summary = <String, dynamic>{
        'رقم البلاغ': _formatReportId(data.id),
        'نوع الخطر': hazardLabel,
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
      try {
        bool same(Map row) => row['ReportID']?.toString() == data.backendId;
        final reports = (await ApiService.getReports()).where(same).toList();
        final tasks =
        (await ApiService.getMaintenanceTasks()).where(same).toList();
        photos = IncidentReportPdfService.photosOf(
          reports.isEmpty ? null : reports.first,
          tasks.isEmpty ? null : tasks.first,
        );
      } catch (_) {
        // التقرير يصدر حتى لو تعذّر جلب الصور.
      }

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
        inspectionSummary: data.inspectionSummary,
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
    final reportData = widget.reportData;
    final isApproved = reportData.status == 'approved';
    final closingDate = _resolveClosingDate(reportData, isApproved: isApproved);
    final reportDate = IncidentReportData._formatDateOnly(reportData.reportDate);
    final hazardLabel = reportData.hazardType.trim().isEmpty
        ? 'بلاغ سلامة'
        : reportData.hazardType.trim();

    return Directionality(
      textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: _bgSoft,
        appBar: AppBar(
          backgroundColor: _primaryGreen,
          elevation: 0,
          centerTitle: true,
          leading: IconButton(
            icon: const Icon(
              Icons.arrow_back_ios_new_rounded,
              color: Colors.white,
              size: 20,
            ),
            onPressed: () =>
            Navigator.canPop(context) ? Navigator.pop(context) : null,
          ),
          title: Text(
            t('معاينة التقرير', 'Preview Report'),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: _borderSoft),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.04),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    t(
                                      'تقرير حادث رسمي',
                                      'Official Incident Report',
                                    ),
                                    style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.bold,
                                      color: _textDark,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    t(
                                      'نظام السلامة الجامعية',
                                      'Campus Safety System',
                                    ),
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      color: _textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: isApproved
                                    ? const Color(0xFFDCFCE7)
                                    : const Color(0xFFFEF3C7),
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Text(
                                isApproved
                                    ? t('معتمد', 'Approved')
                                    : t('مسودة', 'Draft'),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: isApproved
                                      ? const Color(0xFF15803D)
                                      : const Color(0xFFB45309),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 16),
                          child: Divider(height: 1, color: _borderSoft),
                        ),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: _surfaceCard,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: _borderSoft),
                          ),
                          child: Column(
                            children: [
                              _metaRow(
                                label: t('رقم البلاغ', 'Report ID'),
                                value: _formatReportId(reportData.id),
                                isLtrCode: true,
                                isBold: true,
                              ),
                              _metaRow(
                                label: t('نوع الخطر', 'Hazard Type'),
                                value: hazardLabel,
                              ),
                              _metaRow(
                                label: t('الموقع', 'Location'),
                                value: reportData.location.isEmpty
                                    ? '-'
                                    : reportData.location,
                              ),
                              _metaRow(
                                label: t('تاريخ البلاغ', 'Report Date'),
                                value: reportDate == '—' ? '-' : reportDate,
                              ),
                              _metaRow(
                                label: t('تاريخ الإغلاق', 'Closing Date'),
                                value: closingDate,
                              ),
                              _metaRow(
                                label: t('المشرف المعتمد', 'Supervisor'),
                                value: reportData.approvingSupervisor.isEmpty
                                    ? '-'
                                    : reportData.approvingSupervisor,
                                isLast: true,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        _sectionCard(
                          title: t('السبب الجذري', 'Root Cause'),
                          body: reportData.rootCause.trim().isEmpty
                              ? t('غير محدد', 'Not specified')
                              : reportData.rootCause.trim(),
                        ),
                        if (reportData.summaryActions.trim().isNotEmpty)
                          _sectionCard(
                            title: t(
                              'ملخص الإجراءات المتخذة',
                              'Actions Taken',
                            ),
                            body: reportData.summaryActions.trim(),
                          ),
                        if (reportData.impactAssessment.trim().isNotEmpty)
                          _sectionCard(
                            title: t(
                              'تقييم الأثر والضرر',
                              'Impact Assessment',
                            ),
                            body: reportData.impactAssessment.trim(),
                          ),
                        if (reportData.preventiveRecommendations
                            .trim()
                            .isNotEmpty)
                          _sectionCard(
                            title: t(
                              'التوصيات الوقائية',
                              'Preventive Recommendations',
                            ),
                            body: reportData.preventiveRecommendations.trim(),
                          ),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: _surfaceCard,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: _borderSoft),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                t(
                                  'القطع والمواد المستهلكة الموثقة',
                                  'Documented Consumed Materials',
                                ),
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.bold,
                                  color: _primaryGreen,
                                ),
                              ),
                              const SizedBox(height: 8),
                              if (reportData.consumedPartsList.isEmpty)
                                Text(
                                  t('لا توجد قطع مسجلة', 'No parts recorded'),
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: _textMuted,
                                  ),
                                )
                              else
                                ...reportData.consumedPartsList.map(
                                      (part) => Padding(
                                    padding: const EdgeInsets.only(bottom: 4),
                                    child: Text(
                                      '- $part',
                                      style: const TextStyle(
                                        fontSize: 13,
                                        color: _textDark,
                                      ),
                                    ),
                                  ),
                                ),
                              if (reportData.maintenanceReasonNotes
                                  .trim()
                                  .isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Text(
                                  '${t('ملاحظات الصيانة:', 'Maintenance notes:')} ${reportData.maintenanceReasonNotes.trim()}',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: _textMuted,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            _signaturePreviewBox(
                              t('توقيع الفني', 'Technician Signature'),
                              reportData.assignedWorker,
                              reportData.technicianSignatureBase64,
                            ),
                            const SizedBox(width: 12),
                            _signaturePreviewBox(
                              t('توقيع المشرف', 'Supervisor Signature'),
                              reportData.approvingSupervisor,
                              reportData.supervisorSignatureBase64,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (isSupervisor)
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(top: BorderSide(color: _borderSoft)),
                  ),
                  child: SizedBox(
                    height: 52,
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _isExporting
                          ? null
                          : _approveAndExportPdf,
                      icon: _isExporting
                          ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                          : const Icon(Icons.picture_as_pdf_rounded, size: 22),
                      label: Text(
                        _isExporting
                            ? t('جاري التحضير...', 'Preparing...')
                            : isApproved
                            ? t('عرض التقرير PDF', 'View PDF')
                            : t(
                          'اعتماد وعرض التقرير',
                          'Approve & View',
                        ),
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _primaryGreen,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _metaRow({
    required String label,
    required String value,
    bool isLtrCode = false,
    bool isBold = false,
    bool isLast = false,
  }) {
    return Container(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 10),
      margin: EdgeInsets.only(bottom: isLast ? 0 : 10),
      decoration: BoxDecoration(
        border: isLast
            ? null
            : const Border(bottom: BorderSide(color: _borderSoft, width: 0.7)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 108,
            child: Text(
              label,
              style: const TextStyle(fontSize: 12.5, color: _textMuted),
            ),
          ),
          Expanded(
            child: Directionality(
              textDirection:
              isLtrCode ? TextDirection.ltr : TextDirection.rtl,
              child: Text(
                value,
                textAlign: isLtrCode ? TextAlign.left : TextAlign.right,
                softWrap: true,
                style: TextStyle(
                  fontSize: isLtrCode ? 11.5 : 13,
                  fontFamily: isLtrCode ? 'monospace' : null,
                  fontWeight: isBold ? FontWeight.bold : FontWeight.w600,
                  color: _textDark,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionCard({required String title, required String body}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.bold,
              color: _primaryGreen,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            body,
            style: const TextStyle(
              fontSize: 13.5,
              height: 1.5,
              color: _textDark,
            ),
          ),
        ],
      ),
    );
  }
}

class ReportsArchiveScreen extends StatefulWidget {
  final List<IncidentReportData> archive;
  final bool isLoading;
  final Future<void> Function() onRefresh;
  final bool isArabic;
  final Function(IncidentReportData) onViewReport;

  const ReportsArchiveScreen({
    super.key,
    required this.archive,
    required this.isLoading,
    required this.onRefresh,
    required this.isArabic,
    required this.onViewReport,
  });

  @override
  State<ReportsArchiveScreen> createState() => _ReportsArchiveScreenState();
}

class _ReportsArchiveScreenState extends State<ReportsArchiveScreen> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String t(String ar, String en) => widget.isArabic ? ar : en;

  @override
  Widget build(BuildContext context) {
    final q = _searchController.text.trim().toLowerCase();
    final list = q.isEmpty
        ? widget.archive
        : widget.archive
        .where((r) =>
    r.hazardType.toLowerCase().contains(q) ||
        r.location.toLowerCase().contains(q) ||
        r.id.toLowerCase().contains(q))
        .toList();

    return Scaffold(
      backgroundColor: const Color(0xFFF4F7F5),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1A5D3A),
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              color: Colors.white, size: 20),
          onPressed: () =>
          Navigator.canPop(context) ? Navigator.pop(context) : null,
        ),
        title: Text(
          t('أرشيف التقارير', 'Reports Archive'),
          style: const TextStyle(
              color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
            onPressed: widget.onRefresh,
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: TextField(
                controller: _searchController,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: t('البحث في التقارير...', 'Search reports...'),
                  prefixIcon: const Icon(Icons.search_rounded,
                      color: Color(0xFF1A5D3A)),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: Color(0xFFE5ECE8)),
                  ),
                ),
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: widget.onRefresh,
                color: const Color(0xFF1A5D3A),
                child: widget.isLoading
                    ? const Center(
                  child: CircularProgressIndicator(
                    color: Color(0xFF1A5D3A),
                  ),
                )
                    : list.isEmpty
                    ? Center(
                  child: Text(
                    t('لا توجد تقارير في الأرشيف حالياً',
                        'No reports found in archive'),
                    style: const TextStyle(color: Color(0xFF6B7C72)),
                  ),
                )
                    : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: list.length,
                  itemBuilder: (context, index) {
                    final item = list[index];
                    final isApproved = item.status == 'approved';
                    return Container(
                      margin: const EdgeInsets.only(bottom: 14),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                            color: const Color(0xFFE5ECE8)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment:
                            MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  '${item.hazardType} - ${item.location.split('-').first.trim()}',
                                  style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 4),
                                decoration: BoxDecoration(
                                  color: isApproved
                                      ? const Color(0xFFDCFCE7)
                                      : const Color(0xFFFEF3C7),
                                  borderRadius:
                                  BorderRadius.circular(14),
                                ),
                                child: Text(
                                  isApproved
                                      ? t('معتمد', 'Approved')
                                      : t('مسودة', 'Draft'),
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: isApproved
                                        ? const Color(0xFF15803D)
                                        : const Color(0xFFB45309),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${t('تاريخ التقرير:', 'Report Date:')} ${item.reportDate}',
                            style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xFF6B7C72)),
                          ),
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            height: 40,
                            child: ElevatedButton(
                              onPressed: () =>
                                  widget.onViewReport(item),
                              style: ElevatedButton.styleFrom(
                                backgroundColor:
                                const Color(0xFFE3ECE6),
                                foregroundColor:
                                const Color(0xFF1A5D3A),
                                elevation: 0,
                              ),
                              child: Text(
                                  t('عرض التقرير', 'View Report')),
                            ),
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
    );
  }
}
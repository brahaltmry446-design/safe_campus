import 'package:flutter/material.dart';
import 'services/session.dart';
import 'supervisor_incident_report_screen.dart';
import 'services/api_service.dart';

class SupervisorWorkerOption {
  final String employeeId;
  final String labelAr;
  final String labelEn;

  const SupervisorWorkerOption({
    required this.employeeId,
    required this.labelAr,
    required this.labelEn,
  });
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
  String status; // 'pending', 'in_progress', 'resolved'
  String? assignedWorker; // الفني المسؤول عن البلاغ
  String? assignedEmployeeId;
  List<String>? consumedParts; // القطع المستهلكة المرفوعة من الصيانة
  String? maintenanceNote; // سبب وملاحظات الاستخدام
  String? afterRepairPhoto; // صورة بعد الإصلاح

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
    this.assignedWorker,
    this.assignedEmployeeId,
    this.consumedParts,
    this.maintenanceNote,
    this.afterRepairPhoto,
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

    final rawId =
    (json['ReportID'] ?? json['reportId'] ?? json['id'] ?? 'RPT')
        .toString();
    final cleanId = rawId.replaceFirst('#', '');

    final rawStatus = (json['CurrentStatus'] ?? json['status'] ?? 'pending')
        .toString()
        .toLowerCase();
    var normalizedStatus = 'pending';
    if (rawStatus == 'assigned' ||
        rawStatus.contains('progress') ||
        rawStatus == 'in_progress') {
      normalizedStatus = 'in_progress';
    } else if (rawStatus == 'closed' ||
        rawStatus.contains('resolv') ||
        rawStatus == 'completed' ||
        rawStatus == 'resolved') {
      normalizedStatus = 'resolved';
    }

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

    final desc = (json['ProblemDescription'] ??
        json['problemDescription'] ??
        cat['CategoryName'] ??
        'بلاغ سلامة')
        .toString();

    final building =
    (loc['BuildingName'] ?? loc['buildingName'] ?? '').toString();
    final floor = (loc['FloorLevel'] ?? loc['floorLevel'] ?? '').toString();
    final room =
    (loc['RoomOrDetails'] ?? loc['roomOrDetails'] ?? '').toString();
    final locText = [building, floor, room]
        .where((e) => e.trim().isNotEmpty)
        .join(' - ');

    final phone = (json['ReporterPhone'] ??
        json['reporterPhone'] ??
        json['phone'] ??
        student['Phone'] ??
        student['phone'])
        ?.toString();

    final tasks = json['maintenanceTasks'] is List
        ? json['maintenanceTasks'] as List
        : const [];
    String? workerName;
    String? workerId;
    List<String>? parsedParts;
    String? note;

    if (tasks.isNotEmpty && tasks.first is Map) {
      final tMap = Map<String, dynamic>.from(tasks.first as Map);
      workerId = (tMap['EmployeeID'] ?? tMap['employeeId'])?.toString();
      final tech = tMap['technician'] is Map
          ? Map<String, dynamic>.from(tMap['technician'] as Map)
          : <String, dynamic>{};
      final team = tech['team'] is Map
          ? Map<String, dynamic>.from(tech['team'] as Map)
          : <String, dynamic>{};
      final tName =
      (tech['FullName'] ?? tech['fullName'] ?? workerId)?.toString();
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

    return SupervisorReport(
      id: '#$cleanId',
      backendReportId: cleanId,
      titleAr: desc,
      titleEn: desc,
      locationAr: locText.isEmpty ? 'الموقع الجامعي المحدد' : locText,
      locationEn: locText.isEmpty ? 'Specified Campus Location' : locText,
      reporterName: (student['FullName'] ??
          student['fullName'] ??
          json['reporterName'] ??
          'مُبلّغ جامعي')
          .toString(),
      reporterPhone: phone,
      severity: normalizedSeverity,
      status: normalizedStatus,
      assignedWorker: workerName,
      assignedEmployeeId: workerId,
      consumedParts: parsedParts,
      maintenanceNote: note ?? json['maintenanceNotes']?.toString(),
      afterRepairPhoto: json['afterRepairPhoto']?.toString(),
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
  String? _backendNotice;

  final List<SupervisorWorkerOption> _workersList = [];
  final List<SupervisorReport> _reports = [];

  @override
  void initState() {
    super.initState();
    _isAr = widget.isArabic;
    _loadDashboardData();
  }

  String t(String ar, String en) => _isAr ? ar : en;

  String get _effectiveSupervisorId =>
      (widget.supervisorId != null && widget.supervisorId!.trim().isNotEmpty)
          ? widget.supervisorId!.trim()
          : api.user!.id;

  static List<dynamic> _extractReportList(dynamic res) {
    if (res is List) return res;
    if (res is Map) {
      for (final key in ['reports', 'data', 'items', 'tasks', 'technicians']) {
        final val = res[key];
        if (val is List) return val;
      }
    }
    return const [];
  }

  Future<void> _loadDashboardData() async {
    setState(() {
      _isLoading = true;
      _backendNotice = null;
    });

    try {
      await Future.wait([
        _loadTechniciansFromApi(),
        _loadReportsFromApi(),
      ]);
    } finally {
      if (mounted && _isLoading) {
        setState(() => _isLoading = false);
      }
    }
  }

  /// يجلب كل الفنيين من جدول TECHNICIAN عبر ApiService.getTechnicians()
  Future<void> _loadTechniciansFromApi() async {
    try {
      final items = await ApiService.getTechnicians();
      if (!mounted || items.isEmpty) return;

      final Map<String, SupervisorWorkerOption> discovered = {
        for (final w in _workersList) w.employeeId: w,
      };

      for (final raw in items) {
        final map = Map<String, dynamic>.from(raw);

        final techMap = map['technician'] is Map
            ? Map<String, dynamic>.from(map['technician'] as Map)
            : map;

        final empId = (techMap['EmployeeID'] ??
            techMap['employeeId'] ??
            map['EmployeeID'] ??
            map['employeeId'])
            ?.toString()
            .trim();
        if (empId == null || empId.isEmpty) continue;

        final teamMap = techMap['team'] is Map
            ? Map<String, dynamic>.from(techMap['team'] as Map)
            : <String, dynamic>{};

        final fullName =
        (techMap['FullName'] ?? techMap['fullName'] ?? empId).toString();
        final teamName =
            (teamMap['TeamName'] ?? teamMap['teamName'])?.toString() ?? '';
        final label = teamName.isNotEmpty
            ? '$fullName ($teamName - $empId)'
            : '$fullName ($empId)';

        discovered[empId] = SupervisorWorkerOption(
          employeeId: empId,
          labelAr: label,
          labelEn: label,
        );
      }

      final sorted = discovered.values.toList()
        ..sort((a, b) => a.employeeId.compareTo(b.employeeId));

      setState(() {
        _workersList
          ..clear()
          ..addAll(sorted);
      });
    } catch (_) {
      // الإبقاء على أي فنيين تم اكتشافهم من البلاغات
    }
  }

  Future<void> _loadReportsFromApi() async {
    try {
      final dynamic res = await ApiService.getDashboardReports();
      final List rawList = _extractReportList(res);
      if (!mounted) return;

      final seenIds = <String>{};
      final parsed = <SupervisorReport>[];
      final discoveredWorkers = <String, SupervisorWorkerOption>{
        for (final w in _workersList) w.employeeId: w,
      };

      for (final e in rawList) {
        if (e is Map) {
          final report =
          SupervisorReport.fromApiJson(Map<String, dynamic>.from(e));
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
                labelAr: '$name ($id)',
                labelEn: '$name ($id)',
              ),
            );
          }
        }
      }

      final sortedWorkers = discoveredWorkers.values.toList()
        ..sort((a, b) => a.employeeId.compareTo(b.employeeId));

      setState(() {
        _workersList
          ..clear()
          ..addAll(sortedWorkers);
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
      if (!mounted) return;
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
    return _reports.where((r) => r.status == _filterStatus).toList();
  }

  void _assignWorkerDialog(SupervisorReport report) {
    final hasCurrentInList = report.assignedEmployeeId != null &&
        _workersList.any((w) => w.employeeId == report.assignedEmployeeId);
    String? selectedEmployeeId =
    hasCurrentInList ? report.assignedEmployeeId : null;
    final notesController = TextEditingController();
    final manualIdController = TextEditingController(
      text: selectedEmployeeId ?? '',
    );

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => Directionality(
          textDirection: _isAr ? TextDirection.rtl : TextDirection.ltr,
          child: AlertDialog(
            shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Text(
              t('إسناد البلاغ لفني صيانة', 'Assign Report to Worker'),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${t('اختر الفني المسؤول عن إصلاح:', 'Select technician for:')} ${report.displayTitle(_isAr)}',
                    style:
                    const TextStyle(fontSize: 13, color: Color(0xFF6B7C72)),
                  ),
                  const SizedBox(height: 14),
                  if (_workersList.isNotEmpty)
                    DropdownButtonFormField<String>(
                      value: _workersList
                          .any((w) => w.employeeId == selectedEmployeeId)
                          ? selectedEmployeeId
                          : null,
                      hint: Text(t('اختر الفني المناسب', 'Select worker')),
                      isExpanded: true,
                      items: _workersList.map((worker) {
                        return DropdownMenuItem(
                          value: worker.employeeId,
                          child: Text(
                            _isAr ? worker.labelAr : worker.labelEn,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13),
                          ),
                        );
                      }).toList(),
                      onChanged: (val) {
                        setDialogState(() {
                          selectedEmployeeId = val;
                          manualIdController.text = val ?? '';
                        });
                      },
                      decoration: InputDecoration(
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12)),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                      ),
                    ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: manualIdController,
                    decoration: InputDecoration(
                      labelText: t('أو اكتب رقم الفني الوظيفي',
                          'Or enter technician ID'),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    onChanged: (text) => setDialogState(() {
                      final trimmed = text.trim();
                      selectedEmployeeId = trimmed.isEmpty ? null : trimmed;
                    }),
                  ),
                  if (!ApiService.usesCatalog) ...[
                    const SizedBox(height: 10),
                    TextField(
                      controller: notesController,
                      decoration: InputDecoration(
                        labelText: t(
                            'ملاحظات الإسناد (اختياري)', 'Notes (optional)'),
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(t('إلغاء', 'Cancel'),
                    style: const TextStyle(color: Color(0xFF6B7C72))),
              ),
              ElevatedButton(
                onPressed: selectedEmployeeId == null
                    ? null
                    : () async {
                  final chosen = _workersList.firstWhere(
                        (w) => w.employeeId == selectedEmployeeId,
                    orElse: () => SupervisorWorkerOption(
                      employeeId: selectedEmployeeId!,
                      labelAr: selectedEmployeeId!,
                      labelEn: selectedEmployeeId!,
                    ),
                  );
                  try {
                    if (!_isUsingFallback) {
                      await ApiService.assignMaintenanceTask(
                        reportId: report.backendReportId,
                        employeeId: chosen.employeeId,
                        deadlineIso: DateTime.now()
                            .add(const Duration(days: 2))
                            .toIso8601String(),
                        maintenanceNotes:
                        notesController.text.trim().isEmpty
                            ? ''
                            : notesController.text.trim(),
                      );
                    }
                    if (!mounted || !dialogContext.mounted) return;
                    setState(() {
                      report.assignedEmployeeId = chosen.employeeId;
                      report.assignedWorker =
                      _isAr ? chosen.labelAr : chosen.labelEn;
                      if (report.status == 'pending') {
                        report.status = 'in_progress';
                      }
                    });
                    Navigator.pop(dialogContext);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(t('تم إسناد البلاغ بنجاح',
                            'Report assigned successfully')),
                        backgroundColor: const Color(0xFF1A5D3A),
                      ),
                    );
                    if (!_isUsingFallback) {
                      await _loadDashboardData();
                    }
                  } catch (e) {
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                            t('فشل الإسناد: $e', 'Assign failed: $e')),
                        backgroundColor: const Color(0xFFDC2626),
                      ),
                    );
                  }
                },
                style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1A5D3A),
                    foregroundColor: Colors.white),
                child: Text(t('إسناد وتحديث', 'Assign & Update')),
              ),
            ],
          ),
        ),
      ),
    ).whenComplete(() {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        notesController.dispose();
        manualIdController.dispose();
      });
    });
  }

  void _confirmRepairDialog(SupervisorReport report) {
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: _isAr ? TextDirection.rtl : TextDirection.ltr,
        child: AlertDialog(
          shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(t('تأكيد إتمام عملية الإصلاح', 'Confirm Repair Completion'),
              style:
              const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${t('البلاغ:', 'Report:')} ${report.displayTitle(_isAr)} (${report.id})',
                style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1A2E22)),
              ),
              const SizedBox(height: 6),
              Text(
                '${t('الفني المكلف:', 'Assigned Tech:')} ${report.assignedWorker ?? t('غير محدد', 'None')}',
                style: const TextStyle(fontSize: 12.5, color: Color(0xFF6B7C72)),
              ),
              const SizedBox(height: 10),
              Text(
                t(
                  'هل تم التأكد من جودة الإصلاح ومطابقة القطع المستهلكة المرفوعة من الصيانة؟',
                  'Confirm repair quality and match consumed parts submitted by maintenance?',
                ),
                style: const TextStyle(fontSize: 12.5, color: Color(0xFF4A5D52)),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(t('إلغاء', 'Cancel'),
                  style: const TextStyle(color: Color(0xFF6B7C72))),
            ),
            ElevatedButton(
              onPressed: () async {
                try {
                  if (!_isUsingFallback) {
                    await ApiService.updateReportStatus(
                      reportId: report.backendReportId,
                      status: 'Resolved',
                    );
                  }
                  if (!mounted || !ctx.mounted) return;
                  setState(() => report.status = 'resolved');
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(t(
                        'تم تأكيد إتمام الإصلاح بنجاح! يمكنك الآن إنشاء نموذج التقرير الشامل.',
                        'Repair confirmed! You can now create full incident report.',
                      )),
                      backgroundColor: const Color(0xFF1A5D3A),
                    ),
                  );
                } catch (e) {
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                          t('فشل تحديث الحالة: $e', 'Status update failed: $e')),
                      backgroundColor: const Color(0xFFDC2626),
                    ),
                  );
                }
              },
              style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF1A5D3A),
                  foregroundColor: Colors.white),
              child: Text(t('تأكيد واعتماد الإصلاح', 'Confirm & Audit Repair')),
            ),
          ],
        ),
      ),
    );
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
    final pendingCount = _reports.where((r) => r.status == 'pending').length;
    final progressCount =
        _reports.where((r) => r.status == 'in_progress').length;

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
                color: Colors.white, fontSize: 15.5, fontWeight: FontWeight.bold),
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
          child: Column(
            children: [
              Container(
                color: const Color(0xFF0E4228),
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                child: Row(
                  children: [
                    _statBox(t('إجمالي البلاغات', 'Total'),
                        totalCount.toString(), Colors.white),
                    const SizedBox(width: 10),
                    _statBox(t('بانتظار الإسناد', 'Unassigned'),
                        pendingCount.toString(), const Color(0xFFFBBF24)),
                    const SizedBox(width: 10),
                    _statBox(t('قيد المعالجة', 'In Progress'),
                        progressCount.toString(), const Color(0xFF60A5FA)),
                  ],
                ),
              ),
              if (_backendNotice != null)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                  padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
                      child: SizedBox(
                        height: 44,
                        child: ElevatedButton.icon(
                          onPressed: () => _openIncidentModule(0),
                          icon: const Icon(Icons.note_add_rounded, size: 18),
                          label: Text(
                            t('نموذج تقرير حادث', 'Incident Report'),
                            style: const TextStyle(
                                fontSize: 12.5, fontWeight: FontWeight.bold),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF1A5D3A),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SizedBox(
                        height: 44,
                        child: OutlinedButton.icon(
                          onPressed: () => _openIncidentModule(2),
                          icon: const Icon(Icons.picture_as_pdf_outlined,
                              size: 18),
                          label: Text(
                            t('أرشيف التقارير (PDF)', 'Reports Archive'),
                            style: const TextStyle(
                                fontSize: 12.5, fontWeight: FontWeight.bold),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF1A5D3A),
                            side: const BorderSide(
                                color: Color(0xFF1A5D3A), width: 1.2),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _filterBtn('all', t('الكل', 'All')),
                      const SizedBox(width: 8),
                      _filterBtn('pending', t('بانتظار الإسناد', 'Pending')),
                      const SizedBox(width: 8),
                      _filterBtn('in_progress', t('قيد العمل', 'In Progress')),
                      const SizedBox(width: 8),
                      _filterBtn('resolved', t('المكتملة', 'Resolved')),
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
                          color: Color(0xFF1A5D3A)))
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
                              color: const Color(0xFFE5ECE8)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment:
                              MainAxisAlignment.spaceBetween,
                              children: [
                                Text(item.id,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF6B7C72))),
                                _buildSeverityBadge(item.severity),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              item.displayTitle(_isAr),
                              style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF1A2E22)),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${_isAr ? item.locationAr : item.locationEn} • ${t('المُبلّغ:', 'By:')} ${item.reporterName}',
                              style: const TextStyle(
                                  fontSize: 12, color: Color(0xFF6B7C72)),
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
                                          : t('لم يتم إسناد الفني بعد',
                                          'Not assigned to any technician yet'),
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: item.assignedWorker != null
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
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                      color: const Color(0xFFE5ECE8)),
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
                                            color: Color(0xFF1A5D3A)),
                                        const SizedBox(width: 6),
                                        Text(
                                          t(
                                              'القطع المستهلكة الموثقة من الفني:',
                                              'Consumed Parts from Worker:'),
                                          style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.bold,
                                              color: Color(0xFF1A2E22)),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    ...item.consumedParts!.map((part) =>
                                        Padding(
                                          padding: const EdgeInsets.only(
                                              right: 22, top: 2),
                                          child: Text(
                                            '• $part',
                                            style: const TextStyle(
                                                fontSize: 11.5,
                                                color: Color(0xFF15803D),
                                                fontWeight:
                                                FontWeight.bold),
                                          ),
                                        )),
                                    if (item.maintenanceNote != null) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        '${t('ملاحظات الصيانة والسبب:', 'Reason & Notes:')} ${item.maintenanceNote}',
                                        style: const TextStyle(
                                            fontSize: 11,
                                            color: Color(0xFF6B7C72)),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: SizedBox(
                                    height: 38,
                                    child: ElevatedButton.icon(
                                      onPressed: () =>
                                          _assignWorkerDialog(item),
                                      icon: const Icon(
                                          Icons.assignment_ind_rounded,
                                          size: 15),
                                      label: Text(
                                          t('إسناد الفني',
                                              'Assign Worker'),
                                          style: const TextStyle(
                                              fontSize: 11.5)),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor:
                                        const Color(0xFF1A5D3A),
                                        foregroundColor: Colors.white,
                                        shape: RoundedRectangleBorder(
                                            borderRadius:
                                            BorderRadius.circular(
                                                10)),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                if (item.assignedWorker != null &&
                                    item.status != 'resolved')
                                  Expanded(
                                    child: SizedBox(
                                      height: 38,
                                      child: ElevatedButton.icon(
                                        onPressed: () =>
                                            _confirmRepairDialog(item),
                                        icon: const Icon(
                                            Icons
                                                .check_circle_outline_rounded,
                                            size: 15),
                                        label: Text(
                                            t('تأكيد الإصلاح',
                                                'Confirm Repair'),
                                            style: const TextStyle(
                                                fontSize: 11.5)),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor:
                                          const Color(0xFF15803D),
                                          foregroundColor: Colors.white,
                                          shape: RoundedRectangleBorder(
                                              borderRadius:
                                              BorderRadius.circular(
                                                  10)),
                                        ),
                                      ),
                                    ),
                                  )
                                else
                                  Expanded(
                                    child: SizedBox(
                                      height: 38,
                                      child: OutlinedButton.icon(
                                        onPressed: () =>
                                            _openIncidentModule(0,
                                                report: item),
                                        icon: const Icon(
                                            Icons.picture_as_pdf_rounded,
                                            size: 15),
                                        label: Text(
                                            t('تقرير شامل PDF',
                                                'Full PDF Report'),
                                            style: const TextStyle(
                                                fontSize: 11.5)),
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor:
                                          const Color(0xFF1A5D3A),
                                          side: const BorderSide(
                                              color: Color(0xFF1A5D3A)),
                                          shape: RoundedRectangleBorder(
                                              borderRadius:
                                              BorderRadius.circular(
                                                  10)),
                                        ),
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
            Text(count,
                style: TextStyle(
                    fontSize: 20, fontWeight: FontWeight.bold, color: color)),
            const SizedBox(height: 2),
            Text(label,
                style: const TextStyle(fontSize: 11, color: Colors.white70)),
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
              color: active ? const Color(0xFF1A5D3A) : const Color(0xFFE5ECE8)),
        ),
        child: Text(
          label,
          style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: active ? Colors.white : const Color(0xFF4A5D52)),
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
            borderRadius: BorderRadius.circular(6)),
        child: Text(t('خطورة عالية', 'High'),
            style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: Color(0xFFDC2626))),
      );
    }
    if (severity == 'low') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
            color: const Color(0xFFDCFCE7),
            borderRadius: BorderRadius.circular(6)),
        child: Text(t('منخفضة', 'Low'),
            style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: Color(0xFF15803D))),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
          color: const Color(0xFFFEF3C7),
          borderRadius: BorderRadius.circular(6)),
      child: Text(t('متوسطة', 'Medium'),
          style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: Color(0xFFD97706))),
    );
  }
}
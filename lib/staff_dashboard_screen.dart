import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'services/session.dart';
import 'maintenance_parts_screen.dart';
import 'services/api_service.dart';
import 'widgets/campus_design.dart';
import 'widgets/staff_accept_slider.dart';
import 'widgets/campus_role_navigation.dart';
import 'screens/campus_notifications_screen.dart';
import 'screens/staff_task_locations_screen.dart';
import 'screens/periodic_inspections_screen.dart';

import 'dart:io';
import 'package:image_picker/image_picker.dart';

class StaffReport {
  final String id;
  final String? reportCode;
  final String? backendTaskId;
  final String? employeeId;
  String rawTaskStatus;
  final String titleAr;
  final String titleEn;
  final String locationAr;
  final String locationEn;
  final String reporterName;
  final String? submissionDate;
  final DateTime? submittedAt;
  final DateTime? deadline;
  final DateTime? completionDate;
  final String? teamName;
  final double? latitude;
  final double? longitude;
  final String severity;
  String status; // 'pending', 'in_progress', 'awaiting_inspection', 'resolved'
  bool isAccepted;
  String? maintenanceNote;
  final String? assignmentNotes;
  final String? rejectionNotes;
  List<ConsumedPartItem> consumedParts;
  bool noPartsConsumed;
  String? afterRepairPhoto;
  String? hazardPhoto;
  String? technicianSignatureBase64;

  StaffReport({
    required this.id,
    this.reportCode,
    this.backendTaskId,
    this.employeeId,
    this.rawTaskStatus = 'Assigned',
    required this.titleAr,
    required this.titleEn,
    required this.locationAr,
    required this.locationEn,
    required this.reporterName,
    this.submissionDate,
    this.submittedAt,
    this.deadline,
    this.completionDate,
    this.teamName,
    this.latitude,
    this.longitude,
    required this.severity,
    required this.status,
    this.isAccepted = false,
    this.maintenanceNote,
    this.assignmentNotes,
    this.rejectionNotes,
    List<ConsumedPartItem>? consumedParts,
    this.noPartsConsumed = false,
    this.afterRepairPhoto,
    this.hazardPhoto,
    this.technicianSignatureBase64,
  }) : consumedParts = consumedParts ?? [];

  bool get isLockedAfterCompletion =>
      status == 'awaiting_inspection' || status == 'resolved';

  static String _cleanDuplicateTitle(String text) {
    final trimmed = text.trim();
    final parts = trimmed.split(' - ');
    if (parts.length == 2 && parts[0].trim() == parts[1].trim()) {
      return parts[0].trim();
    }
    return trimmed;
  }

  factory StaffReport.fromApiJson(Map json) {
    final reportObj = json['report'] is Map ? json['report'] as Map : {};
    final locationObj = reportObj['location'] is Map
        ? reportObj['location'] as Map
        : {};
    final studentObj = reportObj['student'] is Map
        ? reportObj['student'] as Map
        : {};

    final taskIdStr = (json['TaskID'] ?? json['id'] ?? json['taskId'])
        ?.toString();
    final reportIdStr =
    (reportObj['ReportID'] ?? reportObj['reportId'] ?? reportObj['id'])
        ?.toString();
    final rawId = (taskIdStr ?? reportIdStr ?? '#TASK').toString();

    final rawTaskStatusStr = (json['TaskStatus'] ?? json['status'] ?? '')
        .toString();
    final rawStatus = rawTaskStatusStr.trim().toLowerCase().replaceAll(
      '_',
      ' ',
    );
    final reportStatus =
    (reportObj['CurrentStatus'] ?? reportObj['status'] ?? '')
        .toString()
        .trim()
        .toLowerCase()
        .replaceAll('_', ' ');

    // حالة المهمة من السيرفر هي المرجع، وليس حالة البلاغ العامة.
    // Assigned و Reassigned تحتاجان إلى القبول حتى لو كان البلاغ قيد العمل.
    var normalizedStatus = 'pending';
    if (rawStatus == 'verified' || rawStatus == 'resolved') {
      normalizedStatus = 'resolved';
    } else if (rawStatus == 'completed' || rawStatus == 'awaiting inspection') {
      normalizedStatus = 'awaiting_inspection';
    } else if (rawStatus == 'in progress') {
      normalizedStatus = 'in_progress';
    } else if (rawStatus.isEmpty) {
      // توافق مع الردود القديمة التي لا تحتوي على حالة المهمة.
      if (reportStatus == 'resolved') {
        normalizedStatus = 'resolved';
      } else if (reportStatus == 'awaiting inspection') {
        normalizedStatus = 'awaiting_inspection';
      } else if (reportStatus == 'in progress' || reportStatus == 'assigned') {
        normalizedStatus = 'in_progress';
      }
    }

    final rawSeverity =
    (reportObj['RiskLevel'] ??
        reportObj['riskLevel'] ??
        reportObj['severity'] ??
        json['severity'] ??
        'medium')
        .toString()
        .toLowerCase();

    var normalizedSeverity = 'medium';
    if (rawSeverity.contains('high') ||
        rawSeverity.contains('emerg') ||
        rawSeverity.contains('critic')) {
      normalizedSeverity = 'high';
    } else if (rawSeverity.contains('low')) {
      normalizedSeverity = 'low';
    }

    final titleText = _cleanDuplicateTitle(
      (reportObj['ProblemDescription'] ??
          reportObj['problemDescription'] ??
          reportObj['title'] ??
          json['title'] ??
          'بلاغ صيانة')
          .toString(),
    );

    final rawParts = [
      (locationObj['BuildingName'] ??
          locationObj['buildingName'] ??
          reportObj['buildingName'] ??
          '')
          .toString()
          .trim(),
      (reportObj['FloorLevel'] ??
          locationObj['FloorLevel'] ??
          locationObj['floorLevel'] ??
          reportObj['floorLevel'] ??
          '')
          .toString()
          .trim(),
      (reportObj['RoomOrDetails'] ??
          locationObj['RoomOrDetails'] ??
          locationObj['roomOrDetails'] ??
          reportObj['roomOrDetails'] ??
          '')
          .toString()
          .trim(),
    ].where((p) => p.isNotEmpty).toList();

    final dedupedParts = <String>[];
    for (final p in rawParts) {
      if (dedupedParts.isEmpty || dedupedParts.last != p) {
        dedupedParts.add(p);
      }
    }
    final combinedLocation = dedupedParts.join(' - ');

    final partsRaw = json['consumedParts'];
    final parsedParts = <ConsumedPartItem>[];
    if (partsRaw is List) {
      for (final p in partsRaw) {
        if (p is Map) {
          final pName = (p['PartName'] ?? p['partName'] ?? p['name'] ?? 'قطعة')
              .toString();
          final pQty =
              int.tryParse((p['Quantity'] ?? p['quantity'] ?? 1).toString()) ??
                  1;
          parsedParts.add(ConsumedPartItem(name: pName, quantity: pQty));
        }
      }
    }

    final photosRaw = reportObj['imageUrls'] ?? reportObj['photos'];
    String? hazardImg;
    if (photosRaw is List && photosRaw.isNotEmpty && photosRaw.first != null) {
      final firstPhoto = photosRaw.first;
      hazardImg = firstPhoto is Map
          ? (firstPhoto['ImageURL'] ?? firstPhoto['url'])?.toString()
          : firstPhoto.toString();
    }

    final taskPhotosRaw = json['taskPhotos'];
    String? afterPhoto = json['afterRepairPhoto']?.toString();
    if ((afterPhoto == null || afterPhoto.isEmpty) &&
        taskPhotosRaw is List &&
        taskPhotosRaw.isNotEmpty) {
      final firstTaskPhoto = taskPhotosRaw.first;
      afterPhoto = firstTaskPhoto is Map
          ? (firstTaskPhoto['ImageURL'] ?? firstTaskPhoto['url'])?.toString()
          : firstTaskPhoto?.toString();
    }

    final reporterStr =
    (studentObj['FullName'] ??
        studentObj['fullName'] ??
        reportObj['reporterName'] ??
        '')
        .toString()
        .trim();

    String? rejectionNotes;
    final inspections = json['inspections'];
    if (inspections is List &&
        inspections.isNotEmpty &&
        inspections.first is Map) {
      final latest = inspections.first as Map;
      if (latest['FinalDecision'] == 'Rejected') {
        rejectionNotes = latest['RejectionNotes']?.toString();
      }
    }

    final techSig = (json['TechnicianSignature'] ??
        json['technicianSignature'] ??
        '')
        .toString()
        .trim();

    final rawDate = (reportObj['SubmissionDate'] ??
            reportObj['submissionDate'] ??
            reportObj['createdAt'] ??
            '')
        .toString();
    final submissionDate = DateTime.tryParse(rawDate) == null
        ? null
        : rawDate.split('T').first.split(' ').first;

    final technician = json['technician'] is Map ? json['technician'] as Map : const {};
    final team = technician['team'] is Map ? technician['team'] as Map : const {};
    final teamName = (team['TeamName'] ?? team['teamName'] ?? technician['TeamName'] ?? json['TeamName'] ?? '').toString().trim();
    DateTime? date(Object? value) => DateTime.tryParse((value ?? '').toString());
    double? coordinate(Object? value) => double.tryParse((value ?? '').toString());

    return StaffReport(
      id: rawId.startsWith('#') ? rawId : '#$rawId',
      reportCode: reportIdStr,
      backendTaskId: taskIdStr,
      employeeId: (json['EmployeeID'] ?? json['employeeId'])?.toString(),
      rawTaskStatus: rawTaskStatusStr,
      titleAr: titleText,
      titleEn: titleText,
      locationAr: combinedLocation.isNotEmpty
          ? combinedLocation
          : 'الموقع الجامعي المحدد',
      locationEn: combinedLocation.isNotEmpty
          ? combinedLocation
          : 'Specified Campus Location',
      reporterName: reporterStr.isNotEmpty ? reporterStr : 'مُبلّغ جامعي',
      submissionDate: submissionDate,
      submittedAt: date(rawDate),
      deadline: date(json['Deadline'] ?? json['deadline']),
      completionDate: date(json['CompletionDate'] ?? json['completionDate']),
      teamName: teamName.isEmpty ? null : teamName,
      latitude: coordinate(reportObj['Latitude'] ?? reportObj['latitude']),
      longitude: coordinate(reportObj['Longitude'] ?? reportObj['longitude']),
      severity: normalizedSeverity,
      status: normalizedStatus,
      isAccepted:
      (rawStatus.isEmpty && json['isAccepted'] == true) ||
          normalizedStatus == 'in_progress' ||
          normalizedStatus == 'awaiting_inspection' ||
          normalizedStatus == 'resolved',
      maintenanceNote: (json['MaintenanceNotes'] ?? json['maintenanceNotes'])
          ?.toString(),
      assignmentNotes: json['AssignmentNotes']?.toString(),
      rejectionNotes: rejectionNotes,
      consumedParts: parsedParts,
      noPartsConsumed:
      json['NoPartsUsed'] == true || json['noPartsConsumed'] == true,
      afterRepairPhoto: afterPhoto,
      hazardPhoto: hazardImg,
      technicianSignatureBase64: techSig.isEmpty ? null : techSig,
    );
  }
}

typedef StaffTaskLoader = Future<List<Map<String, dynamic>>> Function({
  String? employeeId,
});

typedef StaffTaskAcceptor = Future<Object?> Function({
  required String taskId,
  String? employeeId,
});

class StaffDashboardScreen extends StatefulWidget {
  final String userName;
  final String userRole;
  final String? employeeId;
  final bool isArabic;
  final StaffTaskLoader? loadTasks;

  const StaffDashboardScreen({
    super.key,
    required this.userName,
    required this.userRole,
    this.employeeId,
    this.isArabic = true,
    this.loadTasks,
  });

  @override
  State<StaffDashboardScreen> createState() => _StaffDashboardScreenState();
}

class _StaffDashboardScreenState extends State<StaffDashboardScreen> {
  late bool _isAr;
  int _tabIndex = 0;
  final List<String> _tabFilters = ['all', 'all', 'all', 'all'];
  String get _filterStatus => _tabFilters[_tabIndex];
  set _filterStatus(String value) => _tabFilters[_tabIndex] = value;
  bool _navigationPending = false;
  bool _isLoading = false;
  String? _backendNotice;
  bool _isUsingFallback = false;

  List<StaffReport> _reports = [];

  @override
  void initState() {
    super.initState();
    _isAr = widget.isArabic;
    _loadMaintenanceTasksFromApi();
  }

  String t(String ar, String en) => _isAr ? ar : en;

  Future<void> _loadMaintenanceTasksFromApi() async {
    if (_isLoading) return;
    setState(() {
      _isLoading = true;
      _backendNotice = null;
    });

    try {
      final loader = widget.loadTasks ?? ApiService.getMaintenanceTasks;
      final res = await loader(
        employeeId: widget.employeeId,
      );

      if (!mounted) return;
      final parsed = res.map(StaffReport.fromApiJson).where((task) =>
        widget.employeeId == null || task.employeeId == null || task.employeeId == widget.employeeId,
      ).toList();

      setState(() {
        _reports = parsed;
        _isUsingFallback = false;
        _isLoading = false;
        _backendNotice = parsed.isEmpty
            ? t(
          'لا توجد مهام صيانة مسجلة في قاعدة البيانات حالياً.',
          'No maintenance tasks found in database yet.',
        )
            : null;
      });
    } catch (e) {
      if (!mounted) return;
      final errMsg = e.toString().replaceFirst('Exception: ', '');
      setState(() {
        _reports = [];
        _isUsingFallback = true;
        _isLoading = false;
        _backendNotice = t(
          'تعذر جلب المهام من الخادم ($errMsg).',
          'Failed to load tasks ($errMsg).',
        );
      });
    }
  }

  List<StaffReport> get _activeTasks => _reports.where((r) => !r.isLockedAfterCompletion).toList();
  List<StaffReport> get _workLog => _reports.where((r) => r.isLockedAfterCompletion).toList();
  String get _employeeId => widget.employeeId ?? activeUser?.id ?? '';

  List<StaffReport> _sortedTasks(Iterable<StaffReport> rows, {bool history = false}) {
    final result = rows.toList();
    result.sort((a, b) {
      if (history) {
        final da = a.completionDate;
        final db = b.completionDate;
        if (da != null && db != null) return db.compareTo(da);
        if (da != null) return -1;
        if (db != null) return 1;
        return (b.submissionDate ?? '').compareTo(a.submissionDate ?? '');
      }
      if (a.isLockedAfterCompletion != b.isLockedAfterCompletion) {
        return a.isLockedAfterCompletion ? 1 : -1;
      }
      int rank(String level) => level == 'high' ? 0 : level == 'medium' ? 1 : 2;
      final severity = rank(a.severity).compareTo(rank(b.severity));
      if (severity != 0) return severity;
      if (a.deadline != null && b.deadline != null) return a.deadline!.compareTo(b.deadline!);
      if (a.deadline != null) return -1;
      if (b.deadline != null) return 1;
      return (b.submissionDate ?? '').compareTo(a.submissionDate ?? '');
    });
    return result;
  }

  List<StaffReport> get _filteredList {
    final source = _tabIndex == 1 ? _activeTasks : _tabIndex == 2 ? _workLog : _reports;
    final rows = _filterStatus == 'all' ? source
      : _filterStatus == 'resolved' && _tabIndex == 0
        ? source.where((r) => r.isLockedAfterCompletion)
        : source.where((r) => r.status == _filterStatus);
    return _sortedTasks(rows, history: _tabIndex == 2);
  }

  void _selectTab(int index) {
    if (mounted && _tabIndex != index) setState(() => _tabIndex = index);
  }

  Future<void> _openNotifications() async {
    if (_employeeId.isEmpty || _navigationPending || !mounted) return;
    _navigationPending = true;
    try {
      await Navigator.push(context, MaterialPageRoute(builder: (_) =>
        CampusNotificationsScreen(isArabic: _isAr, receiverId: _employeeId, receiverRole: 'technician')));
    } finally {
      _navigationPending = false;
    }
  }

  void _openLocations() {
    Navigator.push(context, MaterialPageRoute(builder: (_) => StaffTaskLocationsScreen(
      isArabic: _isAr,
      locations: [
        for (final task in _sortedTasks(_activeTasks))
          StaffTaskLocation(
            title: _isAr ? task.titleAr : task.titleEn,
            location: _isAr ? task.locationAr : task.locationEn,
            latitude: task.latitude, longitude: task.longitude,
          ),
      ],
    )));
  }

  void _confirmLogout() {
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: _isAr ? TextDirection.rtl : TextDirection.ltr,
        child: AlertDialog(
          title: Text(t('تسجيل الخروج','Sign out')),
          content: Text(t('هل تريد تسجيل الخروج من الحساب؟','Sign out of this account?')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(t('إلغاء','Cancel'))),
            FilledButton(onPressed: () { Navigator.pop(ctx); _logout(); },
              child: Text(t('خروج','Sign out'))),
          ],
        ),
      ),
    );
  }

  Widget _buildProfile() {
    final available = !_isLoading && !_isUsingFallback;
    String count(int value) => available ? '$value' : '—';
    final approved = _reports.where((r) => r.status == 'resolved').length;
    final teams = _reports.map((r) => r.teamName).whereType<String>().toSet();
    // No repair-start timestamp is guaranteed by the current schema. Measure
    // only the real interval from submission to recorded completion.
    final durations = _workLog.where((r) =>
      r.submittedAt != null && r.completionDate != null &&
      !r.completionDate!.isBefore(r.submittedAt!),
    ).map((r) => r.completionDate!.difference(r.submittedAt!).inMinutes).toList();
    final avgHours = durations.isEmpty ? null :
      durations.reduce((a,b) => a+b) / durations.length / 60;
    return SafeArea(
      bottom: false,
      child: CampusRoleProfile(
        isArabic: _isAr, name: widget.userName,
        roleLabel: t('فني صيانة','Maintenance technician'),
        stats: [
          CampusProfileStat(t('المهام','Tasks'), count(_reports.length), Icons.assignment_outlined, campusGreen),
          CampusProfileStat(t('نشطة','Active'), count(_activeTasks.length), Icons.build_outlined, const Color(0xFFB96A0D)),
          CampusProfileStat(t('معتمدة','Verified'), count(approved), Icons.check_circle_outline, const Color(0xFF176B87)),
        ],
        fields: [
          CampusProfileField(t('الرقم الوظيفي','Employee ID'),
            _employeeId.isEmpty ? t('غير متوفر','Unavailable') : _employeeId, Icons.badge_outlined),
          CampusProfileField(t('قسم الصيانة','Maintenance team'),
            teams.isEmpty ? t('غير متوفر في بيانات الحساب','Unavailable in account data') : teams.join(' • '),
            Icons.groups_outlined),
          CampusProfileField(t('نسبة المهام المعتمدة','Verified task rate'),
            !available || _reports.isEmpty ? '—' : '${(approved * 100 / _reports.length).round()}%',
            Icons.analytics_outlined),
          CampusProfileField(t('متوسط الوقت من البلاغ إلى الإنجاز','Average report-to-completion time'),
            !available || avgHours == null ? '—' : '${avgHours.toStringAsFixed(1)} ${t('ساعة','hours')}',
            Icons.timer_outlined),
        ],
        onLanguage: () => setState(() => _isAr = !_isAr),
        onNotifications: _employeeId.isEmpty ? null : _openNotifications,
        onLogout: _confirmLogout,
        onRefresh: _loadMaintenanceTasksFromApi,
      ),
    );
  }

  void _openReportDetailsPage(StaffReport report) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => StaffReportDetailScreen(
          report: report,
          employeeId: widget.employeeId,
          isArabic: _isAr,
          onReportUpdated: () {
            if (mounted) setState(() {});
          },
        ),
      ),
    ).then((_) {
      if (mounted && !_isUsingFallback) {
        _loadMaintenanceTasksFromApi();
      }
    });
  }

  Future<void> _logout() => signOut();

  @override
  Widget build(BuildContext context) {
    final pendingCount = _reports.where((r) => r.status == 'pending').length;
    final progressCount = _reports.where((r) => r.status == 'in_progress').length;
    final resolvedCount = _reports.where((r) => r.isLockedAfterCompletion).length;
    final reports = _filteredList;
    final roleTitle = [
      widget.userRole == 'supervisor' ? t('لوحة مشرف السلامة', 'Safety Supervisor Panel')
          : t('لوحة فريق الصيانة', 'Maintenance Team Panel'),
      t('مهامي','My tasks'), t('سجل الإنجاز','Work log'), t('الملف الشخصي','Profile'),
    ][_tabIndex];

    return Directionality(
      textDirection: _isAr ? TextDirection.rtl : TextDirection.ltr,
      child: PopScope(
        canPop: _tabIndex == 0,
        onPopInvokedWithResult: (didPop, _) { if (!didPop && _tabIndex != 0) _selectTab(0); },
        child: Builder(
        builder: (context) => Scaffold(
          backgroundColor: campusBg,
          appBar: _dashboardHeader(context, roleTitle),
          bottomNavigationBar: CampusRoleNavigation(
            role: CampusNavigationRole.technician, index: _tabIndex,
            isArabic: _isAr, onSelected: _selectTab,
          ),
          body: _tabIndex == 3 ? _buildProfile() : SafeArea(
            bottom: false,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final gutter = (constraints.maxWidth -
                            constraints.maxWidth.clamp(0.0, 680.0)) /
                        2 +
                    12;
                return RefreshIndicator(
                  onRefresh: _loadMaintenanceTasksFromApi,
                  color: campusGreen,
                  child: CustomScrollView(
                    key: PageStorageKey('staff_page_$_tabIndex'),
                    physics: const AlwaysScrollableScrollPhysics(),
                    slivers: [
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(gutter, 8, gutter, 12),
                        sliver: SliverToBoxAdapter(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (_tabIndex == 0) Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(child: _statBox(t('جديدة', 'New'), pendingCount, const Color(0xFFB77705), const Color(0xFFFFF6DC), Icons.schedule_rounded)),
                                  const SizedBox(width: 8),
                                  Expanded(child: _statBox(t('قيد العمل', 'Active'), progressCount, const Color(0xFF23758B), const Color(0xFFE4F5FB), Icons.build_rounded)),
                                  const SizedBox(width: 8),
                                  Expanded(child: _statBox(t('منجزة', 'Done'), resolvedCount, campusGreen, const Color(0xFFE5F5E8), Icons.check_circle_rounded)),
                                ],
                              ),
                              if (_tabIndex == 0 || _tabIndex == 1) ...[
                                const SizedBox(height: 10),
                                CampusAction(
                                  key: const ValueKey('staff_periodic_inspections'),
                                  label: t('مهام التفتيش الدوري', 'Periodic inspections'),
                                  icon: Icons.fact_check_outlined,
                                  outlined: true,
                                  onPressed: () => Navigator.push(context, MaterialPageRoute(
                                    builder: (_) => PeriodicInspectionsScreen(
                                      isArabic: _isAr, isSupervisor: false))),
                                ),
                                const SizedBox(height: 8),
                              ],
                              if (_tabIndex == 1 && !_isUsingFallback && !_isLoading) ...[
                                CampusAction(
                                  key: const ValueKey('staff_task_locations'),
                                  label: t('مواقع المهام','Task locations'),
                                  icon: Icons.map_outlined,
                                  onPressed: _openLocations,
                                  outlined: true,
                                ),
                                const SizedBox(height: 10),
                                if (_activeTasks.any((task) => task.deadline != null &&
                                    !task.deadline!.isAfter(DateTime.now().add(const Duration(hours: 24)))))
                                  _StaffNotice(
                                    message: t('لديك مهام تجاوزت الموعد أو تستحق خلال 24 ساعة.',
                                      'Some tasks are overdue or due within 24 hours.'),
                                    icon: Icons.timer_outlined,
                                    color: const Color(0xFFB45309),
                                    background: const Color(0xFFFFF3D0),
                                  ),
                              ],
                              if (_tabIndex == 2 && !_isUsingFallback && !_isLoading)
                                CampusCard(child: Row(children: [
                                  const Icon(Icons.check_circle_outline, color: campusGreen),
                                  const SizedBox(width: 8),
                                  Expanded(child: Text(t('المنجزة: ${_workLog.length}  •  المعتمدة: ${_reports.where((r) => r.status == 'resolved').length}',
                                    'Completed: ${_workLog.length}  •  Verified: ${_reports.where((r) => r.status == 'resolved').length}'),
                                    style: const TextStyle(fontWeight: FontWeight.w700, color: campusDark))),
                                ])),
                              if (_backendNotice != null) ...[
                                const SizedBox(height: 10),
                                _StaffNotice(
                                  message: _backendNotice!,
                                  icon: _isUsingFallback ? Icons.cloud_off_outlined : Icons.info_outline,
                                  color: _isUsingFallback ? const Color(0xFFB45309) : campusGreen,
                                  background: _isUsingFallback ? const Color(0xFFFFF3D0) : const Color(0xFFE5F3E8),
                                ),
                              ],
                              const SizedBox(height: 12),
                              _filterBar(),
                            ],
                          ),
                        ),
                      ),
                      if (_isLoading)
                        const SliverToBoxAdapter(
                          child: Padding(
                            padding: EdgeInsets.symmetric(vertical: 38),
                            child: Center(child: CircularProgressIndicator(color: campusGreen)),
                          ),
                        )
                      else if (reports.isEmpty)
                        SliverPadding(
                          padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 14),
                          sliver: SliverToBoxAdapter(
                            child: CampusCard(
                              padding: const EdgeInsets.all(22),
                              child: Column(
                                children: [
                                  const Icon(Icons.inbox_outlined, color: campusGreen, size: 32),
                                  const SizedBox(height: 8),
                                  Text(
                                    t('لا توجد بلاغات في هذا التصنيف', 'No reports in this filter'),
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(color: campusMuted, fontSize: 13, fontWeight: FontWeight.bold),
                                  ),
                                  if (_isUsingFallback) ...[
                                    const SizedBox(height: 12),
                                    CampusAction(label: t('إعادة المحاولة', 'Retry'), onPressed: _loadMaintenanceTasksFromApi),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        )
                      else
                        SliverPadding(
                          padding: EdgeInsets.fromLTRB(gutter, 2, gutter, 14),
                          sliver: SliverList(
                            delegate: SliverChildBuilderDelegate(
                              (context, index) => Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: _reportCard(reports[index]),
                              ),
                              childCount: reports.length,
                            ),
                          ),
                        ),
                      const CampusFooterSliver(),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
      ),
    );
  }

  AppBar _dashboardHeader(BuildContext context, String title) {
    final extra = (MediaQuery.textScalerOf(context).scale(17) - 17).clamp(0.0, 40.0).toDouble();
    Widget action(IconData icon, String tooltip, VoidCallback? onPressed) => IconButton(
      constraints: const BoxConstraints(minWidth: 36, minHeight: 44),
      padding: const EdgeInsets.symmetric(horizontal: 5),
      iconSize: 21,
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon),
    );
    return AppBar(
      toolbarHeight: 111 + extra * 2.5,
      titleSpacing: 0,
      backgroundColor: campusGreen,
      foregroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: true,
      automaticallyImplyLeading: false,
      flexibleSpace: const CampusBackdrop(mirror: true),
      title: CampusHeaderTitle(
        bottomInset: 12,
        leftActions: [
          CampusNotificationBell(receiverId: _employeeId, receiverRole: 'technician',
            label: t('الإشعارات', 'Notifications'), onOpen: _openNotifications, compact: true),
          action(Icons.refresh_rounded, t('تحديث المهام', 'Refresh tasks'), _isLoading ? null : _loadMaintenanceTasksFromApi),
          action(Icons.language_rounded, t('تغيير اللغة', 'Change language'), () => setState(() => _isAr = !_isAr)),
        ],
        title: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 17, color: Colors.white, fontWeight: FontWeight.w800, height: 1.18),
            ),
            const SizedBox(height: 4),
            Text(
              [
                t('إدارة وتنفيذ مهام الصيانة', 'Manage maintenance tasks'),
                t('المهام المسندة والأولويات','Assigned tasks and priorities'),
                t('الإصلاحات السابقة واعتماد المشرف','Repair history and approval'),
                t('بيانات المستخدم والمعلومات الوظيفية','Account and employment information'),
              ][_tabIndex],
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11.5, height: 1.2, color: Color(0xFFE4F3E8)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statBox(String label, int count, Color color, Color tint, IconData icon) {
    const radius = BorderRadius.all(Radius.circular(16));
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: const [BoxShadow(color: Color(0x170B5032), blurRadius: 10, offset: Offset(0, 4))],
        border: Border.all(color: tint),
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Stack(
          children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.white, tint],
                  ),
                ),
              ),
            ),
            Positioned.fill(child: CampusCorner(color: color)),
            PositionedDirectional(
              bottom: 4,
              end: 6,
              child: Icon(icon, color: color.withValues(alpha: .16), size: 20),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 13, 4, 13),
              child: SizedBox(
                width: double.infinity,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_isLoading || _isUsingFallback ? '—' : '$count', textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 25, height: 1.05, color: color, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 5),
                    Text(label, textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.w800)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _filterBar() {
    final filters = [
      ('all', t('الكل', 'All'), Icons.dashboard_outlined),
      if (_tabIndex != 2) ('pending', t('قيد المراجعة', 'Pending'), Icons.access_time_rounded),
      if (_tabIndex != 2) ('in_progress', t('جاري العمل', 'In Progress'), Icons.settings_outlined),
      if (_tabIndex == 2) ('awaiting_inspection', t('بانتظار الاعتماد', 'Awaiting approval'), Icons.fact_check_outlined),
      if (_tabIndex != 1) ('resolved', _tabIndex == 2 ? t('معتمدة','Verified') : t('تم الإصلاح', 'Repaired'), Icons.check_rounded),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final scaled = MediaQuery.textScalerOf(context).scale(12);
        final twoRows = constraints.maxWidth < 260 || scaled > 19;
        final height = 57.0 + (scaled - 12).clamp(0.0, 35.0).toDouble() * 2.6;
        Widget row(int first, int end) => SizedBox(
          height: height,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = first; i < end; i++) ...[
                if (i > first) const SizedBox(width: 6),
                Expanded(child: _filterBtn(filters[i].$1, filters[i].$2, filters[i].$3)),
              ],
            ],
          ),
        );
        return twoRows && filters.length > 2
            ? Column(children: [row(0, 2), const SizedBox(height: 6), row(2, filters.length)])
            : row(0, filters.length);
      },
    );
  }

  Widget _filterBtn(String value, String label, IconData icon) {
    final active = _filterStatus == value;
    final foreground = active ? Colors.white : campusDark;
    final radius = BorderRadius.circular(16);
    return Semantics(
      button: true,
      selected: active,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: const [BoxShadow(color: Color(0x190B5032), blurRadius: 9, offset: Offset(0, 4))],
        ),
        child: Material(
          color: active ? campusGreen : Colors.white,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: ValueKey('staff_filter_$value'),
            onTap: () => setState(() => _filterStatus = value),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 6),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 19, color: foreground),
                  const SizedBox(height: 3),
                  Flexible(child: Text(
                    label, textAlign: TextAlign.center,
                    maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, height: 1.12, color: foreground),
                  )),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _reportCard(StaffReport item) {
    final high = item.severity == 'high';
    final accent = high ? const Color(0xFFB52B35) : campusGreen;
    final (statusMessage, statusColor, statusBg, statusIcon) = switch (item.status) {
      'resolved' => (t('تم اعتماد وإغلاق المهمة', 'Task verified & closed'), campusGreen, const Color(0xFFD4ECD8), Icons.check_circle_rounded),
      'awaiting_inspection' => (t('بانتظار اعتماد المشرف', 'Awaiting supervisor approval'), const Color(0xFF176B87), const Color(0xFFE0F2FE), Icons.fact_check_outlined),
      'in_progress' => (t('تم قبول البلاغ — جاري العمل', 'Accepted — In progress'), const Color(0xFF1D4ED8), const Color(0xFFDBEAFE), Icons.build_circle_outlined),
      _ => (t('بانتظار القبول والبدء', 'Pending acceptance'), const Color(0xFFB45309), const Color(0xFFFFF2CD), Icons.schedule_rounded),
    };
    const radius = BorderRadius.all(Radius.circular(17));
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: radius,
        border: Border.all(color: campusBorder),
        boxShadow: const [BoxShadow(color: Color(0x1A0B5032), blurRadius: 10, offset: Offset(0, 4))],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Stack(
          children: [
            PositionedDirectional(
              start: 0, top: 0, bottom: 0, width: 4,
              child: ColoredBox(color: accent),
            ),
            Material(
              color: Colors.transparent,
              child: InkWell(
                key: ValueKey('staff_card_${item.id}'),
                onTap: () => _openReportDetailsPage(item),
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(13, 11, 11, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final badges = Wrap(
                            spacing: 5, runSpacing: 4,
                            children: [_buildStatusBadge(item.status), _buildSeverityBadge(item.severity)],
                          );
                          final id = Text(
                            item.id,
                            textDirection: TextDirection.ltr,
                            textAlign: _isAr ? TextAlign.right : TextAlign.left,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: campusMuted, fontSize: 11, fontWeight: FontWeight.w700),
                          );
                          if (constraints.maxWidth < 255 || MediaQuery.textScalerOf(context).scale(12) > 17) {
                            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [badges, const SizedBox(height: 5), id]);
                          }
                          return Row(
                            children: [
                              Flexible(flex: 3, child: badges),
                              const SizedBox(width: 8),
                              Expanded(flex: 4, child: id),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _isAr ? item.titleAr : item.titleEn,
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: campusDark, fontSize: 15, fontWeight: FontWeight.w800, height: 1.28),
                      ),
                      const SizedBox(height: 10),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final location = _StaffMeta(icon: Icons.location_on_rounded, value: _isAr ? item.locationAr : item.locationEn);
                          final date = item.submissionDate;
                          if (date == null) return location;
                          final dateWidget = _StaffMeta(icon: Icons.calendar_month_outlined, value: date, ltr: true);
                          if (constraints.maxWidth < 210 || MediaQuery.textScalerOf(context).scale(12) > 17) {
                            return Column(children: [location, const SizedBox(height: 5), dateWidget]);
                          }
                          return Row(children: [
                            Expanded(flex: 3, child: location),
                            const SizedBox(width: 7),
                            Container(color: campusBorder, width: 1, height: 15),
                            const SizedBox(width: 7),
                            Expanded(flex: 2, child: dateWidget),
                          ]);
                        },
                      ),
                      const SizedBox(height: 6),
                      _StaffMeta(icon: Icons.person_outline_rounded, value: '${t('المُبلّغ:', 'Reporter:')} ${item.reporterName}'),
                      if (!item.isLockedAfterCompletion && item.deadline != null) ...[
                        const SizedBox(height: 7),
                        _deadlineBadge(item.deadline!),
                      ],
                      if (item.isLockedAfterCompletion && _tabIndex == 2) ...[
                        const SizedBox(height: 7),
                        if (item.completionDate != null)
                          _StaffMeta(icon: Icons.event_available_rounded,
                            value: '${t('تاريخ الإنجاز:', 'Completed:')} ${MaterialLocalizations.of(context).formatCompactDate(item.completionDate!.toLocal())}'),
                        _StaffMeta(icon: Icons.inventory_2_outlined,
                          value: item.noPartsConsumed
                            ? t('لم تستخدم قطع','No parts used')
                            : item.consumedParts.isEmpty
                                ? t('لا توجد قطع مسجلة','No recorded parts')
                                : item.consumedParts.map((p) => '${p.name} ×${p.quantity}').join('، ')),
                      ],
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 8),
                              decoration: BoxDecoration(color: statusBg, borderRadius: BorderRadius.circular(9)),
                              child: Row(children: [
                                Icon(statusIcon, size: 17, color: statusColor),
                                const SizedBox(width: 5),
                                Expanded(child: Text(statusMessage, style: TextStyle(color: statusColor, fontSize: 11.5, fontWeight: FontWeight.w800, height: 1.2))),
                              ]),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            width: 32, height: 32,
                            decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFFDCEFE1)),
                            child: Icon(_isAr ? Icons.chevron_left_rounded : Icons.chevron_right_rounded, color: campusGreen, size: 23),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _deadlineBadge(DateTime deadline) {
    final remaining = deadline.toLocal().difference(DateTime.now());
    final late = remaining.isNegative;
    final soon = !late && remaining <= const Duration(hours: 24);
    final tone = late ? const Color(0xFFB82530) : soon ? const Color(0xFFB45309) : campusGreen;
    final localizations = MaterialLocalizations.of(context);
    final due = '${localizations.formatCompactDate(deadline.toLocal())} ${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(deadline.toLocal()))}';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(color: tone.withValues(alpha: .08), borderRadius: BorderRadius.circular(9)),
      child: Row(children: [
        Icon(Icons.timer_outlined, size: 17, color: tone),
        const SizedBox(width: 6),
        Expanded(child: Text(
          '${late ? t('متأخرة','Overdue') : soon ? t('خلال 24 ساعة','Due within 24 h') : t('الموعد النهائي','Deadline')}: $due',
          style: TextStyle(color: tone, fontSize: 11.5, fontWeight: FontWeight.w700),
        )),
      ]),
    );
  }

  Widget _buildStatusBadge(String status) {
    if (status == 'resolved') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: const Color(0xFFDCFCE7),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          t('معتمد', 'Verified'),
          style: const TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.bold,
            color: Color(0xFF15803D),
          ),
        ),
      );
    } else if (status == 'awaiting_inspection') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: const Color(0xFFE0F2FE),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          t('بانتظار الاعتماد', 'Awaiting Audit'),
          style: const TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.bold,
            color: Color(0xFF0369A1),
          ),
        ),
      );
    } else if (status == 'in_progress') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: const Color(0xFFDBEAFE),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          t('جاري العمل', 'In Progress'),
          style: const TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.bold,
            color: Color(0xFF1D4ED8),
          ),
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF3C7),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        t('جديد', 'Pending'),
        style: const TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.bold,
          color: Color(0xFFB45309),
        ),
      ),
    );
  }

  Widget _buildSeverityBadge(String severity) {
    if (severity == 'high') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: const Color(0xFFFEE2E2),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          t('عالية', 'High'),
          style: const TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.bold,
            color: Color(0xFFDC2626),
          ),
        ),
      );
    } else if (severity == 'medium') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: const Color(0xFFFEF3C7),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          t('متوسطة', 'Medium'),
          style: const TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.bold,
            color: Color(0xFFD97706),
          ),
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xFFDCFCE7),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        t('منخفضة', 'Low'),
        style: const TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.bold,
          color: Color(0xFF15803D),
        ),
      ),
    );
  }
}

class StaffReportDetailScreen extends StatefulWidget {
  final StaffReport report;
  final String? employeeId;
  final bool isArabic;
  final VoidCallback onReportUpdated;
  final StaffTaskAcceptor? acceptTask;

  const StaffReportDetailScreen({
    super.key,
    required this.report,
    this.employeeId,
    required this.isArabic,
    required this.onReportUpdated,
    this.acceptTask,
  });

  @override
  State<StaffReportDetailScreen> createState() =>
      _StaffReportDetailScreenState();
}

class _StaffReportDetailScreenState extends State<StaffReportDetailScreen> {
  late String _currentStatus;
  String _selectedWorkStatus = 'in_progress';
  late bool _isAccepted;
  late TextEditingController _noteController;
  late List<ConsumedPartItem> _consumedParts;
  late bool _noPartsConsumed;

  bool _isSubmitting = false;
  XFile? _afterRepairImage;
  String? _technicianSignatureBase64;

  bool get _isCompletedOrSubmitted =>
      widget.report.isLockedAfterCompletion ||
          _currentStatus == 'awaiting_inspection' ||
          _currentStatus == 'resolved';

  @override
  void initState() {
    super.initState();
    _currentStatus = widget.report.status;
    _isAccepted = widget.report.isAccepted;
    _noteController = TextEditingController(
      text: widget.report.maintenanceNote ?? '',
    );
    _consumedParts = widget.report.consumedParts
        .map((p) => ConsumedPartItem(name: p.name, quantity: p.quantity))
        .toList();
    _noPartsConsumed = widget.report.noPartsConsumed && _consumedParts.isEmpty;
    _technicianSignatureBase64 = widget.report.technicianSignatureBase64;
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  String t(String ar, String en) => widget.isArabic ? ar : en;

  Future<void> _acceptReport() async {
    if (_isSubmitting || _isCompletedOrSubmitted || _isAccepted) return;

    final taskId = widget.report.backendTaskId;
    if (taskId == null || taskId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(t('معرّف المهمة غير موجود', 'Missing task ID'))),
      );
      return;
    }
    setState(() => _isSubmitting = true);

    try {
      final accept = widget.acceptTask ?? ApiService.acceptMaintenanceTask;
      await accept(
        taskId: taskId,
        employeeId: widget.employeeId ?? widget.report.employeeId,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            t('تعذر قبول المهمة على الخادم: $e', 'Failed to accept task: $e'),
          ),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
      return;
    }

    if (!mounted) return;

    setState(() {
      _isSubmitting = false;
      _isAccepted = true;
      _currentStatus = 'in_progress';
      _selectedWorkStatus = 'in_progress';
      widget.report.rawTaskStatus = 'In Progress';
      widget.report.isAccepted = true;
      widget.report.status = 'in_progress';
    });
    widget.onReportUpdated();

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          t(
            'تم قبول البلاغ بنجاح! توجه إلى الموقع للبدء بالعمل.',
            'Report accepted! Head to site to start repair.',
          ),
        ),
        backgroundColor: const Color(0xFF1A5D3A),
      ),
    );
  }

  void _addPartDialog() {
    if (_isCompletedOrSubmitted || _isSubmitting) return;

    final nameController = TextEditingController();
    var qty = 1;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => Directionality(
          textDirection: widget.isArabic
              ? TextDirection.rtl
              : TextDirection.ltr,
          child: AlertDialog(
            scrollable: true,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Text(
              t('إضافة قطعة مستهلكة للبلاغ', 'Add Consumed Part'),
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameController,
                  decoration: InputDecoration(
                    labelText: t('اسم القطعة أو المادة', 'Part Name'),
                    hintText: t('مثال: مقبس كهربائي جداري', 'e.g. Wall Socket'),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      t('الكمية:', 'Quantity:'),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          onPressed: qty > 1
                              ? () => setDialogState(() => qty--)
                              : null,
                          icon: const Icon(
                            Icons.remove_circle_outline,
                            color: Color(0xFF1A5D3A),
                          ),
                        ),
                        Text(
                          '$qty',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        IconButton(
                          onPressed: () => setDialogState(() => qty++),
                          icon: const Icon(
                            Icons.add_circle_outline,
                            color: Color(0xFF1A5D3A),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(
                  t('إلغاء', 'Cancel'),
                  style: const TextStyle(color: Color(0xFF6B7C72)),
                ),
              ),
              ElevatedButton(
                onPressed: () {
                  final name = nameController.text.trim();
                  if (name.isNotEmpty) {
                    setState(() {
                      final index = _consumedParts.indexWhere(
                            (part) => part.name.trim() == name,
                      );
                      if (index == -1) {
                        _consumedParts.add(
                          ConsumedPartItem(name: name, quantity: qty),
                        );
                      } else {
                        _consumedParts[index].quantity += qty;
                      }
                      _noPartsConsumed = false;
                    });
                    Navigator.pop(ctx);
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF1A5D3A),
                  foregroundColor: Colors.white,
                ),
                child: Text(t('إضافة', 'Add')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickAfterRepairImage() async {
    if (_isSubmitting || _isCompletedOrSubmitted || !_isAccepted) return;
    try {
      final pickedFile = await ImagePicker().pickImage(
        source: ImageSource.camera,
        imageQuality: 85,
      );
      if (pickedFile == null || !mounted) return;
      setState(() => _afterRepairImage = pickedFile);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(t('تعذّر فتح الكاميرا. تحقق من الأذونات وحاول مجدداً.',
          'Could not open camera. Check permissions and try again.')),
      ));
    }
  }

  Future<void> _saveReportChanges() async {
    if (_isSubmitting || _isCompletedOrSubmitted || !_isAccepted) return;

    final taskId = widget.report.backendTaskId;
    if (taskId == null || taskId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(t('معرّف المهمة غير موجود', 'Missing task ID'))),
      );
      return;
    }

    final isCompleting = _selectedWorkStatus == 'completed';

    if (isCompleting && _afterRepairImage == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            t(
              'التقط صورة بعد الإصلاح قبل إكمال المهمة.',
              'Capture an after-repair photo before completing the task.',
            ),
          ),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
      return;
    }

    if (isCompleting && !_noPartsConsumed && _consumedParts.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            t(
              'أضف القطع المستخدمة أو اختر أنه لم يتم استهلاك أي قطع.',
              'Add the used parts or confirm that no parts were consumed.',
            ),
          ),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
      return;
    }

    if (isCompleting &&
        (_technicianSignatureBase64 == null ||
            _technicianSignatureBase64!.trim().isEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            t(
              'يرجى إضافة توقيع الفني قبل إرسال إتمام الإصلاح.',
              'Please add technician signature before submitting repair.',
            ),
          ),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
      return;
    }

    final partsPayload = <Map<String, dynamic>>[
      if (!_noPartsConsumed)
        for (final p in _consumedParts)
          {'partName': p.name.trim(), 'quantity': p.quantity},
    ];

    final noteText = _noteController.text.trim();
    final backendTaskStatus = isCompleting ? 'Completed' : 'In Progress';

    String? afterRepairPhotoUrl;

    setState(() => _isSubmitting = true);

    try {
      if (isCompleting) {
        afterRepairPhotoUrl =
        await ApiService.uploadImage(_afterRepairImage!);
      }

      await ApiService.completeMaintenanceTask(
        taskId: taskId,
        status: backendTaskStatus,
        maintenanceNotes: noteText,
        noPartsConsumed: _noPartsConsumed,
        consumedParts: partsPayload,
        photoUrls: afterRepairPhotoUrl == null
            ? const <String>[]
            : <String>[afterRepairPhotoUrl],
        technicianSignature: isCompleting ? _technicianSignatureBase64 : null,
      );
    } catch (e) {
      if (!mounted) return;

      setState(() => _isSubmitting = false);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            t('تعذر حفظ التحديث على الخادم: $e', 'Failed to save changes: $e'),
          ),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
      return;
    }

    if (!mounted) return;

    final nextUiStatus = isCompleting ? 'awaiting_inspection' : 'in_progress';

    setState(() {
      _isSubmitting = false;
      _currentStatus = nextUiStatus;
      widget.report.status = nextUiStatus;
      widget.report.rawTaskStatus = backendTaskStatus;
      widget.report.maintenanceNote = noteText;
      widget.report.noPartsConsumed = _noPartsConsumed;
      widget.report.technicianSignatureBase64 = _technicianSignatureBase64;
      widget.report.consumedParts = _noPartsConsumed
          ? []
          : _consumedParts
          .map(
            (p) => ConsumedPartItem(name: p.name, quantity: p.quantity),
      )
          .toList();

      if (afterRepairPhotoUrl != null) {
        widget.report.afterRepairPhoto = afterRepairPhotoUrl;
      }
    });

    widget.onReportUpdated();

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          isCompleting
              ? t(
            'تم إرسال الإصلاح وتوثيق القطع والتوقيع. المهمة بانتظار اعتماد المشرف.',
            'Repair submitted! Task is awaiting supervisor verification.',
          )
              : t(
            'تم حفظ تقدم العمل والقطع بنجاح.',
            'Work progress and parts saved successfully.',
          ),
        ),
        backgroundColor: const Color(0xFF1A5D3A),
      ),
    );

    Navigator.pop(context);
  }


  @override
  Widget build(BuildContext context) {
    final isLocked = _isCompletedOrSubmitted;
    final executing = _isAccepted && !isLocked;

    return Directionality(
      textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Builder(
        builder: (context) => Scaffold(
          backgroundColor: campusBg,
          appBar: campusAppBar(
            context,
            title: executing ? t('تنفيذ الصيانة', 'Repair Execution') : t('تفاصيل المهمة', 'Task Details'),
            subtitle: executing
                ? t('تحديث حالة العمل وتوثيق الإصلاح', 'Update work and document repair')
                : t('عرض تفاصيل البلاغ ومتابعة التنفيذ', 'View report and track progress'),
            isArabic: widget.isArabic,
            illustrated: true,
          ),
          body: SafeArea(
            bottom: false,
            child: CampusPageScroll(
              key: ValueKey(executing ? 'staff_execution' : 'staff_details'),
              showFooter: MediaQuery.of(context).viewInsets.bottom == 0,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 650),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (executing)
                          CampusCard(
                            padding: EdgeInsets.zero,
                            child: ExpansionTile(
                              key: const ValueKey('staff_task_info'),
                              shape: const Border(),
                              collapsedShape: const Border(),
                              leading: const Icon(Icons.assignment_outlined, color: campusGreen),
                              title: Text(t('بيانات البلاغ', 'Report information'),
                                style: const TextStyle(fontSize: 14, color: campusGreen, fontWeight: FontWeight.w800)),
                              subtitle: Text(widget.isArabic ? widget.report.titleAr : widget.report.titleEn,
                                maxLines: 1, overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12, color: campusMuted)),
                              children: [
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                                  child: _taskDetails(isLocked),
                                ),
                              ],
                            ),
                          )
                        else
                          CampusCard(child: _taskDetails(isLocked)),
                        if ((widget.report.assignmentNotes ?? '').trim().isNotEmpty) ...[
                          const SizedBox(height: 10),
                          _StaffNotice(
                            message: '${t('ملاحظات المشرف للإسناد', 'Supervisor assignment notes')}: ${widget.report.assignmentNotes}',
                            icon: Icons.sticky_note_2_outlined,
                            color: campusGreen,
                            background: const Color(0xFFE3F3E7),
                          ),
                        ],
                        if ((widget.report.rejectionNotes ?? '').trim().isNotEmpty && !isLocked) ...[
                          const SizedBox(height: 10),
                          _StaffNotice(
                            message: '${t('سبب إعادة المهمة للصيانة', 'Reason for return to maintenance')}: ${widget.report.rejectionNotes}',
                            icon: Icons.warning_amber_rounded,
                            color: const Color(0xFF92400E),
                            background: const Color(0xFFFFF1CB),
                          ),
                        ],
                        const SizedBox(height: 13),
                        if (isLocked)
                          _lockedSummary()
                        else if (!_isAccepted) ...[
                          _StaffNotice(
                            message: t('البلاغ بانتظار القبول للبدء بالتنفيذ والتوجه للموقع',
                                'Task pending acceptance to start repair on site'),
                            icon: Icons.info_outline_rounded,
                            background: const Color(0xFFFFF1CA),
                            color: const Color(0xFF9A5508),
                          ),
                          const SizedBox(height: 18),
                          StaffAcceptSlider(
                            isArabic: widget.isArabic,
                            busy: _isSubmitting,
                            onAccept: _acceptReport,
                          ),
                        ] else ...[
                          _executionForm(),
                          const SizedBox(height: 16),
                          CampusAction(
                            label: _selectedWorkStatus == 'completed'
                                ? t('إتمام الإصلاح وإرساله للمشرف', 'Submit repair for inspection')
                                : t('حفظ تقدم العمل', 'Save progress'),
                            busy: _isSubmitting,
                            radius: 30,
                            icon: Icons.check_circle_outline_rounded,
                            onPressed: _isSubmitting ? null : _saveReportChanges,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _taskDetails(bool isLocked) {
    final r = widget.report;
    final taskId = r.id.replaceFirst('#', '');
    final reportId = (r.reportCode ?? '').replaceFirst('#', '');
    final photo = (r.afterRepairPhoto ?? '').trim().isNotEmpty
        ? r.afterRepairPhoto
        : r.hazardPhoto;
    final hasPhoto = (photo ?? '').trim().isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 6,
          runSpacing: 5,
          children: [_buildSeverityBadge(r.severity), _buildTaskStatePill(isLocked)],
        ),
        const SizedBox(height: 12),
        Text(
          '${t('مهمة', 'Task')} $taskId',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 11.5, color: campusMuted, height: 1.45),
        ),
        if (reportId.isNotEmpty)
          Text(
            '${t('بلاغ', 'Report')} $reportId',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11.5, color: campusMuted, height: 1.45),
          ),
        const SizedBox(height: 12),
        Text(
          widget.isArabic ? r.titleAr : r.titleEn,
          textAlign: TextAlign.center,
          style: const TextStyle(color: campusDark, fontSize: 17, fontWeight: FontWeight.w900, height: 1.35),
        ),
        const SizedBox(height: 12),
        const Divider(color: campusBorder, height: 1),
        const SizedBox(height: 12),
        _detailRow(Icons.location_on_outlined, t('الموقع', 'Location'), widget.isArabic ? r.locationAr : r.locationEn),
        const SizedBox(height: 8),
        _detailRow(Icons.person_outline_rounded, t('المبلّغ', 'Reporter'), r.reporterName),
        const SizedBox(height: 12),
        if (hasPhoto) ...[
          Text(
            (r.afterRepairPhoto ?? '').trim().isNotEmpty ? t('صورة بعد الإصلاح', 'After-repair photo') : t('صورة البلاغ المرفقة', 'Attached photo'),
            style: const TextStyle(color: campusGreen, fontSize: 13, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 7),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: Image.network(
                photo!,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => _StaffPhotoBox(
                  label: t('تعذّر تحميل الصورة', 'Photo could not be loaded'),
                  icon: Icons.broken_image_outlined,
                ),
              ),
            ),
          ),
        ] else
          _StaffPhotoBox(
            label: t('لا توجد صورة مرفقة', 'No photo attached'),
            icon: Icons.image_outlined,
          ),
      ],
    );
  }

  Widget _lockedSummary() {
    return CampusCard(
      color: const Color(0xFFF1FAF2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _StaffNotice(
            message: _currentStatus == 'resolved'
                ? t('تم اعتماد المهمة وإغلاقها من قِبل المشرف.', 'Task verified and closed by supervisor.')
                : t('تم إرسال إتمام الإصلاح وبانتظار اعتماد المشرف.', 'Completion submitted; awaiting approval.'),
            icon: Icons.verified_rounded,
            color: campusGreen,
            background: const Color(0xFFDDF1DF),
          ),
          if (_noteController.text.trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(t('ملاحظات الصيانة', 'Maintenance notes'),
              style: const TextStyle(fontWeight: FontWeight.w800, color: campusGreen, fontSize: 13)),
            const SizedBox(height: 5),
            Text(_noteController.text.trim(), style: const TextStyle(fontSize: 13, color: campusDark)),
          ],
          const SizedBox(height: 12),
          Text(t('القطع المستهلكة', 'Consumed parts'),
            style: const TextStyle(fontWeight: FontWeight.w800, color: campusGreen, fontSize: 13)),
          const SizedBox(height: 5),
          Text(
            _noPartsConsumed || _consumedParts.isEmpty
                ? t('لا يوجد', 'None')
                : _consumedParts.map((p) => '${p.name} (x${p.quantity})').join('، '),
            style: const TextStyle(color: campusDark, fontSize: 13),
          ),
        ],
      ),
    );
  }

  Widget _executionForm() {
    return CampusCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CampusSectionTitle(title: t('تحديث حالة العمل', 'Update work status'), icon: Icons.settings_outlined),
          const SizedBox(height: 10),
          Row(children: [
            _statusChip('in_progress', t('جاري العمل', 'In progress'), Icons.build_rounded, campusGreen),
            const SizedBox(width: 7),
            _statusChip('completed', t('تم الإصلاح', 'Repair completed'), Icons.check_circle_rounded, campusGreen),
          ]),
          const SizedBox(height: 15),
          Text(
            t('ملاحظات الصيانة وسبب الاستخدام', 'Maintenance notes & reason'),
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: campusDark),
          ),
          const SizedBox(height: 7),
          TextField(
            key: const ValueKey('staff_maintenance_notes'),
            controller: _noteController,
            enabled: !_isSubmitting,
            maxLines: 3,
            style: const TextStyle(fontSize: 16, color: campusDark),
            decoration: InputDecoration(
              hintText: t('اشرح تفاصيل الإصلاح ورقم القاعة/المحبس...', 'Explain repair actions...'),
              hintStyle: const TextStyle(fontSize: 13, color: campusMuted),
              filled: true,
              fillColor: const Color(0xFFF4F8F5),
              prefixIcon: const Icon(Icons.edit_note_rounded, color: campusGreen, size: 20),
              contentPadding: const EdgeInsets.all(12),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: campusBorder)),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: campusGreen)),
            ),
          ),
          const Divider(height: 26, color: campusBorder),
          Row(
            children: [
              Expanded(child: CampusSectionTitle(title: t('القطع والمواد المستخدمة', 'Used parts and materials'), icon: Icons.inventory_2_outlined)),
              const SizedBox(width: 6),
              Flexible(
                child: FilledButton(
                  key: const ValueKey('staff_add_part'),
                  onPressed: _isSubmitting ? null : _addPartDialog,
                  style: FilledButton.styleFrom(backgroundColor: campusGreen, padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.add_rounded, size: 16),
                    const SizedBox(width: 3),
                    Flexible(child: Text(t('إضافة قطعة', 'Add part'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800))),
                  ]),
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          for (var i = 0; i < _consumedParts.length; i++)
            _partRow(i),
          CheckboxListTile(
            key: const ValueKey('staff_no_parts'),
            value: _noPartsConsumed,
            dense: true,
            contentPadding: EdgeInsets.zero,
            onChanged: _isSubmitting
                ? null
                : (val) {
                    if (val == true && _consumedParts.isNotEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(t(
                          'احذف القطع من القائمة أولاً إذا لم تستخدم أي قطع.',
                          'Remove the listed parts first if no parts were used.',
                        ))),
                      );
                      return;
                    }
                    setState(() => _noPartsConsumed = val ?? false);
                  },
            activeColor: campusGreen,
            title: Text(t('لم يتم استهلاك أي قطع غيار لهذا البلاغ', 'No spare parts consumed'),
              style: const TextStyle(fontSize: 12, color: campusMuted)),
            controlAffinity: ListTileControlAffinity.leading,
          ),
          Visibility(
            visible: _selectedWorkStatus == 'completed',
            maintainState: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Divider(height: 22, color: campusBorder),
                TechSignaturePadBox(
                  title: t('توقيع الفني (إتمام الإصلاح)', 'Technician signature (repair completion)'),
                  clearLabel: t('مسح', 'Clear'),
                  enabled: !_isSubmitting,
                  initialBase64: _technicianSignatureBase64,
                  onChanged: (val) {
                    if (mounted) setState(() => _technicianSignatureBase64 = val);
                  },
                ),
              ],
            ),
          ),
          // تظهر وثائق الإصلاح فقط عند اختيار تم الإصلاح.
          if (_selectedWorkStatus == 'completed') ...[
            const Divider(height: 26, color: campusBorder),
            CampusSectionTitle(title: t('توثيق بعد الإصلاح', 'After-repair documentation'), icon: Icons.camera_alt_outlined),
            const SizedBox(height: 10),
            _StaffPhotoBox(
              label: _afterRepairImage == null
                  ? t('التقاط صورة بعد الإصلاح', 'Capture after-repair photo')
                  : t('إعادة التقاط الصورة', 'Retake photo'),
              icon: Icons.add_a_photo_outlined,
              onTap: _isSubmitting ? null : _pickAfterRepairImage,
            ),
            if (_afterRepairImage != null) ...[
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: kIsWeb
                      ? Image.network(_afterRepairImage!.path, fit: BoxFit.cover)
                      : Image.file(File(_afterRepairImage!.path), fit: BoxFit.cover),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _partRow(int index) {
    final item = _consumedParts[index];
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFF4F8F5),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: campusBorder),
      ),
      child: Row(
        children: [
          const SizedBox(width: 9),
          const Icon(Icons.inventory_2_outlined, size: 16, color: campusGreen),
          const SizedBox(width: 6),
          Expanded(child: Text(item.name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: campusDark))),
          const SizedBox(width: 5),
          Container(
            constraints: const BoxConstraints(minWidth: 35),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: campusBorder)),
            child: Text('${item.quantity}', textAlign: TextAlign.center, style: const TextStyle(color: campusGreen, fontSize: 13, fontWeight: FontWeight.w800)),
          ),
          IconButton(
            tooltip: t('حذف القطعة', 'Remove part'),
            onPressed: _isSubmitting ? null : () => setState(() => _consumedParts.removeAt(index)),
            icon: const Icon(Icons.delete_outline_rounded, color: Color(0xFFDC2626), size: 20),
          ),
        ],
      ),
    );
  }

  Widget _buildTaskStatePill(bool isLocked) {
    final label = _currentStatus == 'resolved'
        ? t('مغلقة / معتمدة', 'Closed')
        : isLocked
        ? t('بانتظار الاعتماد', 'Awaiting Audit')
        : _isAccepted
        ? t('قيد التنفيذ', 'In Progress')
        : t('بانتظار القبول', 'Pending');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: isLocked ? const Color(0xFFDCFCE7) : const Color(0xFFE0F2FE),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: isLocked ? const Color(0xFF15803D) : const Color(0xFF0369A1),
        ),
      ),
    );
  }

  Widget _detailRow(IconData icon, String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF5ED),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Container(
            width: 35,
            height: 35,
            decoration: BoxDecoration(
              color: const Color(0xFFD4EEDC),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, size: 23, color: campusGreen),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: campusGreen)),
                const SizedBox(height: 4),
                Text(value, style: const TextStyle(fontSize: 12.5, color: campusDark, height: 1.3)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusChip(String val, String label, IconData icon, Color color) {
    final selected = _selectedWorkStatus == val;
    final radius = BorderRadius.circular(12);
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected ? const Color(0xFFE0F1E3) : const Color(0xFFF4F8F5),
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: BorderSide(color: selected ? color : campusBorder, width: selected ? 1.5 : 1),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: ValueKey('staff_work_status_$val'),
            onTap: _isSubmitting ? null : () => setState(() => _selectedWorkStatus = val),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 5),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 18, color: selected ? color : campusMuted),
                  const SizedBox(width: 5),
                  Flexible(child: Text(label,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: selected ? color : campusDark))),
                ],
              ),
            ),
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
          t('خطورة عالية', 'High Risk'),
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: Color(0xFFDC2626),
          ),
        ),
      );
    } else if (severity == 'medium') {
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
}

/// Compact metadata rows deliberately contain no per-report illustration.
class _StaffMeta extends StatelessWidget {
  const _StaffMeta({required this.icon, required this.value, this.ltr = false});

  final IconData icon;
  final String value;
  final bool ltr;

  @override
  Widget build(BuildContext context) => Row(
    textDirection: ltr ? TextDirection.ltr : null,
    children: [
      Icon(icon, color: campusMuted, size: 15),
      const SizedBox(width: 5),
      Expanded(
        child: Text(
          value,
          textDirection: ltr ? TextDirection.ltr : null,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 11.5, color: campusMuted, height: 1.25),
        ),
      ),
    ],
  );
}

class _StaffNotice extends StatelessWidget {
  const _StaffNotice({
    required this.message,
    required this.icon,
    required this.color,
    required this.background,
  });

  final String message;
  final IconData icon;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(11),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(13),
      border: Border.all(color: color.withValues(alpha: .18)),
    ),
    child: Row(
      children: [
        Icon(icon, color: color, size: 23),
        const SizedBox(width: 9),
        Expanded(
          child: Text(message,
            style: TextStyle(color: color, fontSize: 12.5, fontWeight: FontWeight.w700, height: 1.35)),
        ),
      ],
    ),
  );
}

class _StaffPhotoBox extends StatelessWidget {
  const _StaffPhotoBox({required this.label, required this.icon, this.onTap});

  final String label;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(13));
    return CustomPaint(
      foregroundPainter: const _StaffDashedBorder(),
      child: Material(
        color: const Color(0xFFEDF7F0),
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 104),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, color: const Color(0xFF709B83), size: 34),
                    const SizedBox(height: 7),
                    Text(
                      label,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: campusDark, fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StaffDashedBorder extends CustomPainter {
  const _StaffDashedBorder();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width < 2 || size.height < 2) return;
    final path = Path()..addRRect(RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(.7), const Radius.circular(13),
    ));
    final paint = Paint()
      ..color = const Color(0xFF9BBDA8)
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (final metric in path.computeMetrics()) {
      for (double offset = 0; offset < metric.length; offset += 7) {
        canvas.drawPath(metric.extractPath(offset, (offset + 3.5).clamp(0.0, metric.length).toDouble()), paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _StaffDashedBorder oldDelegate) => false;
}

class TechSignaturePadBox extends StatefulWidget {
  final String title;
  final String? initialBase64;
  final ValueChanged<String?> onChanged;
  final String clearLabel;
  final bool enabled;

  const TechSignaturePadBox({
    super.key,
    required this.title,
    this.initialBase64,
    required this.onChanged,
    this.clearLabel = 'Clear',
    this.enabled = true,
  });

  @override
  State<TechSignaturePadBox> createState() => _TechSignaturePadBoxState();
}

// يحجز اللمسة فوراً حتى لا تتحرك الصفحة أثناء التوقيع.
class _SignaturePanRecognizer extends PanGestureRecognizer {
  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}

class _TechSignaturePadBoxState extends State<TechSignaturePadBox> {
  final GlobalKey _boundaryKey = GlobalKey();
  final List<List<Offset>> _strokes = [];
  List<Offset> _currentStroke = [];
  Uint8List? _initialBytes;
  int _captureVersion = 0;

  @override
  void initState() {
    super.initState();
    _initialBytes = _decodeBase64(widget.initialBase64);
  }

  Uint8List? _decodeBase64(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    var clean = raw.trim();
    final idx = clean.indexOf(',');
    if (clean.startsWith('data:image') && idx != -1) {
      clean = clean.substring(idx + 1);
    }
    try {
      final bytes = base64Decode(clean);
      return bytes.isEmpty ? null : bytes;
    } catch (_) {
      return null;
    }
  }

  Future<void> _capturePngBase64() async {
    final version = ++_captureVersion;
    ui.Image? image;
    try {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || version != _captureVersion) return;
      final boundary = _boundaryKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) return;
      image = await boundary.toImage(pixelRatio: 2.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (!mounted || version != _captureVersion || byteData == null) return;
      widget.onChanged(base64Encode(byteData.buffer.asUint8List()));
    } catch (_) {
      // The existing completion validation prevents sending a missing signature.
    } finally {
      image?.dispose();
    }
  }

  void _clear() {
    if (!widget.enabled) return;
    ++_captureVersion;
    setState(() {
      _strokes.clear();
      _currentStroke = [];
      _initialBytes = null;
    });
    widget.onChanged(null);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: CampusSectionTitle(
                title: widget.title,
                icon: Icons.draw_outlined,
              )),
              TextButton.icon(
                onPressed: widget.enabled ? _clear : null,
                icon: const Icon(Icons.delete_outline, size: 17),
                label: Text(widget.clearLabel, style: const TextStyle(fontSize: 12)),
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFFDC2626),
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Container(
            height: 145,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFD3E0D7)),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: RepaintBoundary(
                key: _boundaryKey,
                child: RawGestureDetector(
                  behavior: HitTestBehavior.opaque,
                  gestures: {
                    if (widget.enabled) _SignaturePanRecognizer:
                    GestureRecognizerFactoryWithHandlers<
                        _SignaturePanRecognizer>(
                      _SignaturePanRecognizer.new,
                          (recognizer) {
                        recognizer
                          ..onStart = (details) {
                            if (!widget.enabled) return;
                            ++_captureVersion;
                            setState(() {
                              _initialBytes = null;
                              _currentStroke = [details.localPosition];
                              _strokes.add(_currentStroke);
                            });
                            // Do not submit a stale signature while a new
                            // stroke is being drawn or captured.
                            widget.onChanged(null);
                          }
                          ..onUpdate = (details) {
                            if (!widget.enabled) return;
                            setState(() {
                              _currentStroke.add(details.localPosition);
                            });
                          }
                          ..onEnd = (_) {
                            // لمسة بدون رسم لا تُحسب توقيعاً.
                            if (widget.enabled && _strokes.any((s) => s.length > 2)) {
                              _capturePngBase64();
                            }
                          };
                      },
                    ),
                  },
                  child: CustomPaint(
                    painter: _TechSignaturePainter(
                      strokes: _strokes,
                      initialBytes: _initialBytes,
                    ),
                    size: Size.infinite,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TechSignaturePainter extends CustomPainter {
  final List<List<Offset>> strokes;
  final Uint8List? initialBytes;

  _TechSignaturePainter({required this.strokes, this.initialBytes});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF1A2E22)
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    for (final stroke in strokes) {
      if (stroke.length < 2) continue;
      final path = Path()..moveTo(stroke.first.dx, stroke.first.dy);
      for (var i = 1; i < stroke.length; i++) {
        path.lineTo(stroke[i].dx, stroke[i].dy);
      }
      canvas.drawPath(path, paint);
    }

    if (strokes.isEmpty && initialBytes != null) {
      final tp = TextPainter(
        text: const TextSpan(
          text: 'توقيع فني محفوظ سابقاً',
          style: TextStyle(color: Color(0xFF5D6F65), fontSize: 12),
        ),
        textDirection: TextDirection.rtl,
      )..layout();
      tp.paint(
        canvas,
        Offset(
          (size.width - tp.width) / 2,
          (size.height - tp.height) / 2,
        ),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _TechSignaturePainter oldDelegate) => true;
}
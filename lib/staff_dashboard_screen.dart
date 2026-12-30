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
    required this.severity,
    required this.status,
    this.isAccepted = false,
    this.maintenanceNote,
    this.assignmentNotes,
    this.rejectionNotes,
    List<ConsumedPartItem>? consumedParts,
    this.noPartsConsumed = false,
    this.afterRepairPhoto,
    this.hazardPhoto = 'https://images.unsplash.com/photo-1473341304170-971dccb5ac1e?w=400&h=250&fit=crop',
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
      (locationObj['FloorLevel'] ??
          locationObj['floorLevel'] ??
          reportObj['floorLevel'] ??
          '')
          .toString()
          .trim(),
      (locationObj['RoomOrDetails'] ??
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

class StaffDashboardScreen extends StatefulWidget {
  final String userName;
  final String userRole;
  final String? employeeId;
  final bool isArabic;

  const StaffDashboardScreen({
    super.key,
    required this.userName,
    required this.userRole,
    this.employeeId,
    this.isArabic = true,
  });

  @override
  State<StaffDashboardScreen> createState() => _StaffDashboardScreenState();
}

class _StaffDashboardScreenState extends State<StaffDashboardScreen> {
  late bool _isAr;
  String _filterStatus = 'all';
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
    setState(() {
      _isLoading = true;
      _backendNotice = null;
    });

    try {
      final res = await ApiService.getMaintenanceTasks(
        employeeId: widget.employeeId,
      );

      if (!mounted) return;
      final parsed = res.map(StaffReport.fromApiJson).toList();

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

  List<StaffReport> get _filteredList {
    if (_filterStatus == 'all') return _reports;
    if (_filterStatus == 'resolved') {
      return _reports
          .where(
            (r) => r.status == 'resolved' || r.status == 'awaiting_inspection',
      )
          .toList();
    }
    return _reports.where((r) => r.status == _filterStatus).toList();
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
            setState(() {});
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
    final progressCount = _reports
        .where((r) => r.status == 'in_progress')
        .length;
    final resolvedCount = _reports
        .where(
          (r) => r.status == 'resolved' || r.status == 'awaiting_inspection',
    )
        .length;

    final roleTitle = widget.userRole == 'supervisor'
        ? t('لوحة مشرف السلامة', 'Safety Supervisor Panel')
        : t('لوحة فريق الصيانة', 'Maintenance Team Panel');

    return Directionality(
      textDirection: _isAr ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: const Color(0xFFF4F7F5),
        appBar: AppBar(
          backgroundColor: const Color(0xFF1A2E22),
          elevation: 0,
          centerTitle: true,
          leading: IconButton(
            icon: const Icon(Icons.language, color: Colors.white),
            onPressed: () => setState(() => _isAr = !_isAr),
          ),
          title: Text(
            roleTitle,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 17,
              fontWeight: FontWeight.bold,
            ),
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh_rounded, color: Colors.white),
              onPressed: _loadMaintenanceTasksFromApi,
            ),
            IconButton(
              icon: const Icon(Icons.logout_rounded, color: Colors.white),
              onPressed: _logout,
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
                          color: const Color(0xFF1A2E22),
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                          child: Row(
                            children: [
                              _statBox(
                                t('جديدة', 'New'),
                                pendingCount.toString(),
                                const Color(0xFFFBBF24),
                              ),
                              const SizedBox(width: 10),
                              _statBox(
                                t('قيد العمل', 'Active'),
                                progressCount.toString(),
                                const Color(0xFF60A5FA),
                              ),
                              const SizedBox(width: 10),
                              _statBox(
                                t('منجزة', 'Done'),
                                resolvedCount.toString(),
                                const Color(0xFF4ADE80),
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
                                  t('قيد المراجعة', 'Pending'),
                                ),
                                const SizedBox(width: 8),
                                _filterBtn(
                                  'in_progress',
                                  t('جاري العمل', 'In Progress'),
                                ),
                                const SizedBox(width: 8),
                                _filterBtn(
                                  'resolved',
                                  t('تم الإصلاح', 'Resolved'),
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
                    onRefresh: _loadMaintenanceTasksFromApi,
                    color: const Color(0xFF1A5D3A),
                    child: _isLoading
                        ? const Center(
                      child: CircularProgressIndicator(
                        color: Color(0xFF1A5D3A),
                      ),
                    )
                        : _filteredList.isEmpty
                        ? ListView(
                      children: [
                        const SizedBox(height: 80),
                        Center(
                          child: Text(
                            t(
                              'لا توجد بلاغات في هذا التصنيف',
                              'No reports in this filter',
                            ),
                            style: const TextStyle(
                              color: Color(0xFF6B7C72),
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    )
                        : ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: _filteredList.length,
                      itemBuilder: (context, index) {
                        final item = _filteredList[index];
                        final isHigh = item.severity == 'high';

                        return GestureDetector(
                          onTap: () => _openReportDetailsPage(item),
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color:
                                isHigh &&
                                    !item.isLockedAfterCompletion
                                    ? const Color(0xFFFCA5A5)
                                    : const Color(0xFFE5ECE8),
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.02),
                                  blurRadius: 8,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment:
                              CrossAxisAlignment.start,
                              children: [
                                Column(
                                  crossAxisAlignment:
                                  CrossAxisAlignment.start,
                                  children: [
                                    Text(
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
                                    const SizedBox(height: 6),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      children: [
                                        _buildStatusBadge(item.status),
                                        _buildSeverityBadge(
                                          item.severity,
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  _isAr ? item.titleAr : item.titleEn,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF1A2E22),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.location_on_outlined,
                                      size: 15,
                                      color: Color(0xFF6B7C72),
                                    ),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        '${_isAr ? item.locationAr : item.locationEn} • ${_isAr ? 'المُبلّغ:' : 'By:'} ${item.reporterName}',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: Color(0xFF6B7C72),
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  mainAxisAlignment:
                                  MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        item.status ==
                                            'awaiting_inspection'
                                            ? t(
                                          '✓ تم إرسال الإصلاح — بانتظار اعتماد المشرف',
                                          'Submitted — Awaiting supervisor approval',
                                        )
                                            : item.status == 'resolved'
                                            ? t(
                                          '✓ تم اعتماد وإغلاق المهمة',
                                          'Task verified & closed',
                                        )
                                            : item.isAccepted
                                            ? t(
                                          '✓ تم قبول البلاغ (اضغط للتفاصيل والقطع)',
                                          'Accepted (Tap for details & parts)',
                                        )
                                            : t(
                                          '• بانتظار القبول والبدء (اضغط للفتح)',
                                          'Pending Acceptance (Tap to open)',
                                        ),
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.bold,
                                          color:
                                          item.isLockedAfterCompletion
                                              ? const Color(0xFF15803D)
                                              : item.isAccepted
                                              ? const Color(0xFF1D4ED8)
                                              : const Color(0xFFD97706),
                                        ),
                                      ),
                                    ),
                                    const Icon(
                                      Icons.arrow_forward_ios_rounded,
                                      size: 14,
                                      color: Color(0xFF1A5D3A),
                                    ),
                                  ],
                                ),
                              ],
                            ),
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
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Text(
              count,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(fontSize: 12, color: Colors.white70),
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
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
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

  const StaffReportDetailScreen({
    super.key,
    required this.report,
    this.employeeId,
    required this.isArabic,
    required this.onReportUpdated,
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
      await ApiService.acceptMaintenanceTask(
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
    final pickedFile = await ImagePicker().pickImage(
      source: ImageSource.camera,
      imageQuality: 85,
    );

    if (pickedFile == null || !mounted) return;

    setState(() {
      _afterRepairImage = pickedFile;
    });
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
    final cleanTaskId = widget.report.id.replaceAll('#', '');
    final cleanReportId = (widget.report.reportCode ?? '').replaceAll('#', '');
    final headerCode = cleanReportId.isNotEmpty
        ? 'مهمة $cleanTaskId  |  بلاغ $cleanReportId'
        : 'مهمة $cleanTaskId';

    return Directionality(
      textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: const Color(0xFFF4F7F5),
        appBar: AppBar(
          backgroundColor: const Color(0xFF1A5D3A),
          elevation: 0,
          centerTitle: true,
          leading: IconButton(
            icon: const Icon(
              Icons.arrow_back_ios_new_rounded,
              color: Colors.white,
              size: 20,
            ),
            onPressed: () => Navigator.pop(context),
          ),
          title: Text(
            t('تفاصيل المهمة', 'Task Details'),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 17,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFFE5ECE8)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.03),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _buildSeverityBadge(widget.report.severity),
                          _buildTaskStatePill(isLocked),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          headerCode,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF6B7C72),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        widget.isArabic
                            ? widget.report.titleAr
                            : widget.report.titleEn,
                        style: const TextStyle(
                          fontSize: 17.5,
                          fontWeight: FontWeight.bold,
                          height: 1.35,
                          color: Color(0xFF1A2E22),
                        ),
                      ),
                      const SizedBox(height: 12),
                      _detailRow(
                        Icons.location_on_outlined,
                        t('الموقع:', 'Location:'),
                        widget.isArabic
                            ? widget.report.locationAr
                            : widget.report.locationEn,
                      ),
                      const SizedBox(height: 6),
                      _detailRow(
                        Icons.person_outline,
                        t('المُبلّغ:', 'Reporter:'),
                        widget.report.reporterName,
                      ),
                      const SizedBox(height: 14),
                      Text(
                        t('صورة البلاغ المرفقة', 'Attached Photo'),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1A2E22),
                        ),
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: AspectRatio(
                          aspectRatio: 16 / 9,
                          child:
                          (widget.report.afterRepairPhoto ??
                              widget.report.hazardPhoto ??
                              '')
                              .isEmpty
                              ? Center(
                            child: Text(
                              t(
                                'لا توجد صورة مرفقة',
                                'No photo attached',
                              ),
                            ),
                          )
                              : Image.network(
                            widget.report.afterRepairPhoto ??
                                widget.report.hazardPhoto!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Container(
                              color: const Color(0xFFE5ECE8),
                              alignment: Alignment.center,
                              child: const Icon(
                                Icons.image_not_supported_outlined,
                                color: Color(0xFF6B7C72),
                                size: 32,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if ((widget.report.assignmentNotes ?? '').trim().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(
                          '${t('ملاحظات المشرف للإسناد', 'Supervisor assignment notes')}: ${widget.report.assignmentNotes}',
                        ),
                      ),
                    ),
                  ),
                if ((widget.report.rejectionNotes ?? '').trim().isNotEmpty &&
                    !isLocked)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF3C7),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '${t('سبب إعادة المهمة للصيانة', 'Reason for return to maintenance')}: ${widget.report.rejectionNotes}',
                        style: const TextStyle(
                          color: Color(0xFF92400E),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 14),
                if (isLocked) ...[
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFECFDF5),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFA7F3D0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.verified_rounded,
                              color: Color(0xFF047857),
                              size: 22,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _currentStatus == 'resolved'
                                    ? t(
                                  'تم اعتماد المهمة وإغلاقها من قِبل المشرف.',
                                  'Task verified and closed by supervisor.',
                                )
                                    : t(
                                  'تم إرسال إتمام الإصلاح وبانتظار اعتماد المشرف.',
                                  'Completion submitted; awaiting approval.',
                                ),
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF047857),
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (_noteController.text.trim().isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Text(
                            '${t('ملاحظات الصيانة:', 'Notes:')} ${_noteController.text.trim()}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: Color(0xFF1A2E22),
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        Text(
                          _noPartsConsumed || _consumedParts.isEmpty
                              ? t(
                            'القطع المستهلكة: لا يوجد',
                            'Consumed parts: None',
                          )
                              : '${t('القطع المستهلكة:', 'Consumed parts:')} ${_consumedParts.map((p) => '${p.name} (x${p.quantity})').join('، ')}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: Color(0xFF1A2E22),
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else if (!_isAccepted) ...[
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF3C7),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFFDE68A)),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.info_outline_rounded,
                              color: Color(0xFFB45309),
                              size: 24,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                t(
                                  'البلاغ بانتظار القبول للبدء بالتنفيذ والتوجه للموقع',
                                  'Task pending acceptance to start repair on site',
                                ),
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFFB45309),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Container(
                          width: double.infinity,
                          constraints: const BoxConstraints(minHeight: 48),
                          child: ElevatedButton.icon(
                            onPressed: _isSubmitting ? null : _acceptReport,
                            icon: const Icon(
                              Icons.check_circle_rounded,
                              size: 20,
                            ),
                            label: Text(
                              t(
                                'قبول البلاغ والتوجه للموقع',
                                'Accept Task & Head to Site',
                              ),
                              style: const TextStyle(
                                fontSize: 15,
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
                      ],
                    ),
                  ),
                ] else ...[
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFE5ECE8)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.build_circle_rounded,
                              color: Color(0xFF1A5D3A),
                              size: 22,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                t(
                                  'تنفيذ الصيانة وتوثيق القطع',
                                  'Repair Execution & Parts Log',
                                ),
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF1A2E22),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const Divider(height: 24),
                        Text(
                          t('تحديث حالة العمل:', 'Update Repair Status:'),
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            _statusChip(
                              'in_progress',
                              t('جاري العمل', 'In Progress'),
                              const Color(0xFF2563EB),
                            ),
                            const SizedBox(width: 8),
                            _statusChip(
                              'completed',
                              t('تم الإصلاح', 'Repair completed'),
                              const Color(0xFF15803D),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Text(
                          t(
                            'ملاحظات الصيانة وسبب الاستخدام:',
                            'Maintenance Notes & Reason:',
                          ),
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _noteController,
                          enabled: !_isSubmitting,
                          maxLines: 2,
                          style: const TextStyle(fontSize: 13),
                          decoration: InputDecoration(
                            hintText: t(
                              'اشرح تفاصيل الإصلاح ورقم القاعة/المحبس...',
                              'Explain repair actions...',
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            contentPadding: const EdgeInsets.all(10),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                t(
                                  'القطع والمواد المستهلكة:',
                                  'Consumed Parts:',
                                ),
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            Flexible(
                              child: TextButton.icon(
                                onPressed: _isSubmitting
                                    ? null
                                    : _addPartDialog,
                                icon: const Icon(
                                  Icons.add_circle_outline,
                                  size: 18,
                                  color: Color(0xFF1A5D3A),
                                ),
                                label: Text(
                                  t('إضافة قطعة', 'Add Part'),
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF1A5D3A),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        CheckboxListTile(
                          value: _noPartsConsumed,
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          onChanged: _isSubmitting
                              ? null
                              : (val) {
                            if (val == true &&
                                _consumedParts.isNotEmpty) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    t(
                                      'احذف القطع من القائمة أولاً إذا لم تستخدم أي قطع.',
                                      'Remove the listed parts first if no parts were used.',
                                    ),
                                  ),
                                ),
                              );
                              return;
                            }
                            setState(() {
                              _noPartsConsumed = val ?? false;
                            });
                          },
                          activeColor: const Color(0xFF1A5D3A),
                          title: Text(
                            t(
                              'لم يتم استهلاك أي قطع غيار لهذا البلاغ',
                              'No spare parts consumed',
                            ),
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF6B7C72),
                            ),
                          ),
                          controlAffinity: ListTileControlAffinity.leading,
                        ),
                        if (_consumedParts.isNotEmpty) ...[
                          Column(
                            children: List.generate(_consumedParts.length, (
                                index,
                                ) {
                              final item = _consumedParts[index];
                              return Container(
                                margin: const EdgeInsets.only(bottom: 6),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF4F7F5),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Row(
                                  children: [
                                    IconButton(
                                      icon: const Icon(
                                        Icons.delete_outline,
                                        color: Color(0xFFDC2626),
                                        size: 20,
                                      ),
                                      onPressed: _isSubmitting
                                          ? null
                                          : () {
                                        setState(() {
                                          _consumedParts.removeAt(index);
                                        });
                                      },
                                    ),
                                    Expanded(
                                      child: Text(
                                        item.name,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      'x${item.quantity}',
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF1A5D3A),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }),
                          ),
                        ],
                        const SizedBox(height: 14),
                        // صورة بعد الإصلاح تظهر فقط عند اختيار "تم الإصلاح".
                        Visibility(
                          visible: _selectedWorkStatus == 'completed',
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              OutlinedButton.icon(
                                onPressed: _isSubmitting ? null : _pickAfterRepairImage,
                                icon: const Icon(Icons.camera_alt_outlined),
                                label: Text(
                                  t('التقاط صورة بعد الإصلاح', 'Capture After-Repair Photo'),
                                ),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: const Color(0xFF1A5D3A),
                                  side: const BorderSide(color: Color(0xFF1A5D3A)),
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                ),
                              ),
                              if (_afterRepairImage != null) ...[
                                const SizedBox(height: 10),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: kIsWeb
                                      ? Image.network(
                                    _afterRepairImage!.path,
                                    height: 180,
                                    width: double.infinity,
                                    fit: BoxFit.cover,
                                  )
                                      : Image.file(
                                    File(_afterRepairImage!.path),
                                    height: 180,
                                    width: double.infinity,
                                    fit: BoxFit.cover,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        Visibility(
                          visible: _selectedWorkStatus == 'completed',
                          maintainState: true,
                          child: TechSignaturePadBox(
                            title: t(
                              'توقيع الفني (إتمام الإصلاح)',
                              'Technician Signature (Repair Completion)',
                            ),
                            initialBase64: _technicianSignatureBase64,
                            onChanged: (val) => setState(
                                  () => _technicianSignatureBase64 = val,
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        Container(
                          constraints: const BoxConstraints(minHeight: 50),
                          child: ElevatedButton.icon(
                            onPressed: _isSubmitting
                                ? null
                                : _saveReportChanges,
                            icon: const Icon(
                              Icons.check_circle_outline_rounded,
                              size: 20,
                            ),
                            label: Text(
                              _isSubmitting
                                  ? t('جاري الحفظ...', 'Saving...')
                                  : _selectedWorkStatus == 'completed'
                                  ? t(
                                'إتمام الإصلاح وإرساله للمشرف',
                                'Submit repair for inspection',
                              )
                                  : t('حفظ تقدم العمل', 'Save progress'),
                              style: const TextStyle(
                                fontSize: 14.5,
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
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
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
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: const Color(0xFF1A5D3A)),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            style: const TextStyle(fontSize: 12.5, color: Color(0xFF6B7C72)),
          ),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.bold,
              color: Color(0xFF1A2E22),
            ),
          ),
        ),
      ],
    );
  }

  Widget _statusChip(String val, String label, Color color) {
    final isSelected = _selectedWorkStatus == val;
    return Expanded(
      child: GestureDetector(
        onTap: _isSubmitting
            ? null
            : () => setState(() => _selectedWorkStatus = val),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(
            color: isSelected ? color.withOpacity(0.14) : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected ? color : const Color(0xFFD1D5DB),
              width: isSelected ? 1.5 : 1,
            ),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.bold,
              color: isSelected ? color : const Color(0xFF4B5563),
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

class TechSignaturePadBox extends StatefulWidget {
  final String title;
  final String? initialBase64;
  final ValueChanged<String?> onChanged;

  const TechSignaturePadBox({
    super.key,
    required this.title,
    this.initialBase64,
    required this.onChanged,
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
    try {
      final boundary = _boundaryKey.currentContext?.findRenderObject()
      as RenderRepaintBoundary?;
      if (boundary == null) return;
      final ui.Image image = await boundary.toImage(pixelRatio: 2.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;
      widget.onChanged(base64Encode(byteData.buffer.asUint8List()));
    } catch (_) {}
  }

  void _clear() {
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
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF9FBFA),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE1EAE4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                widget.title,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1A5D3A),
                ),
              ),
              TextButton.icon(
                onPressed: _clear,
                icon: const Icon(Icons.delete_outline, size: 18),
                label: const Text('مسح'),
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFFDC2626),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Container(
            height: 180,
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
                    _SignaturePanRecognizer:
                    GestureRecognizerFactoryWithHandlers<
                        _SignaturePanRecognizer>(
                      _SignaturePanRecognizer.new,
                          (recognizer) {
                        recognizer
                          ..onStart = (details) {
                            setState(() {
                              _initialBytes = null;
                              _currentStroke = [details.localPosition];
                              _strokes.add(_currentStroke);
                            });
                          }
                          ..onUpdate = (details) {
                            setState(() {
                              _currentStroke.add(details.localPosition);
                            });
                          }
                          ..onEnd = (_) {
                            // لمسة بدون رسم لا تُحسب توقيعاً.
                            if (_strokes.any((s) => s.length > 2)) {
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
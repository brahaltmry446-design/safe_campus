import 'package:flutter/material.dart';
import 'services/api_service.dart';
import 'services/incident_report_pdf_service.dart';
import 'services/session.dart';

// نموذج بيانات تقرير الحادث المكتمل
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
  List<String> consumedPartsList; // القطع المستهلكة المرفوعة من الصيانة
  String maintenanceReasonNotes; // سبب الاستخدام وملاحظات الفني
  String repairPhotoUrl; // صورة بعد الإصلاح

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
  });

  factory IncidentReportData.fromApiJson(
      Map<String, dynamic> json, {
        String fallbackSupervisor = 'مشرف السلامة العامة',
      }) {
    final loc = json['location'] is Map
        ? Map<String, dynamic>.from(json['location'] as Map)
        : <String, dynamic>{};
    final cat = json['category'] is Map
        ? Map<String, dynamic>.from(json['category'] as Map)
        : <String, dynamic>{};

    final rawId =
    (json['ReportID'] ?? json['reportId'] ?? json['id'] ?? 'INC-0')
        .toString();
    final cleanId = rawId.replaceFirst('#', '');

    final building =
    (loc['BuildingName'] ?? loc['buildingName'] ?? '').toString();
    final room =
    (loc['RoomOrDetails'] ?? loc['roomOrDetails'] ?? '').toString();
    final locText =
    [building, room].where((e) => e.trim().isNotEmpty).join(' - ');

    final rawStatus = (json['ReportStatus'] ??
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
    final parts = partsRaw is List
        ? partsRaw.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
        : const <String>[];

    return IncidentReportData(
      id: '#$cleanId',
      backendId: cleanId,
      hazardType: (json['hazardType'] ??
          cat['CategoryName'] ??
          json['ProblemDescription'] ??
          'بلاغ سلامة')
          .toString(),
      location: locText.isEmpty ? 'الموقع الجامعي' : locText,
      closingDate:
      (json['closingDate'] ?? json['updatedAt'] ?? '—').toString(),
      rootCause: (json['RootCause'] ?? json['rootCause'] ?? '').toString(),
      summaryActions: (json['ActionsTaken'] ??
          json['actionsTaken'] ??
          json['summaryActions'] ??
          '')
          .toString(),
      impactAssessment:
      (json['ImpactAssessment'] ?? json['impactAssessment'] ?? '')
          .toString(),
      preventiveRecommendations: (json['PreventiveRecommendations'] ??
          json['preventiveRecommendations'] ??
          '')
          .toString(),
      assignedWorker: (json['assignedWorker'] ?? 'غير محدد').toString(),
      approvingSupervisor:
      (json['approvingSupervisor'] ?? fallbackSupervisor).toString(),
      reportDate: (json['reportDate'] ?? json['createdAt'] ?? '—').toString(),
      status: normalizedStatus,
      consumedPartsList: parts.isEmpty ? const <String>[] : parts,
      maintenanceReasonNotes:
      (json['maintenanceReasonNotes'] ?? json['maintenanceNotes'] ?? '')
          .toString(),
      repairPhotoUrl:
      (json['repairPhotoUrl'] ?? json['afterRepairPhoto'] ?? '').toString(),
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
      if (cleanStatus == 'Approved')
        'supervisorSignature': approvingSupervisor.trim().isNotEmpty
            ? approvingSupervisor.trim()
            : 'Supervisor',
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

// الشاشة الرئيسية للمشرف مع شريط التنقل السفلي (Bottom Navigation)
class SupervisorIncidentReportMainScreen extends StatefulWidget {
  final String userName;
  final String? supervisorId;
  final bool isArabic;
  final int initialTabIndex;
  final dynamic initialReport;
  final VoidCallback? onLogout;

  const SupervisorIncidentReportMainScreen({
    super.key,
    required this.userName,
    this.supervisorId,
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

  final List<IncidentReportData> _reportsArchive = [];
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
    _hydrateInitialReport();
    _loadArchiveFromApi();
  }

  void _hydrateInitialReport() {
    final init = widget.initialReport;
    if (init == null) return;
    try {
      final dynamic d = init;
      final mapped = IncidentReportData(
        id: (d.id ?? '#RPT').toString(),
        backendId: (d.backendReportId ?? '').toString(),
        hazardType: (_isAr ? d.titleAr : d.titleEn).toString(),
        location: (_isAr ? d.locationAr : d.locationEn).toString(),
        closingDate: '—',
        rootCause: (d.maintenanceNote ?? '').toString(),
        summaryActions: '',
        impactAssessment: '',
        preventiveRecommendations: '',
        assignedWorker: (d.assignedWorker ?? 'غير محدد').toString(),
        approvingSupervisor: widget.userName,
        reportDate: '—',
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
      final selected = _reportsArchive.firstOrNull;
      if (selected != null) {
        final i = remote.indexWhere((r) => r.backendId == selected.backendId);
        final first = i < 0 ? selected : remote.removeAt(i);
        remote.insert(0, first);
      }
      _reportsArchive
        ..clear()
        ..addAll(remote);
    } catch (_) {
      _archiveError = true;
    } finally {
      if (mounted) setState(() => _isLoadingArchive = false);
    }
  }

  Future<void> _approveAndPersist(IncidentReportData report) async {
    try {
      await _IncidentReportsApiBridge.approveReport(
        report,
        _effectiveSupervisorId,
      );
      if (!mounted) return;
      setState(() => report.status = 'approved');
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
    if (_isLoadingArchive || _reportsArchive.isEmpty || _archiveError) {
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
    final activeReport = _reportsArchive.first;

    return Directionality(
      textDirection: _isAr ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: const Color(0xFFF4F7F5),
        body: IndexedStack(
          index: _currentIndex,
          children: [
            CreateIncidentReportScreen(
              reportData: activeReport,
              isArabic: _isAr,
              onReportSaved: (updatedData) async {
                await _IncidentReportsApiBridge.saveReport(
                  updatedData,
                  _effectiveSupervisorId,
                );
                if (!mounted) return;
                setState(() => _reportsArchive[0] = updatedData);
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
    return Scaffold(
      backgroundColor: const Color(0xFFF4F7F5),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1A5D3A),
        title: Text(
          t('الملف الشخصي للمشرف', 'Supervisor Profile'),
          style:
          const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
        actions: [
          if (widget.onLogout != null)
            IconButton(
              icon: const Icon(Icons.logout_rounded, color: Colors.white),
              onPressed: widget.onLogout,
            ),
        ],
      ),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircleAvatar(
              radius: 40,
              backgroundColor: Color(0xFF1A5D3A),
              child: Icon(Icons.person, size: 50, color: Colors.white),
            ),
            const SizedBox(height: 14),
            Text(
              widget.userName,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Color(0xFF1A2E22),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              t('مشرف السلامة العامة - USHRS', 'Safety Supervisor - USHRS'),
              style: const TextStyle(color: Color(0xFF6B7C72)),
            ),
          ],
        ),
      ),
    );
  }
}

class CreateIncidentReportScreen extends StatefulWidget {
  final IncidentReportData reportData;
  final bool isArabic;
  final Future<void> Function(IncidentReportData) onReportSaved;

  const CreateIncidentReportScreen({
    super.key,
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

  @override
  void initState() {
    super.initState();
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
                        '${t('تاريخ الإغلاق:', 'Closing Date:')} ${widget.reportData.closingDate}',
                        style: const TextStyle(
                            fontSize: 13, color: Color(0xFF4A5D52))),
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
                      '${t('ملاحظات وسيناريو الاستخدام من الصيانة:', 'Maintenance notes:')} ${widget.reportData.maintenanceReasonNotes}',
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
              const SizedBox(height: 24),
              SizedBox(
                height: 52,
                child: ElevatedButton(
                  onPressed: _isSaving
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
                    t('حفظ ومعاينة التقرير', 'Save & Preview Report'),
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
  final VoidCallback onApproved;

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
  bool _isExporting = false;

  String t(String ar, String en) => widget.isArabic ? ar : en;

  Future<void> _approveAndExportPdf() async {
    if (!isSupervisor || _isExporting) return;
    setState(() => _isExporting = true);

    try {
      widget.onApproved();

      final data = widget.reportData;
      final summary = <String, dynamic>{
        'رقم البلاغ': data.id,
        'نوع الخطر': data.hazardType,
        'الموقع': data.location,
        'تاريخ الإغلاق': data.closingDate,
        'المشرف المعتمد': data.approvingSupervisor,
      };

      final incidents = [
        {
          'status': data.status == 'approved' ? 'معتمد' : 'مسودة',
          'category': data.hazardType,
          'location': data.location,
          'date': data.closingDate,
        },
      ];

      await IncidentReportPdfService.exportReport(
        title: t(
          'تقرير حادث رسمي - نظام USHRS',
          'Official Incident Report - USHRS',
        ),
        summary: summary,
        incidents: incidents,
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

  void _showExportOptionsModal(BuildContext context) {
    if (!isSupervisor) return;
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Directionality(
        textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                t('تصدير التقرير الرسمي', 'Export Official Report'),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1A2E22),
                ),
              ),
              const SizedBox(height: 20),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEE2E2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.picture_as_pdf_rounded,
                    color: Color(0xFFDC2626),
                  ),
                ),
                title: Text(
                  t('تصدير كـ ملف PDF رقمي', 'Export as PDF File'),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _approveAndExportPdf();
                },
              ),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE0E7FF),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.print_rounded,
                    color: Color(0xFF4338CA),
                  ),
                ),
                title: Text(
                  t('طباعة ورقية مباشرة', 'Direct Print'),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _approveAndExportPdf();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final reportData = widget.reportData;

    return Scaffold(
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
                padding: const EdgeInsets.all(16.0),
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE5ECE8)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Text(
                          t(
                            'تقرير حادث رسمي - نظام USHRS',
                            'Official Incident Report - USHRS',
                          ),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1A2E22),
                          ),
                        ),
                      ),
                      const Divider(height: 24),
                      _docRow(
                        t('رقم البلاغ:', 'Report ID:'),
                        reportData.id,
                        isBold: true,
                      ),
                      const SizedBox(height: 6),
                      _docRow(
                        t('نوع الخطر:', 'Hazard Type:'),
                        reportData.hazardType,
                      ),
                      const SizedBox(height: 6),
                      _docRow(
                        t('الموقع:', 'Location:'),
                        reportData.location,
                      ),
                      const SizedBox(height: 6),
                      _docRow(
                        t('تاريخ الإغلاق:', 'Closing Date:'),
                        reportData.closingDate,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        t('السبب الجذري', 'Root Cause'),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        reportData.rootCause.isEmpty ? '—' : reportData.rootCause,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        t(
                          'القطع والمواد المستهلكة الموثقة',
                          'Documented Consumed Materials',
                        ),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      if (reportData.consumedPartsList.isEmpty)
                        Text(t('لا توجد قطع مسجلة', 'No parts recorded'))
                      else
                        ...reportData.consumedPartsList.map((p) => Text('• $p')),
                    ],
                  ),
                ),
              ),
            ),
            if (isSupervisor)
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: SizedBox(
                  height: 52,
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _isExporting
                        ? null
                        : () => _showExportOptionsModal(context),
                    icon: _isExporting
                        ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                        : const Icon(Icons.picture_as_pdf_outlined, size: 22),
                    label: Text(
                      _isExporting
                          ? t('جاري التصدير...', 'Exporting...')
                          : t('اعتماد وتصدير PDF', 'Approve & Export PDF'),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF1A5D3A),
                      foregroundColor: Colors.white,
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
    );
  }

  Widget _docRow(String label, String val, {bool isBold = false}) {
    return Row(
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 13, color: Color(0xFF6B7C72)),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            val,
            style: TextStyle(
              fontSize: 13,
              fontWeight: isBold ? FontWeight.bold : FontWeight.w600,
              color: const Color(0xFF1A2E22),
            ),
          ),
        ),
      ],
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
import 'package:flutter/material.dart';

import 'services/api_service.dart';
import 'services/session.dart' show activeUser;
import 'services/campus_client.dart' show CampusRole;
import 'widgets/repair_rating_panel.dart';
import 'widgets/campus_design.dart';

class ReportStatusEntry {
  const ReportStatusEntry(this.status, this.updatedAt);
  final String status;
  final DateTime? updatedAt;
}

class ReportItem {
  final String id;
  final String titleAr;
  final String titleEn;
  final String categoryAr;
  final String categoryEn;
  final String locationAr;
  final String locationEn;
  final String date;
  final String status; // Filter group.
  final String rawStatus;
  final List<ReportStatusEntry> history;
  final int? categoryId;
  final int? locationId;
  final bool isEmergency;
  final bool isGroupedDuplicate;
  final String severity; // 'low', 'medium', 'high'
  final IconData icon;
  final Color categoryColor;

  const ReportItem({
    required this.id,
    required this.titleAr,
    required this.titleEn,
    required this.categoryAr,
    required this.categoryEn,
    required this.locationAr,
    required this.locationEn,
    required this.date,
    required this.status,
    this.rawStatus = '',
    this.history = const [],
    this.categoryId,
    this.locationId,
    this.isEmergency = false,
    this.isGroupedDuplicate = false,
    required this.severity,
    required this.icon,
    required this.categoryColor,
  });

  factory ReportItem.fromJson(Map<String, dynamic> json) {
    final rawStatus = rawStatusOf(json);
    final status = groupStatus(rawStatus);
    final history = <ReportStatusEntry>[];
    final rawHistory = json['statusHistory'] ?? json['StatusHistory'];
    if (rawHistory is List) {
      for (final row in rawHistory) {
        if (row is! Map) continue;
        final name = (row['StatusName'] ?? row['statusName'] ?? row['status'] ?? '').toString().trim();
        if (name.isEmpty) continue;
        history.add(ReportStatusEntry(name, DateTime.tryParse(
          (row['UpdatedAt'] ?? row['updatedAt'] ?? row['createdAt'] ?? '').toString())));
      }
      history.sort((a, b) {
        if (a.updatedAt == null) return b.updatedAt == null ? 0 : 1;
        if (b.updatedAt == null) return -1;
        return a.updatedAt!.compareTo(b.updatedAt!);
      });
    }

    final rawRisk = (json['RiskLevel'] ?? json['severity'] ?? 'medium')
        .toString()
        .toLowerCase();
    String severity = 'medium';
    if (rawRisk.contains('low')) {
      severity = 'low';
    } else if (rawRisk.contains('high') || rawRisk.contains('critic')) {
      severity = 'high';
    }

    final location = json['location'] is Map
        ? Map<String, dynamic>.from(json['location'] as Map)
        : <String, dynamic>{};
    final building = (location['BuildingName'] ?? '').toString().trim();
    final floor = (json['FloorLevel'] ?? location['FloorLevel'] ?? '').toString().trim();
    final room = (json['RoomOrDetails'] ?? location['RoomOrDetails'] ?? '').toString().trim();
    final locationParts = [
      building,
      floor,
      room,
    ].where((s) => s.isNotEmpty).toList();
    final locationLabel = locationParts.isEmpty
        ? 'غير محدد'
        : locationParts.join(' - ');

    final category = json['category'] is Map
        ? Map<String, dynamic>.from(json['category'] as Map)
        : <String, dynamic>{};
    final categoryName = (category['CategoryName'] ?? 'عام').toString();

    final desc =
        (json['ProblemDescription'] ?? json['title'] ?? 'بلاغ بدون عنوان')
            .toString();
    final rawDate = (json['SubmissionDate'] ?? json['createdAt'] ?? '')
        .toString();
    final date = rawDate.length >= 10 ? rawDate.substring(0, 10) : rawDate;

    final id = (json['ReportID'] ?? json['id'] ?? '').toString();

    return ReportItem(
      id: id.startsWith('#') ? id : '#$id',
      titleAr: desc,
      titleEn: desc,
      categoryAr: categoryName,
      categoryEn: categoryName,
      locationAr: locationLabel,
      locationEn: locationLabel,
      date: date.isEmpty ? '-' : date,
      status: status,
      rawStatus: rawStatus,
      history: List.unmodifiable(history),
      categoryId: int.tryParse((category['CategoryID'] ?? json['CategoryID'] ?? json['categoryId'] ?? '').toString()),
      locationId: int.tryParse((location['LocationID'] ?? json['LocationID'] ?? json['locationId'] ?? '').toString()),
      isEmergency: json['IsEmergency'] == true || json['isEmergency'] == true ||
          id.toUpperCase().startsWith('SOS'),
      isGroupedDuplicate: json['isGroupedDuplicate'] == true,
      severity: severity,
      icon: _iconForCategory(categoryName),
      categoryColor: _colorForCategory(categoryName),
    );
  }

  /// تقييم المشرف (مكرر أو مستبعد) يتقدم على حالة البلاغ عند الطالب.
  static String rawStatusOf(Map<dynamic, dynamic> json) => switch (json['ReviewDecision']) {
        'duplicate' => 'duplicate',
        'not_worthy' || 'false' => 'dismissed',
        _ => (json['CurrentStatus'] ?? json['currentStatus'] ?? json['status'] ?? 'pending').toString(),
      };

  static String groupStatus(String raw) {
    final value = raw.trim().toLowerCase().replaceAll('_', ' ');
    if (value == 'duplicate' || value == 'dismissed') return 'rejected';
    if (value.contains('reject') || value == 'مرفوض') return 'rejected';
    if (value == 'closed' || value.contains('resolv') || value == 'done' ||
        value == 'تم الحل' || value == 'مغلق') return 'resolved';
    if (value.contains('progress') || value.contains('assign') ||
        value.contains('work') || value.contains('inspect') ||
        value.contains('complet') || value.contains('معالج')) return 'in_progress';
    return 'pending';
  }

  static String displayStatus(String raw, bool isArabic) {
    final value = raw.trim().toLowerCase().replaceAll('_', ' ');
    String t(String ar, String en) => isArabic ? ar : en;
    return switch (value) {
      'duplicate' => t('مُبلَّغ عنه مسبقاً', 'Already reported'),
      'dismissed' => t('لم يُعتمد', 'Not accepted'),
      'pending' => t('قيد المراجعة', 'Pending'),
      'under review' => t('قيد المراجعة', 'Under review'),
      'assigned' => t('تم الإسناد', 'Assigned'),
      'reassigned' => t('أعيد الإسناد', 'Reassigned'),
      'reopened' => t('أعيد فتح البلاغ', 'Reopened'),
      'in progress' => t('جاري المعالجة', 'In progress'),
      'completed' || 'awaiting inspection' => t('بانتظار الفحص', 'Awaiting inspection'),
      'resolved' || 'done' => t('تم الحل', 'Resolved'),
      'closed' => t('مغلق', 'Closed'),
      'rejected' => t('مرفوض', 'Rejected'),
      _ => raw.isEmpty ? t('قيد المراجعة', 'Pending') : raw,
    };
  }

  static IconData _iconForCategory(String name) {
    final lower = name.toLowerCase();
    if (lower.contains('كهرب') || lower.contains('elect')) {
      return Icons.bolt_rounded;
    }
    if (lower.contains('مختبر') || lower.contains('lab')) {
      return Icons.science_rounded;
    }
    if (lower.contains('طوارئ') || lower.contains('exit')) {
      return Icons.exit_to_app_rounded;
    }
    return Icons.warning_amber_rounded;
  }

  static Color _colorForCategory(String name) {
    final lower = name.toLowerCase();
    if (lower.contains('كهرب') || lower.contains('elect')) {
      return const Color(0xFFEAB308);
    }
    if (lower.contains('مختبر') || lower.contains('lab')) {
      return const Color(0xFF2563EB);
    }
    if (lower.contains('طوارئ') || lower.contains('exit')) {
      return const Color(0xFF991B1B);
    }
    return const Color(0xFFD97706);
  }
}

typedef ReportsLoader = Future<List<Map<String, dynamic>>> Function({
  String? studentId,
  String? status,
});

class MyReportsScreen extends StatefulWidget {
  final bool isArabic;
  final String? studentId;

  // Optional loader for widget tests; production still uses the original API.
  final ReportsLoader? loadReports;
  // Parent dashboard owns the data and refresh when this is a tab.
  final bool embedded;
  final List<Map<String, dynamic>>? snapshot;
  final bool snapshotLoading;
  final String? snapshotError;
  final Future<void> Function()? refreshSnapshot;
  final ValueChanged<ReportItem>? onReportAgain;

  const MyReportsScreen({
    super.key,
    this.isArabic = true,
    this.studentId,
    this.loadReports,
    this.embedded = false,
    this.snapshot,
    this.snapshotLoading = false,
    this.snapshotError,
    this.refreshSnapshot,
    this.onReportAgain,
  });

  @override
  State<MyReportsScreen> createState() => _MyReportsScreenState();
}

class _MyReportsScreenState extends State<MyReportsScreen> {
  String _selectedFilter = 'all';
  bool _isLoading = true;
  String? _errorMessage;
  List<ReportItem> _allReports = const [];
  int _requestNumber = 0;
  bool _hasLoaded = false;

  bool get _usesCatalog => widget.loadReports != null || ApiService.usesCatalog;

  String t(String ar, String en) => widget.isArabic ? ar : en;

  @override
  void initState() {
    super.initState();
    if (widget.snapshot == null) _fetchReports();
  }

  String? _apiStatusForFilter(String filter) {
    switch (filter) {
      case 'pending':
        return 'Pending';
      case 'in_progress':
        return 'In Progress';
      case 'resolved':
        return 'Resolved';
      case 'rejected':
        return 'Rejected';
      case 'all':
      default:
        return null;
    }
  }

  Future<void> _fetchReports() async {
    if (widget.snapshot != null) {
      await widget.refreshSnapshot?.call();
      return;
    }
    final request = ++_requestNumber;
    final catalog = _usesCatalog;
    final loader = widget.loadReports ?? ApiService.getReports;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final response = await loader(
        studentId: widget.studentId,
        status: catalog ? null : _apiStatusForFilter(_selectedFilter),
      );
      final items = response.map(ReportItem.fromJson).toList();
      if (!mounted || request != _requestNumber) return;
      setState(() {
        _allReports = items;
        _hasLoaded = true;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted || request != _requestNumber) return;
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  void _selectFilter(String value) {
    if (_selectedFilter == value) return;
    setState(() => _selectedFilter = value);
    // Catalog responses already contain all statuses. Switching tabs is
    // immediate and does not send another request. Legacy filters remain
    // server-side, as before.
    if (widget.snapshot == null && (!_usesCatalog || (!_hasLoaded && !_isLoading) || _errorMessage != null)) {
      _fetchReports();
    }
  }

  List<ReportItem> get _sourceReports =>
      widget.snapshot?.map(ReportItem.fromJson).toList() ?? _allReports;

  List<ReportItem> get _filteredReports {
    final source = _sourceReports;
    if (_selectedFilter == 'all') return source;
    return source.where((r) => r.status == _selectedFilter).toList();
  }

  Map<String, dynamic> _getStatusStyle(String status) {
    switch (status) {
      case 'pending':
        return {
          'label': t('قيد المراجعة', 'Pending'),
          'bg': const Color(0xFFFEF3C7),
          'text': const Color(0xFFB45309),
        };
      case 'in_progress':
        return {
          'label': t('جاري المعالجة', 'In Progress'),
          'bg': const Color(0xFFDBEAFE),
          'text': const Color(0xFF1D4ED8),
        };
      case 'rejected':
        return {
          'label': t('مرفوض', 'Rejected'),
          'bg': const Color(0xFFFEE2E2),
          'text': const Color(0xFFB82530),
        };
      case 'resolved':
      default:
        return {
          'label': t('تم الحل', 'Resolved'),
          'bg': const Color(0xFFDCFCE7),
          'text': const Color(0xFF15803D),
        };
    }
  }

  void _showReportDetails(ReportItem report) {
    final statusStyle = _getStatusStyle(report.status);
    if (report.rawStatus.isNotEmpty) {
      statusStyle['label'] = ReportItem.displayStatus(report.rawStatus, widget.isArabic);
    }
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: campusBg,
      clipBehavior: Clip.antiAlias,
      constraints: const BoxConstraints(maxWidth: 680),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) => Directionality(
        textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
          child: SafeArea(
            top: false,
            child: Column(
              key: const ValueKey('student_report_details_sheet'),
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 9, 16, 13),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: AlignmentDirectional.topStart,
                      end: AlignmentDirectional.bottomEnd,
                      colors: [Color(0xFF21714F), campusGreen],
                    ),
                  ),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Container(width: 42, height: 4, decoration: BoxDecoration(
                      color: Colors.white54, borderRadius: BorderRadius.circular(4))),
                    const SizedBox(height: 10),
                    Row(children: [
                      const Icon(Icons.assignment_outlined, color: Colors.white, size: 26),
                      const SizedBox(width: 9),
                      Expanded(child: Text(t('تفاصيل البلاغ', 'Report details'),
                        style: const TextStyle(color: Colors.white, fontSize: 18,
                          fontWeight: FontWeight.w800))),
                    ]),
                  ]),
                ),
                Flexible(child: SingleChildScrollView(
                  key: const ValueKey('student_report_details_scroll'),
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(13, 12, 13, 12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    CampusCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Expanded(child: SelectableText(report.id,
                          textDirection: TextDirection.ltr,
                          textAlign: widget.isArabic ? TextAlign.right : TextAlign.left,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: campusMuted))),
                        const SizedBox(width: 8),
                        Flexible(flex: 1, child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(color: statusStyle['bg'],
                            borderRadius: BorderRadius.circular(18)),
                          child: Text(statusStyle['label'], textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800,
                              color: statusStyle['text'])))),
                      ]),
                      const SizedBox(height: 12),
                      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Container(padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(color: report.categoryColor.withValues(alpha: .13),
                            borderRadius: BorderRadius.circular(13)),
                          child: Icon(report.icon, color: report.categoryColor, size: 25)),
                        const SizedBox(width: 10),
                        Expanded(child: Text(widget.isArabic ? report.titleAr : report.titleEn,
                          style: const TextStyle(fontSize: 18, height: 1.35,
                            fontWeight: FontWeight.w900, color: campusDark))),
                      ]),
                      const SizedBox(height: 13),
                      const Divider(height: 1, color: campusBorder),
                      const SizedBox(height: 9),
                      _detailRow(Icons.category_outlined, t('الفئة', 'Category'),
                        widget.isArabic ? report.categoryAr : report.categoryEn),
                      const Divider(height: 13, color: campusBorder),
                      _detailRow(Icons.location_on_outlined, t('الموقع', 'Location'),
                        widget.isArabic ? report.locationAr : report.locationEn),
                      const Divider(height: 13, color: campusBorder),
                      _detailRow(Icons.calendar_today_outlined, t('تاريخ الإرسال', 'Submitted Date'), report.date),
                    ])),
                    if (report.rawStatus == 'duplicate' || report.rawStatus == 'dismissed') ...[
                      const SizedBox(height: 12),
                      CampusCard(child: Text(
                        report.rawStatus == 'duplicate'
                            ? t('شكراً لك، هذه المشكلة تم الإبلاغ عنها مسبقاً، لذلك استُبعد بلاغك كبلاغ مكرر.',
                                'Thank you. This issue was already reported, so your report was excluded as a duplicate.')
                            : t('راجع مشرف السلامة بلاغك ولم يعتمده.',
                                'The safety supervisor reviewed your report and did not accept it.'),
                        style: const TextStyle(color: campusDark, fontSize: 13, height: 1.5),
                      )),
                    ],
                    if (report.isGroupedDuplicate) ...[
                      const SizedBox(height: 12),
                      CampusCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        CampusSectionTitle(title: t('مرتبط بمشكلة قائمة', 'Linked to an existing incident'),
                          icon: Icons.link_outlined),
                        const SizedBox(height: 8),
                        Text(t('بلاغك وصورك محفوظة بشكل مستقل، وتتم متابعة حالة الإصلاح مع البلاغ الأساسي.',
                          'Your submission and photos are retained separately, and repair progress follows the primary report.'),
                          style: const TextStyle(color: campusDark, fontSize: 13)),
                        if (report.status == 'resolved') ...[
                          const SizedBox(height: 6),
                          Text(t('تقييم الإصلاح متاح لصاحب البلاغ الأساسي فقط.',
                            'The repair rating is available to the primary reporter only.'),
                            style: const TextStyle(color: campusMuted, fontSize: 12)),
                        ],
                      ])),
                    ],
                    const SizedBox(height: 12),
                    CampusCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      CampusSectionTitle(title: t('مراحل متابعة البلاغ', 'Report status history'),
                        icon: Icons.history_rounded),
                      const SizedBox(height: 13),
                      if (report.history.isEmpty)
                        Text(t('لا يوجد سجل تغييرات متاح لهذا البلاغ.', 'No status history available for this report.'),
                          style: const TextStyle(color: campusMuted, fontSize: 12))
                      else
                        for (var index = 0; index < report.history.length; index++)
                          _historyStep(ctx, report.history[index], index == report.history.length - 1),
                    ])),
                    if (report.status == 'resolved' && !report.isGroupedDuplicate && activeUser?.role == CampusRole.student) ...[
                      const SizedBox(height: 12),
                      RepairRatingPanel(reportId: report.id, isArabic: widget.isArabic, readOnly: false),
                    ],
                    if (report.status == 'resolved' && !report.isEmergency && widget.onReportAgain != null) ...[
                      const SizedBox(height: 12),
                      CampusAction(key: const ValueKey('report_again'),
                        label: t('الإبلاغ عن تكرار الخطر', 'Report this hazard again'),
                        icon: Icons.add_circle_outline, outlined: true,
                        onPressed: () { Navigator.pop(ctx); widget.onReportAgain!(report); }),
                    ],
                  ]),
                )),
                Container(
                  padding: const EdgeInsets.fromLTRB(13, 8, 13, 12),
                  decoration: const BoxDecoration(color: campusBg,
                    border: Border(top: BorderSide(color: campusBorder))),
                  child: CampusAction(
                    key: const ValueKey('student_report_details_close'),
                    label: t('إغلاق', 'Close'), icon: Icons.close_rounded,
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _historyStep(BuildContext context, ReportStatusEntry entry, bool last) {
    final state = ReportItem.groupStatus(entry.status);
    final color = state == 'rejected' ? const Color(0xFFB82530) : campusGreen;
    final updated = entry.updatedAt?.toLocal();
    return IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(width: 27, child: Column(children: [
        Container(width: 26, height: 26,
          decoration: BoxDecoration(color: last ? color : const Color(0xFFE4F1E9),
            shape: BoxShape.circle),
          child: Icon(last && state == 'resolved' ? Icons.check_rounded : Icons.history_rounded,
            size: 16, color: last ? Colors.white : color)),
        if (!last) Expanded(child: Container(width: 2, color: campusBorder)),
      ])),
      const SizedBox(width: 11),
      Expanded(child: Container(
        margin: EdgeInsets.only(bottom: last ? 0 : 10),
        padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(color: last ? const Color(0xFFE2F1E7) : const Color(0xFFF4F8F5),
          borderRadius: BorderRadius.circular(11)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(ReportItem.displayStatus(entry.status, widget.isArabic),
            style: const TextStyle(color: campusDark, fontWeight: FontWeight.w800)),
          if (updated != null) ...[
            const SizedBox(height: 4),
            Text('${MaterialLocalizations.of(context).formatCompactDate(updated)}  '
              '${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(updated))}',
              style: const TextStyle(color: campusMuted, fontSize: 12)),
          ],
        ]),
      )),
    ]));
  }

  Widget _detailRow(IconData icon, String label, String value) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Container(padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(color: const Color(0xFFE5F2E9), borderRadius: BorderRadius.circular(9)),
        child: Icon(icon, size: 19, color: campusGreen)),
      const SizedBox(width: 9),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('$label: ', style: const TextStyle(fontSize: 12, color: campusMuted)),
        const SizedBox(height: 2),
        Text(value, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: campusDark)),
      ])),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final reports = _filteredReports;
    final loading = widget.snapshot != null ? widget.snapshotLoading : _isLoading;
    final errorMessage = widget.snapshot != null ? widget.snapshotError : _errorMessage;
    final body = SafeArea(
            bottom: false,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final contentWidth =
                    constraints.maxWidth.clamp(0.0, 650.0).toDouble();
                final gutter = (constraints.maxWidth - contentWidth) / 2 + 13;
                return Column(
                  children: [
                    Padding(
                      padding: EdgeInsets.fromLTRB(gutter, 8, gutter, 10),
                      child: _buildFilters(),
                    ),
                    Expanded(
                      child: RefreshIndicator(
                        onRefresh: _fetchReports,
                        color: campusGreen,
                        child: CustomScrollView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          slivers: [
                            if (loading)
                              SliverPadding(
                                padding: EdgeInsets.fromLTRB(gutter, 12, gutter, 14),
                                sliver: const SliverToBoxAdapter(
                                  child: Padding(
                                    padding: EdgeInsets.symmetric(vertical: 36),
                                    child: Center(
                                      child: CircularProgressIndicator(color: campusGreen),
                                    ),
                                  ),
                                ),
                              )
                            else if (errorMessage != null)
                              _messageSliver(
                                gutter,
                                icon: Icons.cloud_off_rounded,
                                message: t(
                                  'تعذّر تحميل البلاغات: $errorMessage',
                                  'Failed to load reports: $errorMessage',
                                ),
                                retry: true,
                              )
                            else if (reports.isEmpty)
                              _messageSliver(
                                gutter,
                                icon: Icons.inbox_outlined,
                                message: t(
                                  'لا توجد بلاغات في هذا القسم',
                                  'No reports in this category',
                                ),
                              )
                            else
                              SliverPadding(
                                padding: EdgeInsets.fromLTRB(gutter, 4, gutter, 18),
                                sliver: SliverList(
                                  delegate: SliverChildBuilderDelegate(
                                    (context, index) {
                                      final item = reports[index];
                                      return Padding(
                                        padding: const EdgeInsets.only(bottom: 11),
                                        child: _buildReportCard(item),
                                      );
                                    },
                                    childCount: reports.length,
                                  ),
                                ),
                              ),
                            const CampusFooterSliver(),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          );
    return Directionality(
      textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: widget.embedded
          ? body
          : Scaffold(
              backgroundColor: campusBg,
              appBar: campusAppBar(context,
                title: t('بلاغاتي', 'My Reports'),
                subtitle: t('قائمة البلاغات الخاصة بي', 'My submitted reports'),
                isArabic: widget.isArabic, illustrated: true),
              body: body,
            ),
    );
  }

  Widget _messageSliver(
    double gutter, {
    required IconData icon,
    required String message,
    bool retry = false,
  }) => SliverPadding(
    padding: EdgeInsets.fromLTRB(gutter, 12, gutter, 16),
    sliver: SliverToBoxAdapter(
      child: CampusCard(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: campusGreen, size: 34),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: campusMuted, fontSize: 14),
            ),
            if (retry) ...[
              const SizedBox(height: 14),
              CampusAction(label: t('إعادة المحاولة', 'Retry'), onPressed: _fetchReports),
            ],
          ],
        ),
      ),
    ),
  );

  Widget _buildFilters() {
    final filters = [
      ('all', t('الكل', 'All'), Icons.dashboard_rounded),
      ('pending', t('قيد المراجعة', 'Pending'), Icons.access_time_rounded),
      ('in_progress', t('جاري المعالجة', 'In Progress'), Icons.settings_outlined),
      ('resolved', t('تم الحل', 'Resolved'), Icons.check_circle_outline_rounded),
      if (_sourceReports.any((r) => r.status == 'rejected') || _selectedFilter == 'rejected')
        ('rejected', t('مستبعدة', 'Excluded'), Icons.cancel_outlined),
    ];
    return CampusCard(
      padding: const EdgeInsets.all(6),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final scaled = MediaQuery.textScalerOf(context).scale(12.5);
          final twoRows = constraints.maxWidth < 250 || scaled > 19;
          final height = 64.0 + (scaled - 12.5).clamp(0.0, 40.0).toDouble() * 2.6;
          Widget row(int first, int end) => SizedBox(
            height: height,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = first; i < end; i++) ...[
                  if (i > first) const SizedBox(width: 5),
                  Expanded(
                    child: _filterTab(filters[i].$1, filters[i].$2, filters[i].$3),
                  ),
                ],
              ],
            ),
          );
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (twoRows) ...[row(0, 2), const SizedBox(height: 5), row(2, 4)]
              else row(0, 4),
              if (filters.length > 4) ...[const SizedBox(height: 5), row(4, filters.length)],
            ],
          );
        },
      ),
    );
  }

  Widget _filterTab(String value, String label, IconData icon) {
    final selected = _selectedFilter == value;
    final foreground = selected ? Colors.white : campusGreen;
    final radius = BorderRadius.circular(18);
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: BoxDecoration(
            color: selected ? campusGreen : const Color(0xFFEDF4EF),
            gradient: selected
                ? const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF1D7549), Color(0xFF06492F)],
                  )
                : null,
            borderRadius: radius,
          ),
          child: InkWell(
            key: ValueKey('report_filter_$value'),
            onTap: () => _selectFilter(value),
            borderRadius: radius,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 5),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 18, color: foreground),
                  const SizedBox(height: 3),
                  Flexible(
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.12,
                        fontWeight: FontWeight.w800,
                        color: foreground,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildReportCard(ReportItem item) {
    final statusStyle = _getStatusStyle(item.status);
    if (item.rawStatus.isNotEmpty) {
      statusStyle['label'] = ReportItem.displayStatus(item.rawStatus, widget.isArabic);
    }
    const radius = BorderRadius.all(Radius.circular(18));
    final badge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: statusStyle['bg'],
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        statusStyle['label'],
        textAlign: TextAlign.center,
        style: TextStyle(
          color: statusStyle['text'],
          fontWeight: FontWeight.w800,
          fontSize: 11.5,
          height: 1.2,
        ),
      ),
    );

    final mainInfo = Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: item.categoryColor.withValues(alpha: .13),
            borderRadius: BorderRadius.circular(15),
          ),
          child: Icon(item.icon, size: 24, color: item.categoryColor),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.isArabic ? item.titleAr : item.titleEn,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: campusDark,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  height: 1.25,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                '${item.id} • ${widget.isArabic ? item.categoryAr : item.categoryEn}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFF4E6057),
                  fontSize: 11.5,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: radius,
        border: Border.all(color: const Color(0xFFD3E4D9)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x18065032),
            blurRadius: 12,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Stack(
          children: [
            const Positioned.fill(child: CampusCorner()),
            Material(
              color: Colors.transparent,
              child: InkWell(
                key: ValueKey('report_card_${item.id}'),
                onTap: () => _showReportDetails(item),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final stacked = constraints.maxWidth < 220 ||
                          MediaQuery.textScalerOf(context).scale(15) > 22;
                      final location = Row(
                        children: [
                          const Icon(Icons.location_on_rounded, size: 16, color: campusGreen),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              widget.isArabic ? item.locationAr : item.locationEn,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Color(0xFF4F6157),
                                fontSize: 11.5,
                              ),
                            ),
                          ),
                        ],
                      );
                      final date = Row(
                        textDirection: TextDirection.ltr,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.calendar_month_outlined, size: 16, color: campusGreen),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              item.date,
                              textDirection: TextDirection.ltr,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Color(0xFF4F6157),
                                fontSize: 11.5,
                              ),
                            ),
                          ),
                        ],
                      );
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (stacked) ...[
                            mainInfo,
                            const SizedBox(height: 7),
                            Align(alignment: AlignmentDirectional.centerEnd, child: badge),
                          ] else
                            Row(
                              children: [
                                Expanded(child: mainInfo),
                                const SizedBox(width: 8),
                                ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxWidth: (constraints.maxWidth * .31).clamp(64.0, 112.0).toDouble(),
                                  ),
                                  child: badge,
                                ),
                              ],
                            ),
                          if (item.isGroupedDuplicate) ...[
                            const SizedBox(height: 8),
                            Text(t('مرتبط ببلاغ قائم', 'Linked to an existing report'),
                              key: ValueKey('student_grouped_${item.id}'),
                              style: const TextStyle(color: campusGreen, fontSize: 12,
                                fontWeight: FontWeight.w700)),
                          ],
                          const SizedBox(height: 10),
                          const Divider(height: 1, color: Color(0xFFDDE7E0)),
                          const SizedBox(height: 10),
                          if (stacked) ...[
                            location,
                            const SizedBox(height: 7),
                            date,
                          ] else
                            Row(
                              children: [
                                Expanded(flex: 3, child: location),
                                const SizedBox(width: 9),
                                Container(width: 1, height: 17, color: const Color(0xFFD3E0D8)),
                                const SizedBox(width: 9),
                                Flexible(flex: 2, child: date),
                              ],
                            ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

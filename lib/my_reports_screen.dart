import 'package:flutter/material.dart';

import 'services/api_service.dart';

class ReportItem {
  final String id;
  final String titleAr;
  final String titleEn;
  final String categoryAr;
  final String categoryEn;
  final String locationAr;
  final String locationEn;
  final String date;
  final String status; // 'pending', 'in_progress', 'resolved'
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
    required this.severity,
    required this.icon,
    required this.categoryColor,
  });

  factory ReportItem.fromJson(Map<String, dynamic> json) {
    final rawStatus = (json['CurrentStatus'] ?? json['status'] ?? 'pending')
        .toString()
        .toLowerCase();
    String status = 'pending';
    if (rawStatus == 'assigned' ||
        rawStatus.contains('progress') ||
        rawStatus.contains('work')) {
      status = 'in_progress';
    } else if (rawStatus == 'closed' ||
        rawStatus.contains('resolv') ||
        rawStatus.contains('done') ||
        rawStatus.contains('complet')) {
      status = 'resolved';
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
    final floor = (location['FloorLevel'] ?? '').toString().trim();
    final room = (location['RoomOrDetails'] ?? '').toString().trim();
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
      severity: severity,
      icon: _iconForCategory(categoryName),
      categoryColor: _colorForCategory(categoryName),
    );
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

class MyReportsScreen extends StatefulWidget {
  final bool isArabic;
  final String? studentId;

  const MyReportsScreen({super.key, this.isArabic = true, this.studentId});

  @override
  State<MyReportsScreen> createState() => _MyReportsScreenState();
}

class _MyReportsScreenState extends State<MyReportsScreen> {
  String _selectedFilter = 'all';
  bool _isLoading = true;
  String? _errorMessage;
  List<ReportItem> _allReports = const [];

  String t(String ar, String en) => widget.isArabic ? ar : en;

  @override
  void initState() {
    super.initState();
    _fetchReports();
  }

  String? _apiStatusForFilter(String filter) {
    switch (filter) {
      case 'pending':
        return 'Pending';
      case 'in_progress':
        return 'In Progress';
      case 'resolved':
        return 'Resolved';
      case 'all':
      default:
        return null;
    }
  }

  Future<void> _fetchReports() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final response = await ApiService.getReports(
        studentId: widget.studentId,
        status: ApiService.usesCatalog
            ? null
            : _apiStatusForFilter(_selectedFilter),
      );

      final items = response.map(ReportItem.fromJson).toList();

      if (!mounted) return;
      setState(() {
        _allReports = items;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  List<ReportItem> get _filteredReports {
    if (_selectedFilter == 'all') return _allReports;
    return _allReports.where((r) => r.status == _selectedFilter).toList();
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
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Directionality(
        textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    flex: 2,
                    child: SelectableText(
                      report.id,
                      textDirection: TextDirection.ltr,
                      textAlign: widget.isArabic
                          ? TextAlign.right
                          : TextAlign.left,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF6B7C72),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: statusStyle['bg'],
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        statusStyle['label'],
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: statusStyle['text'],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                widget.isArabic ? report.titleAr : report.titleEn,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1A2E22),
                ),
              ),
              const SizedBox(height: 16),
              _detailRow(
                Icons.category_outlined,
                t('الفئة', 'Category'),
                widget.isArabic ? report.categoryAr : report.categoryEn,
              ),
              const SizedBox(height: 10),
              _detailRow(
                Icons.location_on_outlined,
                t('الموقع', 'Location'),
                widget.isArabic ? report.locationAr : report.locationEn,
              ),
              const SizedBox(height: 10),
              _detailRow(
                Icons.calendar_today_outlined,
                t('تاريخ الإرسال', 'Submitted Date'),
                report.date,
              ),
              const SizedBox(height: 24),
              Container(
                constraints: const BoxConstraints(minHeight: 48),
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1A5D3A),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    t('إغلاق', 'Close'),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _detailRow(IconData icon, String label, String value) {
    return Row(
      children: [
        Icon(icon, size: 18, color: const Color(0xFF1A5D3A)),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            '$label: ',
            style: const TextStyle(fontSize: 13, color: Color(0xFF6B7C72)),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Color(0xFF1A2E22),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final reports = _filteredReports;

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
            t('بلاغاتي', 'My Reports'),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh_rounded, color: Colors.white),
              onPressed: _fetchReports,
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              Container(
                color: Colors.white,
                padding: const EdgeInsets.symmetric(
                  vertical: 12,
                  horizontal: 16,
                ),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildFilterChip('all', t('الكل', 'All')),
                      const SizedBox(width: 8),
                      _buildFilterChip('pending', t('قيد المراجعة', 'Pending')),
                      const SizedBox(width: 8),
                      _buildFilterChip(
                        'in_progress',
                        t('جاري المعالجة', 'In Progress'),
                      ),
                      const SizedBox(width: 8),
                      _buildFilterChip('resolved', t('تم الحل', 'Resolved')),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: _isLoading
                    ? const Center(
                        child: CircularProgressIndicator(
                          color: Color(0xFF1A5D3A),
                        ),
                      )
                    : _errorMessage != null
                    ? Center(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                t(
                                  'تعذر تحميل البلاغات: $_errorMessage',
                                  'Failed to load reports: $_errorMessage',
                                ),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Color(0xFF6B7C72),
                                ),
                              ),
                              const SizedBox(height: 12),
                              ElevatedButton(
                                onPressed: _fetchReports,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF1A5D3A),
                                  foregroundColor: Colors.white,
                                ),
                                child: Text(t('إعادة المحاولة', 'Retry')),
                              ),
                            ],
                          ),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _fetchReports,
                        color: const Color(0xFF1A5D3A),
                        child: reports.isEmpty
                            ? ListView(
                                children: [
                                  const SizedBox(height: 120),
                                  Center(
                                    child: Text(
                                      t(
                                        'لا توجد بلاغات في هذا القسم',
                                        'No reports in this category',
                                      ),
                                      style: const TextStyle(
                                        color: Color(0xFF6B7C72),
                                        fontSize: 15,
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            : ListView.builder(
                                padding: const EdgeInsets.all(16),
                                itemCount: reports.length,
                                itemBuilder: (context, index) {
                                  final item = reports[index];
                                  final statusStyle = _getStatusStyle(
                                    item.status,
                                  );

                                  return GestureDetector(
                                    onTap: () => _showReportDetails(item),
                                    child: Container(
                                      margin: const EdgeInsets.only(bottom: 12),
                                      padding: const EdgeInsets.all(16),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(
                                          color: const Color(0xFFE5ECE8),
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black.withValues(
                                              alpha: 0.02,
                                            ),
                                            blurRadius: 8,
                                            offset: const Offset(0, 3),
                                          ),
                                        ],
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Container(
                                                padding: const EdgeInsets.all(
                                                  10,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: item.categoryColor
                                                      .withValues(alpha: 0.12),
                                                  shape: BoxShape.circle,
                                                ),
                                                child: Icon(
                                                  item.icon,
                                                  color: item.categoryColor,
                                                  size: 22,
                                                ),
                                              ),
                                              const SizedBox(width: 12),
                                              Expanded(
                                                flex: 2,
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      widget.isArabic
                                                          ? item.titleAr
                                                          : item.titleEn,
                                                      style: const TextStyle(
                                                        fontSize: 15,
                                                        fontWeight:
                                                            FontWeight.bold,
                                                        color: Color(
                                                          0xFF1A2E22,
                                                        ),
                                                      ),
                                                    ),
                                                    const SizedBox(height: 4),
                                                    Text(
                                                      '${item.id} • ${widget.isArabic ? item.categoryAr : item.categoryEn}',
                                                      maxLines: 2,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: const TextStyle(
                                                        fontSize: 12,
                                                        color: Color(
                                                          0xFF6B7C72,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              Flexible(
                                                child: Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 10,
                                                        vertical: 5,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: statusStyle['bg'],
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          20,
                                                        ),
                                                  ),
                                                  child: Text(
                                                    statusStyle['label'],
                                                    style: TextStyle(
                                                      fontSize: 11,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      color:
                                                          statusStyle['text'],
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const Divider(
                                            height: 20,
                                            color: Color(0xFFF0F4F1),
                                          ),
                                          Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.spaceBetween,
                                            children: [
                                              Expanded(
                                                child: Row(
                                                  children: [
                                                    const Icon(
                                                      Icons
                                                          .location_on_outlined,
                                                      size: 15,
                                                      color: Color(0xFF6B7C72),
                                                    ),
                                                    const SizedBox(width: 4),
                                                    Expanded(
                                                      child: Text(
                                                        widget.isArabic
                                                            ? item.locationAr
                                                            : item.locationEn,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: const TextStyle(
                                                          fontSize: 12,
                                                          color: Color(
                                                            0xFF6B7C72,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              Flexible(
                                                child: Text(
                                                  item.date,
                                                  style: const TextStyle(
                                                    fontSize: 12,
                                                    color: Color(0xFF9CA3AF),
                                                  ),
                                                ),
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
    );
  }

  Widget _buildFilterChip(String value, String label) {
    final bool isSelected = _selectedFilter == value;
    return GestureDetector(
      onTap: () {
        setState(() => _selectedFilter = value);
        _fetchReports();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF1A5D3A) : const Color(0xFFF4F7F5),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.bold,
            color: isSelected ? Colors.white : const Color(0xFF4A5D52),
          ),
        ),
      ),
    );
  }
}

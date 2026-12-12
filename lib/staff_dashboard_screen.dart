import 'package:flutter/material.dart';
import 'main.dart';
import 'maintenance_parts_screen.dart';

class StaffReport {
  final String id;
  final String titleAr;
  final String titleEn;
  final String locationAr;
  final String locationEn;
  final String reporterName;
  final String severity; // 'low', 'medium', 'high'
  String status; // 'pending', 'in_progress', 'resolved'
  bool isAccepted; // هل تم قبول البلاغ والبدء
  String? maintenanceNote;
  List<ConsumedPartItem> consumedParts; // القطع المستهلكة المضافة للبلاغ
  bool noPartsConsumed; // هل لم يتم استهلاك قطع
  String? afterRepairPhoto; // صورة بعد الإصلاح
  String? hazardPhoto; // صورة الخطر المرفوعة من المبلّغ

  StaffReport({
    required this.id,
    required this.titleAr,
    required this.titleEn,
    required this.locationAr,
    required this.locationEn,
    required this.reporterName,
    required this.severity,
    required this.status,
    this.isAccepted = false,
    this.maintenanceNote,
    List<ConsumedPartItem>? consumedParts,
    this.noPartsConsumed = false,
    this.afterRepairPhoto,
    this.hazardPhoto = 'https://images.unsplash.com/photo-1473341304170-971dccb5ac1e?w=400&h=250&fit=crop',
  }) : consumedParts = consumedParts ?? [];
}

class StaffDashboardScreen extends StatefulWidget {
  final String userName;
  final String userRole; // 'worker' or 'supervisor'
  final bool isArabic;

  const StaffDashboardScreen({
    super.key,
    required this.userName,
    required this.userRole,
    this.isArabic = true,
  });

  @override
  State<StaffDashboardScreen> createState() => _StaffDashboardScreenState();
}

class _StaffDashboardScreenState extends State<StaffDashboardScreen> {
  late bool _isAr;
  String _filterStatus = 'all';

  @override
  void initState() {
    super.initState();
    _isAr = widget.isArabic;
  }

  String t(String ar, String en) => _isAr ? ar : en;

  final List<StaffReport> _reports = [
    StaffReport(
      id: '#SC-1042',
      titleAr: 'سلك كهرباء مكشوف في الممر',
      titleEn: 'Exposed electrical wire in hallway',
      locationAr: 'كلية تكنولوجيا المعلومات - الطابق 2 - الغرفة 204',
      locationEn: 'IT Faculty - 2nd Floor - Room 204',
      reporterName: 'براءة التعمري',
      severity: 'high',
      status: 'pending',
      isAccepted: false,
    ),
    StaffReport(
      id: '#SC-1041',
      titleAr: 'تسرب مياه عند مدخل المكتبة',
      titleEn: 'Water leak at Library entrance',
      locationAr: 'المكتبة الرئيسية - الطابق الأرضي',
      locationEn: 'Main Library - Ground Floor',
      reporterName: 'أحمد خالد',
      severity: 'medium',
      status: 'in_progress',
      isAccepted: true,
      maintenanceNote: 'تم إغلاق المحبس الرئيسي واستبدال القاطع الفرعي التالف بنجاح',
      consumedParts: [
        ConsumedPartItem(name: 'مقبس كهربائي جداري', quantity: 1),
        ConsumedPartItem(name: 'مفتاح قاطع فرعي', quantity: 1),
      ],
      afterRepairPhoto: 'https://picsum.photos/300/200?random=20',
    ),
    StaffReport(
      id: '#SC-1035',
      titleAr: 'تلف في قفل باب مخرج الطوارئ',
      titleEn: 'Damaged emergency exit door lock',
      locationAr: 'كلية الهندسة - الجناح الغربي - الطابق الأرضي',
      locationEn: 'Engineering Faculty - West Wing - Ground Floor',
      reporterName: 'سارة محمود',
      severity: 'high',
      status: 'pending',
      isAccepted: false,
    ),
    StaffReport(
      id: '#SC-1028',
      titleAr: 'مصباح معطل في القاعة 104',
      titleEn: 'Broken light in Hall 104',
      locationAr: 'كلية العلوم - الطابق الأول - قاعة 104',
      locationEn: 'Science Faculty - 1st Floor - Hall 104',
      reporterName: 'عمر حسن',
      severity: 'low',
      status: 'resolved',
      isAccepted: true,
      maintenanceNote: 'تم استبدال وحدة الإنارة بالكامل',
      consumedParts: [
        ConsumedPartItem(name: 'وحدة إنارة LED 24 واط', quantity: 1),
      ],
    ),
  ];

  List<StaffReport> get _filteredList {
    if (_filterStatus == 'all') return _reports;
    return _reports.where((r) => r.status == _filterStatus).toList();
  }

  void _openReportDetailsPage(StaffReport report) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => StaffReportDetailScreen(
          report: report,
          isArabic: _isAr,
          onReportUpdated: () {
            setState(() {});
          },
        ),
      ),
    );
  }

  void _logout() {
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(
        builder: (context) => EnhancedLoginScreen(isArabic: _isAr, onToggleLanguage: () {}),
      ),
          (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final pendingCount = _reports.where((r) => r.status == 'pending').length;
    final progressCount = _reports.where((r) => r.status == 'in_progress').length;
    final resolvedCount = _reports.where((r) => r.status == 'resolved').length;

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
          title: Text(roleTitle, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold)),
          actions: [
            IconButton(
              icon: const Icon(Icons.logout_rounded, color: Colors.white),
              onPressed: _logout,
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              // 1. شريط الإحصائيات العلوي الاصلي
              Container(
                color: const Color(0xFF1A2E22),
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                child: Row(
                  children: [
                    _statBox(t('جديدة', 'New'), pendingCount.toString(), const Color(0xFFFBBF24)),
                    const SizedBox(width: 10),
                    _statBox(t('قيد العمل', 'Active'), progressCount.toString(), const Color(0xFF60A5FA)),
                    const SizedBox(width: 10),
                    _statBox(t('منجزة', 'Done'), resolvedCount.toString(), const Color(0xFF4ADE80)),
                  ],
                ),
              ),

              // 2. أزرار الفلترة
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _filterBtn('all', t('الكل', 'All')),
                      const SizedBox(width: 8),
                      _filterBtn('pending', t('قيد المراجعة', 'Pending')),
                      const SizedBox(width: 8),
                      _filterBtn('in_progress', t('جاري العمل', 'In Progress')),
                      const SizedBox(width: 8),
                      _filterBtn('resolved', t('تم الإصلاح', 'Resolved')),
                    ],
                  ),
                ),
              ),

              // 3. قائمة البلاغات الواردة (بدون أزرار سفليّة تحت البطاقات)
              Expanded(
                child: ListView.builder(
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
                            color: isHigh && item.status != 'resolved' ? const Color(0xFFFCA5A5) : const Color(0xFFE5ECE8),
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
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(item.id, style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF6B7C72))),
                                Row(
                                  children: [
                                    _buildStatusBadge(item.status),
                                    const SizedBox(width: 6),
                                    _buildSeverityBadge(item.severity),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _isAr ? item.titleAr : item.titleEn,
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF1A2E22)),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                const Icon(Icons.location_on_outlined, size: 15, color: Color(0xFF6B7C72)),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    '${_isAr ? item.locationAr : item.locationEn} • ${_isAr ? 'المُبلّغ:' : 'By:'} ${item.reporterName}',
                                    style: const TextStyle(fontSize: 12, color: Color(0xFF6B7C72)),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  item.isAccepted
                                      ? t('✓ تم قبول البلاغ (اضغط للتفاصيل والقطع)', 'Accepted (Tap for details & parts)')
                                      : t('• بانتظار القبول والبدء (اضغط للفتح)', 'Pending Acceptance (Tap to open)'),
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.bold,
                                    color: item.isAccepted ? const Color(0xFF15803D) : const Color(0xFFD97706),
                                  ),
                                ),
                                const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: Color(0xFF1A5D3A)),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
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
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Text(count, style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: color)),
            const SizedBox(height: 2),
            Text(label, style: const TextStyle(fontSize: 12, color: Colors.white70)),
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
          border: Border.all(color: active ? const Color(0xFF1A5D3A) : const Color(0xFFE5ECE8)),
        ),
        child: Text(
          label,
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: active ? Colors.white : const Color(0xFF4A5D52)),
        ),
      ),
    );
  }

  Widget _buildStatusBadge(String status) {
    if (status == 'resolved') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(color: const Color(0xFFDCFCE7), borderRadius: BorderRadius.circular(6)),
        child: Text(t('تم الإصلاح', 'Resolved'), style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF15803D))),
      );
    } else if (status == 'in_progress') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(color: const Color(0xFFDBEAFE), borderRadius: BorderRadius.circular(6)),
        child: Text(t('جاري العمل', 'In Progress'), style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF1D4ED8))),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(color: const Color(0xFFFEF3C7), borderRadius: BorderRadius.circular(6)),
      child: Text(t('جديد', 'Pending'), style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFFB45309))),
    );
  }

  Widget _buildSeverityBadge(String severity) {
    if (severity == 'high') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(color: const Color(0xFFFEE2E2), borderRadius: BorderRadius.circular(6)),
        child: Text(t('عالية', 'High'), style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFFDC2626))),
      );
    } else if (severity == 'medium') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(color: const Color(0xFFFEF3C7), borderRadius: BorderRadius.circular(6)),
        child: Text(t('متوسطة', 'Medium'), style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFFD97706))),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(color: const Color(0xFFDCFCE7), borderRadius: BorderRadius.circular(6)),
      child: Text(t('منخفضة', 'Low'), style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF15803D))),
    );
  }
}

// --------------------------------------------------------------------------
// صفحة تفاصيل البلاغ وتنفيذ الصيانة الكاملة للفني
// --------------------------------------------------------------------------
class StaffReportDetailScreen extends StatefulWidget {
  final StaffReport report;
  final bool isArabic;
  final VoidCallback onReportUpdated;

  const StaffReportDetailScreen({
    super.key,
    required this.report,
    required this.isArabic,
    required this.onReportUpdated,
  });

  @override
  State<StaffReportDetailScreen> createState() => _StaffReportDetailScreenState();
}

class _StaffReportDetailScreenState extends State<StaffReportDetailScreen> {
  late String _currentStatus;
  late bool _isAccepted;
  late TextEditingController _noteController;
  late List<ConsumedPartItem> _consumedParts;
  late bool _noPartsConsumed;
  bool _hasPhotoAttached = false;

  @override
  void initState() {
    super.initState();
    _currentStatus = widget.report.status;
    _isAccepted = widget.report.isAccepted;
    _noteController = TextEditingController(text: widget.report.maintenanceNote ?? '');
    _consumedParts = widget.report.consumedParts
        .map((p) => ConsumedPartItem(name: p.name, quantity: p.quantity))
        .toList();
    _noPartsConsumed = widget.report.noPartsConsumed;
    _hasPhotoAttached = widget.report.afterRepairPhoto != null;
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  String t(String ar, String en) => widget.isArabic ? ar : en;

  void _acceptReport() {
    setState(() {
      _isAccepted = true;
      _currentStatus = 'in_progress';
      widget.report.isAccepted = true;
      widget.report.status = 'in_progress';
    });
    widget.onReportUpdated();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(t('تم قبول البلاغ بنجاح! توجه إلى الموقع للبدء بالعمل.', 'Report accepted! Head to site to start repair.')),
        backgroundColor: const Color(0xFF1A5D3A),
      ),
    );
  }

  void _addPartDialog() {
    final nameController = TextEditingController();
    int qty = 1;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => Directionality(
          textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
          child: AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Text(t('إضافة قطعة مستهلكة للبلاغ', 'Add Consumed Part'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameController,
                  decoration: InputDecoration(
                    labelText: t('اسم القطعة أو المادة', 'Part Name'),
                    hintText: t('مثال: مقبس كهربائي جداري', 'e.g. Wall Socket'),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(t('الكمية:', 'Quantity:'), style: const TextStyle(fontWeight: FontWeight.bold)),
                    Row(
                      children: [
                        IconButton(
                          onPressed: qty > 1 ? () => setDialogState(() => qty--) : null,
                          icon: const Icon(Icons.remove_circle_outline, color: Color(0xFF1A5D3A)),
                        ),
                        Text('$qty', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                        IconButton(
                          onPressed: () => setDialogState(() => qty++),
                          icon: const Icon(Icons.add_circle_outline, color: Color(0xFF1A5D3A)),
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
                child: Text(t('إلغاء', 'Cancel'), style: const TextStyle(color: Color(0xFF6B7C72))),
              ),
              ElevatedButton(
                onPressed: () {
                  final name = nameController.text.trim();
                  if (name.isNotEmpty) {
                    setState(() {
                      _consumedParts.add(ConsumedPartItem(name: name, quantity: qty));
                      _noPartsConsumed = false;
                    });
                    Navigator.pop(ctx);
                  }
                },
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1A5D3A), foregroundColor: Colors.white),
                child: Text(t('إضافة', 'Add')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _saveReportChanges() {
    setState(() {
      widget.report.status = _currentStatus;
      widget.report.maintenanceNote = _noteController.text.trim().isEmpty ? null : _noteController.text.trim();
      widget.report.noPartsConsumed = _noPartsConsumed;
      widget.report.consumedParts = _noPartsConsumed ? [] : _consumedParts;
      widget.report.afterRepairPhoto = _hasPhotoAttached ? 'https://picsum.photos/300/200?random=20' : null;
    });
    widget.onReportUpdated();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(t('تم إتمام التحديث وتوثيق القطع بنجاح! انتقلت البيانات للمشرف.', 'Report updated and parts documented successfully! Data sent to supervisor.')),
        backgroundColor: const Color(0xFF1A5D3A),
      ),
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: const Color(0xFFF4F7F5),
        appBar: AppBar(
          backgroundColor: const Color(0xFF1A5D3A),
          elevation: 0,
          centerTitle: true,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
            onPressed: () => Navigator.pop(context),
          ),
          title: Text(
            '${t('تفاصيل البلاغ', 'Report Details')} (${widget.report.id})',
            style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold),
          ),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(18.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. كارت تفاصيل البلاغ والموقع والمُبلّغ
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE5ECE8)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(widget.report.id, style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF6B7C72))),
                          _buildSeverityBadge(widget.report.severity),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        widget.isArabic ? widget.report.titleAr : widget.report.titleEn,
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF1A2E22)),
                      ),
                      const SizedBox(height: 8),
                      _detailRow(Icons.location_on_outlined, t('الموقع الكامل:', 'Location:'), widget.isArabic ? widget.report.locationAr : widget.report.locationEn),
                      const SizedBox(height: 6),
                      _detailRow(Icons.person_outline, t('المُبلّغ:', 'Reporter:'), widget.report.reporterName),
                      const SizedBox(height: 12),

                      // صورة الخطر المرفوعة من المُبلّغ
                      Text(t('صورة الخطر المرفقة:', 'Attached Hazard Photo:'), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF1A2E22))),
                      const SizedBox(height: 6),
                      Container(
                        height: 130,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: const Color(0xFFE5ECE8),
                          borderRadius: BorderRadius.circular(12),
                          image: DecorationImage(
                            image: NetworkImage(
                              widget.report.hazardPhoto ??
                                  'https://images.unsplash.com/photo-1473341304170-971dccb5ac1e?w=400&h=250&fit=crop',
                            ),
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 18),

                // 2. أول خطوة: قبول البلاغ من الفني
                if (!_isAccepted) ...[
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
                            const Icon(Icons.info_outline_rounded, color: Color(0xFFB45309), size: 24),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                t('البلاغ بانتظار القبول للبدء بالتنفيذ والتوجه للموقع', 'Task pending acceptance to start repair on site'),
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFFB45309)),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          height: 48,
                          child: ElevatedButton.icon(
                            onPressed: _acceptReport,
                            icon: const Icon(Icons.check_circle_rounded, size: 20),
                            label: Text(
                              t('قبول البلاغ والتوجه للموقع', 'Accept Task & Head to Site'),
                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF1A5D3A),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else ...[
                  // 3. نموذج العمل وتوثيق القطع والملاحظات بعد القبول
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
                            const Icon(Icons.build_circle_rounded, color: Color(0xFF1A5D3A), size: 22),
                            const SizedBox(width: 8),
                            Text(
                              t('تنفيذ الصيانة وتوثيق القطع', 'Repair Execution & Parts Log'),
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF1A2E22)),
                            ),
                          ],
                        ),
                        const Divider(height: 24),

                        // أ) حالة العمل
                        Text(t('تحديث حالة العمل:', 'Update Repair Status:'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            _statusChip('in_progress', t('جاري العمل', 'In Progress'), const Color(0xFF2563EB)),
                            const SizedBox(width: 8),
                            _statusChip('resolved', t('تم الإصلاح', 'Resolved'), const Color(0xFF15803D)),
                          ],
                        ),

                        const SizedBox(height: 16),

                        // ب) ملاحظات الصيانة والسبب
                        Text(t('ملاحظات الصيانة وسبب الاستخدام:', 'Maintenance Notes & Reason:'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _noteController,
                          maxLines: 2,
                          style: const TextStyle(fontSize: 13),
                          decoration: InputDecoration(
                            hintText: t('اشرح تفاصيل الإصلاح ورقم القاعة/المحبس...', 'Explain repair actions...'),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                            contentPadding: const EdgeInsets.all(10),
                          ),
                        ),

                        const SizedBox(height: 16),

                        // ج) القطع والمواد المستهلكة بداخل البلاغ
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(t('القطع والمواد المستهلكة:', 'Consumed Parts:'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                            TextButton.icon(
                              onPressed: _addPartDialog,
                              icon: const Icon(Icons.add_circle_outline, size: 18, color: Color(0xFF1A5D3A)),
                              label: Text(t('إضافة قطعة', 'Add Part'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF1A5D3A))),
                            ),
                          ],
                        ),

                        CheckboxListTile(
                          value: _noPartsConsumed,
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          onChanged: (val) {
                            setState(() {
                              _noPartsConsumed = val ?? false;
                            });
                          },
                          activeColor: const Color(0xFF1A5D3A),
                          title: Text(
                            t('لم يتم استهلاك أي قطع غيار لهذا البلاغ', 'No spare parts consumed'),
                            style: const TextStyle(fontSize: 12, color: Color(0xFF6B7C72)),
                          ),
                          controlAffinity: ListTileControlAffinity.leading,
                        ),

                        if (!_noPartsConsumed && _consumedParts.isNotEmpty) ...[
                          Column(
                            children: List.generate(_consumedParts.length, (index) {
                              final item = _consumedParts[index];
                              return Container(
                                margin: const EdgeInsets.only(bottom: 6),
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF4F7F5),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Row(
                                  children: [
                                    IconButton(
                                      icon: const Icon(Icons.delete_outline, color: Color(0xFFDC2626), size: 20),
                                      onPressed: () {
                                        setState(() {
                                          _consumedParts.removeAt(index);
                                        });
                                      },
                                    ),
                                    Expanded(
                                      child: Text(item.name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                                    ),
                                    Row(
                                      children: [
                                        IconButton(
                                          constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                                          icon: const Icon(Icons.remove, size: 14, color: Color(0xFF1A5D3A)),
                                          onPressed: item.quantity > 1
                                              ? () {
                                            setState(() {
                                              item.quantity--;
                                            });
                                          }
                                              : null,
                                        ),
                                        Text('${item.quantity}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                                        IconButton(
                                          constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                                          icon: const Icon(Icons.add, size: 14, color: Color(0xFF1A5D3A)),
                                          onPressed: () {
                                            setState(() {
                                              item.quantity++;
                                            });
                                          },
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              );
                            }),
                          ),
                        ],

                        const SizedBox(height: 14),

                        // د) إرفاق صورة بعد الإصلاح
                        InkWell(
                          onTap: () => setState(() => _hasPhotoAttached = !_hasPhotoAttached),
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF4F7F5),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFE5ECE8)),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  _hasPhotoAttached ? Icons.check_circle_rounded : Icons.camera_alt_outlined,
                                  color: const Color(0xFF1A5D3A),
                                  size: 22,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    _hasPhotoAttached
                                        ? t('تم إرفاق صورة بعد الإصلاح 📸', 'Photo after repair attached')
                                        : t('إرفاق صورة بعد الإصلاح 📸', 'Attach photo after repair'),
                                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF1A5D3A)),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                        const SizedBox(height: 20),

                        // زر الحفظ الرئيسي للمهمة
                        SizedBox(
                          height: 50,
                          child: ElevatedButton(
                            onPressed: _saveReportChanges,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF1A5D3A),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            child: Text(
                              t('إتمام الإصلاح وتوثيق القطع', 'Complete Repair & Document Parts'),
                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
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

  Widget _detailRow(IconData icon, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: const Color(0xFF1A5D3A)),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 12.5, color: Color(0xFF6B7C72))),
        const SizedBox(width: 4),
        Expanded(
          child: Text(value, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF1A2E22))),
        ),
      ],
    );
  }

  Widget _statusChip(String val, String label, Color color) {
    bool isSelected = _currentStatus == val;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _currentStatus = val),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? color.withOpacity(0.15) : const Color(0xFFF4F7F5),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: isSelected ? color : Colors.transparent, width: 1.5),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: isSelected ? color : const Color(0xFF6B7C72)),
          ),
        ),
      ),
    );
  }

  Widget _buildSeverityBadge(String severity) {
    if (severity == 'high') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: const Color(0xFFFEE2E2), borderRadius: BorderRadius.circular(6)),
        child: Text(t('خطورة عالية', 'High Risk'), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFFDC2626))),
      );
    } else if (severity == 'medium') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: const Color(0xFFFEF3C7), borderRadius: BorderRadius.circular(6)),
        child: Text(t('متوسطة', 'Medium'), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFFD97706))),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: const Color(0xFFDCFCE7), borderRadius: BorderRadius.circular(6)),
      child: Text(t('منخفضة', 'Low'), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF15803D))),
    );
  }
}
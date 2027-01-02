import 'package:flutter/material.dart';
import 'services/session.dart';
import 'services/api_service.dart';
import 'hazard_categories_screen.dart';
import 'create_report_screen.dart';
import 'my_reports_screen.dart';
import 'safety_guide_screen.dart';
import 'widgets/sos_warning_dialog.dart';
import 'widgets/campus_design.dart';
import 'screens/voice_sos_screen.dart';
import 'screens/rewards_screen.dart';
import 'screens/campus_notifications_screen.dart';
import 'widgets/campus_role_navigation.dart';

class StudentHomeScreen extends StatefulWidget {
  final String userName;
  final String userRole;
  final bool isArabic;
  final String? studentId;
  final ReportsLoader? loadReports;

  const StudentHomeScreen({
    super.key,
    required this.userName,
    this.userRole = 'student',
    this.isArabic = true,
    this.studentId,
    this.loadReports,
  });

  @override
  State<StudentHomeScreen> createState() => _StudentHomeScreenState();
}

class _StudentHomeScreenState extends State<StudentHomeScreen>
    with SingleTickerProviderStateMixin {
  static const Color _textDark = Color(0xFF1A2E22);
  static const Color _textMuted = Color(0xFF6B7C72);
  static const Color _emergencyRed = Color(0xFFDC2626);

  late bool _isAr;
  late final AnimationController _pulseController;
  late final Animation<double> _pulseAnimation;

  bool _isLoadingStats = false;
List<Map<String, dynamic>> _reports = [];
  int _tabIndex = 0;
  bool _statsFailed = false;
  bool _hasLoaded = false;
  bool _navigationPending = false;

  String _selectedSosType = 'medical';
  bool _isSendingSos = false;

  @override
  void initState() {
    super.initState();
    _isAr = widget.isArabic;

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 850),
    );

    _pulseAnimation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween<double>(begin: 1, end: 1.055), weight: 48),
      TweenSequenceItem(tween: Tween<double>(begin: 1.055, end: 1), weight: 52),
    ]).animate(CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut));

    _loadReportsStats();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _pulseController.value = 1;
    } else if (_pulseController.value == 0 && !_pulseController.isAnimating) {
      _pulseController.forward();
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  String t(String ar, String en) => _isAr ? ar : en;

  Future<void> _loadReportsStats() async {
    if (!mounted || _isLoadingStats) return;
    setState(() {
      _isLoadingStats = true;
      _statsFailed = false;
    });

    try {
      final loader = widget.loadReports ?? ApiService.getReports;
      final parsed = await loader(studentId: widget.studentId);
      if (!mounted) return;
      setState(() {
        _reports = parsed;
        _hasLoaded = true;
        _isLoadingStats = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoadingStats = false;
        _statsFailed = true;
      });
    }
  }

  String _normalizeStatus(Map report) => ReportItem.groupStatus(
        (report['CurrentStatus'] ?? report['currentStatus'] ?? report['status'] ?? 'pending')
            .toString(),
      );

  int get _totalCount => _reports.length;

  int get _inProgressCount {
    int count = 0;
    for (final r in _reports) {
      final s = _normalizeStatus(r);
      if (s == 'in_progress' || s == 'pending') {
        count++;
      }
    }
    return count;
  }

  String _formatTwoDigits(int n) => n.toString().padLeft(2, '0');

  Future<void> _openCreateReport({String? previousReportId, int? initialLocationId}) async {
    if (_navigationPending || !mounted) return;
    _navigationPending = true;
    try {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => HazardCategoriesScreen(
            isArabic: _isAr,
            previousReportId: previousReportId,
            initialLocationId: initialLocationId,
          ),
        ),
      );
    } finally {
      _navigationPending = false;
    }
    await _loadReportsStats();
  }

  Future<void> _reportAgain(ReportItem report) async {
    if (ApiService.usesCatalog && report.categoryId == null) {
      await _openCreateReport(
        previousReportId: report.id,
        initialLocationId: report.locationId,
      );
      return;
    }
    if (_navigationPending || !mounted) return;
    _navigationPending = true;
    try {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => CreateReportScreen(
            categoryName: _isAr ? report.categoryAr : report.categoryEn,
            categoryIcon: report.icon,
            categoryColor: report.categoryColor,
            categoryId: report.categoryId,
            initialLocationId: report.locationId,
            previousReportId: report.id,
            isArabic: _isAr,
          ),
        ),
      );
    } finally {
      _navigationPending = false;
    }
    await _loadReportsStats();
  }

  void _selectTab(int index) {
    if (mounted && _tabIndex != index) setState(() => _tabIndex = index);
  }

  void _openMyReports() => _selectTab(1);
  void _openSafetyGuide() => _selectTab(2);

  String get _studentId => widget.studentId ?? activeUser?.id ?? '';

  Future<void> _openNotifications() async {
    if (_studentId.isEmpty || _navigationPending || !mounted) return;
    _navigationPending = true;
    try {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => CampusNotificationsScreen(
            isArabic: _isAr,
            receiverId: _studentId,
            receiverRole: 'student',
          ),
        ),
      );
    } finally {
      _navigationPending = false;
    }
  }

  Future<void> _onSosPressed() async {
    if (_navigationPending || !mounted) return;
    _navigationPending = true;
    bool refresh = false;
    try {
      final confirmed = await showSosWarningDialog(context);
      if (!confirmed || !mounted) return;
      final token = await getSessionToken();
      if (!mounted) return;
      final sent = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => VoiceSosScreen(
            isArabic: _isAr,
            bearerToken: token,
          ),
        ),
      );
      refresh = sent == true && mounted;
    } finally {
      _navigationPending = false;
    }
    if (refresh) await _loadReportsStats();
  }

  Future<void> _sendSosAlert(String alertType) async {
    if (_isSendingSos) return;
    setState(() => _isSendingSos = true);

    try {
      final res = await ApiService.sendSosAlert(alertType: alertType);
      if (!mounted) return;
      final id = (res['id'] ?? res['ReportID'] ?? '').toString();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: _emergencyRed,
          content: Text(
            t(
              'تم إرسال نداء الطوارئ بنجاح${id.isNotEmpty ? ' ($id)' : ''}',
              'SOS alert sent${id.isNotEmpty ? ' ($id)' : ''}',
            ),
          ),
        ),
      );
      await _loadReportsStats();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            t('تعذر إرسال نداء الطوارئ: $e', 'Failed to send SOS: $e'),
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSendingSos = false);
      }
    }
  }

  void _showEmergencySheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final types = [
            ('medical', t('حالة طبية', 'Medical'), Icons.medical_services_rounded),
            ('security', t('أمن / خطر', 'Security'), Icons.shield_rounded),
            ('fire', t('حريق / إخلاء', 'Fire'), Icons.local_fire_department_rounded),
          ];

          return Directionality(
            textDirection: _isAr ? TextDirection.rtl : TextDirection.ltr,
            child: Container(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 42,
                        height: 4,
                        decoration: BoxDecoration(
                          color: campusBorder,
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: _emergencyRed.withValues(alpha: 0.12),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.sos_rounded,
                            color: _emergencyRed,
                            size: 26,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            t('وصول سريع للطوارئ', 'Quick Emergency Access'),
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                              color: _textDark,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: types.map((item) {
                        final (code, label, icon) = item;
                        final selected = _selectedSosType == code;
                        return Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: InkWell(
                              onTap: _isSendingSos
                                  ? null
                                  : () => setModalState(() => _selectedSosType = code),
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
                                decoration: BoxDecoration(
                                  color: selected
                                      ? _emergencyRed.withValues(alpha: 0.12)
                                      : campusBg,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: selected ? _emergencyRed : campusBorder,
                                    width: selected ? 1.5 : 1,
                                  ),
                                ),
                                child: Column(
                                  children: [
                                    Icon(
                                      icon,
                                      size: 20,
                                      color: selected ? _emergencyRed : _textMuted,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      label,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.bold,
                                        color: selected ? _emergencyRed : _textDark,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 14),
                    Container(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: ElevatedButton.icon(
                        onPressed: _isSendingSos
                            ? null
                            : () async {
                                final typeToSend = _selectedSosType;
                                Navigator.pop(ctx);
                                await _sendSosAlert(typeToSend);
                              },
                        icon: _isSendingSos
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.notifications_active_rounded, size: 20),
                        label: Text(
                          t('إرسال نداء طوارئ فوري', 'Send Immediate SOS'),
                          style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _emergencyRed,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      constraints: const BoxConstraints(minHeight: 46),
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _openSafetyGuide();
                        },
                        icon: const Icon(Icons.health_and_safety_outlined, size: 20),
                        label: Text(
                          t('فتح صفحة الطوارئ وإرشادات السلامة', 'Open Emergency & Safety Guide'),
                          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _emergencyRed,
                          side: const BorderSide(color: Color(0xFFFECACA)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: Text(
                        t('إغلاق', 'Close'),
                        style: const TextStyle(color: _textMuted, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  void _confirmLogout() {
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: _isAr ? TextDirection.rtl : TextDirection.ltr,
        child: AlertDialog(
          scrollable: true,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(
            t('تسجيل الخروج', 'Logout'),
            style: const TextStyle(fontWeight: FontWeight.bold, color: _textDark),
          ),
          content: Text(
            t(
              'هل أنت متأكد أنك تريد تسجيل الخروج من النظام؟',
              'Are you sure you want to log out?',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(t('إلغاء', 'Cancel'), style: const TextStyle(color: _textMuted)),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(ctx);
                signOut();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: Text(t('خروج', 'Logout')),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final roleBadge = widget.userRole == 'student'
        ? t('طالب / موظف', 'Student / Employee')
        : widget.userRole == 'worker'
            ? t('الصيانة', 'Maintenance')
            : t('مشرف', 'Supervisor');
    final titles = [
      t('الرئيسية', 'Home'),
      t('بلاغاتي', 'My Reports'),
      t('الطوارئ', 'Emergency'),
      t('الملف الشخصي', 'Profile'),
    ];
    final subtitles = [
      '',
      t('قائمة البلاغات الخاصة بي', 'My submitted reports'),
      t('الإشعارات وإرشادات السلامة', 'Alerts and safety guidance'),
      t('بيانات الحساب والإعدادات', 'Account and settings'),
    ];
    return Directionality(
      textDirection: _isAr ? TextDirection.rtl : TextDirection.ltr,
      child: PopScope(
        canPop: _tabIndex == 0,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && _tabIndex != 0) _selectTab(0);
        },
        child: Scaffold(
          backgroundColor: campusBg,
          appBar: AppBar(
            backgroundColor: campusGreen,
            foregroundColor: Colors.white,
            centerTitle: true,
            elevation: 0,
            surfaceTintColor: Colors.transparent,
            automaticallyImplyLeading: false,
            titleSpacing: 0,
            toolbarHeight: (_tabIndex == 0 ? 60.0 : 105.0) +
                (MediaQuery.textScalerOf(context).scale(17) - 17).clamp(0.0, 40.0).toDouble() * 2,
            flexibleSpace: _tabIndex == 0 ? null : const CampusBackdrop(mirror: true),
            title: CampusHeaderTitle(
              bottomInset: _tabIndex == 0 ? 0 : 14,
              title: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    titles[_tabIndex],
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Colors.white),
                  ),
                  if (_tabIndex != 0) ...[
                    const SizedBox(height: 4),
                    Text(
                      subtitles[_tabIndex],
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 11.5),
                    ),
                  ],
                ],
              ),
              leftActions: [
                CampusNotificationBell(
                  receiverId: _studentId,
                  receiverRole: 'student',
                  label: t('الإشعارات', 'Notifications'),
                  onOpen: _openNotifications,
                ),
                IconButton(
                  tooltip: t('تحديث', 'Refresh'),
                  icon: const Icon(Icons.refresh_rounded),
                  onPressed: _isLoadingStats ? null : _loadReportsStats,
                ),
                IconButton(
                  tooltip: t('اللغة', 'Language'),
                  icon: const Icon(Icons.language),
                  onPressed: () => setState(() => _isAr = !_isAr),
                ),
              ],
            ),
          ),
          bottomNavigationBar: CampusRoleNavigation(
            role: CampusNavigationRole.student,
            index: _tabIndex,
            isArabic: _isAr,
            onSelected: _selectTab,
          ),
          body: IndexedStack(
            index: _tabIndex,
            children: [
              PrimaryScrollController.none(child: _buildHome(roleBadge)),
              PrimaryScrollController.none(
                child: MyReportsScreen(
                  embedded: true,
                  isArabic: _isAr,

                  snapshotLoading: _isLoadingStats,
                  snapshotError: _statsFailed
                      ? t('تحقق من الاتصال بالخادم.', 'Check your server connection.')
                      : null,
                  refreshSnapshot: _loadReportsStats,
                  onReportAgain: _reportAgain,
                ),
              ),
              PrimaryScrollController.none(
                child: SafetyGuideScreen(
                  embedded: true,
                  isArabic: _isAr,
                  onVoiceSos: _onSosPressed,
                  onAlertSent: _loadReportsStats,
                ),
              ),
              PrimaryScrollController.none(child: _buildProfile(roleBadge)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProfile(String roleBadge) {
    final available = _hasLoaded && !_statsFailed;
    final resolved = _reports.where((report) => _normalizeStatus(report) == 'resolved').length;
    String count(int n) => available ? '$n' : '—';
    return SafeArea(
      bottom: false,
      child: CampusRoleProfile(
        isArabic: _isAr,
        name: widget.userName,
        roleLabel: roleBadge,
        stats: [
          CampusProfileStat(t('بلاغاتي', 'Reports'), count(_totalCount), Icons.assignment_outlined, campusGreen),
          CampusProfileStat(t('قيد المعالجة', 'Active'), count(_inProgressCount), Icons.schedule_rounded, const Color(0xFFB96A0D)),
          CampusProfileStat(t('تم الحل', 'Resolved'), count(resolved), Icons.check_circle_outline, const Color(0xFF176B87)),
        ],
        fields: [
          CampusProfileField(
            t('الرقم الجامعي / الوظيفي', 'Account ID'),
            _studentId.isEmpty ? t('غير متوفر', 'Unavailable') : _studentId,
            Icons.badge_outlined,
          ),
          CampusProfileField(
            t('الجامعة', 'University'),
            t('جامعة البلقاء التطبيقية', 'Al-Balqa Applied University'),
            Icons.school_outlined,
          ),
          CampusProfileField(t('النظام', 'System'), 'Safe Campus', Icons.shield_outlined),
        ],
        onLanguage: () => setState(() => _isAr = !_isAr),
        onNotifications: _studentId.isEmpty ? null : _openNotifications,
        onLogout: _confirmLogout,
        onRefresh: _loadReportsStats,
      ),
    );
  }

  Widget _buildHome(String roleBadge) {
    final recentReports = _reports.take(3);
    final countAvailable = _hasLoaded && !_statsFailed;
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: _loadReportsStats,
        color: campusGreen,
        child: CampusPageScroll(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildWelcomeBanner(roleBadge),
                    const SizedBox(height: 10),
                    CampusAction(
                      label: t('الإبلاغ عن خطر جديد', 'Report a New Hazard'),
                      icon: Icons.add_circle_outline,
                      onPressed: _openCreateReport,
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: _buildStatCard(
                            count: countAvailable ? _formatTwoDigits(_totalCount) : '—',
                            label: t('بلاغاتي', 'My Reports'),
                            numberColor: campusGreen,
                            icon: Icons.layers_outlined,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _buildStatCard(
                            count: countAvailable ? _formatTwoDigits(_inProgressCount) : '—',
                            label: t('قيد المعالجة', 'In Progress'),
                            numberColor: const Color(0xFFB96A0D),
                            icon: Icons.pending_actions_rounded,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    RewardsCard(isArabic: _isAr),
                    const SizedBox(height: 15),
                    CampusSectionTitle(title: t('آخر التحديثات', 'Recent Updates'), color: campusDark),
                    const SizedBox(height: 9),
                    if (_isLoadingStats)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 8),
                        child: LinearProgressIndicator(
                          minHeight: 2,
                          color: campusGreen,
                          backgroundColor: campusBorder,
                        ),
                      ),
                    if (_statsFailed)
                      CampusCard(
                        child: TextButton(
                          onPressed: _loadReportsStats,
                          child: Text(
                            t('تعذّر تحديث البلاغات. إعادة المحاولة', 'Could not refresh reports. Retry'),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                    if (recentReports.isEmpty && !_statsFailed && !_isLoadingStats)
                      CampusCard(
                        child: Text(
                          t('لا توجد بلاغات مسجلة حالياً.', 'No reports yet.'),
                          style: const TextStyle(fontSize: 13, color: campusMuted),
                        ),
                      ),
                    for (final report in recentReports)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _reportCard(report),
                      ),
                    const SizedBox(height: 6),
                    CampusAction(
                      label: t('عرض كل بلاغاتي', 'View All My Reports'),
                      onPressed: _openMyReports,
                      outlined: true,
                    ),
                    const SizedBox(height: 9),
                    CampusAction(
                      label: t('الطوارئ وإرشادات السلامة', 'Emergency & Safety Guide'),
                      icon: Icons.health_and_safety_outlined,
                      onPressed: _openSafetyGuide,
                      color: _emergencyRed,
                      fillColor: const Color(0xFFFFEDEE),
                      outlined: true,
                    ),
                    const SizedBox(height: 12),
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(0, 8, 0, 12),
                        child: _buildSosButton(),
                      ),
                    ),
                    Center(
                      child: TextButton.icon(
                        onPressed: _confirmLogout,
                        icon: const Icon(Icons.logout_rounded, color: campusGreen, size: 20),
                        label: Text(
                          t('تسجيل الخروج من الحساب', 'Sign Out'),
                          style: const TextStyle(
                            color: campusGreen,
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                      ),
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

  Widget _buildWelcomeBanner(String roleBadge) => ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Stack(
          children: [
            const Positioned.fill(child: CampusBackdrop()),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 12),
                  Text(
                    t('سلامتك', 'Salamtak'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 29,
                      height: 1.15,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    t('نظام السلامة وإدارة المخاطر', 'Safety & Hazard Management'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const SizedBox(width: 24, child: Divider(color: Colors.white)),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          t('جامعة البلقاء التطبيقية', 'Al-Balqa Applied University'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      const SizedBox(width: 24, child: Divider(color: Colors.white)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0F8F3),
                      borderRadius: BorderRadius.circular(17),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: const BoxDecoration(color: campusGreen, shape: BoxShape.circle),
                          child: const Icon(Icons.person_rounded, color: Colors.white, size: 27),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                t('مرحباً،', 'Welcome,'),
                                style: const TextStyle(
                                  color: campusGreen,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                widget.userName,
                                style: const TextStyle(
                                  color: campusDark,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 16,
                                  height: 1.2,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          constraints: const BoxConstraints(maxWidth: 83),
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
                          decoration: BoxDecoration(
                            color: campusGreen,
                            borderRadius: BorderRadius.circular(22),
                          ),
                          child: Text(
                            roleBadge,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _buildStatCard({
    required String count,
    required String label,
    required Color numberColor,
    required IconData icon,
  }) {
    final warm = numberColor != campusGreen;
    return CampusCard(
      color: warm ? const Color(0xFFFFF9EE) : const Color(0xFFF1FAF4),
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(17),
        child: Stack(
          children: [
            Positioned.fill(
              child: CampusCorner(
                color: warm ? const Color(0xFFF5C66D) : const Color(0xFF86C39B),
              ),
            ),
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: _openMyReports,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                  child: Row(
                    children: [
                      Icon(icon, color: numberColor, size: 27),
                      const SizedBox(width: 8),
                      Container(width: 1, height: 36, color: numberColor.withValues(alpha: .19)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          children: [
                            Text(
                              count,
                              style: TextStyle(
                                fontSize: 24,
                                height: 1.12,
                                fontWeight: FontWeight.w900,
                                color: numberColor,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              label,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: campusMuted,
                              ),
                            ),
                          ],
                        ),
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

  Widget _reportCard(Map report) {
    final Map loc = report['location'] is Map ? report['location'] : const {};
    final Map cat = report['category'] is Map ? report['category'] : const {};
    final title = (report['ProblemDescription'] ??
            report['problemDescription'] ??
            cat['CategoryName'] ??
            t('بلاغ سلامة', 'Hazard Report'))
        .toString();
    final location = [
      loc['BuildingName'] ?? loc['buildingName'],
      loc['FloorLevel'] ?? loc['floorLevel'],
      loc['RoomOrDetails'] ?? loc['roomOrDetails'],
    ].where((e) => e != null && e.toString().trim().isNotEmpty).join(' • ');
    final status = _normalizeStatus(report);
    final resolved = status == 'resolved';
    final tone = resolved
        ? const Color(0xFF187647)
        : status == 'rejected'
            ? const Color(0xFFB82530)
            : const Color(0xFFB96A0D);
    final soft = resolved
        ? const Color(0xFFE5F5E9)
        : status == 'rejected'
            ? const Color(0xFFFFEDEE)
            : const Color(0xFFFFF0CF);
    return CampusCard(
      padding: const EdgeInsets.all(11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(12)),
            child: Icon(
              resolved ? Icons.check_circle_outline : Icons.warning_amber_rounded,
              color: tone,
              size: 23,
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: campusDark,
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  location.isEmpty ? t('الموقع الجامعي', 'Campus Location') : location,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: campusMuted, fontSize: 12, height: 1.35),
                ),
              ],
            ),
          ),
          const SizedBox(width: 7),
          Container(
            constraints: const BoxConstraints(maxWidth: 83),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(9)),
            child: Text(
              ReportItem.displayStatus(
                (report['CurrentStatus'] ?? report['currentStatus'] ?? report['status'] ?? 'pending')
                    .toString(),
                _isAr,
              ),
              textAlign: TextAlign.center,
              style: TextStyle(color: tone, fontSize: 10.5, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSosButton() => ScaleTransition(
        scale: _pulseAnimation,
        child: Container(
          width: 164,
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: const Color(0xFFFFDCDC),
            borderRadius: BorderRadius.circular(40),
            border: Border.all(color: const Color(0xFFF8B9BC), width: 3),
          ),
          child: CampusAction(
            label: 'SOS',
            icon: Icons.notifications_active_outlined,
            color: const Color(0xFFD31125),
            radius: 32,
            onPressed: _onSosPressed,
          ),
        ),
      );
}

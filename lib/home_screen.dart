import 'package:flutter/material.dart';

import 'services/session.dart';
import 'services/api_service.dart';
import 'hazard_categories_screen.dart';
import 'my_reports_screen.dart';
import 'safety_guide_screen.dart';

class StudentHomeScreen extends StatefulWidget {
  final String userName;
  final String userRole;
  final bool isArabic;

  const StudentHomeScreen({
    super.key,
    required this.userName,
    this.userRole = 'student',
    this.isArabic = true,
  });

  @override
  State<StudentHomeScreen> createState() => _StudentHomeScreenState();
}

class _StudentHomeScreenState extends State<StudentHomeScreen>
    with SingleTickerProviderStateMixin {
  static const Color _primaryGreen = Color(0xFF1A5D3A);
  static const Color _secondaryGreen = Color(0xFF25754B);
  static const Color _backgroundLight = Color(0xFFF4F7F5);
  static const Color _surfaceSoft = Color(0xFFF7FAF8);
  static const Color _textDark = Color(0xFF1A2E22);
  static const Color _textMuted = Color(0xFF6B7C72);
  static const Color _borderColor = Color(0xFFE6EEE9);
  static const Color _goldAccent = Color(0xFFD4AF37);
  static const Color _goldSoftText = Color(0xFFFFE082);
  static const Color _emergencyRed = Color(0xFFDC2626);
  static const Color _emergencyDark = Color(0xFFB91C1C);

  late bool _isAr;
  late final AnimationController _pulseController;
  late final Animation<double> _pulseAnimation;

  bool _isLoadingStats = false;
  List _reports = [];

  @override
  void initState() {
    super.initState();
    _isAr = widget.isArabic;

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);

    _pulseAnimation = Tween(begin: 0.96, end: 1.06).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    _loadReportsStats();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  String t(String ar, String en) => _isAr ? ar : en;

  Future<void> _loadReportsStats() async {
    if (!mounted) return;
    setState(() => _isLoadingStats = true);

    try {
      final parsed = await ApiService.getReports();
      if (!mounted) return;
      setState(() {
        _reports = parsed;
        _isLoadingStats = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoadingStats = false);
    }
  }

  String _normalizeStatus(Map report) {
    final raw =
        (report['CurrentStatus'] ??
                report['currentStatus'] ??
                report['status'] ??
                'pending')
            .toString()
            .toLowerCase();

    if (raw == 'closed' ||
        raw == 'rejected' ||
        raw.contains('resolv') ||
        raw.contains('complet') ||
        raw.contains('حل')) {
      return 'resolved';
    }
    if (raw.contains('progress') ||
        raw.contains('assign') ||
        raw.contains('معالج')) {
      return 'in_progress';
    }
    return 'pending';
  }

  int get _totalCount => _reports.length;

  int get _inProgressCount {
    int count = 0;
    for (final r in _reports) {
      if (r is Map) {
        final s = _normalizeStatus(r);
        if (s == 'in_progress' || s == 'pending') {
          count++;
        }
      }
    }
    return count;
  }

  String _formatTwoDigits(int n) => n.toString().padLeft(2, '0');

  Future<void> _openCreateReport() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => HazardCategoriesScreen(isArabic: _isAr),
      ),
    );
    await _loadReportsStats();
  }

  Future<void> _openMyReports() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => MyReportsScreen(isArabic: _isAr)),
    );
    await _loadReportsStats();
  }

  void _openSafetyGuide() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => SafetyGuideScreen(isArabic: _isAr),
      ),
    );
  }

  void _showEmergencySheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Directionality(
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
                      color: _borderColor,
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
                const SizedBox(height: 16),
                Container(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _openSafetyGuide();
                    },
                    icon: const Icon(
                      Icons.health_and_safety_outlined,
                      size: 20,
                    ),
                    label: Text(
                      t(
                        'فتح صفحة الطوارئ وإرشادات السلامة',
                        'Open Emergency & Safety Guide',
                      ),
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _emergencyRed,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(
                    t('إغلاق', 'Close'),
                    style: const TextStyle(
                      color: _textMuted,
                      fontWeight: FontWeight.w600,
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

  void _confirmLogout() {
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: _isAr ? TextDirection.rtl : TextDirection.ltr,
        child: AlertDialog(
          scrollable: true,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Text(
            t('تسجيل الخروج', 'Logout'),
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              color: _textDark,
            ),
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
              child: Text(
                t('إلغاء', 'Cancel'),
                style: const TextStyle(color: _textMuted),
              ),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(ctx);
                signOut();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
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
    final String roleBadge = widget.userRole == 'student'
        ? t('بوابة الطالب', 'Student Portal')
        : widget.userRole == 'worker'
        ? t('فريق الصيانة', 'Maintenance Team')
        : t('مشرف السلامة', 'Safety Supervisor');

    final recentReports = _reports.take(3).toList();

    return Directionality(
      textDirection: _isAr ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: _backgroundLight,
        appBar: AppBar(
          backgroundColor: _primaryGreen,
          elevation: 0,
          centerTitle: true,
          leading: IconButton(
            icon: const Icon(Icons.language, color: Colors.white),
            onPressed: () => setState(() => _isAr = !_isAr),
          ),
          title: Text(
            t('الرئيسية', 'Home'),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh_rounded, color: Colors.white),
              onPressed: _loadReportsStats,
            ),
            IconButton(
              icon: const Icon(Icons.logout_rounded, color: Colors.white),
              onPressed: _confirmLogout,
            ),
          ],
        ),
        floatingActionButtonLocation: _isAr
            ? FloatingActionButtonLocation.startFloat
            : FloatingActionButtonLocation.endFloat,
        floatingActionButton: _buildEmergencyCornerButton(),
        body: SafeArea(
          child: RefreshIndicator(
            onRefresh: _loadReportsStats,
            color: _primaryGreen,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 96),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildWelcomeBanner(roleBadge),
                  const SizedBox(height: 18),
                  Container(
                    constraints: const BoxConstraints(minHeight: 52),
                    child: ElevatedButton.icon(
                      onPressed: _openCreateReport,
                      icon: const Icon(Icons.add_circle_outline, size: 22),
                      label: Text(
                        t('الإبلاغ عن خطر جديد', 'Report a New Hazard'),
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
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: _openMyReports,
                          child: _buildStatCard(
                            count: _isLoadingStats
                                ? '...'
                                : _formatTwoDigits(_totalCount),
                            label: t('بلاغاتي', 'My Reports'),
                            numberColor: _primaryGreen,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: GestureDetector(
                          onTap: _openMyReports,
                          child: _buildStatCard(
                            count: _isLoadingStats
                                ? '...'
                                : _formatTwoDigits(_inProgressCount),
                            label: t('قيد المعالجة', 'In Progress'),
                            numberColor: const Color(0xFFD97706),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  Text(
                    t('آخر التحديثات', 'Recent Updates'),
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.bold,
                      color: _textDark,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (recentReports.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: _borderColor),
                      ),
                      child: Text(
                        _isLoadingStats
                            ? t('جاري تحميل التحديثات...', 'Loading updates...')
                            : t(
                                'لا توجد بلاغات مسجلة حالياً.',
                                'No reports yet.',
                              ),
                        style: const TextStyle(fontSize: 13, color: _textMuted),
                      ),
                    )
                  else
                    ...recentReports.map((report) {
                      final Map reportMap = report is Map ? report : const {};
                      final Map loc = reportMap['location'] is Map
                          ? reportMap['location']
                          : const {};
                      final Map cat = reportMap['category'] is Map
                          ? reportMap['category']
                          : const {};

                      final title =
                          (reportMap['ProblemDescription'] ??
                                  reportMap['problemDescription'] ??
                                  cat['CategoryName'] ??
                                  t('بلاغ سلامة', 'Hazard Report'))
                              .toString();

                      final locationParts =
                          [
                                loc['BuildingName'] ?? loc['buildingName'],
                                loc['FloorLevel'] ?? loc['floorLevel'],
                                loc['RoomOrDetails'] ?? loc['roomOrDetails'],
                              ]
                              .where(
                                (e) =>
                                    e != null && e.toString().trim().isNotEmpty,
                              )
                              .toList();
                      final locationText = locationParts.join(' • ');

                      final status = _normalizeStatus(reportMap);
                      final isResolved = status == 'resolved';

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _buildUpdateCard(
                          title: title,
                          location: locationText.isEmpty
                              ? t('الموقع الجامعي', 'Campus Location')
                              : locationText,
                          status: isResolved
                              ? t('تم الإصلاح', 'Resolved')
                              : t('قيد المعالجة', 'In Progress'),
                          statusBgColor: isResolved
                              ? const Color(0xFFDCFCE7)
                              : const Color(0xFFFEF3C7),
                          statusTextColor: isResolved
                              ? const Color(0xFF15803D)
                              : const Color(0xFFB45309),
                          icon: isResolved
                              ? Icons.check_circle_outline
                              : Icons.report_problem_outlined,
                          iconColor: isResolved
                              ? const Color(0xFF15803D)
                              : const Color(0xFFD97706),
                        ),
                      );
                    }),
                  const SizedBox(height: 12),
                  Container(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: OutlinedButton(
                      onPressed: _openMyReports,
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: _primaryGreen,
                        side: const BorderSide(
                          color: _primaryGreen,
                          width: 1.2,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        t('عرض كل بلاغاتي', 'View All My Reports'),
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: ElevatedButton.icon(
                      onPressed: _openSafetyGuide,
                      icon: const Icon(
                        Icons.health_and_safety_outlined,
                        size: 20,
                      ),
                      label: Text(
                        t(
                          'الطوارئ وإرشادات السلامة',
                          'Emergency & Safety Guide',
                        ),
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFFEF2F2),
                        foregroundColor: _emergencyRed,
                        elevation: 0,
                        side: const BorderSide(color: Color(0xFFFECACA)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Center(
                    child: TextButton.icon(
                      onPressed: _confirmLogout,
                      icon: const Icon(
                        Icons.logout,
                        color: Colors.redAccent,
                        size: 19,
                      ),
                      label: Text(
                        t('تسجيل الخروج من الحساب', 'Sign Out'),
                        style: const TextStyle(
                          color: Colors.redAccent,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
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
    );
  }

  Widget _buildEmergencyCornerButton() {
    return ScaleTransition(
      scale: _pulseAnimation,
      child: Container(
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: _emergencyRed.withValues(alpha: 0.16),
          shape: BoxShape.circle,
        ),
        child: FloatingActionButton(
          onPressed: _showEmergencySheet,
          backgroundColor: _emergencyRed,
          foregroundColor: Colors.white,
          elevation: 6,
          shape: const CircleBorder(
            side: BorderSide(color: _emergencyDark, width: 1.5),
          ),
          tooltip: t('طوارئ SOS', 'Emergency SOS'),
          child: const Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.sos_rounded, size: 22),
              Text(
                'SOS',
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.6,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWelcomeBanner(String roleBadge) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [_primaryGreen, _secondaryGreen],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Text('👋', style: TextStyle(fontSize: 24)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: _goldAccent.withValues(alpha: 0.24),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    roleBadge,
                    style: const TextStyle(
                      color: _goldSoftText,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  t(
                    'مرحباً، ${widget.userName}',
                    'Welcome, ${widget.userName}',
                  ),
                  style: const TextStyle(
                    fontSize: 18.5,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard({
    required String count,
    required String label,
    required Color numberColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _borderColor),
      ),
      child: Column(
        children: [
          Text(
            count,
            style: TextStyle(
              fontSize: 25,
              fontWeight: FontWeight.bold,
              color: numberColor,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              color: _textMuted,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUpdateCard({
    required String title,
    required String location,
    required String status,
    required Color statusBgColor,
    required Color statusTextColor,
    required IconData icon,
    required Color iconColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _borderColor),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: _surfaceSoft,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: iconColor, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.bold,
                    color: _textDark,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  location,
                  style: const TextStyle(fontSize: 12, color: _textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: statusBgColor,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                status,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: statusTextColor,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

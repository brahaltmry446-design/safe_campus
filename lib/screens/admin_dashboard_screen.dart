
import 'package:flutter/material.dart';

import '../services/session.dart';
import 'admin_students_screen.dart';
import 'admin_management_screen.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({
    super.key,
    required this.isArabic,
  });

  final bool isArabic;

  @override
  State<AdminDashboardScreen> createState() =>
      _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic> _counts = {};
  String? _adminLevel;

  String t(String ar, String en) =>
      widget.isArabic ? ar : en;

  @override
  void initState() {
    super.initState();
    _loadOverview();
  }

  Future<void> _loadOverview() async {
    if (!canAccessAdminDashboard) {
      setState(() {
        _loading = false;
        _error = t(
          'ليس لديك صلاحية الوصول إلى لوحة الإدارة.',
          'You are not authorized to access this dashboard.',
        );
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final response = await api.request(
        'GET',
        '/admin/overview',
      );

      if (response is! Map ||
          response['counts'] is! Map) {
        throw Exception('Invalid dashboard response');
      }

      if (!mounted) return;

      setState(() {
        _counts = Map<String, dynamic>.from(
          response['counts'] as Map,
        );

        final admin = response['currentAdmin'];
        _adminLevel = admin is Map
            ? admin['adminLevel']?.toString()
            : null;

        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Widget _countCard({
    required IconData icon,
    required String title,
    required String key,
  }) {
    final value = _counts[key] ?? 0;

    return Card(
      elevation: 2,
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            Icon(
              icon,
              size: 32,
              color: const Color(0xFF16845B),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment:
                    CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14,
                      color: Colors.black54,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    value.toString(),
                    style: const TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: widget.isArabic
          ? TextDirection.rtl
          : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: const Color(0xFFF4F7F6),
        appBar: AppBar(
          title: Text(t('لوحة الإدارة', 'Admin Dashboard')),
          backgroundColor: const Color(0xFF126B4B),
          foregroundColor: Colors.white,
          actions: [
            IconButton(
              onPressed: _loading ? null : _loadOverview,
              icon: const Icon(Icons.refresh_rounded),
              tooltip: t('تحديث', 'Refresh'),
            ),
          ],
        ),
        body: _loading
            ? const Center(
                child: CircularProgressIndicator(),
              )
            : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.error_outline,
                            size: 48,
                            color: Colors.red,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _error!,
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 16),
                          ElevatedButton(
                            onPressed: _loadOverview,
                            child: Text(
                              t('إعادة المحاولة', 'Retry'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: _loadOverview,
                    child: ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        Text(
                          t(
                            'مرحبًا بك في لوحة الإدارة',
                            'Welcome to the Admin Dashboard',
                          ),
                          style: const TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '${t('مستوى الصلاحية', 'Access level')}: '
                          '${_adminLevel ?? '—'}',
                          style: const TextStyle(
                            color: Colors.black54,
                          ),
                        ),
                        const SizedBox(height: 20),
                        _countCard(
                          icon: Icons.school_rounded,
                          title: t('الطلاب', 'Students'),
                          key: 'students',
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => AdminStudentsScreen(
                                    isArabic: widget.isArabic,
                                  ),
                                ),
                              );
                            },
                            icon: const Icon(Icons.manage_accounts),
                            label: Text(t('إدارة الطلاب', 'Manage Students')),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF126B4B),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                            ),
                          ),
                        ),
                        _countCard(
                          icon: Icons.supervisor_account_rounded,
                          title: t('المشرفون', 'Supervisors'),
                          key: 'supervisors',
                        ),
                        _countCard(
                          icon: Icons.engineering_rounded,
                          title: t('الفنيون', 'Technicians'),
                          key: 'technicians',
                        ),
                        _countCard(
                          icon: Icons.location_on_rounded,
                          title: t('المواقع', 'Locations'),
                          key: 'locations',
                        ),
                        const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              onPressed: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => AdminManagementScreen(
                                      isArabic: widget.isArabic,
                                    ),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.settings),
                              label: Text(
                                t(
                                  'إدارة المشرفين والفنيين والمواقع',
                                  'Manage Supervisors, Technicians & Locations',
                                ),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF126B4B),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 14),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
      ),
    );
  }
}

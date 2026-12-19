import 'dart:async';
import 'package:flutter/material.dart';

import 'home_screen.dart';
import 'staff_dashboard_screen.dart';
import 'supervisor_dashboard_screen.dart';
import 'services/api_service.dart';

final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
  };

  runZonedGuarded(
        () => runApp(const SafeCampusPrototypeApp()),
        (error, stackTrace) {
      debugPrint('Uncaught error: $error');
    },
  );
}

class SafeCampusPrototypeApp extends StatefulWidget {
  const SafeCampusPrototypeApp({super.key});

  @override
  State<SafeCampusPrototypeApp> createState() => _SafeCampusPrototypeAppState();
}

class _SafeCampusPrototypeAppState extends State<SafeCampusPrototypeApp> {
  bool _isArabic = true;

  void _toggleLanguage() {
    setState(() {
      _isArabic = !_isArabic;
    });
  }

  Future<void> _logoutToLogin() async {
    await ApiService.logout();
    final nav = appNavigatorKey.currentState;
    if (nav == null) return;
    nav.pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => EnhancedLoginScreen(
          isArabic: _isArabic,
          onToggleLanguage: _toggleLanguage,
        ),
      ),
          (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: appNavigatorKey,
      title: 'Safe Campus - BAU',
      debugShowCheckedModeBanner: false,
      builder: (context, child) {
        return Directionality(
          textDirection: _isArabic ? TextDirection.rtl : TextDirection.ltr,
          child: child ?? const SizedBox.shrink(),
        );
      },
      theme: ThemeData(
        primaryColor: const Color(0xFF135233),
        scaffoldBackgroundColor: const Color(0xFFF4F7F5),
        fontFamily: 'Arial',
      ),
      home: SplashScreen(
        isArabic: _isArabic,
        onToggleLanguage: _toggleLanguage,
        onLogout: _logoutToLogin,
      ),
    );
  }
}

class SplashScreen extends StatefulWidget {
  final bool isArabic;
  final VoidCallback onToggleLanguage;
  final Future<void> Function() onLogout;

  const SplashScreen({
    super.key,
    required this.isArabic,
    required this.onToggleLanguage,
    required this.onLogout,
  });

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  static const Color _bgDark = Color(0xFF0E171D);
  static const Color _goldAccent = Color(0xFFD4AF37);

  late final AnimationController _controller;
  late final Animation<double> _fadeAnim;
  late final Animation<double> _scaleAnim;
  Timer? _timer;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );

    _fadeAnim = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOut,
    );

    _scaleAnim = Tween<double>(begin: 0.88, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Curves.easeOutCubic,
      ),
    );

    _controller.forward();

    _timer = Timer(const Duration(milliseconds: 2000), () {
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        PageRouteBuilder(
          transitionDuration: const Duration(milliseconds: 450),
          pageBuilder: (_, __, ___) => EnhancedLoginScreen(
            isArabic: widget.isArabic,
            onToggleLanguage: widget.onToggleLanguage,
            onLogout: widget.onLogout,
          ),
          transitionsBuilder: (_, animation, __, child) {
            return FadeTransition(opacity: animation, child: child);
          },
        ),
      );
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgDark,
      body: Center(
        child: FadeTransition(
          opacity: _fadeAnim,
          child: ScaleTransition(
            scale: _scaleAnim,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 112,
                  height: 112,
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF3EFE6),
                    shape: BoxShape.circle,
                    border: Border.all(color: _goldAccent, width: 2.5),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF287D50).withValues(alpha: 0.35),
                        blurRadius: 24,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: ClipOval(
                    child: Image.asset(
                      'assets/images/project_logo.jpeg',
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const Icon(
                        Icons.security_rounded,
                        size: 48,
                        color: Color(0xFF1A5D3A),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  'Safe Campus',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  widget.isArabic
                      ? 'نظام السلامة وإدارة المخاطر الجامعية'
                      : 'Campus Safety & Hazard Management',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.78),
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 22),
                const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    valueColor: AlwaysStoppedAnimation<Color>(_goldAccent),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class EnhancedLoginScreen extends StatefulWidget {
  final bool isArabic;
  final VoidCallback onToggleLanguage;
  final Future<void> Function()? onLogout;

  const EnhancedLoginScreen({
    super.key,
    required this.isArabic,
    required this.onToggleLanguage,
    this.onLogout,
  });

  @override
  State<EnhancedLoginScreen> createState() => _EnhancedLoginScreenState();
}

class _EnhancedLoginScreenState extends State<EnhancedLoginScreen> {
  static const Color _darkGreen = Color(0xFF0E4228);
  static const Color _primaryGreen = Color(0xFF1A5D3A);
  static const Color _secondaryGreen = Color(0xFF287D50);
  static const Color _goldAccent = Color(0xFFD4AF37);
  static const Color _textDark = Color(0xFF1A2E22);
  static const Color _textMuted = Color(0xFF6B7C72);
  static const Color _hintColor = Color(0xFFA3B0A8);
  static const Color _fieldFill = Color(0xFFF8FAF9);
  static const Color _fieldBorder = Color(0xFFDDE5E0);

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _idController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  bool _obscurePassword = true;
  bool _isLoading = false;
  late bool _isAr;
  int _selectedRole = 0; // 0: طالب, 1: صيانة, 2: مشرف

  @override
  void initState() {
    super.initState();
    _isAr = widget.isArabic;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _idController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _switchLang() {
    setState(() {
      _isAr = !_isAr;
    });
    widget.onToggleLanguage();
  }

  String t(String ar, String en) => _isAr ? ar : en;

  String _roleApiValue() {
    if (_selectedRole == 0) return 'student';
    if (_selectedRole == 1) return 'technician';
    return 'supervisor';
  }

  Future<void> _logoutToLogin() async {
    if (widget.onLogout != null) {
      await widget.onLogout!();
      return;
    }
    await ApiService.logout();
    final nav = appNavigatorKey.currentState;
    if (nav == null) return;
    nav.pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => EnhancedLoginScreen(
          isArabic: _isAr,
          onToggleLanguage: widget.onToggleLanguage,
        ),
      ),
          (route) => false,
    );
  }

  Future<void> _handleLogin() async {
    final String enteredName = _nameController.text.trim();
    final String enteredId = _idController.text.trim();
    final String enteredPassword = _passwordController.text;

    if (enteredId.isEmpty || enteredPassword.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            t(
              'الرجاء إدخال الرقم الجامعي / الوظيفي وكلمة المرور',
              'Please enter your ID and password',
            ),
          ),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      final response = await ApiService.login(
        identifier: enteredId,
        password: enteredPassword,
        role: _roleApiValue(),
      );

      if (!mounted) return;

      final Map<String, dynamic>? user =
      response is Map && response['user'] is Map
          ? Map<String, dynamic>.from(response['user'] as Map)
          : null;

      final String resolvedName = enteredName.isNotEmpty
          ? enteredName
          : (user?['fullName']?.toString() ??
          user?['FullName']?.toString() ??
          enteredId);

      final String resolvedEmployeeId = (user?['employeeId'] ??
          user?['EmployeeID'] ??
          user?['id'] ??
          enteredId)
          .toString();

      final rawRole = response is Map
          ? (response['role'] ?? user?['role'] ?? user?['Role'])
          : null;
      final String resolvedRole =
      rawRole != null ? rawRole.toString().toLowerCase() : _roleApiValue();

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) {
            if (resolvedRole == 'student') {
              return StudentHomeScreen(
                userName: resolvedName,
                userRole: 'student',
                isArabic: _isAr,
              );
            } else if (resolvedRole == 'technician' || resolvedRole == 'worker') {
              return StaffDashboardScreen(
                userName: resolvedName,
                userRole: 'worker',
                employeeId: resolvedEmployeeId,
                isArabic: _isAr,
              );
            } else {
              return SupervisorDashboardScreen(
                userName: resolvedName,
                supervisorId: resolvedEmployeeId,
                isArabic: _isAr,
                onLogout: () => unawaited(_logoutToLogin()),
              );
            }
          },
        ),
      );
    } catch (e) {
      if (!mounted) return;
      final String errorText = e.toString().replaceFirst('Exception: ', '');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            errorText.isNotEmpty
                ? errorText
                : t('فشل تسجيل الدخول', 'Login failed'),
          ),
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final String idLabel = _selectedRole == 0
        ? t('الرقم الجامعي', 'Student ID')
        : t('الرقم الوظيفي / اسم المستخدم', 'Employee ID / Username');

    return Scaffold(
      body: Stack(
        children: [
          Container(
            height: 280,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [_darkGreen, _primaryGreen, _secondaryGreen],
              ),
              borderRadius: BorderRadius.only(
                bottomLeft: Radius.circular(36),
                bottomRight: Radius.circular(36),
              ),
            ),
          ),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Column(
                children: [
                  _buildTopBar(),
                  const SizedBox(height: 16),
                  _buildUniversityHeader(),
                  const SizedBox(height: 20),
                  _buildLoginCard(idLabel),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopBar() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            children: [
              const Icon(Icons.verified_user, color: _goldAccent, size: 16),
              const SizedBox(width: 6),
              Text(
                t('البوابة الموحدة', 'Unified Portal'),
                style: const TextStyle(color: Colors.white, fontSize: 12),
              ),
            ],
          ),
        ),
        InkWell(
          onTap: _isLoading ? null : _switchLang,
          borderRadius: BorderRadius.circular(20),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                const Icon(Icons.language, color: _primaryGreen, size: 18),
                const SizedBox(width: 6),
                Text(
                  _isAr ? 'English' : 'عربي',
                  style: const TextStyle(
                    color: _primaryGreen,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildUniversityHeader() {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            border: Border.all(color: _goldAccent, width: 2.5),
          ),
          child:
          const Icon(Icons.account_balance, size: 38, color: _primaryGreen),
        ),
        const SizedBox(height: 8),
        Text(
          t('جامعة البلقاء التطبيقية', 'Al-Balqa Applied University'),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          t(
            'نظام السلامة وإدارة المخاطر (Safe Campus)',
            'University Safety & Hazard System',
          ),
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.85),
            fontSize: 12,
          ),
        ),
      ],
    );
  }

  Widget _buildLoginCard(String idLabel) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: _primaryGreen.withValues(alpha: 0.08),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: const Color(0xFFF0F4F2),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                _buildRoleTab(0, t('طالب', 'Student'), Icons.school_outlined),
                _buildRoleTab(
                    1, t('الصيانة', 'Worker'), Icons.engineering_outlined),
                _buildRoleTab(
                  2,
                  t('مشرف', 'Supervisor'),
                  Icons.admin_panel_settings_outlined,
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text(
            t('الاسم الكامل (اختياري)', 'Full Name (Optional)'),
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: _textDark,
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _nameController,
            enabled: !_isLoading,
            textInputAction: TextInputAction.next,
            decoration: _inputDecoration(
              hintText: t('أدخل اسمك الكامل', 'Enter your full name'),
              prefixIcon: Icons.person_outline,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            idLabel,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: _textDark,
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _idController,
            enabled: !_isLoading,
            keyboardType: TextInputType.text,
            textInputAction: TextInputAction.next,
            decoration: _inputDecoration(
              hintText: _selectedRole == 0 ? '3230100000' : '10452',
              prefixIcon: Icons.badge_outlined,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            t('كلمة المرور', 'Password'),
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: _textDark,
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _passwordController,
            enabled: !_isLoading,
            obscureText: _obscurePassword,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _isLoading ? null : _handleLogin(),
            decoration: _inputDecoration(
              hintText: '••••••••',
              prefixIcon: Icons.lock_outline,
              suffixIcon: IconButton(
                icon: Icon(
                  _obscurePassword
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  color: _textMuted,
                  size: 20,
                ),
                onPressed: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
              ),
            ),
          ),
          const SizedBox(height: 22),
          SizedBox(
            height: 50,
            child: ElevatedButton.icon(
              onPressed: _isLoading ? null : _handleLogin,
              icon: _isLoading
                  ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
                  : const Icon(Icons.login_rounded),
              label: Text(
                _isLoading
                    ? t('جاري التحقق...', 'Signing in...')
                    : t('تسجيل الدخول', 'Login'),
                style:
                const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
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
        ],
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String hintText,
    required IconData prefixIcon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: const TextStyle(color: _hintColor, fontSize: 13),
      prefixIcon: Icon(prefixIcon, color: _primaryGreen),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: _fieldFill,
      contentPadding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _fieldBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _primaryGreen, width: 1.5),
      ),
    );
  }

  Widget _buildRoleTab(int index, String label, IconData icon) {
    final bool isSelected = _selectedRole == index;
    return Expanded(
      child: GestureDetector(
        onTap: _isLoading ? null : () => setState(() => _selectedRole = index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? _primaryGreen : Colors.transparent,
            borderRadius: BorderRadius.circular(11),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: isSelected ? Colors.white : const Color(0xFF5C6E63),
              ),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                  color: isSelected ? Colors.white : const Color(0xFF5C6E63),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
import 'package:flutter/material.dart';

import 'home_screen.dart';
import 'staff_dashboard_screen.dart';
import 'supervisor_dashboard_screen.dart';
import 'services/campus_client.dart';
import 'services/session.dart';
import 'screens/salamtak_login_screen.dart';
import 'widgets/salamtak_motion.dart';

export 'screens/salamtak_login_screen.dart' show EnhancedLoginScreen;

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SafeCampusPrototypeApp());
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

  bool _restoring = true;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      await api.restoreSession();
    } catch (_) {
      sessionWarning.value =
          'تعذّر التحقق من الجلسة. تأكّد من الاتصال وسجّل الدخول.';
    }
    if (mounted) setState(() => _restoring = false);
  }

  Widget _home(CampusUser? user) {
    if (_restoring) return const Scaffold(); // بدون شاشة انتظار
    if (user == null) {
      return EnhancedLoginScreen(
        isArabic: _isArabic,
        onToggleLanguage: _toggleLanguage,
      );
    }
    return SalamtakScreenEntrance(
      child: switch (user.role) {
        CampusRole.student => StudentHomeScreen(
          userName: user.name,
          userRole: 'student',
          isArabic: _isArabic,
        ),
        CampusRole.technician => StaffDashboardScreen(
          userName: user.name,
          userRole: 'worker',
          employeeId: user.id,
          isArabic: _isArabic,
        ),
        CampusRole.supervisor => SupervisorDashboardScreen(
          supervisorId: user.id,
          userName: user.name,
          isArabic: _isArabic,
        ),
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<CampusUser?>(
      valueListenable: currentUser,
      builder: (context, user, _) => MaterialApp(
        // عند الخروج أو انتهاء الجلسة نتخلص من مسارات الحساب السابق.
        key: ObjectKey(user),
        title: 'Safe Campus - BAU',
        debugShowCheckedModeBanner: false,
        builder: (context, child) => Directionality(
          textDirection: _isArabic ? TextDirection.rtl : TextDirection.ltr,
          child: child!,
        ),
        theme: ThemeData(
          primaryColor: const Color(0xFF135233),
          scaffoldBackgroundColor: const Color(0xFFF4F7F5),
          fontFamily: 'Arial',
          pageTransitionsTheme: const PageTransitionsTheme(
            builders: {
              TargetPlatform.android: SalamtakPageTransitionsBuilder(),
              TargetPlatform.fuchsia: SalamtakPageTransitionsBuilder(),
              TargetPlatform.iOS: SalamtakPageTransitionsBuilder(),
              TargetPlatform.macOS: SalamtakPageTransitionsBuilder(),
              TargetPlatform.linux: SalamtakPageTransitionsBuilder(),
              TargetPlatform.windows: SalamtakPageTransitionsBuilder(),
            },
          ),
        ),
        home: _home(user),
      ),
    );
  }
}

class SplashScreen extends StatefulWidget {
  final bool isArabic;
  const SplashScreen({super.key, required this.isArabic});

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

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );

    _fadeAnim = CurvedAnimation(parent: _controller, curve: Curves.easeOut);

    _scaleAnim = Tween<double>(
      begin: 0.88,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _controller.value = 1;
    } else if (_controller.value == 0 && !_controller.isAnimating) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgDark,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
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
                          color: const Color(0xFF287D50)
                              .withValues(alpha: 0.35),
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
      ),
    );
  }
}

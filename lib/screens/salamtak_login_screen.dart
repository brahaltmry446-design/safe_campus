import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/campus_client.dart';
import '../services/session.dart';
import '../widgets/salamtak_motion.dart';
import '../widgets/campus_design.dart';

const _forest = Color(0xFF074D34);
const _dark = Color(0xFF17352A);
const _green = Color(0xFF17683F);
const _gold = Color(0xFFEAC84F);
const _muted = Color(0xFF6D8076);
const _mint = Color(0xFFEEF5F1);
const _fieldFill = Color(0xFFF1F5F3);

/// Unified portal. Network calls and role identifiers match the existing app.
class EnhancedLoginScreen extends StatefulWidget {
  final bool isArabic;
  final VoidCallback onToggleLanguage;

  const EnhancedLoginScreen({
    super.key,
    required this.isArabic,
    required this.onToggleLanguage,
  });

  @override
  State<EnhancedLoginScreen> createState() => _EnhancedLoginScreenState();
}

class _EnhancedLoginScreenState extends State<EnhancedLoginScreen>
    with SingleTickerProviderStateMixin {
  final _idController = TextEditingController();
  final _passwordController = TextEditingController();
  final _passwordFocus = FocusNode();
  bool _obscurePassword = true;
  bool _isLoading = false;
  int _selectedRole = 0;

  late final AnimationController _entrance;
  late final Animation<double> _headerOpacity;
  late final Animation<double> _cardOpacity;
  late final Animation<Offset> _cardOffset;
  bool _started = false;

  bool get _isAr => widget.isArabic;
  String t(String ar, String en) => _isAr ? ar : en;

  @override
  void initState() {
    super.initState();
    _entrance = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
    );
    _headerOpacity = _entrance.drive(
      CurveTween(curve: const Interval(0, .75, curve: Curves.easeOut)),
    );
    final card = _entrance.drive(
      CurveTween(curve: const Interval(.12, 1, curve: Curves.easeOutCubic)),
    );
    _cardOpacity = card;
    _cardOffset = card.drive(
      Tween<Offset>(begin: const Offset(0, .035), end: Offset.zero),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _entrance.value = 1;
      _started = true;
    } else if (!_started) {
      _started = true;
      _entrance.forward();
    }
  }

  @override
  void dispose() {
    _entrance.dispose();
    _idController.dispose();
    _passwordController.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  String _roleApiValue() {
    if (_selectedRole == 0) return 'student';
    if (_selectedRole == 1) return 'technician';
    return 'supervisor';
  }

  Future<void> _handleLogin() async {
    if (_isLoading) return;
    sessionWarning.value = null;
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

    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _isLoading = true;
    });

    try {
      await api.login(
        identifier: enteredId,
        password: enteredPassword,
        role: _roleApiValue(),
      );
      TextInput.finishAutofillContext();
      // تغيير currentUser ينقلنا تلقائيًا إلى لوحة الحساب.
    } catch (e) {
      if (!mounted) return;
      final message = switch (e) {
        ApiException(status: 401) => t(
          'تأكّد من الحساب والدور وكلمة المرور',
          'Check your account, role and password',
        ),
        ApiException(status: 404) => t(
          'مسار الدخول غير موجود. تحقّق من نسخة السيرفر.',
          'Login route not found. Check your server.',
        ),
        ApiException(
        message: 'Cannot reach the server' || 'Connection timed out',
        ) =>
            t(
              'تعذّر الاتصال بالسيرفر. تأكّد من تشغيله ومن عنوان الاتصال.',
              'Check the server address and connection.',
            ),
        ApiException() => t(
          'تعذّر تسجيل الدخول. تحقّق من إعدادات السيرفر وردّه.',
          'Could not sign in. Check the server response.',
        ),
        _ => t(
          'تعذّر حفظ الجلسة على الجهاز.',
          'Could not save the session on this device.',
        ),
      };
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(message), backgroundColor: Colors.redAccent),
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
    final idLabel = switch (_selectedRole) {
      0 => t('الرقم الجامعي / الرقم الوظيفي', 'Student ID / Employee ID'),
      1 => t('الرقم الوظيفي للفني', 'Technician employee ID'),
      _ => t('الرقم الوظيفي للمشرف', 'Supervisor employee ID'),
    };
    return Scaffold(
      backgroundColor: _mint,
      body: LayoutBuilder(
        builder: (context, viewport) {
          final narrow = viewport.maxWidth < 370;
          final gutter = narrow ? 16.0 : 24.0;
          final keyboardVisible = MediaQuery.of(context).viewInsets.bottom > 0;
          return DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFFE0EDE5), Color(0xFFF7FAF8), _mint],
              ),
            ),
            child: CampusPageScroll(
              showFooter: !keyboardVisible,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: Column(
                children: [
                  _buildHero(gutter),
                  Transform.translate(
                    offset: const Offset(0, -26),
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: gutter),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 520),
                        child: FadeTransition(
                          opacity: _cardOpacity,
                          child: SlideTransition(
                            position: _cardOffset,
                            child: _buildLoginCard(idLabel, narrow),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildHero(double gutter) {
    return Stack(
      fit: StackFit.passthrough,
      children: [
        Positioned.fill(
          child: RepaintBoundary(
            child: Stack(
              fit: StackFit.expand,
              children: [
                const ColoredBox(color: _forest),
                Image.asset(
                  'assets/images/salamtak_login_campus.jpg',
                  fit: BoxFit.cover,
                  alignment: Alignment.bottomCenter,
                  excludeFromSemantics: true,
                  filterQuality: FilterQuality.low,
                  errorBuilder: (_, _, _) => const ColoredBox(color: _forest),
                ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x27074D34), Color(0x78074D34)],
                    ),
                  ),
                ),
                const Align(
                  alignment: Alignment.bottomCenter,
                  child: SizedBox(
                    width: double.infinity,
                    height: 61,
                    child: CustomPaint(painter: _HeroWavesPainter()),
                  ),
                ),
              ],
            ),
          ),
        ),
        SafeArea(
          bottom: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(gutter, 12, gutter, 49),
            child: Column(
              children: [
                _buildTopBar(),
                const SizedBox(height: 2),
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: FadeTransition(
                      opacity: _headerOpacity,
                      child: Column(
                        children: [
                          const RepaintBoundary(
                            child: SizedBox(
                              key: ValueKey('salamtak_login_brand_mark'),
                              width: 85,
                              height: 85,
                              child: CustomPaint(painter: _SafetyEmblemPainter()),
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            t('سلامتك', 'Salamtak'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 34,
                              height: 1.2,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            t('نظام السلامة وإدارة المخاطر', 'Safety & Hazard Management'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              height: 1.35,
                            ),
                          ),
                          const SizedBox(height: 2),
                          const Text(
                            'Safe Campus',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Flexible(child: _UniversityRule()),
                              const SizedBox(width: 9),
                              Flexible(
                                flex: 6,
                                child: Text(
                                  t('جامعة البلقاء التطبيقية', 'Al-Balqa Applied University'),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 9),
                              const Flexible(child: _UniversityRule()),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTopBar() {
    return Row(
      textDirection: TextDirection.ltr,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 112),
          child: Semantics(
            button: true,
            child: Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: _isLoading ? null : widget.onToggleLanguage,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  child: Row(
                    textDirection: TextDirection.ltr,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.language_rounded, size: 18, color: _forest),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          _isAr ? 'English' : 'عربي',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: _forest,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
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
        const SizedBox(width: 8),
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .14),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                child: Row(
                  textDirection: _isAr ? TextDirection.rtl : TextDirection.ltr,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.verified_user_rounded, size: 17, color: _gold),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        t('البوابة الموحدة', 'Unified Portal'),
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 9),
        const CampusEmblem(size: CampusHeaderTitle.logoSize),
      ],
    );
  }

  Widget _buildLoginCard(String idLabel, bool narrow) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFFFCFDFC),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: Colors.white, width: 1.2),
        boxShadow: const [
          BoxShadow(color: Color(0x12105035), blurRadius: 20, offset: Offset(0, 9)),
        ],
      ),
      child: Padding(
        padding: EdgeInsets.all(narrow ? 14 : 18),
        child: AutofillGroup(child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xFFE2ECE7),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Row(
                  children: [
                    _roleTab(0, t('طالب / موظف', 'Student / Employee'), Icons.school_outlined),
                    _roleTab(1, t('الصيانة', 'Maintenance'), Icons.handyman_outlined),
                    _roleTab(2, t('مشرف', 'Supervisor'), Icons.groups_outlined),
                  ],
                ),
              ),
            ),
            ValueListenableBuilder<String?>(
              valueListenable: sessionWarning,
              builder: (_, warning, _) => warning == null
                  ? const SizedBox.shrink()
                  : Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(warning, style: const TextStyle(color: Color(0xFFB42318))),
              ),
            ),
            const SizedBox(height: 19),
            _label(idLabel),
            const SizedBox(height: 7),
            Directionality(
              textDirection: TextDirection.ltr,
              child: TextField(
                key: const ValueKey('salamtak_login_id'),
                controller: _idController,
                autofillHints: const [AutofillHints.username],
                enabled: !_isLoading,
                keyboardType: TextInputType.text,
                textInputAction: TextInputAction.next,
                onSubmitted: (_) => _passwordFocus.requestFocus(),
                textAlign: _isAr ? TextAlign.right : TextAlign.left,
                style: const TextStyle(fontSize: 16, color: _dark),
                decoration: _inputDecoration(
                  hint: _selectedRole == 0
                      ? t('أدخل رقمك', 'Enter your ID')
                      : t('أدخل رقمك الوظيفي', 'Enter employee ID'),
                  icon: Icons.badge_outlined,
                  semanticsLabel: idLabel,
                ),
              ),
            ),
            const SizedBox(height: 16),
            _label(t('كلمة المرور', 'Password')),
            const SizedBox(height: 7),
            Directionality(
              textDirection: TextDirection.ltr,
              child: TextField(
                key: const ValueKey('salamtak_login_password'),
                controller: _passwordController,
                autofillHints: const [AutofillHints.password],
                focusNode: _passwordFocus,
                enabled: !_isLoading,
                obscureText: _obscurePassword,
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _handleLogin(),
                style: const TextStyle(fontSize: 16, color: _dark),
                decoration: _inputDecoration(
                  hint: '••••••••',
                  icon: Icons.lock_outline_rounded,
                  semanticsLabel: t('كلمة المرور', 'Password'),
                  suffix: IconButton(
                    tooltip: _obscurePassword
                        ? t('إظهار كلمة المرور', 'Show password')
                        : t('إخفاء كلمة المرور', 'Hide password'),
                    onPressed: _isLoading
                        ? null
                        : () => setState(() => _obscurePassword = !_obscurePassword),
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      color: _muted,
                      size: 21,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 19),
            SalamtakPressButton(
              key: const ValueKey('salamtak_login_submit'),
              onPressed: _isLoading ? null : _handleLogin,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (_isLoading)
                    const SizedBox(
                      width: 19,
                      height: 19,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.2),
                    )
                  else
                    const Icon(Icons.login_rounded, size: 24),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      _isLoading ? t('جاري التحقق...', 'Signing in...') : t('تسجيل الدخول', 'Login'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ),
          ],
        )),
      ),
    );
  }

  Widget _label(String value) {
    return Text(
      value,
      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: _dark),
    );
  }

  InputDecoration _inputDecoration({
    required String hint,
    required IconData icon,
    required String semanticsLabel,
    Widget? suffix,
  }) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(15),
      borderSide: const BorderSide(color: Color(0xFFD3E1DA)),
    );
    return InputDecoration(
      // A semantic label within the decoration gives assistive technologies
      // the field name; the external visible heading preserves the mockup.
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF879A90), fontSize: 14),
      prefixIcon: Icon(icon, color: _forest, size: 23, semanticLabel: semanticsLabel),
      suffixIcon: suffix,
      filled: true,
      fillColor: _fieldFill,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: border,
      enabledBorder: border,
      disabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: const BorderSide(color: _green, width: 1.6),
      ),
    );
  }

  Widget _roleTab(int index, String label, IconData icon) {
    final selected = _selectedRole == index;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        child: AnimatedContainer(
          duration: salamtakMotionDuration(context, const Duration(milliseconds: 170)),
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            color: selected ? _forest : Colors.transparent,
            borderRadius: BorderRadius.circular(13),
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(13),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: _isLoading ? null : () => setState(() => _selectedRole = index),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 46),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(icon, size: 19, color: selected ? Colors.white : _forest),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          label,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11.5,
                            height: 1.2,
                            fontWeight: FontWeight.w700,
                            color: selected ? Colors.white : _dark,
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
      ),
    );
  }
}

class _UniversityRule extends StatelessWidget {
  const _UniversityRule();

  @override
  Widget build(BuildContext context) => const SizedBox(
    width: 23,
    child: Divider(color: Color(0xDDE9F3EC), thickness: 1, height: 1),
  );
}

/// The supplied shield/academic building/helmet motif is drawn as lightweight
/// canvas geometry, not as a screenshot, so it stays sharp at any pixel ratio.
class _SafetyEmblemPainter extends CustomPainter {
  const _SafetyEmblemPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100, size.height / 100);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xFFF7FAF8);
    final shield = Path()
      ..moveTo(48, 5)
      ..quadraticBezierTo(65, 15, 90, 20)
      ..quadraticBezierTo(93, 54, 75, 75)
      ..quadraticBezierTo(64, 91, 48, 96)
      ..quadraticBezierTo(11, 78, 8, 44)
      ..lineTo(8, 20)
      ..quadraticBezierTo(30, 15, 48, 5)
      ..close();
    canvas.drawPath(shield, stroke);
    final inner = Path()
      ..moveTo(48, 12)
      ..quadraticBezierTo(66, 21, 84, 24)
      ..quadraticBezierTo(88, 66, 48, 88)
      ..quadraticBezierTo(14, 73, 14, 25)
      ..quadraticBezierTo(32, 21, 48, 12)
      ..close();
    canvas.drawPath(inner, Paint()..color = Colors.white);
    final green = Paint()..color = _forest;
    final roof = Path()
      ..moveTo(26, 34)
      ..lineTo(48, 24)
      ..lineTo(70, 34)
      ..lineTo(70, 39)
      ..lineTo(26, 39)
      ..close();
    canvas.drawPath(roof, green);
    for (final x in [29.0, 43.0, 57.0]) {
      canvas.drawRect(Rect.fromLTWH(x, 42, 8, 17), green);
    }
    canvas.drawRect(const Rect.fromLTWH(25, 62, 45, 5), green);

    // Gold safety helmet and white check.
    final helmet = Path()
      ..moveTo(41, 84)
      ..lineTo(39, 76)
      ..quadraticBezierTo(37, 72, 44, 67)
      ..cubicTo(48, 55, 58, 51, 67, 55)
      ..quadraticBezierTo(78, 58, 83, 70)
      ..lineTo(87, 76)
      ..quadraticBezierTo(89, 80, 83, 83)
      ..quadraticBezierTo(64, 93, 47, 92)
      ..quadraticBezierTo(42, 91, 41, 84)
      ..close();
    canvas.drawPath(helmet, Paint()..color = _gold);
    canvas.drawPath(helmet, Paint()
      ..color = _forest
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeJoin = StrokeJoin.round);
    final check = Path()
      ..moveTo(55, 70)
      ..lineTo(61, 76)
      ..lineTo(71, 64);
    canvas.drawPath(check, Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.1
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round);
    final orbit = Path()
      ..moveTo(23, 87)
      ..cubicTo(30, 102, 64, 91, 90, 72)
      ..quadraticBezierTo(101, 63, 94, 50)
      ..quadraticBezierTo(108, 59, 95, 75)
      ..cubicTo(73, 96, 34, 104, 23, 87)
      ..close();
    canvas.drawPath(orbit, Paint()..color = const Color(0xFFDDBC4A));
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SafetyEmblemPainter oldDelegate) => false;
}

class _HeroWavesPainter extends CustomPainter {
  const _HeroWavesPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final light = Path()
      ..moveTo(0, 0)
      ..cubicTo(w * .23, h * .76, w * .49, h * 1.03, w, 0)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(light, Paint()..color = const Color(0xFF81AC69));
    final green = Path()
      ..moveTo(0, h * .56)
      ..cubicTo(w * .22, h * -.12, w * .43, h * 1.38, w, h * .31)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(green, Paint()..color = const Color(0xFF27764D));
    final pale = Path()
      ..moveTo(0, h)
      ..cubicTo(w * .23, h * .07, w * .61, h * 1.14, w, h * .47)
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(pale, Paint()..color = const Color(0xFFE0EDE5));
  }

  @override
  bool shouldRepaint(covariant _HeroWavesPainter oldDelegate) => false;
}

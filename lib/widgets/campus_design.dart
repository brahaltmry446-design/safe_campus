import 'package:flutter/material.dart';

import 'salamtak_motion.dart';

const campusGreen = Color(0xFF075337);
const campusDark = Color(0xFF12382A);
const campusMuted = Color(0xFF5F7469);
const campusBg = Color(0xFFEDF5F0);
const campusBorder = Color(0xFFDCE9E1);
const campusGold = Color(0xFFEAC84F);

/// Original university logo, reserved for the top-right header corner.
const campusUniversityLogoAsset = 'assets/images/bau_university_logo.jpeg';

class CampusEmblem extends StatelessWidget {
  const CampusEmblem({super.key, this.size = 40});
  final double size;

  // Source image is 1093 x 1207. Never stretch it to fill a square or a toolbar.
  static const double _aspectRatio = 1093 / 1207;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Align(
      alignment: Alignment.center,
      widthFactor: 1,
      heightFactor: 1,
      child: RepaintBoundary(
        child: SizedBox.square(
          dimension: size,
          child: FittedBox(
            fit: BoxFit.contain,
            child: SizedBox(
              width: size * _aspectRatio,
              height: size,
              child: ClipPath(
                clipper: const _UniversityLogoOutline(),
                clipBehavior: Clip.antiAlias,
                child: Image.asset(
                  campusUniversityLogoAsset,
                  key: const ValueKey('campus_university_logo'),
                  fit: BoxFit.contain,
                  alignment: Alignment.center,
                  filterQuality: FilterQuality.medium,
                  // One shared decode for small UI emblems on native platforms.
                  cacheWidth: 384,
                  excludeFromSemantics: true,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Clip only the black exterior corners of the supplied JPEG. The image
/// itself remains unmodified; a conservative outline keeps the crest and
/// its lettering intact. Normalized measurements follow the original edge.
class _UniversityLogoOutline extends CustomClipper<Path> {
  const _UniversityLogoOutline();

  // (vertical fraction, left inset). Right edge is symmetric.
  static const _edge = <Offset>[
    Offset(0, 0), Offset(.30, 0), Offset(.35, 0),
    Offset(.40, 0), Offset(.45, .004), Offset(.50, .011),
    Offset(.55, .022), Offset(.60, .036), Offset(.65, .053),
    Offset(.70, .074), Offset(.75, .101), Offset(.80, .135),
    Offset(.85, .177), Offset(.90, .232), Offset(.93, .277),
    Offset(.95, .311), Offset(.97, .355), Offset(.98, .383),
    Offset(.99, .418), Offset(.995, .441), Offset(.999, .470),
    Offset(1, .475),
  ];

  @override
  Path getClip(Size size) {
    final path = Path()..moveTo(0, 0)..lineTo(size.width, 0);
    for (final point in _edge.skip(1)) {
      path.lineTo((1 - point.dy) * size.width, point.dx * size.height);
    }
    for (final point in _edge.reversed) {
      path.lineTo(point.dy * size.width, point.dx * size.height);
    }
    return path..close();
  }

  @override
  bool shouldReclip(covariant _UniversityLogoOutline oldClipper) => false;
}

/// The same compact campus photograph used on the first redesigned screen.
class CampusBackdrop extends StatelessWidget {
  const CampusBackdrop({super.key, this.mirror = false, this.waves = true});
  final bool mirror;
  final bool waves;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: campusGreen),
        Transform.flip(
          flipX: mirror,
          child: Image.asset(
            'assets/images/salamtak_login_campus.jpg',
            fit: BoxFit.cover,
            alignment: Alignment.bottomCenter,
            filterQuality: FilterQuality.low,
            excludeFromSemantics: true,
            errorBuilder: (_, _, _) => const ColoredBox(color: campusGreen),
          ),
        ),
        const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(
          begin: Alignment.topCenter, end: Alignment.bottomCenter,
          colors: [Color(0xA4074D34), Color(0x28074D34), Color(0xA4074D34)],
        ))),
        if (waves)
          const Positioned(bottom: 0, left: 0, right: 0, height: 34,
            child: CustomPaint(painter: _WavePainter(header: true))),
      ],
    ),
  );
}

class CampusFooter extends StatelessWidget {
  const CampusFooter({super.key, this.height});
  final double? height;

  static double preferredHeight(BuildContext context) =>
      (MediaQuery.sizeOf(context).width * .22).clamp(64.0, 112.0).toDouble();
  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(child: SizedBox(
      height: height ?? preferredHeight(context), width: double.infinity,
      child: const CustomPaint(painter: _ForestFooterPainter()),
    )),
  );
}

/// Reserve the last part of the scroll extent for the decorative waves.
/// On a short page the bottom edge follows the viewport; on a long page it
/// follows the last control. Never place an overlay on top of the controls.
class CampusFooterSliver extends StatelessWidget {
  const CampusFooterSliver({super.key, this.height});
  final double? height;

  @override
  Widget build(BuildContext context) => SliverFillRemaining(
    hasScrollBody: false,
    fillOverscroll: false,
    child: Align(
      alignment: Alignment.bottomCenter,
      child: CampusFooter(height: height),
    ),
  );
}

/// Use content padding only for the cards, not the full-width footer.
class CampusPageScroll extends StatelessWidget {
  const CampusPageScroll({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.physics,
    this.footerHeight,
    this.showFooter = true,
    this.keyboardDismissBehavior = ScrollViewKeyboardDismissBehavior.manual,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final ScrollPhysics? physics;
  final double? footerHeight;
  final bool showFooter;
  final ScrollViewKeyboardDismissBehavior keyboardDismissBehavior;

  @override
  Widget build(BuildContext context) => CustomScrollView(
    physics: physics,
    keyboardDismissBehavior: keyboardDismissBehavior,
    slivers: [
      SliverToBoxAdapter(
        child: Padding(padding: padding, child: child),
      ),
      if (showFooter) CampusFooterSliver(height: footerHeight),
    ],
  );
}

class _WavePainter extends CustomPainter {
  const _WavePainter({this.header = false});
  final bool header;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    canvas.drawPath(
      Path()
        ..moveTo(0, h * .46)
        ..cubicTo(w * .22, h * .1, w * .67, h * 1.25, w, 0)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close(),
      Paint()..color = const Color(0xFF72AD85),
    );
    canvas.drawPath(
      Path()
        ..moveTo(0, h * .74)
        ..cubicTo(w * .26, h * .2, w * .63, h * 1.25, w, h * .32)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close(),
      Paint()..color = campusBg,
    );
  }

  @override
  bool shouldRepaint(covariant _WavePainter oldDelegate) => oldDelegate.header != header;
}

/// The shared landscape is drawn once, at the actual page width.
/// All three waves reach the edge; varied tree silhouettes sit between them.
/// Fixed normalized coordinates keep the illustration consistent across pages.
class _ForestFooterPainter extends CustomPainter {
  const _ForestFooterPainter();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final w = size.width;
    final h = size.height;
    canvas.save();
    canvas.clipRect(Offset.zero & size);

    final distant = Path()
      ..moveTo(0, 0)
      ..cubicTo(w * .17, h * .06, w * .31, h * .57, w * .50, h * .57)
      ..cubicTo(w * .69, h * .59, w * .86, h * .05, w, 0)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(distant, Paint()..color = const Color(0xFFAEDCC2));

    final middle = Path()
      ..moveTo(0, h * .21)
      ..cubicTo(w * .18, h * .20, w * .31, h * .71, w * .50, h * .73)
      ..cubicTo(w * .68, h * .75, w * .85, h * .20, w, h * .25)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(
      middle,
      Paint()..shader = const LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [Color(0xFF328E59), Color(0xFF7ABB8B), Color(0xFF21894F)],
      ).createShader(Offset.zero & size),
    );

    // Soft, distant forest. A shallow valley lets the treetops remain visible.
    // (x, base-y, height, type) are proportions of the footer.
    const farTrees = [
      (.235, .56, .14, false), (.270, .64, .22, true),
      (.322, .68, .17, false), (.365, .71, .13, true),
      (.405, .74, .18, true), (.455, .76, .14, false),
      (.485, .77, .16, true), (.525, .77, .13, true),
      (.565, .76, .16, false), (.602, .74, .14, true),
      (.646, .71, .16, true), (.699, .66, .19, false),
      (.741, .60, .15, true),
    ];
    for (final (x, base, height, pine) in farTrees) {
      _tree(canvas, Offset(w * x, h * base), h * height,
          const Color(0xFF7FBA91), const Color(0xFFA3D1AA), pine);
    }

    const nearTrees = [
      (.277, .58, .34, false), (.323, .65, .26, false),
      (.420, .74, .23, true), (.451, .76, .12, true),
      (.501, .77, .24, true), (.535, .78, .14, true),
      (.574, .76, .11, true), (.615, .74, .19, true),
      (.677, .67, .29, false), (.733, .59, .30, false),
    ];
    for (final (x, base, height, pine) in nearTrees) {
      _tree(canvas, Offset(w * x, h * base), h * height,
          const Color(0xFF388B56), const Color(0xFF67AA76), pine);
    }

    final foreground = Path()
      ..moveTo(0, h * .48)
      ..cubicTo(w * .19, h * .24, w * .34, h * .79, w * .50, h * .78)
      ..cubicTo(w * .69, h * .79, w * .83, h * .25, w, h * .50)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(
      foreground,
      Paint()..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF074D31), Color(0xFF075437)],
      ).createShader(Offset.zero & size),
    );
    canvas.restore();
  }

  void _tree(Canvas canvas, Offset base, double height, Color shade,
      Color light, bool pine) {
    canvas.save();
    canvas.translate(base.dx, base.dy);
    canvas.scale(height, height);
    final dark = Paint()..color = shade;
    final highlight = Paint()..color = light;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-.035, -.40, .07, .43),
        const Radius.circular(.025),
      ),
      dark,
    );
    if (pine) {
      // Jagged branch tiers instead of geometric triangle placeholders.
      final crown = Path()..moveTo(0, -1);
      crown
        ..quadraticBezierTo(.075, -.83, .18, -.73)
        ..lineTo(.09, -.74)
        ..quadraticBezierTo(.17, -.57, .24, -.48)
        ..lineTo(.13, -.49)
        ..quadraticBezierTo(.25, -.33, .28, -.13)
        ..quadraticBezierTo(.04, -.06, -.28, -.14)
        ..quadraticBezierTo(-.25, -.32, -.13, -.49)
        ..lineTo(-.24, -.48)
        ..quadraticBezierTo(-.15, -.59, -.09, -.74)
        ..lineTo(-.18, -.73)
        ..quadraticBezierTo(-.065, -.88, 0, -1)
        ..close();
      canvas.drawPath(crown, dark);
      canvas.drawPath(
        Path()
          ..moveTo(0, -.96)
          ..quadraticBezierTo(-.035, -.60, -.18, -.37)
          ..lineTo(-.09, -.39)
          ..quadraticBezierTo(-.09, -.26, -.20, -.18)
          ..quadraticBezierTo(-.07, -.15, 0, -.20)
          ..close(),
        highlight,
      );
    } else {
      // Rounded, irregular foliage silhouette with small overlapping lobes.
      final crown = Path()
        ..moveTo(-.03, -.13)
        ..cubicTo(-.31, -.12, -.49, -.26, -.43, -.43)
        ..cubicTo(-.58, -.48, -.48, -.66, -.35, -.68)
        ..cubicTo(-.42, -.81, -.26, -.91, -.15, -.85)
        ..cubicTo(-.10, -1.03, .10, -1.04, .18, -.92)
        ..cubicTo(.32, -.99, .43, -.83, .37, -.71)
        ..cubicTo(.53, -.69, .56, -.49, .44, -.43)
        ..cubicTo(.52, -.28, .30, -.12, .12, -.16)
        ..close();
      canvas.drawPath(crown, dark);
      for (final (x, y, r) in const [
        (-.21, -.70, .14), (-.09, -.87, .12), (.08, -.83, .12),
        (-.32, -.51, .11), (-.13, -.54, .15), (.04, -.65, .13),
        (.24, -.73, .10), (-.22, -.34, .10),
      ]) {
        canvas.drawCircle(Offset(x, y), r, highlight);
      }
      final branch = Paint()
        ..color = shade
        ..strokeWidth = .035
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(const Offset(0, -.12), const Offset(-.13, -.46), branch);
      canvas.drawLine(const Offset(0, -.13), const Offset(.16, -.37), branch);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ForestFooterPainter oldDelegate) => false;
}

/// Physical left/right placement is independent of the current text direction.
/// Shared by all branded app bars so the university logo never moves into the
/// opposite corner when the interface switches from Arabic to English.
class CampusHeaderTitle extends StatelessWidget {
  const CampusHeaderTitle({
    super.key,
    required this.title,
    this.leftActions = const [],
    this.bottomInset = 0,
  });

  final Widget title;
  final List<Widget> leftActions;
  final double bottomInset;

  static const double logoSize = 40;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: bottomInset),
    child: Row(
      textDirection: TextDirection.ltr,
      children: [
        if (leftActions.isEmpty)
          const SizedBox(width: 52)
        else
          Row(
            textDirection: TextDirection.ltr,
            mainAxisSize: MainAxisSize.min,
            children: leftActions,
          ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: title,
          ),
        ),
        const SizedBox(
          width: 52,
          child: Center(child: CampusEmblem(size: logoSize)),
        ),
      ],
    ),
  );
}

AppBar campusAppBar(
  BuildContext context, {
  required String title,
  required bool isArabic,
  String? subtitle,
  bool illustrated = false,
  VoidCallback? onBack,
}) {
  final back = IconButton(
    tooltip: isArabic ? 'رجوع' : 'Back',
    onPressed: onBack ?? () => Navigator.maybePop(context),
    icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
  );
  final extra = (MediaQuery.textScalerOf(context).scale(17) - 17).clamp(0.0, 40.0).toDouble();
  return AppBar(
    backgroundColor: campusGreen,
    foregroundColor: Colors.white,
    elevation: 0,
    surfaceTintColor: Colors.transparent,
    automaticallyImplyLeading: false,
    centerTitle: true,
    titleSpacing: 0,
    toolbarHeight: (illustrated ? 105.0 : 60.0) + extra * 2,
    flexibleSpace: illustrated ? const CampusBackdrop(mirror: true) : null,
    title: CampusHeaderTitle(
      bottomInset: illustrated ? 16 : 0,
      leftActions: [SizedBox(width: 52, child: back)],
      title: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(title, textAlign: TextAlign.center, maxLines: 2,
          style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800, height: 1.18)),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          Text(subtitle, textAlign: TextAlign.center, maxLines: 2,
            style: const TextStyle(color: Color(0xFFE4F3E8), fontSize: 12, fontWeight: FontWeight.w500)),
        ],
      ]),
    ),
  );
}

class CampusCard extends StatelessWidget {
  const CampusCard({super.key, required this.child, this.padding = const EdgeInsets.all(14), this.color = Colors.white});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color color;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: color, borderRadius: BorderRadius.circular(18),
      border: Border.all(color: campusBorder),
      boxShadow: const [BoxShadow(color: Color(0x140B5032), blurRadius: 12, offset: Offset(0, 5))],
    ),
    child: Material(
      type: MaterialType.transparency,
      child: Padding(padding: padding, child: child),
    ),
  );
}

class CampusCorner extends StatelessWidget {
  const CampusCorner({super.key, this.color = const Color(0xFF83BD96)});
  final Color color;
  @override
  Widget build(BuildContext context) => IgnorePointer(child: CustomPaint(painter: _CornerPainter(color)));
}

class _CornerPainter extends CustomPainter {
  const _CornerPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    canvas.drawPath(Path()..moveTo(w*.55,h)..quadraticBezierTo(w*.83,h*.77,w,h*.69)..lineTo(w,h)..close(), Paint()..color=color.withValues(alpha:.22));
    canvas.drawPath(Path()..moveTo(w*.68,h)..quadraticBezierTo(w*.88,h*.93,w,h*.83)..lineTo(w,h)..close(), Paint()..color=color.withValues(alpha:.45));
  }
  @override
  bool shouldRepaint(covariant _CornerPainter oldDelegate) => oldDelegate.color != color;
}

class CampusSectionTitle extends StatelessWidget {
  const CampusSectionTitle({super.key, required this.title, this.icon, this.color = campusGreen});
  final String title;
  final IconData? icon;
  final Color color;
  @override
  Widget build(BuildContext context) => Row(children: [
    if (icon != null) ...[
      Container(padding: const EdgeInsets.all(7), decoration: BoxDecoration(color: const Color(0xFFE9F5ED), borderRadius: BorderRadius.circular(11)), child: Icon(icon, size: 21, color: color)),
      const SizedBox(width: 9),
    ] else ...[
      Container(width: 4, height: 21, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4))),
      const SizedBox(width: 8),
    ],
    Expanded(child: Text(title, style: TextStyle(fontSize: 16, height: 1.3, fontWeight: FontWeight.w800, color: color))),
  ]);
}

/// Press feedback only during interaction; no repeating animation or blur.
class CampusAction extends StatefulWidget {
  const CampusAction({super.key, required this.label, required this.onPressed, this.icon, this.outlined = false, this.color = campusGreen, this.fillColor, this.busy = false, this.radius = 14});
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool outlined, busy;
  final Color color;
  final Color? fillColor;
  final double radius;

  @override
  State<CampusAction> createState() => _CampusActionState();
}

class _CampusActionState extends State<CampusAction> {
  bool _pressed = false;
  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null && !widget.busy;
    final border = BorderRadius.circular(widget.radius);
    final reduced = MediaQuery.of(context).disableAnimations;
    final foreground = !enabled ? const Color(0xFF71827A) : widget.outlined ? widget.color : Colors.white;
    return AnimatedScale(
      scale: enabled && _pressed && !reduced ? .98 : 1,
      duration: salamtakMotionDuration(context, const Duration(milliseconds: 95)),
      child: Material(
        color: Colors.transparent, borderRadius: border, clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: border,
            color: !enabled ? const Color(0xFFD6E3DA) : widget.outlined ? (widget.fillColor ?? Colors.white) : widget.color,
            gradient: enabled && !widget.outlined ? LinearGradient(
              begin: Alignment.topLeft, end: Alignment.bottomRight,
              colors: [Color.lerp(widget.color, Colors.white, .12)!, widget.color],
            ) : null,
            border: widget.outlined ? Border.all(color: enabled ? widget.color.withValues(alpha:.72) : campusBorder, width: 1.2) : null,
          ),
          child: InkWell(
            onTap: enabled ? widget.onPressed : null,
            onHighlightChanged: (value) { if (mounted) setState(() => _pressed = value); },
            borderRadius: border,
            child: Semantics(
              button: true, enabled: enabled,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 49),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    if (widget.busy) ...[
                      SizedBox.square(dimension:18, child: CircularProgressIndicator(strokeWidth:2, color:foreground)),
                      const SizedBox(width: 8),
                    ] else if (widget.icon != null) ...[
                      Icon(widget.icon, color: foreground, size: 23),
                      const SizedBox(width: 8),
                    ],
                    Flexible(child: Text(widget.label, textAlign: TextAlign.center, style: TextStyle(color: foreground, fontWeight: FontWeight.w800, fontSize: 16))),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import 'campus_design.dart';
import 'salamtak_motion.dart';

const supervisorMint = Color(0xFFE5F4EB);
const supervisorAmber = Color(0xFFB77909);
const supervisorAmberLight = Color(0xFFFFF3D9);
const supervisorBlue = Color(0xFF15618A);
const supervisorBlueLight = Color(0xFFE0F0FA);
const supervisorPurple = Color(0xFF5C4384);
const supervisorRed = Color(0xFFB82530);

double supervisorGutter(double width) => (width - width.clamp(0.0, 700.0)) / 2 + 14;

class SupervisorHeaderAction extends StatelessWidget {
  const SupervisorHeaderAction({
    super.key, required this.icon, required this.label, required this.onPressed,
  });
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: label,
    onPressed: onPressed,
    constraints: const BoxConstraints(minWidth: 38, minHeight: 44),
    padding: const EdgeInsets.symmetric(horizontal: 6),
    iconSize: 22,
    color: Colors.white,
    icon: Icon(icon),
  );
}

/// Same campus backdrop and safety shield as the student and technician headers.
AppBar supervisorHeader(BuildContext context, {
  required String title,
  String? subtitle,
  List<Widget> actions = const [],
}) {
  final extra = (MediaQuery.textScalerOf(context).scale(17) - 17)
      .clamp(0.0, 45.0).toDouble();
  return AppBar(
    backgroundColor: campusGreen,
    foregroundColor: Colors.white,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
    toolbarHeight: 114 + extra * 2.5,
    titleSpacing: 0,
    automaticallyImplyLeading: false,
    centerTitle: true,
    flexibleSpace: const CampusBackdrop(mirror: true),
    title: CampusHeaderTitle(
      bottomInset: 14,
      leftActions: actions,
      title: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(title, textAlign: TextAlign.center, maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 17, color: Colors.white,
            fontWeight: FontWeight.w900, height: 1.22)),
        if (subtitle != null) ...[
          const SizedBox(height: 6),
          Text(subtitle, textAlign: TextAlign.center,
            maxLines: 2, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11.5, color: Color(0xFFE6F4EC),
              fontWeight: FontWeight.w500, height: 1.2)),
        ],
      ]),
    ),
  );
}

/// Separate surface keeps Material/ink visible inside a decorated card.
class SupervisorPanel extends StatelessWidget {
  const SupervisorPanel({
    super.key, required this.child, this.color = Colors.white,
    this.padding = const EdgeInsets.all(14), this.accent, this.corner = false,
  });
  final Widget child;
  final Color color;
  final EdgeInsetsGeometry padding;
  final Color? accent;
  final bool corner;

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(18));
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        color: color,
        border: Border.all(color: campusBorder),
        boxShadow: const [
          BoxShadow(color: Color(0x18064D32), offset: Offset(0, 5), blurRadius: 12),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Stack(children: [
          if (corner)
            Positioned.fill(child: CampusCorner(color: accent ?? const Color(0xFF70BE90))),
          if (accent != null)
            PositionedDirectional(top: 0, bottom: 0, start: 0, width: 4,
              child: ColoredBox(color: accent!)),
          Material(
            type: MaterialType.transparency,
            child: Padding(padding: padding, child: child),
          ),
        ]),
      ),
    );
  }
}

class SupervisorStatCard extends StatelessWidget {
  const SupervisorStatCard({
    super.key, required this.label, required this.value,
    required this.icon, required this.color, required this.tint,
  });
  final String label, value;
  final IconData icon;
  final Color color, tint;

  @override
  Widget build(BuildContext context) => SupervisorPanel(
    color: tint,
    padding: EdgeInsets.zero,
    child: Stack(children: [
      Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
          colors: [Colors.white, tint]),
      ))),
      Positioned.fill(child: CampusCorner(color: color.withValues(alpha: .65))),
      Padding(
        padding: const EdgeInsets.fromLTRB(5, 12, 5, 14),
        child: SizedBox(width: double.infinity, child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 25, color: color),
            const SizedBox(height: 4),
            Text(value, maxLines: 1, overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 25, height: 1.12, fontWeight: FontWeight.w900, color: color)),
            const SizedBox(height: 4),
            Text(label, textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, height: 1.25,
                fontWeight: FontWeight.w700, color: campusDark)),
          ],
        )),
      ),
    ]),
  );
}

class SupervisorPill extends StatelessWidget {
  const SupervisorPill({
    super.key, required this.label, required this.color, required this.background,
    this.icon,
  });
  final String label;
  final Color color, background;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(30)),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 10),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[Icon(icon, size: 17, color: color), const SizedBox(width: 5)],
        Flexible(child: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: color))),
      ]),
    ),
  );
}

class SupervisorInfoRow extends StatelessWidget {
  const SupervisorInfoRow({
    super.key, required this.icon, required this.label, required this.value,
    this.strong = false,
  });
  final IconData icon;
  final String label, value;
  final bool strong;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, size: 21, color: campusGreen),
      const SizedBox(width: 9),
      Expanded(child: Text('$label $value',
        style: TextStyle(color: campusDark, height: 1.4, fontSize: 13.5,
          fontWeight: strong ? FontWeight.w800 : FontWeight.w500))),
    ]),
  );
}

/// The card actions wrap into two equal columns only when there is room.
class SupervisorActions extends StatelessWidget {
  const SupervisorActions({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final two = constraints.maxWidth >= 250 &&
          MediaQuery.textScalerOf(context).scale(14) <= 18;
      final width = two ? (constraints.maxWidth - 8) / 2 : constraints.maxWidth;
      return Wrap(spacing: 8, runSpacing: 8, children: [
        for (final child in children) SizedBox(width: width, child: child),
      ]);
    },
  );
}

class SupervisorButton extends StatelessWidget {
  const SupervisorButton({
    super.key, required this.label, required this.icon, required this.onPressed,
    this.color = campusGreen, this.outlined = false, this.fill,
  });
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final Color color;
  final bool outlined;
  final Color? fill;

  @override
  Widget build(BuildContext context) {
    final style = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(0, 44)),
      padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 10, vertical: 10)),
      foregroundColor: WidgetStatePropertyAll(outlined ? color : Colors.white),
      backgroundColor: WidgetStatePropertyAll(outlined ? (fill ?? Colors.white) : color),
      shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(28))),
      side: WidgetStatePropertyAll(outlined ? BorderSide(color: color, width: 1.15) : BorderSide.none),
      elevation: const WidgetStatePropertyAll(0),
      textStyle: const WidgetStatePropertyAll(TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
    );
    final content = Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      Icon(icon, size: 19),
      const SizedBox(width: 6),
      Flexible(child: Text(label, textAlign: TextAlign.center)),
    ]);
    return outlined
        ? OutlinedButton(onPressed: onPressed, style: style, child: content)
        : ElevatedButton(onPressed: onPressed, style: style, child: content);
  }
}

/// Match the rest of Salamtak: full-width green waves and trees.
class SupervisorFooter extends StatelessWidget {
  const SupervisorFooter({super.key});

  @override
  Widget build(BuildContext context) => const CampusFooter();
}

class SupervisorFooterSliver extends StatelessWidget {
  const SupervisorFooterSliver({super.key});
  @override
  Widget build(BuildContext context) => const SliverFillRemaining(
    hasScrollBody: false,
    child: Align(alignment: Alignment.bottomCenter, child: SupervisorFooter()),
  );
}

class SupervisorPageScroll extends StatelessWidget {
  const SupervisorPageScroll({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, constraints) {
    final gutter = supervisorGutter(constraints.maxWidth);
    return CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverPadding(padding: EdgeInsets.fromLTRB(gutter, 10, gutter, 18),
          sliver: SliverToBoxAdapter(child: child)),
        const SupervisorFooterSliver(),
      ],
    );
  });
}

/// Five visible destinations; index 1 remains the internal incident form.
class SupervisorNavigationBar extends StatelessWidget {
  const SupervisorNavigationBar({
    super.key, required this.index, required this.isArabic, required this.onSelected,
  });
  final int index;
  final bool isArabic;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final labels = isArabic
        ? const ['الرئيسية', 'التفتيش الدوري', 'الإحصائيات', 'الأرشيف', 'الملف الشخصي']
        : const ['Home', 'Inspections', 'Analytics', 'Archive', 'Profile'];
    // Preserve existing internal IDs for home, report creation, archive, profile.
    const destinations = [0, 4, 5, 2, 3];
    const icons = [Icons.home_outlined, Icons.fact_check_outlined,
      Icons.analytics_outlined, Icons.folder_outlined, Icons.person_outline];
    const filled = [Icons.home_rounded, Icons.fact_check_rounded,
      Icons.analytics_rounded, Icons.folder_rounded, Icons.person_rounded];
    final selected = index == 1 ? 0 : index;
    return DecoratedBox(
      decoration: const BoxDecoration(gradient: LinearGradient(
        begin: Alignment.topCenter, end: Alignment.bottomCenter,
        colors: [campusGreen, Color(0xFF5BA581), campusBg],
        stops: [0, .42, 1],
      )),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(10, 6, 10, 10),
        child: Align(
          alignment: Alignment.center, heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white, borderRadius: BorderRadius.circular(23),
                boxShadow: const [BoxShadow(color: Color(0x22074F35), blurRadius: 14, offset: Offset(0, 6))],
              ),
              child: Padding(
                padding: const EdgeInsets.all(5),
                child: Row(children: [
                  for (var i = 0; i < labels.length; i++)
                    Expanded(child: Semantics(
                      button: true, selected: destinations[i] == selected,
                      child: AnimatedContainer(
                        key: ValueKey('supervisor_tab_${destinations[i]}'),
                        duration: salamtakMotionDuration(context, const Duration(milliseconds: 150)),
                        decoration: BoxDecoration(
                          color: destinations[i] == selected ? campusGreen : Colors.transparent,
                          borderRadius: BorderRadius.circular(19),
                        ),
                        child: Material(
                          type: MaterialType.transparency,
                          borderRadius: BorderRadius.circular(19),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () => onSelected(destinations[i]),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 56),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 7),
                                child: Column(mainAxisSize: MainAxisSize.min,
                                  mainAxisAlignment: MainAxisAlignment.center, children: [
                                    Icon(destinations[i] == selected ? filled[i] : icons[i], size: 24,
                                      color: destinations[i] == selected ? Colors.white : campusDark),
                                    const SizedBox(height: 3),
                                    Text(labels[i], textAlign: TextAlign.center, maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontSize: 11, height: 1.1,
                                        color: destinations[i] == selected ? Colors.white : campusDark, fontWeight: FontWeight.w700)),
                                  ]),
                              ),
                            ),
                          ),
                        ),
                      ),
                    )),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

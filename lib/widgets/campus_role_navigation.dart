import 'package:flutter/material.dart';

import 'campus_design.dart';
import 'salamtak_motion.dart';

enum CampusNavigationRole { student, technician }

/// Same visual language as the supervisor bar. Index 0 is rightmost in
/// Arabic and leftmost in English. This widget never pushes a new route.
class CampusRoleNavigation extends StatelessWidget {
  const CampusRoleNavigation({
    super.key,
    required this.role,
    required this.index,
    required this.isArabic,
    required this.onSelected,
  });

  final CampusNavigationRole role;
  final int index;
  final bool isArabic;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final student = role == CampusNavigationRole.student;
    final labels = isArabic
        ? ['الرئيسية', student ? 'بلاغاتي' : 'مهامي',
            student ? 'الطوارئ' : 'سجل الإنجاز', 'الملف الشخصي']
        : ['Home', student ? 'My reports' : 'My tasks',
            student ? 'Emergency' : 'Work log', 'Profile'];
    final icons = [
      Icons.home_outlined, Icons.assignment_outlined,
      student ? Icons.health_and_safety_outlined : Icons.folder_outlined,
      Icons.person_outline_rounded,
    ];
    final selectedIcons = [
      Icons.home_rounded, Icons.assignment_rounded,
      student ? Icons.health_and_safety_rounded : Icons.folder_rounded,
      Icons.person_rounded,
    ];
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
                color: Colors.white,
                borderRadius: BorderRadius.circular(23),
                boxShadow: const [BoxShadow(
                  color: Color(0x22074F35), blurRadius: 14, offset: Offset(0, 6),
                )],
              ),
              child: Padding(
                padding: const EdgeInsets.all(5),
                child: Row(
                  textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
                  children: [
                    for (var i = 0; i < labels.length; i++)
                      Expanded(
                        child: Semantics(
                          button: true,
                          selected: index == i,
                          child: AnimatedContainer(
                            key: ValueKey('${student ? 'student' : 'staff'}_tab_$i'),
                            duration: salamtakMotionDuration(
                              context, const Duration(milliseconds: 150),
                            ),
                            decoration: BoxDecoration(
                              color: index == i ? campusGreen : Colors.transparent,
                              borderRadius: BorderRadius.circular(19),
                            ),
                            child: Material(
                              type: MaterialType.transparency,
                              borderRadius: BorderRadius.circular(19),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: () => onSelected(i),
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(minHeight: 57),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 7),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(index == i ? selectedIcons[i] : icons[i],
                                          size: 23, color: index == i ? Colors.white : campusDark),
                                        const SizedBox(height: 3),
                                        Text(labels[i],
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            color: index == i ? Colors.white : campusDark,
                                            fontWeight: FontWeight.w700, fontSize: 11, height: 1.15,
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
}

class CampusProfileStat {
  const CampusProfileStat(this.label, this.value, this.icon, this.color);
  final String label;
  final String value;
  final IconData icon;
  final Color color;
}

class CampusProfileField {
  const CampusProfileField(this.label, this.value, this.icon);
  final String label;
  final String value;
  final IconData icon;
}

/// Read-only account profile. Values originate from the signed-in account and
/// existing report/task records, never fabricated profile attributes.
class CampusRoleProfile extends StatelessWidget {
  const CampusRoleProfile({
    super.key,
    required this.isArabic,
    required this.name,
    required this.roleLabel,
    required this.stats,
    required this.fields,
    required this.onLanguage,
    required this.onNotifications,
    required this.onLogout,
    this.onRefresh,
  });

  final bool isArabic;
  final String name;
  final String roleLabel;
  final List<CampusProfileStat> stats;
  final List<CampusProfileField> fields;
  final VoidCallback onLanguage;
  final VoidCallback? onNotifications;
  final VoidCallback onLogout;
  final Future<void> Function()? onRefresh;

  String t(String ar, String en) => isArabic ? ar : en;

  @override
  Widget build(BuildContext context) {
    final content = CampusPageScroll(
      physics: const AlwaysScrollableScrollPhysics(),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 16, 14, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 88, height: 88,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFFD9EFE1),
                      border: Border.all(color: Colors.white, width: 3),
                      boxShadow: const [BoxShadow(
                        color: Color(0x22074F35), blurRadius: 13, offset: Offset(0, 6),
                      )],
                    ),
                    child: const Icon(Icons.person_rounded, size: 45, color: campusGreen),
                  ),
                ),
                const SizedBox(height: 10),
                Text(name, textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: campusDark)),
                const SizedBox(height: 8),
                Center(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: const Color(0xFFD9EFE1), borderRadius: BorderRadius.circular(20),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 7),
                      child: Text(roleLabel, textAlign: TextAlign.center,
                        style: const TextStyle(color: campusGreen, fontWeight: FontWeight.bold)),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = 0; i < stats.length; i++) ...[
                      if (i > 0) const SizedBox(width: 7),
                      Expanded(child: CampusCard(
                        color: Color.alphaBlend(stats[i].color.withValues(alpha: .055), Colors.white),
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 11),
                        child: Column(
                          children: [
                            Icon(stats[i].icon, color: stats[i].color, size: 23),
                            const SizedBox(height: 4),
                            Text(stats[i].value, textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900,
                                color: stats[i].color)),
                            const SizedBox(height: 3),
                            Text(stats[i].label, textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 11.5, color: campusDark,
                                fontWeight: FontWeight.w700)),
                          ],
                        ),
                      )),
                    ],
                  ],
                ),
                const SizedBox(height: 15),
                CampusCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < fields.length; i++) ...[
                        if (i > 0) const Divider(color: campusBorder, height: 20),
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0xFFE3F2E8), borderRadius: BorderRadius.circular(13),
                              ),
                              child: Icon(fields[i].icon, color: campusGreen, size: 22),
                            ),
                            const SizedBox(width: 11),
                            Expanded(child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(fields[i].label, style: const TextStyle(color: campusMuted, fontSize: 12)),
                                const SizedBox(height: 2),
                                SelectableText(fields[i].value, style: const TextStyle(
                                  color: campusDark, fontSize: 15, fontWeight: FontWeight.w800,
                                )),
                              ],
                            )),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 13),
                CampusCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      ListTile(
                        key: const ValueKey('profile_notifications'),
                        enabled: onNotifications != null,
                        leading: const Icon(Icons.notifications_none_rounded, color: campusGreen),
                        title: Text(t('الإشعارات', 'Notifications')),
                        trailing: const Icon(Icons.chevron_right, color: campusMuted),
                        onTap: onNotifications,
                      ),
                      const Divider(color: campusBorder, height: 1, indent: 12, endIndent: 12),
                      ListTile(
                        key: const ValueKey('profile_language'),
                        leading: const Icon(Icons.language_rounded, color: campusGreen),
                        title: Text(t('لغة الواجهة', 'Interface language')),
                        subtitle: Text(t('العربية • English', 'English • العربية')),
                        trailing: const Icon(Icons.swap_horiz, color: campusGreen),
                        onTap: onLanguage,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 15),
                CampusAction(
                  label: t('تسجيل الخروج', 'Sign out'),
                  icon: Icons.logout_rounded,
                  color: const Color(0xFFBE2635),
                  fillColor: const Color(0xFFFFEDEE),
                  outlined: true,
                  onPressed: onLogout,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return onRefresh == null
        ? content
        : RefreshIndicator(onRefresh: onRefresh!, color: campusGreen, child: content);
  }
}

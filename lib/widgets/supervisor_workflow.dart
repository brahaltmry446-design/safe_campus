import 'package:flutter/material.dart';

import 'campus_design.dart';
import 'supervisor_design.dart';

/// A real technician and the maintenance-team fields returned by the directory.
class SupervisorWorkerOption {
  const SupervisorWorkerOption({
    required this.employeeId,
    required this.labelAr,
    required this.labelEn,
    this.teamId,
    this.teamName,
    this.displayName,
  });
  final String employeeId, labelAr, labelEn;
  final String? teamId, teamName, displayName;

  String get teamKey {
    final id = teamId?.trim() ?? '';
    if (id.isNotEmpty) return 'id:$id';
    final name = teamName?.trim() ?? '';
    if (name.isNotEmpty) return 'name:$name';
    return 'unclassified';
  }

  String departmentLabel(bool isArabic) {
    final name = teamName?.trim() ?? '';
    if (name.isNotEmpty) return name;
    final id = teamId?.trim() ?? '';
    if (id.isNotEmpty) return isArabic ? 'قسم #$id' : 'Team #$id';
    return isArabic ? 'قسم غير محدد' : 'Unspecified department';
  }

  String technicianLabel(bool isArabic) {
    final name = displayName?.trim() ?? '';
    return name.isNotEmpty
        ? '$name ($employeeId)'
        : (isArabic ? labelAr : labelEn);
  }

  static String? _text(Object? value) {
    if (value == null) return null;
    final s = value.toString().trim();
    return s.isEmpty ? null : s;
  }

  /// Supports both the directory's direct record and nested technician records.
  static SupervisorWorkerOption? fromApiJson(Map<String, dynamic> json) {
    final tech = json['technician'] is Map
        ? Map<String, dynamic>.from(json['technician'] as Map)
        : json;
    final team = tech['team'] is Map
        ? Map<String, dynamic>.from(tech['team'] as Map)
        : json['team'] is Map
            ? Map<String, dynamic>.from(json['team'] as Map)
            : <String, dynamic>{};
    final id = _text(tech['EmployeeID'] ?? tech['employeeId'] ??
        json['EmployeeID'] ?? json['employeeId']);
    if (id == null) return null;
    final name = _text(tech['FullName'] ?? tech['fullName']) ?? id;
    final teamId = _text(tech['TeamID'] ?? tech['teamId'] ??
        team['TeamID'] ?? team['teamId'] ?? json['TeamID'] ?? json['teamId']);
    final teamName = _text(team['TeamName'] ?? team['teamName'] ??
        tech['TeamName'] ?? tech['teamName'] ?? json['TeamName'] ?? json['teamName']);
    final label = teamName == null ? '$name ($id)' : '$name ($teamName - $id)';
    return SupervisorWorkerOption(
      employeeId: id, labelAr: label, labelEn: label,
      teamId: teamId, teamName: teamName, displayName: name,
    );
  }
}

/// Keep the department identity stable even when two departments have the same
/// display name. No department or technician is fabricated by this picker.
class SupervisorTechnicianPicker extends StatelessWidget {
  const SupervisorTechnicianPicker({
    super.key,
    required this.workers,
    required this.isArabic,
    required this.department,
    required this.employeeId,
    required this.onDepartmentChanged,
    required this.onEmployeeChanged,
    this.enabled = true,
    this.reassignment = false,
    this.busyEmployeeIds,
  });
  /// فنيون لديهم مهمة لم تنتهِ: يظهرون «مشغول» ولا يمكن اختيارهم.
  /// عند تمريرها تظهر قائمة بشارات «متاح / مشغول»، وبدونها قائمة منسدلة عادية.
  final Set<String>? busyEmployeeIds;
  final List<SupervisorWorkerOption> workers;
  final bool isArabic, enabled, reassignment;
  final String? department, employeeId;
  final ValueChanged<String?> onDepartmentChanged, onEmployeeChanged;
  String t(String ar, String en) => isArabic ? ar : en;

  static String? departmentFor(List<SupervisorWorkerOption> workers, String? id) {
    for (final worker in workers) {
      if (worker.employeeId == id) return worker.teamKey;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final unique = <String, SupervisorWorkerOption>{
      for (final worker in workers) worker.employeeId: worker,
    }.values.toList();
    final departments = <String, String>{};
    for (final worker in unique) {
      final label = worker.departmentLabel(isArabic);
      if (!departments.containsKey(worker.teamKey) ||
          worker.teamName?.trim().isNotEmpty == true) {
        departments[worker.teamKey] = label;
      }
    }
    final sorted = departments.entries.toList()
      ..sort((a,b) => a.value.compareTo(b.value));
    // Distinguish different team IDs with the same display label.
    final nameCounts = <String,int>{};
    for (final team in sorted) {
      nameCounts.update(team.value, (v) => v+1, ifAbsent: () => 1);
    }
    final active = departments.containsKey(department) ? department : null;
    // المتاحون أولاً ثم المشغولون.
    int busyRank(SupervisorWorkerOption w) =>
        (busyEmployeeIds?.contains(w.employeeId) ?? false) ? 1 : 0;
    final filtered = unique.where((w) => w.teamKey == active).toList()
      ..sort((a,b) => busyRank(a) != busyRank(b)
          ? busyRank(a) - busyRank(b)
          : a.technicianLabel(isArabic).compareTo(b.technicianLabel(isArabic)));
    final allBusy = filtered.isNotEmpty && filtered.every((w) => busyRank(w) == 1);
    final selected = filtered.any((w) => w.employeeId == employeeId) ? employeeId : null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _dropdown(
        keyValue: const ValueKey('supervisor_department_picker'),
        icon: Icons.layers_outlined,
        label: t('قسم الصيانة', 'Maintenance department'),
        hint: t('اختر القسم', 'Select department'),
        value: active,
        items: [
          for (final team in sorted)
            DropdownMenuItem<String>(
              value: team.key,
              child: Text(
                nameCounts[team.value]! > 1 && team.key.startsWith('id:')
                    ? '${team.value} (#${team.key.substring(3)})'
                    : team.value,
                maxLines: 2, overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        onChanged: enabled && sorted.isNotEmpty ? (value) {
          if (value == active) return;
          onEmployeeChanged(null);
          onDepartmentChanged(value);
        } : null,
      ),
      const SizedBox(height: 12),
      if (busyEmployeeIds != null)
        _AvailabilityList(
          key: ValueKey('availability_$active'),
          workers: filtered,
          busyIds: busyEmployeeIds!,
          selected: selected,
          isArabic: isArabic,
          label: reassignment
              ? t('الفني لإعادة الإسناد', 'Reassign technician')
              : t('الفني المسؤول', 'Responsible technician'),
          hint: active == null
              ? t('اختر القسم أولاً', 'Select a department first')
              : allBusy
                  ? t('كل فنيي القسم مشغولون', 'All technicians are busy')
                  : t('اختر الفني', 'Select technician'),
          onChanged: enabled && active != null && filtered.isNotEmpty
              ? onEmployeeChanged : null,
        )
      else
      _dropdown(
        keyValue: const ValueKey('supervisor_technician_picker'),
        icon: Icons.engineering_outlined,
        label: reassignment
            ? t('الفني لإعادة الإسناد', 'Reassign technician')
            : t('الفني المسؤول', 'Responsible technician'),
        hint: active == null
            ? t('اختر القسم أولاً', 'Select a department first')
            : allBusy
                ? t('كل فنيي القسم مشغولون', 'All technicians are busy')
                : t('اختر الفني', 'Select technician'),
        value: selected,
        items: [
          for (final worker in filtered)
            DropdownMenuItem<String>(
              value: worker.employeeId,
              enabled: busyRank(worker) == 0,
              child: busyRank(worker) == 0
                  ? Text(worker.technicianLabel(isArabic),
                      maxLines: 2, overflow: TextOverflow.ellipsis)
                  : Text('${worker.technicianLabel(isArabic)} • ${t('مشغول', 'Busy')}',
                      maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: campusMuted)),
            ),
        ],
        onChanged: enabled && active != null && filtered.isNotEmpty
            ? onEmployeeChanged : null,
      ),
      if (workers.isEmpty) ...[
        const SizedBox(height: 8),
        Text(t('لا توجد أسماء فنيين متاحة', 'No technicians available'),
          style: const TextStyle(color: supervisorRed, fontSize: 12)),
      ],
    ]);
  }

  Widget _dropdown({
    required Key keyValue,
    required IconData icon,
    required String label,
    required String hint,
    required String? value,
    required List<DropdownMenuItem<String>> items,
    required ValueChanged<String?>? onChanged,
  }) => InputDecorator(
    decoration: workflowInputDecoration(label: label, icon: icon, enabled: onChanged != null).copyWith(floatingLabelBehavior: FloatingLabelBehavior.always),
    isEmpty: value == null,
    child: DropdownButtonHideUnderline(
      child: DropdownButton<String>(
        key: keyValue,
        value: value,
        isExpanded: true,
        isDense: false,
        itemHeight: null,
        menuMaxHeight: 300,
        borderRadius: BorderRadius.circular(15),
        dropdownColor: Colors.white,
        iconEnabledColor: campusGreen,
        style: const TextStyle(fontSize: 14, color: campusDark, fontWeight: FontWeight.w600),
        hint: Text(hint, style: const TextStyle(color: campusMuted, fontSize: 13)),
        disabledHint: Text(hint, style: const TextStyle(color: campusMuted, fontSize: 13)),
        items: items,
        onChanged: onChanged,
      ),
    ),
  );
}

/// قائمة الفنيين المفتوحة داخل النافذة مع حالة كل فني.
class _AvailabilityList extends StatefulWidget {
  const _AvailabilityList({
    super.key,
    required this.workers,
    required this.busyIds,
    required this.selected,
    required this.isArabic,
    required this.label,
    required this.hint,
    required this.onChanged,
  });
  final List<SupervisorWorkerOption> workers;
  final Set<String> busyIds;
  final String? selected;
  final bool isArabic;
  final String label, hint;
  final ValueChanged<String?>? onChanged;

  @override
  State<_AvailabilityList> createState() => _AvailabilityListState();
}

class _AvailabilityListState extends State<_AvailabilityList> {
  bool _open = false;

  // الاسم فقط، ونضيف الرقم إذا تكرر الاسم.
  String _name(SupervisorWorkerOption worker) {
    final name = worker.displayName;
    if (name == null ||
        widget.workers.where((w) => w.displayName == name).length > 1) {
      return worker.technicianLabel(widget.isArabic);
    }
    return name;
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onChanged != null;
    String? selectedName;
    for (final worker in widget.workers) {
      if (worker.employeeId == widget.selected) selectedName = _name(worker);
    }
    return InputDecorator(
      decoration: workflowInputDecoration(
        label: widget.label, icon: Icons.engineering_outlined, enabled: enabled,
      ).copyWith(floatingLabelBehavior: FloatingLabelBehavior.always),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        InkWell(
          key: const ValueKey('supervisor_technician_picker'),
          onTap: enabled ? () => setState(() => _open = !_open) : null,
          child: Row(children: [
            Expanded(child: Text(selectedName ?? widget.hint,
                style: TextStyle(
                  fontSize: selectedName == null ? 13 : 14,
                  fontWeight: FontWeight.w600,
                  color: selectedName == null ? campusMuted : campusDark,
                ))),
            Icon(_open ? Icons.expand_less : Icons.expand_more,
                color: enabled ? campusGreen : campusMuted),
          ]),
        ),
        if (_open && enabled) ...[
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 260),
            child: SingleChildScrollView(
              child: Column(children: [
                for (final worker in widget.workers) _row(worker),
              ]),
            ),
          ),
        ],
      ]),
    );
  }

  Widget _row(SupervisorWorkerOption worker) {
    final busy = widget.busyIds.contains(worker.employeeId);
    final selected = worker.employeeId == widget.selected;
    final color = busy ? supervisorAmber : campusGreen;
    return InkWell(
      key: ValueKey('technician_option_${worker.employeeId}'),
      onTap: busy
          ? null
          : () {
              setState(() => _open = false);
              widget.onChanged?.call(worker.employeeId);
            },
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 6),
        decoration: BoxDecoration(
          color: busy ? supervisorAmberLight.withValues(alpha: 0.4) : null,
          border: const Border(top: BorderSide(color: campusBorder)),
        ),
        child: Row(children: [
          Icon(selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
              color: busy ? campusBorder : campusGreen, size: 24),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: busy ? supervisorAmberLight : supervisorMint,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(busy ? Icons.schedule_rounded : Icons.circle,
                  size: busy ? 14 : 9, color: color),
              const SizedBox(width: 5),
              Text(
                  busy
                      ? (widget.isArabic ? 'مشغول' : 'Busy')
                      : (widget.isArabic ? 'متاح' : 'Available'),
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color)),
            ]),
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(_name(worker),
              textAlign: TextAlign.end,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 13.5, fontWeight: FontWeight.w600, color: campusDark))),
          const SizedBox(width: 6),
          const Icon(Icons.engineering_outlined, color: campusGreen, size: 20),
        ]),
      ),
    );
  }
}

InputDecoration workflowInputDecoration({
  String? label, String? hint, IconData? icon, bool enabled = true,
}) => InputDecoration(
  labelText: label, hintText: hint, enabled: enabled,
  prefixIcon: icon == null ? null : Icon(icon, color: campusGreen, size: 22),
  filled: true, fillColor: enabled ? const Color(0xFFF8FBF9) : campusBg,
  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
  labelStyle: const TextStyle(color: campusGreen, fontWeight: FontWeight.w700),
  hintStyle: const TextStyle(color: campusMuted),
  border: OutlineInputBorder(borderRadius: BorderRadius.circular(13),
    borderSide: const BorderSide(color: campusBorder)),
  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13),
    borderSide: const BorderSide(color: Color(0xFFB6D5C4))),
  disabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13),
    borderSide: const BorderSide(color: campusBorder)),
  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13),
    borderSide: const BorderSide(color: campusGreen, width: 1.5)),
);

class WorkflowHeading extends StatelessWidget {
  const WorkflowHeading({super.key, required this.label, required this.icon});
  final String label;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Row(children: [
    Container(
      padding: const EdgeInsets.all(7),
      decoration: BoxDecoration(color: supervisorMint, borderRadius: BorderRadius.circular(10)),
      child: Icon(icon, color: campusGreen, size: 22),
    ),
    const SizedBox(width: 9),
    Expanded(child: Text(label, style: const TextStyle(
      fontSize: 16, fontWeight: FontWeight.w900, color: campusDark, height: 1.3))),
  ]);
}

/// Information is readable at phone widths, without restricting the value to
/// a single line or cutting off IDs and long locations.
class WorkflowValueRow extends StatelessWidget {
  const WorkflowValueRow({super.key, required this.label, required this.value,
    required this.icon, this.tinted = false, this.stack = false});
  final String label, value;
  final IconData icon;
  final bool tinted, stack;
  @override
  Widget build(BuildContext context) {
    final title = Row(children: [
      Icon(icon, color: campusGreen, size: 21),
      const SizedBox(width: 6),
      Expanded(child: Text(label, style: const TextStyle(
        color: campusGreen, fontWeight: FontWeight.w800, fontSize: 13.5))),
    ]);
    final text = Text(value, style: const TextStyle(
      fontSize: 14, height: 1.4, color: campusDark));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: tinted ? BoxDecoration(color: supervisorMint,
        borderRadius: BorderRadius.circular(12)) : null,
      child: LayoutBuilder(builder: (context, c) {
        if (stack || c.maxWidth < 260 ||
            MediaQuery.textScalerOf(context).scale(14) > 18) {
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            title, const SizedBox(height: 5), text,
          ]);
        }
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 5, child: title),
          const SizedBox(width: 9),
          Expanded(flex: 6, child: text),
        ]);
      }),
    );
  }
}

/// Draw only simple green waves: no campus or building scene.
class WorkflowDialogBanner extends StatelessWidget {
  const WorkflowDialogBanner({super.key, required this.title,
    required this.subtitle, required this.onClose});
  final String title, subtitle;
  final VoidCallback? onClose;
  @override
  Widget build(BuildContext context) => Stack(children: [
    const Positioned(left: 0, right: 0, top: 0, height: 116,
      child: CustomPaint(painter: _DialogWaves())),
    Padding(
      padding: const EdgeInsets.fromLTRB(18, 20, 18, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Center(child: Container(
          width: 64, height: 64,
          decoration: BoxDecoration(
            color: const Color(0xFFC8E8D4),
            border: Border.all(color: Colors.white, width: 3),
            borderRadius: BorderRadius.circular(20),
            boxShadow: const [BoxShadow(color: Color(0x19074F35), blurRadius: 8, offset: Offset(0, 3))],
          ),
          child: const Icon(Icons.handyman_rounded, color: campusGreen, size: 34),
        )),
        const SizedBox(height: 9),
        Text(title, textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w900, color: campusGreen)),
        const SizedBox(height: 4),
        Text(subtitle, textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 14, height: 1.35, color: campusMuted)),
      ]),
    ),
    PositionedDirectional(top: 10, end: 10, child: Material(
      color: Colors.white, shape: const CircleBorder(),
      child: IconButton(tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
        onPressed: onClose, icon: const Icon(Icons.close, color: campusGreen),
        iconSize: 22),
    )),
  ]);
}

class _DialogWaves extends CustomPainter {
  const _DialogWaves();
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final bg = Paint()..shader = const LinearGradient(
      colors: [Color(0xFFCDEBDD), Color(0xFFA2D4B8)],
    ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, bg);
    canvas.drawPath(Path()
      ..moveTo(0, h*.57)
      ..cubicTo(w*.35, h*1.15, w*.67, h*.08, w, h*.50)
      ..lineTo(w, h)..lineTo(0,h)..close(),
      Paint()..color=const Color(0xFF82C6A0));
    canvas.drawPath(Path()
      ..moveTo(0,h*.86)
      ..cubicTo(w*.36,h*.17,w*.55,h*.84,w,h*.93)
      ..lineTo(w,h)..lineTo(0,h)..close(),
      Paint()..color=Colors.white);
  }
  @override
  bool shouldRepaint(covariant _DialogWaves oldDelegate) => false;
}

class WorkflowCaptureButton extends StatelessWidget {
  const WorkflowCaptureButton({super.key, required this.label, required this.onPressed});
  final String label;
  final VoidCallback? onPressed;
  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: const _DashedOutline(),
    child: TextButton.icon(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: supervisorPurple,
        minimumSize: const Size(double.infinity, 67),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 15),
      ),
      icon: const Icon(Icons.add_a_photo_outlined, size: 24),
      label: Text(label, textAlign: TextAlign.center),
    ),
  );
}

class _DashedOutline extends CustomPainter {
  const _DashedOutline();
  @override
  void paint(Canvas canvas, Size size) {
    final outline = Path()..addRRect(RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(.7), const Radius.circular(15)));
    final paint = Paint()..color = const Color(0xFF90B4A2)
      ..style = PaintingStyle.stroke..strokeWidth = 1.3;
    for (final metric in outline.computeMetrics()) {
      for (double start = 0; start < metric.length; start += 9) {
        canvas.drawPath(metric.extractPath(start, (start+5).clamp(0.0, metric.length).toDouble()), paint);
      }
    }
  }
  @override
  bool shouldRepaint(covariant _DashedOutline oldDelegate) => false;
}

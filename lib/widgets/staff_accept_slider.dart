import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/material.dart';

import 'campus_design.dart';

/// The thumb must be deliberately dragged from left to right. A tap or
/// incomplete swipe never accepts a task. The parent is responsible for the
/// authenticated request and for changing the task state after success.
class StaffAcceptSlider extends StatefulWidget {
  const StaffAcceptSlider({
    super.key,
    required this.isArabic,
    required this.onAccept,
    this.busy = false,
  });

  final bool isArabic;
  final Future<void> Function() onAccept;
  final bool busy;

  @override
  State<StaffAcceptSlider> createState() => _StaffAcceptSliderState();
}

class _StaffAcceptSliderState extends State<StaffAcceptSlider> {
  double _progress = 0;
  bool _dragging = false;
  bool _committing = false;

  bool get _disabled => widget.busy || _committing;

  String t(String ar, String en) => widget.isArabic ? ar : en;

  Future<void> _commit() async {
    if (_disabled) return;
    setState(() {
      _committing = true;
      _dragging = false;
      _progress = 1;
    });
    try {
      await widget.onAccept();
    } finally {
      if (mounted) {
        setState(() {
          _progress = 0;
          _committing = false;
        });
      }
    }
  }

  // Screen readers and keyboard users have an explicit confirmation route.
  // A normal touch on the circular thumb does not accept the task.
  Future<void> _accessibleConfirm() async {
    if (_disabled) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t('تأكيد قبول المهمة', 'Confirm task acceptance')),
        content: Text(t(
          'هل تريد قبول المهمة والبدء بالتنفيذ؟',
          'Accept this task and start work?',
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(t('إلغاء', 'Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(t('قبول المهمة', 'Accept task')),
          ),
        ],
      ),
    );
    if (mounted && confirmed == true) await _commit();
  }

  void _reset() {
    if (!mounted || _disabled) return;
    setState(() {
      _dragging = false;
      _progress = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.of(context).disableAnimations;
    final scale = MediaQuery.textScalerOf(context).scale(13);
    final height = (64.0 + (scale - 13).clamp(0.0, 28.0) * 2).toDouble();
    final label = t(
      'اسحب لليمين لقبول البلاغ والتوجه للموقع',
      'Slide right to accept and start work',
    );

    return Semantics(
      button: true,
      enabled: !_disabled,
      label: label,
      onTap: _disabled ? null : _accessibleConfirm,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          final thumb = (w - 14).clamp(32.0, 52.0).toDouble();
          const inset = 7.0;
          final travel = (w - thumb - inset * 2).clamp(1.0, double.infinity).toDouble();
          return DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(height / 2),
              gradient: const LinearGradient(
                colors: [Color(0xFF176B42), Color(0xFF074B30)],
              ),
              border: Border.all(color: Colors.white, width: 2),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x29045333),
                  blurRadius: 11,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: SizedBox(
              height: height,
              child: Stack(
                textDirection: TextDirection.ltr,
                children: [
                  Positioned(
                    left: thumb + inset + 10,
                    right: 12,
                    top: 0,
                    bottom: 0,
                    child: Center(
                      child: ExcludeSemantics(
                        child: Text(
                          _disabled ? t('جاري القبول...', 'Accepting...') : label,
                          textDirection: widget.isArabic
                              ? TextDirection.rtl
                              : TextDirection.ltr,
                          textAlign: TextAlign.center,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                            height: 1.25,
                          ),
                        ),
                      ),
                    ),
                  ),
                  AnimatedPositioned(
                    duration: reduced || _dragging
                        ? Duration.zero
                        : const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    left: inset + travel * _progress,
                    top: (height - thumb) / 2,
                    width: thumb,
                    height: thumb,
                    child: FocusableActionDetector(
                      enabled: !_disabled,
                      actions: <Type, Action<Intent>>{
                        ActivateIntent: CallbackAction<ActivateIntent>(
                          onInvoke: (_) {
                            _accessibleConfirm();
                            return null;
                          },
                        ),
                      },
                      child: GestureDetector(
                        key: const ValueKey('staff_accept_thumb'),
                        behavior: HitTestBehavior.opaque,
                        dragStartBehavior: DragStartBehavior.down,
                        onHorizontalDragStart: _disabled
                            ? null
                            : (_) => setState(() => _dragging = true),
                        onHorizontalDragUpdate: _disabled
                            ? null
                            : (details) {
                                setState(() {
                                  _progress = (_progress + details.delta.dx / travel)
                                      .clamp(0.0, 1.0)
                                      .toDouble();
                                });
                              },
                        onHorizontalDragCancel: _reset,
                        onHorizontalDragEnd: _disabled
                            ? null
                            : (_) {
                                if (_progress >= .88) {
                                  _commit();
                                } else {
                                  _reset();
                                }
                              },
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: const Color(0xFFF4FBF5),
                            shape: BoxShape.circle,
                            boxShadow: const [
                              BoxShadow(color: Color(0x26033F27), blurRadius: 4),
                            ],
                          ),
                          child: Center(
                            child: _disabled
                                ? const SizedBox.square(
                                    dimension: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: campusGreen,
                                    ),
                                  )
                                : const Icon(
                                    Icons.keyboard_double_arrow_right_rounded,
                                    color: campusGreen,
                                    size: 30,
                                  ),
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
}

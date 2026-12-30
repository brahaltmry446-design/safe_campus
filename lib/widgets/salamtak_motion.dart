import 'package:flutter/material.dart';

Duration salamtakMotionDuration(BuildContext context, Duration normal) =>
    MediaQuery.of(context).disableAnimations ? Duration.zero : normal;

/// A finite, lightweight entrance on the dashboard after session changes.
/// The existing session-keyed MaterialApp still disposes all old routes.
class SalamtakScreenEntrance extends StatelessWidget {
  const SalamtakScreenEntrance({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: salamtakMotionDuration(context, const Duration(milliseconds: 220)),
      curve: Curves.easeOutCubic,
      child: child,
      builder: (_, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, (1 - value) * 7),
          child: child,
        ),
      ),
    );
  }
}

/// Small slide/fade for Flutter page transitions. Keep Cupertino's standard
/// transitions (including back gestures) on native iOS.
class SalamtakPageTransitionsBuilder extends PageTransitionsBuilder {
  const SalamtakPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.of(context).disableAnimations) return child;
    final curved = animation.drive(CurveTween(curve: Curves.easeOutCubic));
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: curved.drive(
          Tween<Offset>(begin: const Offset(0, .022), end: Offset.zero),
        ),
        child: child,
      ),
    );
  }
}

/// Material ink, keyboard focus and brief scale feedback are confined to the
/// button; no animation runs continuously while the user is idle.
class SalamtakPressButton extends StatefulWidget {
  const SalamtakPressButton({
    super.key,
    required this.onPressed,
    required this.child,
  });

  final VoidCallback? onPressed;
  final Widget child;

  @override
  State<SalamtakPressButton> createState() => _SalamtakPressButtonState();
}

class _SalamtakPressButtonState extends State<SalamtakPressButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final reduced = MediaQuery.of(context).disableAnimations;
    final radius = BorderRadius.circular(16);
    return Semantics(
      button: true,
      enabled: enabled,
      child: AnimatedScale(
        scale: _pressed && enabled && !reduced ? .975 : 1,
        duration: salamtakMotionDuration(context, const Duration(milliseconds: 100)),
        curve: Curves.easeOutCubic,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            boxShadow: const [
              BoxShadow(color: Color(0x16065335), blurRadius: 10, offset: Offset(0, 4)),
            ],
          ),
          child: Material(
            color: const Color(0xFF075536),
            borderRadius: radius,
            clipBehavior: Clip.antiAlias,
            child: Ink(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: enabled
                      ? const [Color(0xFF247D4D), Color(0xFF064C32)]
                      : const [Color(0xFF487B60), Color(0xFF32664E)],
                ),
              ),
              child: InkWell(
                onTap: widget.onPressed,
                onHighlightChanged: (value) {
                  if (mounted) setState(() => _pressed = value);
                },
                borderRadius: radius,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 53),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    child: DefaultTextStyle.merge(
                      style: const TextStyle(color: Colors.white),
                      child: IconTheme(
                        data: const IconThemeData(color: Colors.white),
                        child: widget.child,
                      ),
                    ),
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

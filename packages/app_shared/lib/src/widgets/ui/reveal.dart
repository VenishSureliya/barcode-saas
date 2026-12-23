import 'package:flutter/widgets.dart';

import '../../theme/motion.dart';

/// Runs one entrance for every [Reveal] beneath it.
///
/// A page with twelve sections should not own twelve tickers or twelve
/// staggered delays. One short controller drives the whole page once, and
/// stops as soon as it has settled.
class RevealGroup extends StatefulWidget {
  const RevealGroup({required this.child, super.key});

  final Widget child;

  @override
  State<RevealGroup> createState() => _RevealGroupState();
}

class _RevealGroupState extends State<RevealGroup>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: Motion.slow,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      _controller.value = 1;
    } else if (_controller.status == AnimationStatus.dismissed) {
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
    return _RevealScope(animation: _controller, child: widget.child);
  }
}

class _RevealScope extends InheritedWidget {
  const _RevealScope({required this.animation, required super.child});

  final Animation<double> animation;

  static Animation<double>? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_RevealScope>()?.animation;

  @override
  bool updateShouldNotify(_RevealScope oldWidget) =>
      oldWidget.animation != animation;
}

/// Fades and lifts its child once, when the page first appears.
///
/// One reveal per page: every [Reveal] in the same [RevealGroup] rises
/// together, with no stagger. Under reduced motion the child is drawn
/// immediately.
class Reveal extends StatelessWidget {
  const Reveal({required this.child, this.distance = 8, super.key});

  final Widget child;

  /// How far the child travels, in logical pixels. Small: this is a settle,
  /// not a slide.
  final double distance;

  @override
  Widget build(BuildContext context) {
    final Animation<double>? controller = _RevealScope.maybeOf(context);
    if (controller == null || Motion.reduced(context)) return child;

    return AnimatedBuilder(
      animation: controller,
      builder: (BuildContext context, Widget? child) {
        final double t = Motion.standard.transform(controller.value);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, (1 - t) * distance),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}

/// Draws a hairline from left to right once, in the brand blue.
///
/// The same idea as a proofing mark on a printed page: a short rule under a
/// heading that shows the page has started. It is decoration only, so it is
/// excluded from the accessibility tree.
class RuleReveal extends StatelessWidget {
  const RuleReveal({
    required this.width,
    required this.color,
    this.thickness = 2,
    super.key,
  });

  final double width;
  final Color color;
  final double thickness;

  @override
  Widget build(BuildContext context) {
    final Animation<double>? controller = _RevealScope.maybeOf(context);
    if (controller == null || Motion.reduced(context)) {
      return _bar(1);
    }
    return AnimatedBuilder(
      animation: controller,
      builder: (BuildContext context, Widget? child) {
        return _bar(Motion.standard.transform(controller.value));
      },
    );
  }

  Widget _bar(double t) {
    return ExcludeSemantics(
      child: Align(
        alignment: Alignment.centerLeft,
        child: SizedBox(
          height: thickness,
          width: width,
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: t.clamp(0.0, 1.0),
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: color,
                shape: const RoundedSuperellipseBorder(
                  borderRadius: BorderRadius.all(Radius.circular(2)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

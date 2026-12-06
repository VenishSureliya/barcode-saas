import 'package:flutter/widgets.dart';

import '../../theme/motion.dart';

/// Runs one entrance for every [Reveal] beneath it.
///
/// A page with twelve sections should not own twelve tickers. One controller
/// drives them all, and each child takes a slice of it, so the stagger costs a
/// single animation and stops as soon as the page has settled.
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
    duration: Motion.reveal,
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

  static Animation<double>? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<_RevealScope>()
      ?.animation;

  @override
  bool updateShouldNotify(_RevealScope oldWidget) =>
      oldWidget.animation != animation;
}

/// Fades and lifts its child once, when the page first appears.
///
/// [order] sets its place in the stagger; leave it out for a section that
/// should arrive with the page rather than after it. Under reduced motion the
/// child is drawn immediately.
class Reveal extends StatelessWidget {
  const Reveal({
    required this.child,
    this.order = 0,
    this.distance = 14,
    super.key,
  });

  final Widget child;
  final int order;

  /// How far the child travels, in logical pixels. Small: this is a settle,
  /// not a slide.
  final double distance;

  @override
  Widget build(BuildContext context) {
    final Animation<double>? controller = _RevealScope.maybeOf(context);
    if (controller == null || Motion.reduced(context)) return child;

    final double start = (order * 0.055).clamp(0.0, 0.5);
    final Interval interval = Interval(start, 1, curve: Motion.ground);

    return AnimatedBuilder(
      animation: controller,
      builder: (BuildContext context, Widget? child) {
        final double t = interval.transform(controller.value);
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
    this.order = 0,
    super.key,
  });

  final double width;
  final Color color;
  final double thickness;
  final int order;

  @override
  Widget build(BuildContext context) {
    final Animation<double>? controller = _RevealScope.maybeOf(context);
    if (controller == null || Motion.reduced(context)) {
      return _bar(1);
    }
    final double start = (order * 0.055).clamp(0.0, 0.5);
    final Interval interval = Interval(start, 1, curve: Motion.ground);
    return AnimatedBuilder(
      animation: controller,
      builder: (BuildContext context, Widget? child) {
        return _bar(interval.transform(controller.value));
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

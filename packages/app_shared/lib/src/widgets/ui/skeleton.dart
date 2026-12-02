import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import '../../theme/motion.dart';

/// Placeholder shapes for content that has not arrived yet.
///
/// A read reserves its space before the answer comes back, so the page never
/// jumps and nobody watches a spinner. The shapes are built from the same
/// components as the real screen: a table keeps its headings, a panel keeps
/// its title, and only the cells and figures that are still unknown become
/// grey bars.
///
/// One [Skeleton] region drives every shape beneath it, so a whole page of
/// placeholders costs a single ticker. The shimmer is suppressed when the
/// platform asks for reduced motion; the shapes stay as still, readable
/// placeholders.
class Skeleton extends StatefulWidget {
  const Skeleton({required this.child, super.key});

  final Widget child;

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shimmer = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );
  bool _running = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final bool reduced = Motion.reduced(context);
    if (reduced && _running) {
      _running = false;
      _shimmer.stop();
    } else if (!reduced && !_running) {
      _running = true;
      _shimmer.repeat();
    }
  }

  @override
  void dispose() {
    _shimmer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _ShimmerScope(animation: _shimmer, child: widget.child);
  }
}

class _ShimmerScope extends InheritedWidget {
  const _ShimmerScope({required this.animation, required super.child});

  final Animation<double> animation;

  static Animation<double>? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_ShimmerScope>()?.animation;

  @override
  bool updateShouldNotify(_ShimmerScope oldWidget) =>
      oldWidget.animation != animation;
}

/// One placeholder shape.
///
/// Without a width it fills the space it is given, which is what a row of text
/// or a chart block needs. A width makes it a standalone mark, such as the line
/// under the brand while the session loads.
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({this.width, this.height = 12, this.radius, super.key});

  final double? width;
  final double height;

  /// Rounded ends are the default because text placeholders read as bars, not
  /// as disabled fields. Pass a corner radius for larger blocks.
  final BorderRadius? radius;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;
    // A touch darker than `muted`: placeholders have to be noticed as loading,
    // not mistaken for a very quiet border.
    final Color base = Color.lerp(scheme.muted, scheme.border, 0.7)!;
    final Color highlight = theme.brightness == Brightness.dark
        ? Color.lerp(base, scheme.background, 0.6)!
        : Color.lerp(base, scheme.card, 0.9)!;
    final BorderRadius shape =
        radius ?? BorderRadius.circular(height <= 16 ? height / 2 : 8);

    final Widget box = SizedBox(
      width: width,
      height: height,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: base,
          shape: AppTheme.squircle(radius: shape),
        ),
      ),
    );

    final Animation<double>? animation = _ShimmerScope.maybeOf(context);
    if (animation == null || Motion.reduced(context)) return box;

    return AnimatedBuilder(
      animation: animation,
      builder: (BuildContext context, Widget? child) {
        // The band crosses from outside the left edge to outside the right, so
        // the loop restarts while it is invisible instead of snapping back on
        // screen.
        final double centre = -1.8 + 3.6 * animation.value;
        return DecoratedBox(
          decoration: ShapeDecoration(
            shape: AppTheme.squircle(radius: shape),
            gradient: LinearGradient(
              begin: Alignment(centre - 0.7, 0),
              end: Alignment(centre + 0.7, 0),
              colors: <Color>[base, highlight, base],
              stops: const <double>[0.4, 0.5, 0.6],
            ),
          ),
          child: child,
        );
      },
      child: box,
    );
  }
}

/// A bar standing in for one line of text.
///
/// [width] is the fraction of the space the line is given, so a name and a
/// timestamp keep their proportions instead of every placeholder becoming a
/// full-width block. Set [align] to line a figure up with the numbers around
/// it.
class SkeletonLine extends StatelessWidget {
  const SkeletonLine({
    this.width = 1,
    this.height = 12,
    this.align = Alignment.centerLeft,
    super.key,
  });

  final double width;
  final double height;
  final Alignment align;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: align,
      child: FractionallySizedBox(
        widthFactor: width.clamp(0.0, 1.0),
        child: SkeletonBox(height: height),
      ),
    );
  }
}

/// A pill: the shape of a badge or a chip whose label is not known yet.
class SkeletonPill extends StatelessWidget {
  const SkeletonPill({this.width = 64, this.height = 22, super.key});

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SkeletonBox(
      width: width,
      height: height,
      radius: BorderRadius.circular(height / 2),
    );
  }
}

import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import '../../theme/motion.dart';

/// Placeholder shapes for content that has not arrived yet.
///
/// A read reserves its space before the answer comes back, so the page never
/// jumps and nobody watches a spinner: the grey shapes become the rows in
/// place. One [Skeleton] region drives every shape beneath it, so a whole panel
/// of placeholders costs a single ticker.
///
/// The shimmer is suppressed when the platform asks for reduced motion; the
/// shapes stay as still, readable placeholders.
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
        decoration: BoxDecoration(color: base, borderRadius: shape),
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
          decoration: BoxDecoration(
            borderRadius: shape,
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

/// A panel-shaped placeholder: a short heading, the large block that becomes a
/// chart or a table, and the rows beneath it.
///
/// It adapts to the height the page reserved. A short strip gets rows only; a
/// tall page gets the block and fills the rest with rows, so the placeholder
/// never overflows the space the real content will take.
class SkeletonPanel extends StatelessWidget {
  const SkeletonPanel({super.key});

  static const double _line = 12;
  static const double _heading = 14;
  static const double _rowGap = Space.lg;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double height = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : 140;

        final List<Widget> children = <Widget>[];
        double used = 0;

        if (height >= 112) {
          children.add(const _Line(fraction: 0.26, height: _heading));
          used = _heading + Space.md;
        }

        final double left = height - used;
        if (left >= 132) {
          final double block = (left * 0.42).clamp(64.0, 176.0);
          children.add(
            SkeletonBox(height: block, radius: BorderRadius.circular(8)),
          );
          children.add(const SizedBox(height: Space.md));
          used += block + Space.md;
        }

        final int rows = (height - used + _rowGap) ~/ (_line + _rowGap);
        for (int i = 0; i < rows.clamp(1, 9); i++) {
          children.add(_Row(index: i));
          if (i < rows - 1) children.add(const SizedBox(height: _rowGap));
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        );
      },
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.fraction, required this.height});

  final double fraction;
  final double height;

  @override
  Widget build(BuildContext context) {
    return FractionallySizedBox(
      alignment: Alignment.centerLeft,
      widthFactor: fraction,
      child: SkeletonBox(height: height),
    );
  }
}

/// Table-like rows: a wide first cell and two shorter figures, with the widths
/// varied row by row so the placeholder reads as content rather than a pattern.
class _Row extends StatelessWidget {
  const _Row({required this.index});

  final int index;

  static const List<List<int>> _cells = <List<int>>[
    <int>[5, 2, 2],
    <int>[6, 1, 2],
    <int>[4, 2, 3],
    <int>[7, 2, 1],
  ];

  @override
  Widget build(BuildContext context) {
    final List<int> cells = _cells[index % _cells.length];

    return Row(
      children: <Widget>[
        Expanded(flex: cells[0], child: const SkeletonBox()),
        const SizedBox(width: Space.lg),
        Expanded(flex: cells[1], child: const SkeletonBox()),
        const SizedBox(width: Space.lg),
        Expanded(flex: cells[2], child: const SkeletonBox()),
      ],
    );
  }
}

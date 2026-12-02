import 'dart:math' as math;

import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import '../ui/skeleton.dart';

/// Weekly revenue as bars, drawn from theme colours only.
///
/// A charting package would add ~1 MB and its own theming layer for one chart,
/// so this is layout instead. The bars grow once on first paint, then stay
/// still; the whole plot is one semantics node with a written summary, because
/// a screen reader cannot interrogate painted bars.
///
/// The average is drawn as a dashed rule rather than another series: it answers
/// "is this week normal?" without adding a legend or a second colour.
class SalesChart extends StatefulWidget {
  const SalesChart({required this.points, this.plotHeight = 190, super.key});

  final List<TrendPoint> points;
  final double plotHeight;

  @override
  State<SalesChart> createState() => _SalesChartState();
}

class _SalesChartState extends State<SalesChart>
    with SingleTickerProviderStateMixin {
  late final AnimationController _entrance = AnimationController(
    vsync: this,
    duration: Motion.slow,
  );
  late final Animation<double> _grow = CurvedAnimation(
    parent: _entrance,
    curve: Motion.emphasized,
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (Motion.reduced(context)) {
      _entrance.value = 1;
    } else {
      _entrance.forward();
    }
  }

  @override
  void dispose() {
    _entrance.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;
    final List<Color> palette = ChartPalette.of(context);
    final List<TrendPoint> points = widget.points;

    if (points.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.xl),
        child: Text('No sales recorded yet.', style: theme.muted),
      );
    }

    final List<String> labels = points
        .map((TrendPoint point) => DateFormat('d MMM').format(point.weekStart))
        .toList();

    final int peak = math.max(
      1,
      points.map((TrendPoint point) => point.revenuePaise).reduce(math.max),
    );
    final int total = points.fold<int>(
      0,
      (int sum, TrendPoint point) => sum + point.revenuePaise,
    );
    // An all-zero series has nothing to plot: peak would become one paisa and
    // the axis would read "₹0.01" over an empty grid, which looks like a bug.
    if (total == 0) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.xl),
        child: Text(
          'No sales recorded in these weeks yet.',
          style: theme.muted,
        ),
      );
    }

    final int average = total ~/ points.length;
    final TrendPoint best = points.reduce(
      (TrendPoint a, TrendPoint b) => a.revenuePaise >= b.revenuePaise ? a : b,
    );
    final String bestLabel = DateFormat('d MMM').format(best.weekStart);

    // Axis labels grow with the text setting, so the gutter widens and the plot
    // gets a little taller instead of the labels wrapping under themselves.
    final double textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final double axisWidth = (42 * textScale).clamp(42, 96);
    final double plotHeight = widget.plotHeight * textScale.clamp(1, 1.35);

    return Semantics(
      label: 'Weekly revenue, last ${points.length} weeks',
      value:
          'Total ${formatPaise(total)}. Average ${formatPaise(average)}. '
          'Best week $bestLabel at ${formatPaise(best.revenuePaise)}.',
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: _grow,
            builder: (BuildContext context, Widget? child) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  SizedBox(
                    height: plotHeight,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        SizedBox(
                          width: axisWidth,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: <Widget>[
                              for (int step = 2; step >= 0; step--)
                                Text(
                                  compactPaise(peak * step ~/ 2),
                                  maxLines: 1,
                                  softWrap: false,
                                  style: theme.tiny.copyWith(fontSize: 11),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: Space.sm),
                        Expanded(
                          child: LayoutBuilder(
                            builder: (BuildContext context, BoxConstraints constraints) {
                              final double height = constraints.maxHeight;
                              return Stack(
                                children: <Widget>[
                                  for (int step = 0; step <= 2; step++)
                                    Positioned(
                                      top: height * step / 2,
                                      left: 0,
                                      right: 0,
                                      child: Container(
                                        height: 1,
                                        color: step == 2
                                            ? scheme.border
                                            : scheme.border.withValues(
                                                alpha: 0.55,
                                              ),
                                      ),
                                    ),
                                  // The average sits above the bars as a
                                  // reference rule: the bars stay solid,
                                  // and the eye can still see the line it
                                  // is being compared with.
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: <Widget>[
                                      for (int i = 0; i < points.length; i++)
                                        Expanded(
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 3,
                                            ),
                                            child: ShadTooltip(
                                              builder: (_) => Text(
                                                '${labels[i]} · '
                                                '${compactPaise(points[i].revenuePaise)}',
                                              ),
                                              child: Align(
                                                alignment:
                                                    Alignment.bottomCenter,
                                                child: Container(
                                                  key: ValueKey<String>(
                                                    'bar-${labels[i]}',
                                                  ),
                                                  height:
                                                      height *
                                                      points[i].revenuePaise /
                                                      peak *
                                                      _grow.value,
                                                  decoration: ShapeDecoration(
                                                    // The current week is
                                                    // the accent; history
                                                    // steps back one tone.
                                                    color:
                                                        i == points.length - 1
                                                        ? palette[0]
                                                        : palette[2],
                                                    shape: RoundedSuperellipseBorder(
                                                      borderRadius:
                                                          const BorderRadius.vertical(
                                                            top:
                                                                Radius.circular(
                                                                  4,
                                                                ),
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
                                  Positioned(
                                    top: height * (1 - average / peak),
                                    left: 0,
                                    right: 0,
                                    child: _DashedRule(
                                      color: scheme.mutedForeground.withValues(
                                        alpha: 0.5,
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    top: height * (1 - average / peak) - 14,
                                    left: 0,
                                    child: Text(
                                      'avg',
                                      style: theme.tiny.copyWith(
                                        fontSize: 10,
                                        color: scheme.mutedForeground,
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                  Padding(
                    padding: EdgeInsets.only(left: axisWidth + Space.sm),
                    child: LayoutBuilder(
                      builder:
                          (BuildContext context, BoxConstraints constraints) {
                            // Narrow phones have ~20 px per bar: "7 Sep" would
                            // wrap under its own bar, so drop the month and
                            // keep the day only.
                            final bool showMonth =
                                constraints.maxWidth / points.length >= 34;

                            return Row(
                              children: <Widget>[
                                for (int i = 0; i < points.length; i++)
                                  Expanded(
                                    child: Text(
                                      i % 3 == 0 || i == points.length - 1
                                          ? showMonth
                                                ? labels[i]
                                                : labels[i].split(' ').first
                                          : '',
                                      textAlign: TextAlign.center,
                                      maxLines: 1,
                                      softWrap: false,
                                      style: theme.tiny.copyWith(fontSize: 11),
                                    ),
                                  ),
                              ],
                            );
                          },
                    ),
                  ),
                  const SizedBox(height: Space.md),
                  // The dashed rule is only useful if its value is written
                  // down; these two figures are that sentence.
                  Wrap(
                    spacing: Space.lg,
                    runSpacing: Space.xs,
                    children: <Widget>[
                      Text(
                        'Average ${compactPaise(average)}',
                        style: theme.tiny,
                      ),
                      Text(
                        'Best $bestLabel · ${compactPaise(best.revenuePaise)}',
                        style: theme.tiny,
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// The plot before its weeks arrive.
///
/// The axis stubs, the bars and the two footnotes are the same three parts the
/// chart draws, at the same height, so the panel does not resize when the
/// trend lands. Bar heights are fixed and uneven: an even row of bars would
/// read as an empty chart rather than a business.
class SalesChartSkeleton extends StatelessWidget {
  const SalesChartSkeleton({this.plotHeight = 190, this.weeks = 12, super.key});

  final double plotHeight;
  final int weeks;

  static const List<double> _heights = <double>[
    0.34,
    0.52,
    0.44,
    0.68,
    0.56,
    0.76,
    0.5,
    0.86,
    0.6,
    0.8,
    0.46,
    0.95,
  ];

  @override
  Widget build(BuildContext context) {
    const double axisWidth = 42;

    return ExcludeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SizedBox(
            height: plotHeight,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                SizedBox(
                  width: axisWidth,
                  child: const Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: <Widget>[
                      SkeletonLine(width: 0.85, height: 9),
                      SkeletonLine(width: 0.7, height: 9),
                      SkeletonLine(width: 0.85, height: 9),
                    ],
                  ),
                ),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: <Widget>[
                      for (int i = 0; i < weeks; i++)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 3),
                            child: LayoutBuilder(
                              builder:
                                  (
                                    BuildContext context,
                                    BoxConstraints constraints,
                                  ) => Align(
                                    alignment: Alignment.bottomCenter,
                                    child: SkeletonBox(
                                      width: double.infinity,
                                      height:
                                          constraints.maxHeight *
                                          _heights[i % _heights.length],
                                      radius: const BorderRadius.vertical(
                                        top: Radius.circular(4),
                                      ),
                                    ),
                                  ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: Space.sm),
          Padding(
            padding: const EdgeInsets.only(left: axisWidth + Space.sm),
            child: Row(
              children: <Widget>[
                for (int i = 0; i < weeks; i++)
                  Expanded(
                    child: i % 3 == 0 || i == weeks - 1
                        ? const Center(
                            child: SkeletonLine(width: 0.62, height: 9),
                          )
                        : const SizedBox.shrink(),
                  ),
              ],
            ),
          ),
          const SizedBox(height: Space.md),
          const Wrap(
            spacing: Space.lg,
            runSpacing: Space.xs,
            children: <Widget>[
              SkeletonBox(width: 104, height: 9),
              SkeletonBox(width: 148, height: 9),
            ],
          ),
        ],
      ),
    );
  }
}

/// A one-pixel rule broken into 3 px dashes.
class _DashedRule extends StatelessWidget {
  const _DashedRule({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 1,
      width: double.infinity,
      child: CustomPaint(painter: _DashPainter(color)),
    );
  }
}

class _DashPainter extends CustomPainter {
  const _DashPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()..color = color;
    for (double x = 0; x < size.width; x += 6) {
      canvas.drawRect(Rect.fromLTWH(x, 0, 3, 1), paint);
    }
  }

  @override
  bool shouldRepaint(_DashPainter oldDelegate) => oldDelegate.color != color;
}

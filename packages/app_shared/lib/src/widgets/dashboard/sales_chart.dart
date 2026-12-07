import 'dart:math' as math;

import 'package:app_core/app_core.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import '../ui/app_surface.dart';

/// Weekly revenue as a line, drawn from theme colours only.
///
/// A charting package would add ~1 MB and its own theming layer for one chart,
/// so this is a painter instead. Revenue is a value over time, and a line reads
/// the direction and the rate of change more directly than twelve bars: the
/// eye follows the slope instead of comparing heights.
///
/// One series, one colour, no legend. The line draws once from left to right on
/// first paint, then stays still; the whole plot is one semantics node with a
/// written summary, because a screen reader cannot interrogate a painted line.
///
/// The average is a dashed rule rather than a second series: it answers "is
/// this week normal?" without adding a legend or a second colour.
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

  /// The week under the pointer, or null when the pointer is off the plot.
  int? _hovered;

  @override
  void didUpdateWidget(covariant SalesChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A shorter series would leave the crosshair on a week that no longer
    // exists; dropping it is safer than clamping to a stale index.
    if (oldWidget.points.length != widget.points.length) _hovered = null;
  }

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
    final List<int> values = points
        .map((TrendPoint point) => point.revenuePaise)
        .toList();

    final int peak = math.max(1, values.reduce(math.max));
    final int total = values.fold<int>(0, (int sum, int value) => sum + value);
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
                            builder:
                                (
                                  BuildContext context,
                                  BoxConstraints box,
                                ) {
                                  final double plotWidth = box.maxWidth;
                                  final int? hovered =
                                      _hovered != null &&
                                          _hovered! < values.length
                                      ? _hovered
                                      : null;
                                  final double? hoverX = hovered == null
                                      ? null
                                      : plotWidth * (hovered + .5) /
                                            values.length;

                                  return MouseRegion(
                                    // One listener for the whole plot. Twelve
                                    // tooltips, one per column, meant the old
                                    // card flickered as the pointer crossed
                                    // from column to column: each one closed
                                    // while the next opened in the same spot.
                                    // A single crosshair updates in place
                                    // instead, and the value is shown in a
                                    // fixed corner so nothing jumps.
                                    onHover: (PointerHoverEvent event) {
                                      if (plotWidth <= 0) return;
                                      final int index =
                                          (event.localPosition.dx /
                                                  plotWidth *
                                                  values.length)
                                              .floor()
                                              .clamp(0, values.length - 1);
                                      if (index != _hovered) {
                                        setState(() => _hovered = index);
                                      }
                                    },
                                    onExit: (_) {
                                      if (_hovered != null) {
                                        setState(() => _hovered = null);
                                      }
                                    },
                                    child: Stack(
                                      clipBehavior: Clip.none,
                                      children: <Widget>[
                                        for (int step = 0; step <= 2; step++)
                                          Positioned(
                                            top: plotHeight * step / 2,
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
                                        // The average sits above the grid
                                        // but under the line as a reference
                                        // rule: the line stays solid, and the
                                        // eye can still see the level it is
                                        // being compared with.
                                        Positioned(
                                          top: _plotY(
                                            average,
                                            peak,
                                            plotHeight,
                                          ),
                                          left: 0,
                                          right: 0,
                                          child: _DashedRule(
                                            color: scheme.mutedForeground
                                                .withValues(alpha: 0.5),
                                          ),
                                        ),
                                        Positioned(
                                          // Clamped so the label stays inside
                                          // the plot when the average is close
                                          // to the peak.
                                          top:
                                              (_plotY(
                                                        average,
                                                        peak,
                                                        plotHeight,
                                                      ) -
                                                      14)
                                                  .clamp(0, plotHeight - 14),
                                          left: 0,
                                          child: Text(
                                            'avg',
                                            style: theme.tiny.copyWith(
                                              fontSize: 10,
                                              color: scheme.mutedForeground,
                                            ),
                                          ),
                                        ),
                                        Positioned.fill(
                                          child: TrendLine(
                                            values: values,
                                            progress: _grow.value,
                                            color: scheme.primary,
                                            surface: scheme.card,
                                          ),
                                        ),
                                        if (hovered != null && hoverX != null)
                                          Positioned(
                                            left: hoverX - .5,
                                            top: 0,
                                            bottom: 0,
                                            child: Container(
                                              width: 1,
                                              color: scheme.primary.withValues(
                                                alpha: .28,
                                              ),
                                            ),
                                          ),
                                        if (hovered != null && hoverX != null)
                                          Positioned(
                                            left: hoverX - 5.5,
                                            top:
                                                _plotY(
                                                  values[hovered],
                                                  peak,
                                                  plotHeight,
                                                ) -
                                                5.5,
                                            child: Container(
                                              width: 11,
                                              height: 11,
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                color: scheme.primary,
                                                border: Border.all(
                                                  color: scheme.card,
                                                  width: 2,
                                                ),
                                              ),
                                            ),
                                          ),
                                        if (hovered != null)
                                          Positioned(
                                            top: 0,
                                            right: 0,
                                            child: IgnorePointer(
                                              child: AppSurface(
                                                color: scheme.background,
                                                radius: AppTheme.radius,
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: Space.sm,
                                                      vertical: 2,
                                                    ),
                                                child: Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: <Widget>[
                                                    Text(
                                                      labels[hovered],
                                                      style: theme.tiny,
                                                    ),
                                                    const SizedBox(
                                                      width: Space.xs,
                                                    ),
                                                    Text(
                                                      formatPaise(
                                                        values[hovered],
                                                      ),
                                                      style: theme.tiny.copyWith(
                                                        color: scheme
                                                            .foreground,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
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
                            // Narrow phones get ~24 px per point: "15 Sep"
                            // does not fit its own column, so the month
                            // becomes a number ("15/9") and every label is
                            // given three columns to sit in, centred under
                            // its dot. Only every third column is labelled,
                            // so the boxes never touch.
                            final double column =
                                constraints.maxWidth / points.length;
                            final bool showMonth = column >= 34;
                            // Every third week is labelled when the month fits
                            // in the column; on a phone that would put four
                            // dates in 280 px, so only every sixth is printed
                            // and the latest week still gets one.
                            final int stride = showMonth ? 3 : 6;
                            final double labelBox = column * stride;
                            final TextStyle axisStyle = theme.tiny.copyWith(
                              fontSize: 11,
                            );

                            // The row is exactly one line tall at whatever
                            // text scale is active, measured rather than
                            // guessed so 200 % text does not clip.
                            final TextPainter ruler =
                                TextPainter(
                                  text: TextSpan(
                                    text: labels.first,
                                    style: axisStyle,
                                  ),
                                  textDirection: TextDirection.ltr,
                                  textScaler: MediaQuery.textScalerOf(context),
                                  maxLines: 1,
                                )..layout();
                            final double labelHeight = ruler.height;
                            ruler.dispose();

                            return SizedBox(
                              height: labelHeight,
                              child: Stack(
                                clipBehavior: Clip.none,
                                children: <Widget>[
                                  for (int i = 0; i < points.length; i++)
                                    if (i % stride == 0 ||
                                        i == points.length - 1)
                                      Positioned(
                                        left: _labelLeft(
                                          i,
                                          points.length,
                                          constraints.maxWidth,
                                          labelBox,
                                        ),
                                        top: 0,
                                        width: labelBox,
                                        child: Text(
                                          showMonth
                                              ? labels[i]
                                              : DateFormat('d/M').format(
                                                  points[i].weekStart,
                                                ),
                                          textAlign: TextAlign.center,
                                          maxLines: 1,
                                          softWrap: false,
                                          style: axisStyle,
                                        ),
                                      ),
                                ],
                              ),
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

/// The plotted line: a 2 px path through each week's revenue, with a dot per
/// point and a larger dot on the newest week.
///
/// [progress] is the draw-on amount, 0 to 1, measured left to right. It is a
/// field rather than an animation so the state that owns it stays the only
/// thing that knows about time - and so a test can read the reveal without
/// painting.
class TrendLine extends StatelessWidget {
  const TrendLine({
    required this.values,
    required this.progress,
    required this.color,
    required this.surface,
    super.key,
  });

  /// One value per point, all on the same scale.
  final List<int> values;

  final double progress;

  /// The line and the dots.
  final Color color;

  /// The page behind the line: the newest dot is ringed in it so it reads as
  /// the end of the path even where it crosses the average rule.
  final Color surface;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _TrendLinePainter(
        values: values,
        progress: progress.clamp(0, 1),
        color: color,
        surface: surface,
      ),
    );
  }
}

class _TrendLinePainter extends CustomPainter {
  const _TrendLinePainter({
    required this.values,
    required this.progress,
    required this.color,
    required this.surface,
  });

  final List<int> values;
  final double progress;
  final Color color;
  final Color surface;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty || progress <= 0) return;

    final int peak = math.max(1, values.reduce(math.max));
    final int last = values.length - 1;
    final double width = size.width;
    final double height = size.height;
    if (width <= 0 || height <= 0) return;

    // Points sit at the centre of their week's column, so the x-axis labels
    // below line up with the dots instead of drifting half a column.
    double x(int index) => width * (index + 0.5) / values.length;
    double y(int value) => _plotY(value, peak, height);

    final double tip = width * progress;
    final Path path = Path()..moveTo(x(0), y(values[0]));
    for (int i = 1; i < values.length; i++) {
      if (x(i) <= tip) {
        path.lineTo(x(i), y(values[i]));
        continue;
      }
      // Finish the segment in progress so the tip slides instead of jumping
      // from point to point.
      final double from = x(i - 1);
      final double span = x(i) - from;
      final double t = span <= 0 ? 1 : ((tip - from) / span).clamp(0.0, 1.0);
      path.lineTo(
        from + span * t,
        y(values[i - 1]) + (y(values[i]) - y(values[i - 1])) * t,
      );
      break;
    }

    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    final Paint dot = Paint()..color = color;
    for (int i = 0; i < values.length; i++) {
      if (x(i) > tip) break;
      final bool newest = i == last;
      if (newest) {
        canvas.drawCircle(
          Offset(x(i), y(values[i])),
          6,
          Paint()..color = surface,
        );
      }
      canvas.drawCircle(Offset(x(i), y(values[i])), newest ? 4.5 : 3, dot);
    }
  }

  @override
  bool shouldRepaint(_TrendLinePainter old) =>
      old.progress != progress ||
      old.color != color ||
      old.surface != surface ||
      !_sameNumbers(old.values, values);

  static bool _sameNumbers(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// Left edge of a label box centred under point [index], kept inside the plot
/// at the right edge so the last date is not cut by the card.
double _labelLeft(int index, int count, double width, double box) {
  final double centre = width * (index + .5) / count;
  final double left = centre - box / 2;
  final double rightmost = width - box;
  return left > rightmost ? rightmost : left;
}

/// Where a value lands vertically in a plot [height] tall, with [peak] at the
/// top of the scale.
///
/// The peak and zero sit [_plotInset] px inside the frame rather than on its
/// edge, so a dot at either end is drawn whole instead of being sliced by the
/// plot's bounds. The centre of the scale still lands on the middle gridline,
/// so only the two extremes move, and they move by the same amount.
double _plotY(int value, int peak, double height) {
  return _plotInset + (height - _plotInset * 2) * (1 - value / peak);
}

/// Half the widest dot plus its ring, so neither is clipped.
const double _plotInset = 8;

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

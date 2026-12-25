import 'dart:math' as math;

import 'package:app_core/app_core.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../tenancy/tenancy_providers.dart';
import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import '../ui/app_surface.dart';

/// Revenue over the chosen period: a blue line with a soft area below it, a
/// faint baseline grid, and one floating value card for the point under the
/// finger or pointer.
///
/// The series is one colour and one series, so there is no legend. The chart
/// rests clean with no tooltip; hovering the plot (or tapping and dragging it
/// on a touch screen) selects a point and shows its value. Moving the pointer
/// away, or tapping outside the plot, clears the selection.
/// The chart still carries one written summary for a screen reader, because a
/// painted line cannot be interrogated.
class SalesChart extends StatefulWidget {
  const SalesChart({
    required this.points,
    this.period = ReportPeriod.month,
    this.plotHeight = 190,
    super.key,
  });

  final List<SalesPoint> points;
  final ReportPeriod period;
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
  late final Animation<double> _grow = _entrance.drive(
    CurveTween(curve: Motion.emphasized),
  );
  bool _started = false;

  /// The point under the pointer or finger; null leaves the chart at rest.
  int? _selected;

  @override
  void didUpdateWidget(covariant SalesChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.points, widget.points)) _selected = null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      _entrance.value = 1;
    } else if (!_started) {
      _started = true;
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
    final List<SalesPoint> points = widget.points;
    final List<int> values = <int>[
      for (final SalesPoint point in points) point.revenuePaise,
    ];
    final int total = values.fold<int>(0, (int sum, int value) => sum + value);

    if (points.isEmpty || total == 0) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.xl),
        child: Text(
          'No sales recorded in this ${widget.period.shortLabel.toLowerCase()} '
          'yet.',
          style: theme.muted,
        ),
      );
    }

    final int average = total ~/ points.length;
    final SalesPoint best = points.reduce(
      (SalesPoint a, SalesPoint b) => a.revenuePaise >= b.revenuePaise ? a : b,
    );
    final double textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final double plotHeight = widget.plotHeight * textScale.clamp(1, 1.35);

    final List<String> labels = <String>[
      for (final SalesPoint point in points)
        _axisLabel(point.at, widget.period),
    ];

    return Semantics(
      container: true,
      label: 'Revenue for ${widget.period.shortLabel.toLowerCase()}',
      value:
          'Total ${formatPaise(total)}. Average ${formatPaise(average)}. '
          'Best ${_tooltipDate(best.at, widget.period)} at '
          '${formatPaise(best.revenuePaise)}.',
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: _grow,
            builder: (BuildContext context, Widget? child) {
              final int? selected = _selected?.clamp(0, points.length - 1);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  SizedBox(
                    height: plotHeight,
                    child: LayoutBuilder(
                      builder:
                          (BuildContext context, BoxConstraints constraints) {
                            final double width = constraints.maxWidth;
                            final double? selectedX = selected == null
                                ? null
                                : width * (selected + 0.5) / points.length;

                            void pick(double x) {
                              if (width <= 0) return;
                              final int index = (x / width * points.length)
                                  .floor()
                                  .clamp(0, points.length - 1);
                              if (index != _selected) {
                                setState(() => _selected = index);
                              }
                            }

                            void clear() {
                              if (_selected != null) {
                                setState(() => _selected = null);
                              }
                            }

                            return TapRegion(
                              onTapOutside: (_) => clear(),
                              child: Stack(
                                clipBehavior: Clip.none,
                                children: <Widget>[
                                  Positioned.fill(
                                    child: MouseRegion(
                                      onHover: (PointerHoverEvent event) =>
                                          pick(event.localPosition.dx),
                                      onExit: (_) => clear(),
                                      child: GestureDetector(
                                        behavior: HitTestBehavior.opaque,
                                        onTapDown: (TapDownDetails details) =>
                                            pick(details.localPosition.dx),
                                        onHorizontalDragUpdate: (
                                          DragUpdateDetails details,
                                        ) => pick(details.localPosition.dx),
                                        child: TrendLine(
                                          values: values,
                                          progress: _grow.value,
                                          color: theme.colorScheme.primary,
                                          surface: theme.colorScheme.card,
                                          selected: selected,
                                          gridColor: theme.colorScheme.border,
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (selected != null && selectedX != null)
                                    Positioned(
                                      top: 0,
                                      left: (selectedX - 78).clamp(
                                        0.0,
                                        math.max(0, width - 156),
                                      ),
                                      child: _ChartTooltip(
                                        date: _tooltipDate(
                                          points[selected].at,
                                          widget.period,
                                        ),
                                        value: formatPaise(
                                          points[selected].revenuePaise,
                                        ),
                                        sales: points[selected].saleCount,
                                      ),
                                    ),
                                ],
                              ),
                            );
                          },
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                  _AxisLabels(
                    labels: labels,
                    style: theme.tiny.copyWith(fontSize: 11),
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

class _ChartTooltip extends StatelessWidget {
  const _ChartTooltip({
    required this.date,
    required this.value,
    required this.sales,
  });

  final String date;
  final String value;
  final int sales;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;

    return IgnorePointer(
      child: SizedBox(
        key: const ValueKey<String>('sales-chart-tooltip'),
        width: 156,
        child: AppSurface(
          color: scheme.primary,
          borderColor: scheme.primary,
          radius: BorderRadius.circular(AppTheme.corner),
          padding: const EdgeInsets.symmetric(
            horizontal: Space.sm + 2,
            vertical: Space.sm,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                date,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.tiny.copyWith(
                  color: scheme.primaryForeground.withValues(alpha: .78),
                  fontSize: 11,
                ),
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  maxLines: 1,
                  style: theme.figure.copyWith(
                    color: scheme.primaryForeground,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (sales > 0) ...<Widget>[
                const SizedBox(height: 1),
                Text(
                  sales == 1 ? '1 sale' : '$sales sales',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.tiny.copyWith(
                    color: scheme.primaryForeground.withValues(alpha: .78),
                    fontSize: 10.5,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Four evenly spaced date labels under the plot. Four stays legible at
/// 200 % text and on a 320 px phone; the tooltip carries the exact bucket.
class _AxisLabels extends StatelessWidget {
  const _AxisLabels({required this.labels, required this.style});

  final List<String> labels;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final List<int> indices = <int>[];
    final int count = labels.length;
    if (count <= 4) {
      for (int i = 0; i < count; i++) {
        indices.add(i);
      }
    } else {
      for (int i = 0; i < 4; i++) {
        final int index = (i * (count - 1) / 3).round();
        if (!indices.contains(index)) indices.add(index);
      }
    }

    return Row(
      children: <Widget>[
        for (final int index in indices)
          Expanded(
            child: Text(
              labels[index],
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: style,
            ),
          ),
      ],
    );
  }
}

String _axisLabel(DateTime at, ReportPeriod period) => switch (period) {
  ReportPeriod.today => DateFormat('h a').format(at),
  ReportPeriod.week => DateFormat('EEE').format(at),
  ReportPeriod.month => DateFormat('d MMM').format(at),
};

String _tooltipDate(DateTime at, ReportPeriod period) => switch (period) {
  ReportPeriod.today => DateFormat('h:mm a, d MMM').format(at),
  ReportPeriod.week => DateFormat('EEE, d MMM').format(at),
  ReportPeriod.month => DateFormat('d MMM').format(at),
};

/// The plotted line and its soft area, drawn from the theme's colours.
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
    this.selected,
    this.gridColor,
    super.key,
  });

  /// One value per point, all on the same scale.
  final List<int> values;

  final double progress;
  final Color color;
  final Color surface;

  /// The selected point, or null for no crosshair.
  final int? selected;

  /// Faint horizontal rules; null leaves the plot clean.
  final Color? gridColor;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _TrendLinePainter(
        values: values,
        progress: progress.clamp(0, 1),
        color: color,
        surface: surface,
        selected: selected,
        gridColor: gridColor,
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
    required this.selected,
    required this.gridColor,
  });

  final List<int> values;
  final double progress;
  final Color color;
  final Color surface;
  final int? selected;
  final Color? gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    final double width = size.width;
    final double height = size.height;
    if (width <= 0 || height <= 0) return;

    final int peak = math.max(1, values.reduce(math.max));
    final int last = values.length - 1;

    double x(int index) => width * (index + 0.5) / values.length;
    double y(int value) => _plotY(value, peak, height);

    if (gridColor case final Color rule) {
      final Paint grid = Paint()
        ..color = rule.withValues(alpha: .65)
        ..strokeWidth = 1;
      for (int step = 0; step <= 2; step++) {
        final double gy = _plotY(peak * step ~/ 2, peak, height);
        canvas.drawLine(Offset(0, gy), Offset(width, gy), grid);
      }
    }

    if (progress <= 0) return;

    final List<Offset> points = <Offset>[
      for (int i = 0; i < values.length; i++) Offset(x(i), y(values[i])),
    ];
    final Path line = _smoothPath(points, _plotInset, height - _plotInset);

    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, width * progress, height));

    final Path area = Path.from(line)
      ..lineTo(points.last.dx, height - _plotInset)
      ..lineTo(points.first.dx, height - _plotInset)
      ..close();
    final Paint fill = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[
          color.withValues(alpha: .16),
          color.withValues(alpha: .015),
        ],
      ).createShader(Rect.fromLTWH(0, 0, width, height));
    canvas.drawPath(area, fill);

    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.restore();

    if (selected case final int index
        when index >= 0 && index <= last && x(index) <= width * progress) {
      final double sx = x(index);
      final double sy = y(values[index]);
      final Paint dash = Paint()
        ..color = color.withValues(alpha: .35)
        ..strokeWidth = 1;
      for (double dy = _plotInset; dy < height - _plotInset; dy += 6) {
        canvas.drawLine(
          Offset(sx, dy),
          Offset(sx, math.min(dy + 3, height - _plotInset)),
          dash,
        );
      }
      canvas.drawCircle(Offset(sx, sy), 6.5, Paint()..color = surface);
      canvas.drawCircle(Offset(sx, sy), 4.2, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_TrendLinePainter old) =>
      old.progress != progress ||
      old.color != color ||
      old.surface != surface ||
      old.selected != selected ||
      old.gridColor != gridColor ||
      !_sameNumbers(old.values, values);

  static bool _sameNumbers(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

Path _smoothPath(List<Offset> points, double top, double bottom) {
  final Path path = Path()..moveTo(points.first.dx, points.first.dy);
  for (int i = 0; i < points.length - 1; i++) {
    final Offset p0 = i > 0 ? points[i - 1] : points[i];
    final Offset p1 = points[i];
    final Offset p2 = points[i + 1];
    final Offset p3 = i + 2 < points.length ? points[i + 2] : p2;
    final Offset c1 = Offset(
      p1.dx + (p2.dx - p0.dx) / 6,
      (p1.dy + (p2.dy - p0.dy) / 6).clamp(top, bottom),
    );
    final Offset c2 = Offset(
      p2.dx - (p3.dx - p1.dx) / 6,
      (p2.dy - (p3.dy - p1.dy) / 6).clamp(top, bottom),
    );
    path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p2.dx, p2.dy);
  }
  return path;
}

/// Where a value lands vertically in a plot [height] tall, with [peak] at the
/// top of the scale.
///
/// The peak and zero sit [_plotInset] px inside the frame rather than on its
/// edge, so the dot and the area fill are drawn whole instead of being sliced
/// by the plot's bounds.
double _plotY(int value, int peak, double height) {
  return _plotInset + (height - _plotInset * 2) * (1 - value / peak);
}

/// Half the widest dot plus its ring, so neither is clipped.
const double _plotInset = 10;

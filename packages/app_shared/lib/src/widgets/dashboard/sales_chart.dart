import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../demo/demo_data.dart';
import '../../theme/app_theme.dart';
import '../../theme/motion.dart';

/// Weekly revenue as bars, drawn from theme colours only.
///
/// A charting package would add ~1 MB and its own theming layer for one chart,
/// so this is layout instead. The bars grow once on first paint, then stay
/// still; the whole plot is one semantics node with a written summary, because
/// a screen reader cannot interrogate painted bars.
class SalesChart extends StatefulWidget {
  const SalesChart({required this.points, super.key});

  final List<SalesPoint> points;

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
    final List<SalesPoint> points = widget.points;

    final num peak = math.max(
      1,
      points.map((SalesPoint point) => point.value).reduce(math.max),
    );
    final num total = points.fold<num>(
      0,
      (num sum, SalesPoint point) => sum + point.value,
    );
    final SalesPoint best = points.reduce(
      (SalesPoint a, SalesPoint b) => a.value >= b.value ? a : b,
    );
    final SalesPoint latest = points.last;

    // Axis labels grow with the text setting, so the gutter widens and the plot
    // gets a little taller instead of the labels wrapping under themselves.
    final double textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final double axisWidth = (46 * textScale).clamp(46, 96);
    final double plotHeight = 190 * textScale.clamp(1, 1.35);

    return Semantics(
      label: 'Weekly revenue, last ${points.length} weeks',
      value:
          'Total ${money(total)}. Best week ${best.label} at '
          '${money(best.value)}. Latest ${latest.label} at '
          '${money(latest.value)}.',
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: _grow,
            builder: (BuildContext context, Widget? child) {
              return Column(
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
                              for (int step = 4; step >= 0; step--)
                                Text(
                                  compactMoney(peak * step / 4),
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
                              final double bottom = constraints.maxHeight;
                              return Stack(
                                children: <Widget>[
                                  for (int step = 0; step <= 4; step++)
                                    Positioned(
                                      top: bottom * step / 4,
                                      left: 0,
                                      right: 0,
                                      child: Container(
                                        height: 1,
                                        color: scheme.border,
                                      ),
                                    ),
                                  Positioned(
                                    bottom: 0,
                                    left: 0,
                                    right: 0,
                                    child: Container(
                                      height: 1,
                                      color: scheme.input,
                                    ),
                                  ),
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
                                                '${points[i].label} · '
                                                '${compactMoney(points[i].value)}',
                                              ),
                                              child: Align(
                                                alignment:
                                                    Alignment.bottomCenter,
                                                child: Container(
                                                  key: ValueKey<String>(
                                                    'bar-${points[i].label}',
                                                  ),
                                                  height:
                                                      bottom *
                                                      points[i].value /
                                                      peak *
                                                      _grow.value,
                                                  decoration: BoxDecoration(
                                                    color:
                                                        i == points.length - 1
                                                        ? palette[0]
                                                        : palette[1],
                                                    borderRadius:
                                                        const BorderRadius.vertical(
                                                          top: Radius.circular(
                                                            3,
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
                                                ? points[i].label
                                                : points[i].label
                                                      .split(' ')
                                                      .first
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
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

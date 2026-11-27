import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../demo/demo_data.dart';
import '../../theme/app_theme.dart';

/// Weekly revenue as bars, drawn from theme colours only.
///
/// A charting package would add ~1 MB and its own theming layer for one chart,
/// so this is 60 lines of layout instead.
class SalesChart extends StatelessWidget {
  const SalesChart({required this.points, super.key});

  final List<SalesPoint> points;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;
    final double peak = points
        .map((SalesPoint point) => point.value)
        .reduce(math.max)
        .toDouble();

    return Column(
      children: <Widget>[
        SizedBox(
          height: 190,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              SizedBox(
                width: 42,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    for (int step = 4; step >= 0; step--)
                      Text(
                        compactMoney(peak * step / 4),
                        style: theme.tiny.copyWith(fontSize: 11),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: LayoutBuilder(
                  builder: (BuildContext context, BoxConstraints constraints) {
                    return Stack(
                      children: <Widget>[
                        for (int step = 0; step <= 4; step++)
                          Positioned(
                            top: constraints.maxHeight * step / 4,
                            left: 0,
                            right: 0,
                            child: Container(height: 1, color: scheme.border),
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
                                    child: Container(
                                      height:
                                          constraints.maxHeight *
                                          points[i].value /
                                          peak,
                                      decoration: BoxDecoration(
                                        color: i == points.length - 1
                                            ? scheme.primary
                                            : scheme.primary.withValues(
                                                alpha: 0.55,
                                              ),
                                        borderRadius:
                                            const BorderRadius.vertical(
                                              top: Radius.circular(3),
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
          padding: const EdgeInsets.only(left: 50),
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              // Narrow phones have ~20px per bar: "7 Sep" would wrap under its
              // own bar, so drop the month and keep the day only.
              final bool showMonth = constraints.maxWidth / points.length >= 34;

              return Row(
                children: <Widget>[
                  for (int i = 0; i < points.length; i++)
                    Expanded(
                      child: Text(
                        i % 3 == 0 || i == points.length - 1
                            ? showMonth
                                  ? points[i].label
                                  : points[i].label.split(' ').first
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
  }
}

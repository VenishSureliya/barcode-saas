import 'package:flutter/widgets.dart';

import '../../theme/app_theme.dart';
import '../ui/app_panel.dart';
import '../ui/data_table.dart';
import '../ui/skeleton.dart';
import '../ui/stat_tile.dart';
import 'activity_feed.dart';
import 'metric_ledger.dart';
import 'restock_list.dart';
import 'sales_chart.dart';

/// The dashboard before its read answers.
///
/// It is the same page, not a generic card: the four tiles in today's strip,
/// the revenue panel with its plot, the outlet table with its headings, the
/// activity list and the restock queue, in the same wide or stacked order as
/// the real content. Every heading that is already known stays as words, so
/// only values become grey.
class DashboardLoading extends StatelessWidget {
  const DashboardLoading({required this.owner, super.key});

  /// An employee sees their own sales ledger instead of the activity feed.
  final bool owner;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool wide = constraints.maxWidth >= 1000;
        final double gap = wide ? Space.lg + 4 : Space.md;

        final Widget trend = AppPanel(
          title: 'Revenue',
          eyebrow: 'This month',
          trailing: const SkeletonPill(width: 58),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // The month's headline figure, before it is a figure.
              const SkeletonLine(width: 0.42, height: 32),
              const SizedBox(height: Space.lg),
              SalesChartSkeleton(plotHeight: wide ? 220 : 170),
            ],
          ),
        );

        final Widget side = owner
            ? const AppPanel(
                title: 'Recent activity',
                subtitle: 'Sales, stock and decisions',
                child: ActivityFeedSkeleton(rows: 6),
              )
            : const AppPanel(
                title: 'Your sales',
                eyebrow: 'This month',
                child: MetricLedgerSkeleton(),
              );

        final Widget outlets = AppPanel(
          title: 'Outlets this month',
          subtitle: 'Revenue, sales and margin, outlet by outlet',
          child: AppTableSkeleton(
            minWidth: 620,
            rows: 3,
            columns: const <AppColumn>[
              AppColumn('Outlet', flex: 4),
              AppColumn('Revenue', flex: 3, numeric: true),
              AppColumn('Sales', flex: 2, numeric: true),
              AppColumn('Gross margin', flex: 3, numeric: true),
              AppColumn('Stock value', flex: 3, numeric: true),
            ],
          ),
        );

        final Widget restock = AppPanel(
          title: 'Needs restocking',
          subtitle: 'At or below the reorder point, across every outlet',
          child: const RestockListSkeleton(items: 4),
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            StatStrip(
              tiles: <Widget>[
                for (int i = 0; i < 4; i++)
                  StatTileSkeleton(
                    tone: i == 0 ? PanelTone.wash : PanelTone.plain,
                  ),
              ],
            ),
            SizedBox(height: gap),
            if (wide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    flex: 8,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        trend,
                        SizedBox(height: gap),
                        outlets,
                      ],
                    ),
                  ),
                  SizedBox(width: gap),
                  Expanded(
                    flex: 5,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        side,
                        SizedBox(height: gap),
                        restock,
                      ],
                    ),
                  ),
                ],
              )
            else ...<Widget>[
              trend,
              SizedBox(height: gap),
              side,
              SizedBox(height: gap),
              outlets,
              SizedBox(height: gap),
              restock,
            ],
          ],
        );
      },
    );
  }
}

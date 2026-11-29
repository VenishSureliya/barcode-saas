import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../demo/demo_data.dart';
import '../greeting.dart';
import '../theme/app_theme.dart';
import '../widgets/dashboard/activity_feed.dart';
import '../widgets/dashboard/category_breakdown.dart';
import '../widgets/dashboard/restock_list.dart';
import '../widgets/dashboard/sales_chart.dart';
import '../widgets/dashboard/stat_card.dart';
import '../widgets/ui/app_panel.dart';
import '../widgets/ui/button_label.dart';

/// Front-end-only inventory dashboard. Every value comes from `demo_data.dart`.
class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool wide = constraints.maxWidth >= 1000;
        final double gap = wide ? Space.lg + 4 : Space.md;

        return SingleChildScrollView(
          padding: EdgeInsets.all(wide ? 28 : Space.lg),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1360),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  _PageHeader(wide: wide),
                  SizedBox(height: wide ? Space.xl : Space.lg),
                  _KpiGrid(wide: wide, gap: gap),
                  SizedBox(height: gap),
                  if (wide)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        const Expanded(flex: 2, child: _RevenuePanel()),
                        SizedBox(width: gap),
                        const Expanded(child: _CategoryPanel()),
                      ],
                    )
                  else ...<Widget>[
                    const _RevenuePanel(),
                    SizedBox(height: gap),
                    _CategoryPanel(),
                  ],
                  SizedBox(height: gap),
                  if (wide)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Expanded(child: _ActivityPanel()),
                        SizedBox(width: gap),
                        Expanded(child: _RestockPanel()),
                      ],
                    )
                  else ...<Widget>[
                    _ActivityPanel(),
                    SizedBox(height: gap),
                    _RestockPanel(),
                  ],
                  SizedBox(height: Space.xl),
                  Text(
                    'Demo data · updated 2 min ago · all amounts in INR',
                    textAlign: TextAlign.center,
                    style: theme.tiny,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _PageHeader extends StatelessWidget {
  const _PageHeader({required this.wide});

  final bool wide;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    final Widget intro = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Semantics(
          header: true,
          child: Text(greetingFor(DateTime.now()), style: theme.pageTitle),
        ),
        const SizedBox(height: Space.xs),
        Text(
          "Here's what's moving across your inventory today.",
          style: theme.muted,
        ),
      ],
    );

    final List<Widget> actions = <Widget>[
      ShadButton.outline(
        height: 48,
        leading: const Icon(LucideIcons.calendarDays, size: 15),
        trailing: const Icon(LucideIcons.chevronDown, size: 14),
        onPressed: () {},
        child: const ButtonLabel('Last 12 weeks'),
      ),
      ShadButton(
        height: 48,
        leading: const Icon(LucideIcons.plus, size: 15),
        onPressed: () {},
        child: const ButtonLabel('Add product'),
      ),
    ];

    if (!wide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          intro,
          const SizedBox(height: Space.md),
          Wrap(spacing: Space.sm, runSpacing: Space.sm, children: actions),
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: <Widget>[
        Expanded(child: intro),
        Row(children: actions),
      ],
    );
  }
}

class _KpiGrid extends StatelessWidget {
  const _KpiGrid({required this.wide, required this.gap});

  final bool wide;
  final double gap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        // One column only on the narrowest phones or at 200 % text, where two
        // 150 px cards would squeeze a scaled-up metric. Otherwise two.
        final bool largeText = MediaQuery.textScalerOf(context).scale(14) > 19;
        final int columns = wide
            ? 4
            : constraints.maxWidth < 340 || largeText
            ? 1
            : 2;
        final double cardWidth =
            (constraints.maxWidth - gap * (columns - 1)) / columns;

        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: <Widget>[
            for (final Kpi kpi in kpis)
              SizedBox(width: cardWidth, child: StatCard(kpi)),
          ],
        );
      },
    );
  }
}

class _RevenuePanel extends StatelessWidget {
  const _RevenuePanel();

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return AppPanel(
      title: 'Revenue',
      subtitle: 'Weekly, last 12 weeks',
      trailing: const ShadBadge.secondary(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(LucideIcons.arrowUpRight, size: 12),
            SizedBox(width: 2),
            Text('12.4%'),
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: Space.sm,
            runSpacing: 2,
            children: <Widget>[
              Text('₹1.07Cr', style: theme.metric),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text('vs ₹98.6L previous', style: theme.tiny),
              ),
            ],
          ),
          const SizedBox(height: Space.lg),
          const SalesChart(points: salesTrend),
        ],
      ),
    );
  }
}

class _CategoryPanel extends StatelessWidget {
  const _CategoryPanel();

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return AppPanel(
      title: 'Stock by category',
      subtitle: 'Share of ₹48.7L on hand',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const CategoryBreakdown(),
          const SizedBox(height: Space.sm),
          const ShadSeparator.horizontal(margin: EdgeInsets.zero),
          const SizedBox(height: Space.sm),
          Text('1,248 SKUs across 5 categories', style: theme.tiny),
        ],
      ),
    );
  }
}

class _ActivityPanel extends StatelessWidget {
  const _ActivityPanel();

  @override
  Widget build(BuildContext context) {
    return AppPanel(
      title: 'Recent activity',
      subtitle: 'Every scan, sale and delivery',
      trailing: ShadButton.ghost(
        height: 48,
        onPressed: () {},
        child: const ButtonLabel('View all'),
      ),
      child: const ActivityFeed(),
    );
  }
}

class _RestockPanel extends StatelessWidget {
  const _RestockPanel();

  @override
  Widget build(BuildContext context) {
    return AppPanel(
      title: 'Needs restocking',
      subtitle: 'Below reorder point',
      trailing: const ShadBadge.destructive(child: Text('5 products')),
      child: const RestockList(),
    );
  }
}

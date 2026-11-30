import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../demo/demo_data.dart';
import '../greeting.dart';
import '../theme/app_theme.dart';
import '../widgets/dashboard/activity_feed.dart';
import '../widgets/dashboard/category_breakdown.dart';
import '../widgets/dashboard/metric_ledger.dart';
import '../widgets/dashboard/restock_list.dart';
import '../widgets/dashboard/sales_chart.dart';
import '../widgets/ui/app_panel.dart';
import '../widgets/ui/button_label.dart';

/// Front-end-only inventory dashboard. Every value comes from `demo_data.dart`.
///
/// The page is built around one reading order: the week's revenue (the widest
/// surface, tinted), the numbers behind it (a ledger column), then the two
/// questions a shopkeeper asks next - how is stock split, and what moved - and
/// finally what to reorder. Four equal cards would flatten that order.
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
                  if (wide)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Expanded(
                          flex: 7,
                          child: const _RevenuePanel(wide: true),
                        ),
                        SizedBox(width: gap),
                        const Expanded(flex: 4, child: _LedgerPanel()),
                      ],
                    )
                  else ...<Widget>[
                    const _RevenuePanel(wide: false),
                    SizedBox(height: gap),
                    const _LedgerPanel(),
                  ],
                  SizedBox(height: gap),
                  if (wide)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Expanded(child: _CategoryPanel()),
                        SizedBox(width: gap),
                        Expanded(child: _ActivityPanel()),
                      ],
                    )
                  else ...<Widget>[
                    _CategoryPanel(),
                    SizedBox(height: gap),
                    _ActivityPanel(),
                  ],
                  SizedBox(height: gap),
                  const _RestockPanel(),
                  SizedBox(height: Space.xl),
                  Text(
                    'Demo data · all amounts in INR',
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
    final String today = DateFormat('EEEE, d MMMM').format(DateTime.now());

    final Widget intro = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text('$today · updated 2 min ago', style: theme.eyebrow),
        const SizedBox(height: Space.sm),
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

class _RevenuePanel extends StatelessWidget {
  const _RevenuePanel({required this.wide});

  final bool wide;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return AppPanel(
      title: 'Revenue',
      eyebrow: 'Last 12 weeks',
      tone: PanelTone.wash,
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
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: Space.md,
            runSpacing: Space.xs,
            children: <Widget>[
              Text('₹1.07Cr', style: theme.hero),
              Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: Text('vs ₹98.6L previous', style: theme.tiny),
              ),
            ],
          ),
          const SizedBox(height: Space.lg),
          SalesChart(points: salesTrend, plotHeight: wide ? 230 : 170),
        ],
      ),
    );
  }
}

class _LedgerPanel extends StatelessWidget {
  const _LedgerPanel();

  @override
  Widget build(BuildContext context) {
    return const AppPanel(
      title: 'Shop ledger',
      eyebrow: 'Live',
      child: MetricLedger(),
    );
  }
}

class _CategoryPanel extends StatelessWidget {
  const _CategoryPanel();

  @override
  Widget build(BuildContext context) {
    final num onHand = categories.fold<num>(
      0,
      (num sum, CategoryStock category) => sum + category.value,
    );

    return AppPanel(
      title: 'Stock by category',
      subtitle: '${compactMoney(onHand)} on hand · 1,248 SKUs',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const CategoryBreakdown(),
          const SizedBox(height: Space.lg),
          ShadButton.outline(
            width: double.infinity,
            height: 48,
            leading: const Icon(LucideIcons.boxes, size: 16),
            onPressed: () {},
            child: const ButtonLabel('View inventory'),
          ),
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
    return const AppPanel(
      title: 'Needs restocking',
      subtitle: 'Below their reorder point',
      trailing: ShadBadge.destructive(child: Text('5 products')),
      child: RestockList(),
    );
  }
}

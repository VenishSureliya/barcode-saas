import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../auth/session.dart';
import '../greeting.dart';
import '../tenancy/tenancy_providers.dart';
import '../tenancy/tenancy_repository.dart';
import '../theme/app_theme.dart';
import '../widgets/dashboard/activity_feed.dart';
import '../widgets/dashboard/metric_ledger.dart';
import '../widgets/dashboard/restock_list.dart';
import '../widgets/dashboard/sales_chart.dart';
import '../widgets/ui/app_panel.dart';
import '../widgets/ui/async_content.dart';
import '../widgets/ui/page_scaffold.dart';

/// The business at a glance: what it took, what it made, what is running out,
/// and what changed.
///
/// Every number comes from an aggregate function, so an employee reads the same
/// totals as an owner without being able to open a colleague's sale.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShadThemeData theme = ShadTheme.of(context);
    final Session? session = ref.watch(sessionProvider).value;
    final Membership? member = ref.watch(currentMembershipProvider);
    final AsyncValue<DashboardData> data = ref.watch(dashboardProvider);
    final DateTime now = DateTime.now();
    final String firstName = session == null
        ? ''
        : session.fullName.trim().split(RegExp(r'\s+')).first;

    return PageScaffold(
      eyebrow: DateFormat('EEEE, d MMMM').format(now),
      title: firstName.isEmpty
          ? greetingFor(now)
          : '${greetingFor(now)}, $firstName',
      subtitle: member == null
          ? null
          : "Here's what's moving at ${member.businessName}.",
      children: <Widget>[
        AsyncContent<DashboardData>(
          value: data,
          height: 360,
          onRetry: () => ref.invalidate(dashboardProvider),
          builder: (DashboardData dashboard) {
            final bool owner = member?.role == BusinessRole.owner;
            return _Content(
              data: dashboard,
              owner: owner,
              member: member,
            );
          },
        ),
        const SizedBox(height: Space.xl),
        Text(
          'All amounts in INR · prices are business-wide, stock is per outlet',
          textAlign: TextAlign.center,
          style: theme.tiny,
        ),
      ],
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({
    required this.data,
    required this.owner,
    required this.member,
  });

  final DashboardData data;
  final bool owner;
  final Membership? member;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool wide = constraints.maxWidth >= 1000;
        final double gap = wide ? Space.lg + 4 : Space.md;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (owner && data.pendingApprovals > 0) ...<Widget>[
              _PendingPanel(count: data.pendingApprovals),
              SizedBox(height: gap),
            ],
            if (wide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(flex: 7, child: _RevenuePanel(data: data)),
                  SizedBox(width: gap),
                  Expanded(flex: 4, child: _LedgerPanel(data: data)),
                ],
              )
            else ...<Widget>[
              _RevenuePanel(data: data, wide: false),
              SizedBox(height: gap),
              _LedgerPanel(data: data),
            ],
            SizedBox(height: gap),
            if (wide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(flex: 7, child: _OutletPanel(data: data)),
                  SizedBox(width: gap),
                  Expanded(flex: 4, child: _SidePanel(data: data)),
                ],
              )
            else ...<Widget>[
              _OutletPanel(data: data),
              SizedBox(height: gap),
              _SidePanel(data: data),
            ],
            SizedBox(height: gap),
            _RestockPanel(data: data),
          ],
        );
      },
    );
  }
}

class _PendingPanel extends StatelessWidget {
  const _PendingPanel({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return ShadCard(
      padding: const EdgeInsets.symmetric(
        horizontal: Space.lg,
        vertical: Space.md,
      ),
      backgroundColor: theme.wash,
      rowMainAxisSize: MainAxisSize.max,
      child: Row(
        children: <Widget>[
          Icon(LucideIcons.clipboardCheck, size: 18, color: theme.link),
          const SizedBox(width: Space.sm),
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: Text(
                count == 1
                    ? '1 request is waiting for an owner'
                    : '$count requests are waiting for an owner',
                style: theme.bodyStrong,
              ),
            ),
          ),
          Text('Team', style: theme.tiny),
        ],
      ),
    );
  }
}

class _RevenuePanel extends StatelessWidget {
  const _RevenuePanel({required this.data, this.wide = true});

  final DashboardData data;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return AppPanel(
      title: 'Revenue',
      eyebrow: 'This month',
      tone: PanelTone.wash,
      trailing: ShadBadge.secondary(
        child: Text(
          data.month.saleCount == 1
              ? '1 sale'
              : '${data.month.saleCount} sales',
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
              Text(
                compactPaise(data.month.revenuePaise),
                style: theme.hero,
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: Text(
                  '${compactPaise(data.month.profitPaise)} gross profit',
                  style: theme.tiny,
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.lg),
          SalesChart(points: data.trend, plotHeight: wide ? 230 : 170),
        ],
      ),
    );
  }
}

class _LedgerPanel extends StatelessWidget {
  const _LedgerPanel({required this.data});

  final DashboardData data;

  @override
  Widget build(BuildContext context) {
    final BusinessSummary today = data.today;

    return AppPanel(
      title: 'Shop ledger',
      eyebrow: 'Today',
      child: MetricLedger(
        entries: <LedgerEntry>[
          LedgerEntry(
            label: 'Revenue',
            value: formatPaise(today.revenuePaise),
            memo: today.saleCount == 1
                ? 'from 1 sale'
                : 'from ${today.saleCount} sales',
          ),
          LedgerEntry(
            label: 'Gross profit',
            value: formatPaise(today.profitPaise),
            memo: '${formatPaise(today.cogsPaise)} cost of goods',
          ),
          LedgerEntry(
            label: 'Items sold',
            value: formatQty(today.itemsSold),
            memo: 'across ${today.outletCount} outlets',
          ),
          LedgerEntry(
            label: 'Stock value',
            value: compactPaise(today.stockValuePaise),
            memo: '${today.productCount} products at cost',
          ),
          LedgerEntry(
            label: 'Below reorder point',
            value: '${today.lowStockCount}',
            memo: today.lowStockCount == 0
                ? 'nothing needs ordering'
                : 'products need restocking',
            alert: today.lowStockCount > 0,
          ),
        ],
      ),
    );
  }
}

class _OutletPanel extends StatelessWidget {
  const _OutletPanel({required this.data});

  final DashboardData data;

  @override
  Widget build(BuildContext context) {
    return AppPanel(
      title: 'Outlets this month',
      subtitle: 'Revenue and gross margin, outlet by outlet',
      child: data.outlets.isEmpty
          ? EmptyState(
              title: 'No outlets yet',
              body: 'Open one from the Outlets screen.',
              icon: LucideIcons.store,
            )
          : Column(
              children: <Widget>[
                for (int i = 0; i < data.outlets.length; i++) ...<Widget>[
                  if (i > 0)
                    const ShadSeparator.horizontal(margin: EdgeInsets.zero),
                  _OutletRow(snapshot: data.outlets[i]),
                ],
              ],
            ),
    );
  }
}

class _OutletRow extends StatelessWidget {
  const _OutletRow({required this.snapshot});

  final OutletSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    // At 200 % text the figures cannot sit in a column beside the name, so the
    // row becomes two stacked blocks instead of clipping a number.
    final bool stacked = MediaQuery.textScalerOf(context).scale(14) > 19;

    final Widget name = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          snapshot.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.bodyStrong,
        ),
        const SizedBox(height: 2),
        Text(
          snapshot.saleCount == 1
              ? '1 sale · ${formatQty(snapshot.itemsSold)} items'
              : '${snapshot.saleCount} sales · '
                    '${formatQty(snapshot.itemsSold)} items',
          style: theme.tiny,
        ),
      ],
    );

    final Widget figures = Column(
      crossAxisAlignment: stacked
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      children: <Widget>[
        Text(
          formatPaise(snapshot.revenuePaise),
          style: theme.figure.copyWith(fontSize: 15),
        ),
        const SizedBox(height: 2),
        Text(
          '${formatPaise(snapshot.grossMarginPaise)} margin',
          style: theme.tiny,
        ),
      ],
    );

    return Semantics(
      container: true,
      label:
          '${snapshot.name}, ${formatPaise(snapshot.revenuePaise)} revenue, '
          '${formatPaise(snapshot.grossMarginPaise)} gross margin, '
          '${snapshot.saleCount} sales',
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.md),
          child: stacked
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    name,
                    const SizedBox(height: Space.sm),
                    figures,
                  ],
                )
              : Row(
                  children: <Widget>[
                    Expanded(child: name),
                    const SizedBox(width: Space.sm),
                    figures,
                  ],
                ),
        ),
      ),
    );
  }
}

class _SidePanel extends StatelessWidget {
  const _SidePanel({required this.data});

  final DashboardData data;

  @override
  Widget build(BuildContext context) {
    final PersonSummary? mine = data.mineMonth;

    if (mine != null) {
      return AppPanel(
        title: 'Your sales',
        eyebrow: 'This month',
        child: MetricLedger(
          entries: <LedgerEntry>[
            LedgerEntry(
              label: 'Revenue',
              value: formatPaise(mine.revenuePaise),
              memo: mine.saleCount == 1
                  ? '1 sale'
                  : '${mine.saleCount} sales',
            ),
            LedgerEntry(
              label: 'Gross profit',
              value: formatPaise(mine.profitPaise),
              memo: '${formatPaise(mine.cogsPaise)} cost of goods',
            ),
            LedgerEntry(
              label: 'Items sold',
              value: formatQty(mine.itemsSold),
              memo: 'by you, at any outlet',
            ),
          ],
        ),
      );
    }

    return AppPanel(
      title: 'Recent activity',
      subtitle: 'Sales, stock and decisions',
      child: ActivityFeed(events: data.activity),
    );
  }
}

class _RestockPanel extends StatelessWidget {
  const _RestockPanel({required this.data});

  final DashboardData data;

  @override
  Widget build(BuildContext context) {
    return AppPanel(
      title: 'Needs restocking',
      subtitle: 'At or below the reorder point, across every outlet',
      trailing: data.today.lowStockCount == 0
          ? null
          : ShadBadge.destructive(
              child: Text(
                data.today.lowStockCount == 1
                    ? '1 product'
                    : '${data.today.lowStockCount} products',
              ),
            ),
      child: RestockList(items: data.lowStock),
    );
  }
}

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
import '../widgets/dashboard/dashboard_loading.dart';
import '../widgets/dashboard/metric_ledger.dart';
import '../widgets/dashboard/restock_list.dart';
import '../widgets/dashboard/sales_chart.dart';
import '../widgets/ui/app_panel.dart';
import '../widgets/ui/async_content.dart';
import '../widgets/ui/data_table.dart';
import '../widgets/ui/page_scaffold.dart';
import '../widgets/ui/stat_tile.dart';

/// The business at a glance: what it took, what it made, where it sold, and
/// what is running out.
///
/// The page answers three questions in that order - today, this month, this
/// week's work - so it is read top to bottom rather than scanned card by card.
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
      onRefresh: () => reloadBusiness(ref, <PageRead>[
        () => ref.read(dashboardProvider.future),
      ]),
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
          height: 420,
          skeleton: DashboardLoading(owner: member?.role == BusinessRole.owner),
          onRetry: () => ref.invalidate(dashboardProvider),
          builder: (DashboardData dashboard) {
            return _Content(
              data: dashboard,
              member: member,
              owner: member?.role == BusinessRole.owner,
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

        final Widget trend = _RevenuePanel(data: data, wide: wide);
        final Widget side = owner
            ? _ActivityPanel(data: data)
            : _MySalesPanel(data: data);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (owner && data.pendingApprovals > 0) ...<Widget>[
              _PendingPanel(count: data.pendingApprovals),
              SizedBox(height: gap),
            ],
            _TodayStrip(data: data),
            SizedBox(height: gap),
            // Two independent stacks rather than one row of two cards: the
            // chart and the activity list rarely have the same height, and a
            // shared row would leave a card-shaped hole under the shorter one.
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
                        _OutletsPanel(data: data),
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
                        _RestockPanel(data: data),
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
              _OutletsPanel(data: data),
              SizedBox(height: gap),
              _RestockPanel(data: data),
            ],
          ],
        );
      },
    );
  }
}

/// Today, in four numbers. The one strip a person should be able to read from
/// across the room, and the reason the dashboard does not open with a chart.
class _TodayStrip extends StatelessWidget {
  const _TodayStrip({required this.data});

  final DashboardData data;

  @override
  Widget build(BuildContext context) {
    final BusinessSummary today = data.today;

    return StatStrip(
      tiles: <Widget>[
        StatTile(
          label: 'Revenue · today',
          value: formatPaise(today.revenuePaise),
          memo: today.saleCount == 1
              ? 'from 1 sale'
              : 'from ${today.saleCount} sales',
          tone: PanelTone.wash,
        ),
        StatTile(
          label: 'Gross profit · today',
          value: formatPaise(today.profitPaise),
          memo: '${formatPaise(today.cogsPaise)} cost of goods',
        ),
        StatTile(
          label: 'Items sold · today',
          value: formatQty(today.itemsSold),
          memo:
              'across ${today.outletCount} '
              '${today.outletCount == 1 ? 'outlet' : 'outlets'}',
        ),
        StatTile(
          label: 'Stock value',
          value: compactPaise(today.stockValuePaise),
          memo: today.productCount == 1
              ? '1 product at cost'
              : '${today.productCount} products at cost',
        ),
      ],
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
  const _RevenuePanel({required this.data, required this.wide});

  final DashboardData data;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final BusinessSummary month = data.month;

    return AppPanel(
      title: 'Revenue',
      eyebrow: 'This month',
      tone: PanelTone.plain,
      trailing: ShadBadge.secondary(
        child: Text(
          month.saleCount == 1 ? '1 sale' : '${month.saleCount} sales',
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
              Text(compactPaise(month.revenuePaise), style: theme.hero),
              Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: Text(
                  '${formatPaise(month.profitPaise)} gross profit · '
                  '${formatQty(month.itemsSold)} items',
                  style: theme.tiny,
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.lg),
          SalesChart(points: data.trend, plotHeight: wide ? 220 : 170),
        ],
      ),
    );
  }
}

/// The owner's answer to "what changed while I was away".
class _ActivityPanel extends StatelessWidget {
  const _ActivityPanel({required this.data});

  final DashboardData data;

  @override
  Widget build(BuildContext context) {
    return AppPanel(
      title: 'Recent activity',
      subtitle: 'Sales, stock and decisions',
      child: ActivityFeed(events: data.activity, limit: 6),
    );
  }
}

/// An employee's own month, not the business's: what they rang up, and what it
/// kept. It sits beside the business chart so the comparison is immediate.
class _MySalesPanel extends StatelessWidget {
  const _MySalesPanel({required this.data});

  final DashboardData data;

  @override
  Widget build(BuildContext context) {
    final PersonSummary? mine = data.mineMonth;

    return AppPanel(
      title: 'Your sales',
      eyebrow: 'This month',
      subtitle: mine?.saleCount == 1
          ? '1 sale at any outlet'
          : '${mine?.saleCount ?? 0} sales at any outlet',
      child: MetricLedger(
        entries: <LedgerEntry>[
          LedgerEntry(
            label: 'Revenue',
            value: formatPaise(mine?.revenuePaise ?? 0),
            memo: 'what you rang up',
          ),
          LedgerEntry(
            label: 'Gross profit',
            value: formatPaise(mine?.profitPaise ?? 0),
            memo: '${formatPaise(mine?.cogsPaise ?? 0)} cost of goods',
          ),
          LedgerEntry(
            label: 'Items sold',
            value: formatQty(mine?.itemsSold ?? 0),
            memo: 'by you, at any outlet',
          ),
        ],
      ),
    );
  }
}

class _OutletsPanel extends StatelessWidget {
  const _OutletsPanel({required this.data});

  final DashboardData data;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return AppPanel(
      title: 'Outlets this month',
      subtitle: 'Revenue, sales and margin, outlet by outlet',
      child: data.outlets.isEmpty
          ? const EmptyState(
              title: 'No outlets yet',
              body: 'Open one from the Outlets screen.',
              icon: LucideIcons.store,
            )
          : AppTable(
              minWidth: 620,
              columns: const <AppColumn>[
                AppColumn('Outlet', flex: 4),
                AppColumn('Revenue', flex: 3, numeric: true),
                AppColumn('Sales', flex: 2, numeric: true),
                AppColumn('Gross margin', flex: 3, numeric: true),
                AppColumn('Stock value', flex: 3, numeric: true),
              ],
              rows: <List<Widget>>[
                for (final OutletSnapshot outlet in data.outlets)
                  <Widget>[
                    Text(outlet.name, style: theme.bodyStrong),
                    Text(formatPaise(outlet.revenuePaise), style: theme.figure),
                    Text('${outlet.saleCount}', style: theme.figure),
                    Text(
                      formatPaise(outlet.grossMarginPaise),
                      style: theme.figure,
                    ),
                    Text(
                      formatPaise(outlet.stockValuePaise),
                      style: theme.figure,
                    ),
                  ],
              ],
            ),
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

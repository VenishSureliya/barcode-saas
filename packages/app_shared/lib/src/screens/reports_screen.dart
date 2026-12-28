import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../navigation/app_paths.dart';
import '../tenancy/tenancy_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/dashboard/metric_ledger.dart';
import '../widgets/ui/app_panel.dart';
import '../widgets/ui/async_content.dart';
import '../widgets/ui/button_label.dart';
import '../widgets/ui/choice_chips.dart';
import '../widgets/ui/data_table.dart';
import '../widgets/ui/metric_figure.dart';
import '../widgets/ui/page_action.dart';
import '../widgets/ui/page_scaffold.dart';
import '../widgets/ui/stat_tile.dart';

/// The outlet comparison.
///
/// Same business, same prices, different shops - so the only honest comparison
/// is what each one took and what it kept. The period lives in the page header,
/// the totals are one strip, and the table underneath repeats the same columns
/// per outlet so a row can be read against the strip without re-learning the
/// layout.
class ReportsScreen extends ConsumerWidget {
  const ReportsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<OutletSnapshot>> data = ref.watch(
      outletComparisonProvider,
    );
    final ReportPeriod period = ref.watch(reportPeriodProvider);
    final AsyncValue<List<DeadStockItem>> dead = ref.watch(deadStockProvider);
    final AsyncValue<List<OutletMovement>> movements = ref.watch(
      movementSummaryProvider,
    );
    final int deadDays = ref.watch(deadStockWindowProvider);

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        // Four actions and the period strip share one row on a desk. Below a
        // full monitor width the wider gutter leaves that row a few pixels
        // short, so the side margins step in until there is room again.
        final double gutter = constraints.maxWidth >= 1200
            ? Space.huge
            : Space.xl;
        return PageScaffold(
          gutter: gutter,
          onRefresh: () => reloadBusiness(ref, <PageRead>[
            () => ref.read(outletComparisonProvider.future),
            () => ref.read(deadStockProvider.future),
            () => ref.read(movementSummaryProvider.future),
          ]),
          actions: <Widget>[
            PageAction(
              label: 'Sales history',
              icon: LucideIcons.receipt,
              onPressed: () =>
                  context.go(AppPath.salesHistory, extra: AppPath.reports),
            ),
            PageAction(
              label: 'Stock ledger',
              icon: LucideIcons.clipboardList,
              onPressed: () =>
                  context.go(AppPath.stockLedger, extra: AppPath.reports),
            ),
            PageAction(
              label: 'Restock plan',
              icon: LucideIcons.clipboardCopy,
              onPressed: () =>
                  context.go(AppPath.restock, extra: AppPath.reports),
            ),
            PageAction(
              label: 'Finance',
              icon: LucideIcons.wallet,
              onPressed: () =>
                  context.go(AppPath.finance, extra: AppPath.reports),
            ),
          ],
          filters: <Widget>[
            ChoiceChips<ReportPeriod>(
              values: ReportPeriod.values,
              selected: period,
              labelOf: (ReportPeriod value) => value.shortLabel,
              onChoose: (ReportPeriod value) =>
                  ref.read(reportPeriodProvider.notifier).choose(value),
            ),
          ],
          inlineFilters: true,
          children: <Widget>[
            AsyncContent<List<OutletSnapshot>>(
              value: data,
              height: 320,
              loading: 'Adding up ${period.label.toLowerCase()}',
              onRetry: () => ref.invalidate(outletComparisonProvider),
              builder: (List<OutletSnapshot> outlets) {
                if (outlets.isEmpty) {
                  return const EmptyState(
                    title: 'No outlets to compare',
                    body: 'Open a second outlet to compare two shops.',
                    icon: LucideIcons.store,
                  );
                }
                return _Comparison(outlets: outlets, period: period.label);
              },
            ),
            const SizedBox(height: Space.lg),
            const _MoneyOwedPanel(),
            const SizedBox(height: Space.xxl),
            _StockPanel(
              value: ref.watch(stockValueProvider),
              categories: ref.watch(categoryValueProvider),
            ),
            const SizedBox(height: Space.lg),
            AsyncContent<List<DeadStockItem>>(
              value: dead,
              loading: 'Checking what has not sold',
              height: 260,
              onRetry: () => ref.invalidate(deadStockProvider),
              builder: (List<DeadStockItem> items) =>
                  _DeadStockPanel(items: items, days: deadDays),
            ),
            const SizedBox(height: Space.lg),
            AsyncContent<List<OutletMovement>>(
              value: movements,
              loading: 'Adding up movements',
              height: 240,
              onRetry: () => ref.invalidate(movementSummaryProvider),
              builder: (List<OutletMovement> rows) =>
                  _MovementPanel(rows: rows, period: period.label),
            ),
          ],
        );
      },
    );
  }
}

/// A small bridge to Finance: who owes the shop and whom the shop still owes,
/// with a way into either list. Loading shows a sentence and a dash, never a
/// made-up zero.
class _MoneyOwedPanel extends ConsumerWidget {
  const _MoneyOwedPanel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShadThemeData theme = ShadTheme.of(context);
    final bool largeText = MediaQuery.textScalerOf(context).scale(14) > 19;
    final AsyncValue<List<Customer>> customers = ref.watch(customersProvider);
    final AsyncValue<List<SupplierBalance>> suppliers = ref.watch(
      supplierBalancesProvider,
    );
    final int receivables = ref.watch(outstandingReceivablesProvider);
    final int payables = ref.watch(payablesTotalProvider);

    final Widget udhaar;
    if (customers.hasValue) {
      final List<Customer> all = customers.value ?? const <Customer>[];
      final int open = all.where((Customer c) => c.hasOutstanding).length;
      udhaar = _OwedBlock(
        label: 'Customers owe you',
        paise: receivables,
        memo: open == 0
            ? 'All khatas are clear'
            : open == 1
            ? '1 customer has a balance'
            : '$open customers have a balance',
        actionLabel: 'Open udhaar',
        onPressed: () =>
            context.go(AppPath.financeTab('udhaar'), extra: AppPath.reports),
      );
    } else if (customers.hasError) {
      udhaar = AsyncContent<List<Customer>>(
        value: customers,
        height: largeText ? 200 : 110,
        onRetry: () => ref.invalidate(customersProvider),
        builder: (List<Customer> _) => const SizedBox.shrink(),
      );
    } else {
      udhaar = _OwedBlock(
        label: 'Customers owe you',
        paise: 0,
        amountOverride: '—',
        memo: 'Reading udhaar…',
        actionLabel: 'Open udhaar',
        onPressed: () =>
            context.go(AppPath.financeTab('udhaar'), extra: AppPath.reports),
      );
    }

    final Widget supplierBills;
    if (suppliers.hasValue) {
      final List<SupplierBalance> all =
          suppliers.value ?? const <SupplierBalance>[];
      final int open = all
          .where((SupplierBalance s) => s.hasOutstanding)
          .length;
      supplierBills = _OwedBlock(
        label: 'You owe suppliers',
        paise: payables,
        memo: open == 0
            ? 'Nothing to pay right now'
            : open == 1
            ? '1 supplier to pay'
            : '$open suppliers to pay',
        actionLabel: 'Open payables',
        onPressed: () =>
            context.go(AppPath.financeTab('payables'), extra: AppPath.reports),
      );
    } else if (suppliers.hasError) {
      supplierBills = AsyncContent<List<SupplierBalance>>(
        value: suppliers,
        height: largeText ? 200 : 110,
        onRetry: () => ref.invalidate(supplierBalancesProvider),
        builder: (List<SupplierBalance> _) => const SizedBox.shrink(),
      );
    } else {
      supplierBills = _OwedBlock(
        label: 'You owe suppliers',
        paise: 0,
        amountOverride: '—',
        memo: 'Reading supplier bills…',
        actionLabel: 'Open payables',
        onPressed: () =>
            context.go(AppPath.financeTab('payables'), extra: AppPath.reports),
      );
    }

    return AppPanel(
      title: 'Money owed',
      subtitle: 'What customers still owe you, and what you still need to pay suppliers.',
      stackTrailing: true,
      trailing: ShadButton.outline(
        height: 48,
        leading: const Icon(LucideIcons.wallet, size: 15),
        onPressed: () => context.go(AppPath.finance, extra: AppPath.reports),
        child: const ButtonLabel('Open finance'),
      ),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          if (largeText || constraints.maxWidth < 520) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                udhaar,
                const SizedBox(height: Space.lg),
                Container(height: 1, color: theme.colorScheme.border),
                const SizedBox(height: Space.lg),
                supplierBills,
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(child: udhaar),
              const SizedBox(width: Space.xl),
              Expanded(child: supplierBills),
            ],
          );
        },
      ),
    );
  }
}

class _OwedBlock extends StatelessWidget {
  const _OwedBlock({
    required this.label,
    required this.paise,
    required this.memo,
    required this.actionLabel,
    required this.onPressed,
    this.amountOverride,
  });

  final String label;
  final int paise;
  final String memo;
  final String actionLabel;
  final VoidCallback onPressed;
  final String? amountOverride;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final String amount = amountOverride ?? formatPaise(paise);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Semantics(
          container: true,
          label: '$label, $amount, $memo',
          child: ExcludeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(label, style: theme.eyebrow),
                const SizedBox(height: Space.xs),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    amount,
                    maxLines: 1,
                    style: theme.metric.copyWith(
                      fontSize: 26,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.9,
                      height: 1,
                    ),
                  ),
                ),
                const SizedBox(height: Space.xs),
                Text(memo, style: theme.tiny),
              ],
            ),
          ),
        ),
        const SizedBox(height: Space.sm),
        ShadButton.outline(
          height: 48,
          leading: const Icon(LucideIcons.arrowRight, size: 15),
          onPressed: onPressed,
          child: ButtonLabel(actionLabel),
        ),
      ],
    );
  }
}

class _Comparison extends StatelessWidget {
  const _Comparison({required this.outlets, required this.period});

  final List<OutletSnapshot> outlets;
  final String period;

  int get _revenue =>
      outlets.fold<int>(0, (int sum, OutletSnapshot o) => sum + o.revenuePaise);
  int get _margin => outlets.fold<int>(
    0,
    (int sum, OutletSnapshot o) => sum + o.grossMarginPaise,
  );
  int get _sales =>
      outlets.fold<int>(0, (int sum, OutletSnapshot o) => sum + o.saleCount);
  double get _items => outlets.fold<double>(
    0,
    (double sum, OutletSnapshot o) => sum + o.itemsSold,
  );
  int get _stock => outlets.fold<int>(
    0,
    (int sum, OutletSnapshot o) => sum + o.stockValuePaise,
  );
  int get _low => outlets.fold<int>(
    0,
    (int sum, OutletSnapshot o) => sum + o.lowStockCount,
  );

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        StatStrip(
          tiles: <Widget>[
            StatTile(
              label: 'Revenue',
              value: formatPaise(_revenue),
              memo: period,
              lead: true,
            ),
            StatTile(
              label: 'Gross margin',
              value: formatPaise(_margin),
              memo: _revenue == 0
                  ? 'nothing sold yet'
                  : '${(_margin * 100 / _revenue).round()}% of revenue',
            ),
            StatTile(
              label: 'Sales',
              value: '$_sales',
              memo: _sales == 1 ? '1 receipt' : '$_sales receipts',
            ),
            StatTile(
              label: 'Items sold',
              value: formatQty(_items),
              memo: outlets.length == 1
                  ? 'across 1 outlet'
                  : 'across ${outlets.length} outlets',
            ),
            StatTile(
              label: 'Stock value',
              value: compactPaise(_stock),
              memo: 'at cost, all outlets',
            ),
            StatTile(
              label: 'Below reorder',
              value: '$_low',
              memo: _low == 0 ? 'nothing needs ordering' : 'restock needed',
              alert: _low > 0,
            ),
          ],
        ),
        const SizedBox(height: Space.lg),
        AppPanel(
          title: 'Outlet comparison',
          eyebrow: period,
          subtitle: outlets.length == 1
              ? 'One outlet so far. Open a second shop to compare them side '
                    'by side.'
              : 'What each shop took, kept and holds. Shares are of total '
                    'revenue.',
          child: _OutletComparison(outlets: outlets),
        ),
        const SizedBox(height: Space.lg),
        LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            // Two shops read side by side; one shop gets the whole width rather
            // than a card with an empty half beside it.
            final int columns =
                constraints.maxWidth >= 900 && outlets.length > 1 ? 2 : 1;
            final double width =
                (constraints.maxWidth - Space.lg * (columns - 1)) / columns;
            return Wrap(
              spacing: Space.lg,
              runSpacing: Space.lg,
              children: <Widget>[
                for (final OutletSnapshot outlet in outlets)
                  SizedBox(
                    width: width,
                    child: _TopItemsPanel(outlet: outlet),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _OutletComparison extends StatelessWidget {
  const _OutletComparison({required this.outlets});

  final List<OutletSnapshot> outlets;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final int totalRevenue = outlets.fold<int>(
      0,
      (int sum, OutletSnapshot outlet) => sum + outlet.revenuePaise,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (int i = 0; i < outlets.length; i++) ...<Widget>[
          if (i > 0) ...<Widget>[
            const SizedBox(height: Space.lg),
            Container(height: 1, color: theme.colorScheme.border),
            const SizedBox(height: Space.lg),
          ],
          _OutletScorecard(
            outlet: outlets[i],
            totalRevenue: totalRevenue,
            compareShares: outlets.length > 1,
          ),
        ],
      ],
    );
  }
}

/// One shop in the comparison: its revenue leads, its share of the total is a
/// bar and a printed percentage, and the other five figures sit on one ruled
/// grid so the same number is always in the same place in every shop's block.
class _OutletScorecard extends StatelessWidget {
  const _OutletScorecard({
    required this.outlet,
    required this.totalRevenue,
    required this.compareShares,
  });

  final OutletSnapshot outlet;
  final int totalRevenue;
  final bool compareShares;

  String get _summary {
    final int revenue = outlet.revenuePaise;
    final int margin = outlet.grossMarginPaise;
    final String share = totalRevenue == 0
        ? 'no revenue in this period'
        : compareShares
        ? '${(revenue * 100 / totalRevenue).round()}% of total revenue'
        : 'the only outlet';
    final String marginMemo = revenue == 0
        ? 'nothing sold yet'
        : '${(margin * 100 / revenue).round()}% of revenue';
    final String reorder = outlet.lowStockCount == 0
        ? 'nothing below reorder'
        : '${outlet.lowStockCount} below reorder';
    return '${outlet.name}: revenue ${formatPaise(revenue)}, $share, '
        'gross margin ${formatPaise(margin)}, $marginMemo, '
        '${outlet.saleCount} ${outlet.saleCount == 1 ? 'sale' : 'sales'}, '
        '${formatQty(outlet.itemsSold)} items sold, '
        'stock value ${formatPaise(outlet.stockValuePaise)}, $reorder';
  }

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final int revenue = outlet.revenuePaise;
    final int margin = outlet.grossMarginPaise;
    final bool largeText = MediaQuery.textScalerOf(context).scale(14) > 19;
    final int share = totalRevenue == 0 || !compareShares
        ? 0
        : (revenue * 100 / totalRevenue).round();
    final String shareLabel = totalRevenue == 0
        ? 'No revenue in this period'
        : '$share% of total revenue';
    final String marginMemo = revenue == 0
        ? 'nothing sold yet'
        : '${(margin * 100 / revenue).round()}% of revenue';
    final String itemsMemo = outlet.saleCount == 0
        ? 'nothing sold yet'
        : '${formatQty(outlet.itemsSold / outlet.saleCount)} per sale';

    return Semantics(
      container: true,
      label: _summary,
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final double width = constraints.maxWidth;
            // Five narrow columns on a desk, then three/two as the panel
            // narrows, and one at 200 % text so no number is squeezed.
            final int columns = largeText || width < 250
                ? 1
                : width >= 760
                ? 5
                : width >= 520
                ? 3
                : 2;
            final double itemWidth =
                (width - Space.lg * (columns - 1)) / columns;

            Widget metric(
              String label,
              String value,
              String memo, {
              bool alert = false,
            }) => SizedBox(
              width: itemWidth,
              child: MetricFigure(
                label: label,
                value: value,
                memo: memo,
                alert: alert,
              ),
            );

            final Widget heading = largeText || width < 300
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(outlet.name, style: theme.cardTitle),
                      if (compareShares) ...<Widget>[
                        const SizedBox(height: Space.xs),
                        Text(shareLabel, style: theme.tiny),
                      ],
                    ],
                  )
                : Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(outlet.name, style: theme.cardTitle),
                      ),
                      if (compareShares) ...<Widget>[
                        const SizedBox(width: Space.sm),
                        Flexible(
                          child: Text(
                            shareLabel,
                            textAlign: TextAlign.right,
                            style: theme.tiny,
                          ),
                        ),
                      ],
                    ],
                  );

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                heading,
                const SizedBox(height: Space.md),
                Text('Revenue', style: theme.eyebrow),
                const SizedBox(height: Space.xs),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    formatPaise(revenue),
                    maxLines: 1,
                    style: theme.metric.copyWith(fontSize: 28),
                  ),
                ),
                if (compareShares) ...<Widget>[
                  const SizedBox(height: Space.sm),
                  _RevenueShareBar(
                    fraction: totalRevenue == 0 ? 0 : revenue / totalRevenue,
                  ),
                ] else if (totalRevenue == 0) ...<Widget>[
                  const SizedBox(height: Space.xs),
                  Text('No revenue in this period', style: theme.tiny),
                ],
                const SizedBox(height: Space.lg),
                Wrap(
                  spacing: Space.lg,
                  runSpacing: Space.lg,
                  children: <Widget>[
                    metric('Gross margin', formatPaise(margin), marginMemo),
                    metric(
                      'Sales',
                      '${outlet.saleCount}',
                      outlet.saleCount == 1
                          ? '1 receipt'
                          : '${outlet.saleCount} receipts',
                    ),
                    metric(
                      'Items sold',
                      formatQty(outlet.itemsSold),
                      itemsMemo,
                    ),
                    metric(
                      'Stock value',
                      formatPaise(outlet.stockValuePaise),
                      'at cost',
                    ),
                    metric(
                      'Below reorder',
                      '${outlet.lowStockCount}',
                      outlet.lowStockCount == 0
                          ? 'nothing to reorder'
                          : 'restock needed',
                      alert: outlet.lowStockCount > 0,
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _RevenueShareBar extends StatelessWidget {
  const _RevenueShareBar({required this.fraction});

  final double fraction;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    const BorderRadius pill = BorderRadius.all(Radius.circular(999));
    final double share = fraction.isNaN
        ? 0
        : fraction.clamp(0.0, 1.0).toDouble();
    return SizedBox(
      height: 6,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: theme.quiet,
          shape: const RoundedSuperellipseBorder(borderRadius: pill),
        ),
        child: Align(
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: share,
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: theme.colorScheme.primary,
                shape: const RoundedSuperellipseBorder(borderRadius: pill),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TopItemsPanel extends StatelessWidget {
  const _TopItemsPanel({required this.outlet});

  final OutletSnapshot outlet;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return AppPanel(
      title: outlet.name,
      eyebrow: 'Top sellers',
      child: outlet.topItems.isEmpty
          ? Text('Nothing sold in this period.', style: theme.muted)
          : Column(
              children: <Widget>[
                for (int i = 0; i < outlet.topItems.length; i++) ...<Widget>[
                  if (i > 0)
                    Container(
                      height: 1,
                      color: ShadTheme.of(context).colorScheme.border,
                    ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: Space.sm),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        SizedBox(
                          width: 20,
                          child: Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              '${i + 1}',
                              style: theme.tiny.copyWith(
                                fontFeatures: const <FontFeature>[
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                outlet.topItems[i].name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.body,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${formatQty(outlet.topItems[i].qty)} sold Â· '
                                '${formatPaise(outlet.topItems[i].revenuePaise)}',
                                style: theme.tiny.copyWith(
                                  fontFeatures: const <FontFeature>[
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}

class _StockPanel extends StatelessWidget {
  const _StockPanel({required this.value, required this.categories});

  final StockValue value;
  final List<CategoryValue> categories;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final List<CategoryValue> shown = categories.take(6).toList();
    final List<CategoryValue> rest = categories.skip(6).toList();
    final int listTotal = value.listPaise;

    return AppPanel(
      title: 'What the shelves are worth',
      subtitle: value.qty == 0
          ? 'Nothing is on hand right now.'
          : '${formatQty(value.qty)} units at cost, and what they would bring '
                'in at list price.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          MetricLedger(
            entries: <LedgerEntry>[
              LedgerEntry(
                label: 'At cost',
                value: formatPaise(value.costPaise),
                memo: 'what the goods cost the business',
              ),
              LedgerEntry(
                label: 'At list',
                value: formatPaise(value.listPaise),
                memo: 'if every unit sold at its price',
              ),
              LedgerEntry(
                label: 'Margin in stock',
                value: formatPaise(value.marginPaise),
                memo: listTotal == 0
                    ? 'nothing to price'
                    : '${(value.marginRate * 100).round()}% of the list value',
              ),
            ],
          ),
          if (categories.isNotEmpty) ...<Widget>[
            const SizedBox(height: Space.xl),
            Text('By category', style: theme.eyebrow),
            const SizedBox(height: Space.sm),
            for (final CategoryValue row in shown)
              _CategoryRow(row: row, listTotal: listTotal),
            if (rest.isNotEmpty)
              _CategoryRow(
                row: CategoryValue(
                  category: 'Other (${rest.length})',
                  qty: rest.fold(
                    0,
                    (double sum, CategoryValue r) => sum + r.qty,
                  ),
                  costPaise: rest.fold(
                    0,
                    (int sum, CategoryValue r) => sum + r.costPaise,
                  ),
                  listPaise: rest.fold(
                    0,
                    (int sum, CategoryValue r) => sum + r.listPaise,
                  ),
                ),
                listTotal: listTotal,
              ),
          ],
        ],
      ),
    );
  }
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({required this.row, required this.listTotal});

  final CategoryValue row;
  final int listTotal;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final int share = listTotal == 0
        ? 0
        : (row.listPaise * 100 / listTotal).round();
    // At 200 % text the figure and its share no longer fit beside the category,
    // so the row becomes one sentence: the numbers below their heading rather
    // than a value squeezed off the edge.
    final bool stacked = MediaQuery.textScalerOf(context).scale(14) > 19;

    final Widget heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          row.category,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.body,
        ),
        const SizedBox(height: 2),
        Text(
          '${formatQty(row.qty)} units Â· ${formatPaise(row.costPaise)} at cost',
          style: theme.tiny.copyWith(
            fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
    final Widget figure = Text(
      formatPaise(row.listPaise),
      style: theme.figure.copyWith(
        fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
      ),
    );
    final Widget shareText = Text('$share% of stock', style: theme.tiny);

    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: theme.colorScheme.border)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.sm),
        child: stacked
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  heading,
                  const SizedBox(height: Space.xs),
                  Wrap(
                    spacing: Space.sm,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[figure, shareText],
                  ),
                ],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(child: heading),
                  const SizedBox(width: Space.md),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: <Widget>[
                      figure,
                      const SizedBox(height: 2),
                      shareText,
                    ],
                  ),
                ],
              ),
      ),
    );
  }
}

class _DeadStockPanel extends ConsumerWidget {
  const _DeadStockPanel({required this.items, required this.days});

  final List<DeadStockItem> items;
  final int days;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShadThemeData theme = ShadTheme.of(context);
    final DateTime now = DateTime.now();
    final int tiedUp = items.fold(
      0,
      (int sum, DeadStockItem item) => sum + item.costPaise,
    );

    return AppPanel(
      title: 'Dead stock',
      subtitle: items.isEmpty
          ? 'Nothing with stock has gone $days days without a sale.'
          : '${formatPaise(tiedUp)} tied up in '
                '${items.length == 1 ? 'one product' : '${items.length} products'} '
                'with no sale in $days days.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Text('No sale for', style: theme.tiny),
              ChoiceChips<int>(
                values: const <int>[30, 60, 90],
                selected: days,
                labelOf: (int value) => '$value days',
                onChoose: (int value) =>
                    ref.read(deadStockWindowProvider.notifier).choose(value),
              ),
            ],
          ),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: Space.md),
              child: Text(
                'Every product with stock has sold inside this window. Give it '
                'time, or widen the window to see the slow movers.',
                style: theme.muted,
              ),
            )
          else
            for (final DeadStockItem item in items.take(8))
              _DeadStockRow(item: item, now: now),
          if (items.length > 8)
            Padding(
              padding: const EdgeInsets.only(top: Space.sm),
              child: Text(
                'And ${items.length - 8} more. The panel shows the eight '
                'biggest piles; the stock ledger has every movement.',
                style: theme.tiny,
              ),
            ),
        ],
      ),
    );
  }
}

class _DeadStockRow extends StatelessWidget {
  const _DeadStockRow({required this.item, required this.now});

  final DeadStockItem item;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final int? soldDays = item.daysSinceSold(now);
    final String sold = soldDays == null
        ? 'never sold'
        : soldDays == 1
        ? 'last sold yesterday'
        : 'last sold $soldDays days ago';

    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: theme.colorScheme.border)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.sm),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    item.product.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.body,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${formatQty(item.qty)} ${item.product.unit} on hand Â· '
                    '$sold',
                    style: theme.tiny.copyWith(
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: Space.md),
            Text(
              formatPaise(item.costPaise),
              style: theme.figure.copyWith(
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MovementPanel extends StatelessWidget {
  const _MovementPanel({required this.rows, required this.period});

  final List<OutletMovement> rows;
  final String period;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final bool empty = rows.every((OutletMovement row) => row.isEmpty);

    return AppPanel(
      title: 'What moved',
      eyebrow: period,
      subtitle:
          'Stock that arrived, left, sold and was written off. Sales are '
          'counted apart from the rest.',
      child: empty
          ? Padding(
              padding: const EdgeInsets.only(top: Space.md),
              child: Text('No movements in this period.', style: theme.muted),
            )
          : LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                if (constraints.maxWidth < 620) {
                  return _MovementFacts(rows: rows);
                }
                return AppTable(
                  minWidth: 620,
                  columns: const <AppColumn>[
                    AppColumn('Outlet', flex: 4),
                    AppColumn('In', flex: 2, numeric: true),
                    AppColumn('Out', flex: 2, numeric: true),
                    AppColumn('Sold', flex: 2, numeric: true),
                    AppColumn('Damaged', flex: 2, numeric: true),
                  ],
                  rows: <List<Widget>>[
                    for (final OutletMovement row in rows)
                      <Widget>[
                        Text(row.outletName, style: theme.bodyStrong),
                        Text(formatQty(row.inQty), style: theme.figure),
                        Text(formatQty(row.outQty), style: theme.figure),
                        Text(formatQty(row.soldQty), style: theme.figure),
                        Text(
                          formatQty(row.damagedQty),
                          style: row.damagedQty > 0
                              ? theme.figure.copyWith(color: theme.dangerText)
                              : theme.figure,
                        ),
                      ],
                  ],
                );
              },
            ),
    );
  }
}

class _MovementFacts extends StatelessWidget {
  const _MovementFacts({required this.rows});

  final List<OutletMovement> rows;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    Widget pair(String label, String value, {bool alert = false}) {
      return Text.rich(
        TextSpan(
          children: <InlineSpan>[
            TextSpan(text: '$label ', style: theme.tiny),
            TextSpan(
              text: value,
              style: alert && value != '0'
                  ? theme.figure.copyWith(color: theme.dangerText)
                  : theme.figure,
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (int i = 0; i < rows.length; i++) ...<Widget>[
          if (i > 0) Container(height: 1, color: theme.colorScheme.border),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(rows[i].outletName, style: theme.bodyStrong),
                const SizedBox(height: Space.sm),
                Wrap(
                  spacing: Space.lg,
                  runSpacing: Space.xs,
                  children: <Widget>[
                    pair('In', formatQty(rows[i].inQty)),
                    pair('Out', formatQty(rows[i].outQty)),
                    pair('Sold', formatQty(rows[i].soldQty)),
                    pair('Damaged', formatQty(rows[i].damagedQty), alert: true),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

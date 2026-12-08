import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../tenancy/tenancy_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/dashboard/metric_ledger.dart';
import '../widgets/ui/app_page_route.dart';
import '../widgets/ui/app_panel.dart';
import '../widgets/ui/async_content.dart';
import '../widgets/ui/button_label.dart';
import '../widgets/ui/choice_chips.dart';
import '../widgets/ui/data_table.dart';
import '../widgets/ui/page_scaffold.dart';
import '../widgets/ui/stat_tile.dart';
import 'stock_ledger_screen.dart';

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

    return PageScaffold(
      onRefresh: () => reloadBusiness(ref, <PageRead>[
        () => ref.read(outletComparisonProvider.future),
        () => ref.read(deadStockProvider.future),
        () => ref.read(movementSummaryProvider.future),
      ]),
      title: 'Reports',
      subtitle:
          'Revenue, gross margin and stock, outlet by outlet. Everyone in the '
          'business sees these totals.',
      actions: <Widget>[
        ShadButton.outline(
          height: 48,
          leading: const Icon(LucideIcons.clipboardList, size: 15),
          onPressed: () =>
              Navigator.of(context)
                  .push(appPageRoute<void>(const StockLedgerScreen())),
          child: const ButtonLabel('Stock ledger'),
        ),
        ChoiceChips<ReportPeriod>(
          values: ReportPeriod.values,
          selected: period,
          labelOf: (ReportPeriod value) => value.label,
          onChoose: (ReportPeriod value) =>
              ref.read(reportPeriodProvider.notifier).choose(value),
        ),
      ],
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

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        // Seven columns need 760 px. A phone only ever saw "Outlet" and a
        // clipped "Revenue", and the scroll bar that would reveal the rest is
        // invisible on touch. Below the table's own minimum each shop becomes a
        // short fact sheet: the same seven numbers, two per line, with nothing
        // off-screen.
        if (constraints.maxWidth < 760) {
          return _Facts(outlets: outlets);
        }

        return AppTable(
          minWidth: 760,
          columns: const <AppColumn>[
            AppColumn('Outlet', flex: 4),
            AppColumn('Revenue', flex: 3, numeric: true),
            AppColumn('Gross margin', flex: 3, numeric: true),
            AppColumn('Sales', flex: 2, numeric: true),
            AppColumn('Items sold', flex: 2, numeric: true),
            AppColumn('Stock value', flex: 3, numeric: true),
            AppColumn('Below reorder', flex: 2, numeric: true),
          ],
          rows: <List<Widget>>[
            for (final OutletSnapshot outlet in outlets)
              <Widget>[
                Text(outlet.name, style: theme.bodyStrong),
                Text(formatPaise(outlet.revenuePaise), style: theme.figure),
                Text(formatPaise(outlet.grossMarginPaise), style: theme.figure),
                Text('${outlet.saleCount}', style: theme.figure),
                Text(formatQty(outlet.itemsSold), style: theme.figure),
                Text(formatPaise(outlet.stockValuePaise), style: theme.figure),
                Text(
                  outlet.lowStockCount == 0 ? '0' : '${outlet.lowStockCount}',
                  style: outlet.lowStockCount == 0
                      ? theme.figure
                      : theme.figure.copyWith(color: theme.dangerText),
                ),
              ],
          ],
        );
      },
    );
  }
}

class _Facts extends StatelessWidget {
  const _Facts({required this.outlets});

  final List<OutletSnapshot> outlets;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final bool largeText = MediaQuery.textScalerOf(context).scale(14) > 19;

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        // Two pairs need room for the widest label beside its number. Below
        // that the facts stack, one per line, rather than shaving either side.
        final bool single = largeText || constraints.maxWidth < 340;
        final double pairWidth = single
            ? constraints.maxWidth
            : (constraints.maxWidth - Space.lg) / 2;

        Widget fact(String label, String value, {bool alert = false}) {
          return SizedBox(
            width: pairWidth,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Flexible(child: Text(label, style: theme.tiny)),
                const SizedBox(width: Space.sm),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      value,
                      textAlign: TextAlign.right,
                      style: alert
                          ? theme.figure.copyWith(color: theme.dangerText)
                          : theme.figure,
                    ),
                  ),
                ),
              ],
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            for (int i = 0; i < outlets.length; i++) ...<Widget>[
              if (i > 0)
                Container(
                  height: 1,
                  color: ShadTheme.of(context).colorScheme.border,
                ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: Space.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(outlets[i].name, style: theme.bodyStrong),
                    const SizedBox(height: Space.sm),
                    Wrap(
                      spacing: Space.lg,
                      runSpacing: Space.xs,
                      children: <Widget>[
                        fact('Revenue', formatPaise(outlets[i].revenuePaise)),
                        fact(
                          'Gross margin',
                          formatPaise(outlets[i].grossMarginPaise),
                        ),
                        fact('Sales', '${outlets[i].saleCount}'),
                        fact('Items sold', formatQty(outlets[i].itemsSold)),
                        fact(
                          'Stock value',
                          formatPaise(outlets[i].stockValuePaise),
                        ),
                        fact(
                          'Below reorder',
                          '${outlets[i].lowStockCount}',
                          alert: outlets[i].lowStockCount > 0,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ],
        );
      },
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
                                '${formatQty(outlet.topItems[i].qty)} sold · '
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
          '${formatQty(row.qty)} units · ${formatPaise(row.costPaise)} at cost',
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
                    '${formatQty(item.qty)} ${item.product.unit} on hand · '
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

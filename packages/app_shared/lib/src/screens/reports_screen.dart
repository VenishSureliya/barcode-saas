import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../tenancy/tenancy_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/ui/app_panel.dart';
import '../widgets/ui/async_content.dart';
import '../widgets/ui/button_label.dart';
import '../widgets/ui/data_table.dart';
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

    return PageScaffold(
      onRefresh: () => reloadBusiness(ref, <PageRead>[
        () => ref.read(outletComparisonProvider.future),
      ]),
      title: 'Reports',
      subtitle:
          'Revenue, gross margin and stock, outlet by outlet. Everyone in the '
          'business sees these totals.',
      actions: <Widget>[const _PeriodPicker()],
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
      ],
    );
  }
}

class _PeriodPicker extends ConsumerWidget {
  const _PeriodPicker();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ReportPeriod chosen = ref.watch(reportPeriodProvider);

    return Wrap(
      spacing: Space.sm,
      runSpacing: Space.sm,
      children: <Widget>[
        for (final ReportPeriod period in ReportPeriod.values)
          period == chosen
              ? ShadButton(
                  height: 48,
                  onPressed: () {},
                  child: ButtonLabel(period.label),
                )
              : ShadButton.outline(
                  height: 48,
                  onPressed: () =>
                      ref.read(reportPeriodProvider.notifier).choose(period),
                  child: ButtonLabel(period.label),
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
              tone: PanelTone.wash,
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
                Container(height: 1, color: ShadTheme.of(context).colorScheme.border),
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
                    Container(height: 1, color: ShadTheme.of(context).colorScheme.border),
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

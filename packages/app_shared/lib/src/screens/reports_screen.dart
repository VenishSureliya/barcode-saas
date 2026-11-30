import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../tenancy/tenancy_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/ui/app_panel.dart';
import '../widgets/ui/async_content.dart';
import '../widgets/ui/button_label.dart';
import '../widgets/ui/page_scaffold.dart';

/// The outlet comparison.
///
/// Same business, same prices, different shops - so the only honest comparison
/// is what each one took and what it kept. The table carries the numbers; the
/// cards under it answer the next question, "of what?".
class ReportsScreen extends ConsumerWidget {
  const ReportsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<OutletSnapshot>> data = ref.watch(
      outletComparisonProvider,
    );
    final ReportPeriod period = ref.watch(reportPeriodProvider);

    return PageScaffold(
      title: 'Reports',
      subtitle:
          'Revenue, gross margin and stock, outlet by outlet. Everyone in the '
          'business sees these totals.',
      children: <Widget>[
        const _PeriodPicker(),
        const SizedBox(height: Space.lg),
        AsyncContent<List<OutletSnapshot>>(
          value: data,
          height: 320,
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
  int get _margin =>
      outlets.fold<int>(0, (int sum, OutletSnapshot o) => sum + o.grossMarginPaise);
  int get _sales =>
      outlets.fold<int>(0, (int sum, OutletSnapshot o) => sum + o.saleCount);
  double get _items =>
      outlets.fold<double>(0, (double sum, OutletSnapshot o) => sum + o.itemsSold);
  int get _stock => outlets.fold<int>(
    0,
    (int sum, OutletSnapshot o) => sum + o.stockValuePaise,
  );
  int get _low =>
      outlets.fold<int>(0, (int sum, OutletSnapshot o) => sum + o.lowStockCount);

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        AppPanel(
          title: 'All outlets',
          eyebrow: period,
          tone: PanelTone.wash,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Wrap(
                spacing: Space.xl,
                runSpacing: Space.md,
                children: <Widget>[
                  _Total(label: 'Revenue', value: formatPaise(_revenue)),
                  _Total(label: 'Gross margin', value: formatPaise(_margin)),
                  _Total(label: 'Sales', value: '$_sales'),
                  _Total(label: 'Items sold', value: formatQty(_items)),
                  _Total(label: 'Stock value', value: formatPaise(_stock)),
                  _Total(
                    label: 'Below reorder',
                    value: '$_low',
                    alert: _low > 0,
                  ),
                ],
              ),
              const SizedBox(height: Space.lg),
              const ShadSeparator.horizontal(margin: EdgeInsets.zero),
              const SizedBox(height: Space.md),
              _OutletTable(outlets: outlets),
            ],
          ),
        ),
        const SizedBox(height: Space.lg),
        LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final bool wide = constraints.maxWidth >= 900;
            return Wrap(
              spacing: Space.lg,
              runSpacing: Space.lg,
              children: <Widget>[
                for (final OutletSnapshot outlet in outlets)
                  SizedBox(
                    width: wide
                        ? (constraints.maxWidth - Space.lg) / 2
                        : constraints.maxWidth,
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

class _Total extends StatelessWidget {
  const _Total({required this.label, required this.value, this.alert = false});

  final String label;
  final String value;
  final bool alert;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return Semantics(
      label: '$label, $value',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(label, style: theme.eyebrow),
            const SizedBox(height: 2),
            Text(
              value,
              style: theme.metric.copyWith(
                fontSize: 20,
                color: alert ? theme.dangerText : theme.fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OutletTable extends StatelessWidget {
  const _OutletTable({required this.outlets});

  final List<OutletSnapshot> outlets;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return Column(
      children: <Widget>[
        for (int i = 0; i < outlets.length; i++) ...<Widget>[
          if (i > 0) const ShadSeparator.horizontal(margin: EdgeInsets.zero),
          Semantics(
            container: true,
            label:
                '${outlets[i].name}: ${formatPaise(outlets[i].revenuePaise)} '
                'revenue, ${formatPaise(outlets[i].grossMarginPaise)} gross '
                'margin, ${outlets[i].saleCount} sales, '
                '${formatQty(outlets[i].itemsSold)} items, '
                '${formatPaise(outlets[i].stockValuePaise)} stock, '
                '${outlets[i].lowStockCount} below reorder',
            child: ExcludeSemantics(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: Space.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            outlets[i].name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.bodyStrong,
                          ),
                        ),
                        if (outlets[i].lowStockCount > 0)
                          ShadBadge.destructive(
                            child: Text(
                              '${outlets[i].lowStockCount} low',
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: Space.xs),
                    Wrap(
                      spacing: Space.lg,
                      runSpacing: Space.xs,
                      children: <Widget>[
                        _Cell(
                          label: 'Revenue',
                          value: formatPaise(outlets[i].revenuePaise),
                        ),
                        _Cell(
                          label: 'Margin',
                          value: formatPaise(outlets[i].grossMarginPaise),
                        ),
                        _Cell(
                          label: 'Sales',
                          value: '${outlets[i].saleCount}',
                        ),
                        _Cell(
                          label: 'Items',
                          value: formatQty(outlets[i].itemsSold),
                        ),
                        _Cell(
                          label: 'Stock',
                          value: formatPaise(outlets[i].stockValuePaise),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(label, style: theme.eyebrow),
        Text(value, style: theme.figure.copyWith(fontSize: 14)),
      ],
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
                    const ShadSeparator.horizontal(margin: EdgeInsets.zero),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: Space.sm),
                    child: Row(
                      children: <Widget>[
                        SizedBox(
                          width: 20,
                          child: Text(
                            '${i + 1}',
                            style: theme.tiny.copyWith(
                              fontFeatures: const <FontFeature>[
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            outlet.topItems[i].name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.body,
                          ),
                        ),
                        const SizedBox(width: Space.sm),
                        Text(
                          formatQty(outlet.topItems[i].qty),
                          style: theme.figure.copyWith(fontSize: 14),
                        ),
                        const SizedBox(width: Space.md),
                        Text(
                          formatPaise(outlet.topItems[i].revenuePaise),
                          style: theme.tiny,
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

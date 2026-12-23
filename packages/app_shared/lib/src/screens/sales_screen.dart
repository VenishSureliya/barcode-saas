import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../navigation/app_paths.dart';
import '../tenancy/tenancy_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/dashboard/product_search.dart';
import '../widgets/ui/app_panel.dart';
import '../widgets/ui/app_row_button.dart';
import '../widgets/ui/async_content.dart';
import '../widgets/ui/button_label.dart';
import '../widgets/ui/choice_chips.dart';
import '../widgets/ui/page_scaffold.dart';

/// Selling: search products to add to the cart and read previous sales.
///
/// The basket itself lives on the separate cart page, reached from the top-bar
/// cart button and the floating cart chip. That keeps this page focused on
/// finding the next product and reviewing past sales instead of scrolling past
/// a thousand-product list to reach the checkout.
class SalesScreen extends ConsumerWidget {
  const SalesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PageScaffold(
      onRefresh: () => reloadBusiness(ref, <PageRead>[
        () => ref.read(outletsProvider.future),
        () => ref.read(productsProvider.future),
        () => ref.read(stockLevelsProvider.future),
        () => ref.read(mySalesProvider.future),
      ]),
      children: <Widget>[
        ProductSearch(
          productBackPath: AppPath.sales,
          child: const _RecentSalesPanel(),
        ),
      ],
    );
  }
}

enum _SaleRange { all, today, week, month }

extension on _SaleRange {
  String get label => switch (this) {
    _SaleRange.all => 'All',
    _SaleRange.today => 'Today',
    _SaleRange.week => '7 days',
    _SaleRange.month => '30 days',
  };

  bool includes(DateTime at, DateTime now) => switch (this) {
    _SaleRange.all => true,
    _SaleRange.today =>
      at.year == now.year && at.month == now.month && at.day == now.day,
    _SaleRange.week => !at.isBefore(now.subtract(const Duration(days: 7))),
    _SaleRange.month => !at.isBefore(now.subtract(const Duration(days: 30))),
  };
}

enum _SaleSort { newest, oldest, highest, lowest }

extension on _SaleSort {
  String get label => switch (this) {
    _SaleSort.newest => 'Newest',
    _SaleSort.oldest => 'Oldest',
    _SaleSort.highest => 'Highest',
    _SaleSort.lowest => 'Lowest',
  };
}

class _RecentSalesPanel extends ConsumerStatefulWidget {
  const _RecentSalesPanel();

  @override
  ConsumerState<_RecentSalesPanel> createState() => _RecentSalesPanelState();
}

class _RecentSalesPanelState extends ConsumerState<_RecentSalesPanel> {
  _SaleRange _range = _SaleRange.all;
  _SaleSort _sort = _SaleSort.newest;
  String _outletId = '';

  DateTime _soldAt(Map<String, dynamic> row) =>
      DateTime.parse(row['sold_at'] as String).toLocal();

  int _total(Map<String, dynamic> row) => (row['total_paise'] as num).toInt();

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final AsyncValue<List<Map<String, dynamic>>> sales = ref.watch(
      mySalesProvider,
    );
    final List<Outlet> outlets =
        ref.watch(outletsProvider).value ?? const <Outlet>[];
    final Map<String, String> names = <String, String>{
      for (final Outlet outlet in outlets) outlet.id: outlet.name,
    };

    final List<Map<String, dynamic>> all =
        sales.value ?? const <Map<String, dynamic>>[];
    final DateTime now = DateTime.now();
    final List<Map<String, dynamic>> shown = all.where((
      Map<String, dynamic> row,
    ) {
      if (_outletId.isNotEmpty && row['outlet_id'] != _outletId) return false;
      return _range.includes(_soldAt(row), now);
    }).toList();
    shown.sort((Map<String, dynamic> a, Map<String, dynamic> b) {
      final DateTime aAt = _soldAt(a);
      final DateTime bAt = _soldAt(b);
      return switch (_sort) {
        _SaleSort.newest => bAt.compareTo(aAt),
        _SaleSort.oldest => aAt.compareTo(bAt),
        _SaleSort.highest => _total(b).compareTo(_total(a)),
        _SaleSort.lowest => _total(a).compareTo(_total(b)),
      };
    });

    Widget filterRow(String label, Widget chips) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(label, style: theme.tiny),
        const SizedBox(height: Space.xs),
        chips,
      ],
    );

    return AppPanel(
      title: 'Your recent sales',
      subtitle: 'Only your own, at any outlet',
      stackTrailing: true,
      trailing: ShadButton.outline(
        height: 48,
        leading: const Icon(LucideIcons.history, size: 15),
        onPressed: () => context.go(AppPath.salesHistory),
        child: const ButtonLabel('All sales'),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          filterRow(
            'Period',
            ChoiceChips<_SaleRange>(
              values: _SaleRange.values,
              selected: _range,
              labelOf: (_SaleRange value) => value.label,
              onChoose: (_SaleRange value) => setState(() => _range = value),
            ),
          ),
          if (outlets.isNotEmpty) ...<Widget>[
            const SizedBox(height: Space.sm),
            filterRow(
              'Outlet',
              ChoiceChips<String>(
                values: <String>['', ...outlets.map((Outlet o) => o.id)],
                selected: _outletId,
                labelOf: (String value) =>
                    value.isEmpty ? 'All outlets' : names[value] ?? 'Outlet',
                onChoose: (String value) => setState(() => _outletId = value),
              ),
            ),
          ],
          const SizedBox(height: Space.sm),
          filterRow(
            'Sort',
            ChoiceChips<_SaleSort>(
              values: _SaleSort.values,
              selected: _sort,
              labelOf: (_SaleSort value) => value.label,
              onChoose: (_SaleSort value) => setState(() => _sort = value),
            ),
          ),
          const SizedBox(height: Space.lg),
          AsyncContent<List<Map<String, dynamic>>>(
            value: sales,
            loading: 'Reading your sales',
            onRetry: () => ref.invalidate(mySalesProvider),
            builder: (List<Map<String, dynamic>> rows) {
              if (rows.isEmpty) {
                return const EmptyState(
                  title: 'No sales yet',
                  body: 'The first sale you record will appear here.',
                  icon: LucideIcons.receipt,
                );
              }
              if (shown.isEmpty) {
                return const EmptyState(
                  title: 'No sales match',
                  body: 'Try another period, outlet or sort.',
                  icon: LucideIcons.searchX,
                );
              }
              return Column(
                children: <Widget>[
                  for (int i = 0; i < shown.length; i++) ...<Widget>[
                    if (i > 0)
                      const ShadSeparator.horizontal(margin: EdgeInsets.zero),
                    AppRowButton(
                      onPressed: () => context.go(
                        AppPath.bill(shown[i]['id'] as String),
                        // Back returns the cashier to Sales, not to a history
                        // they never opened.
                        extra: AppPath.sales,
                      ),
                      label:
                          'Sale at ${names[shown[i]['outlet_id']] ?? 'an outlet'}, '
                          '${formatPaise(_total(shown[i]))}',
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: Space.sm),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: <Widget>[
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  Text(
                                    names[shown[i]['outlet_id']] ?? 'An outlet',
                                    style: theme.body,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    DateFormat('d MMM, HH:mm')
                                        .format(_soldAt(shown[i])),
                                    style: theme.tiny,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: Space.md),
                            Text(
                              formatPaise(_total(shown[i])),
                              style: theme.figure,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

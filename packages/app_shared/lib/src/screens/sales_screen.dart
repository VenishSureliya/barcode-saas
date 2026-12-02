import 'package:app_core/app_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../tenancy/tenancy_providers.dart';
import '../tenancy/tenancy_repository.dart';
import '../theme/app_theme.dart';
import '../widgets/ui/app_panel.dart';
import '../widgets/ui/app_row_button.dart';
import '../widgets/ui/app_toast.dart';
import '../widgets/ui/async_content.dart';
import '../widgets/ui/button_label.dart';
import '../widgets/ui/field_semantics.dart';
import '../widgets/ui/page_scaffold.dart';
import '../widgets/ui/skeleton.dart';

/// Ringing a sale.
///
/// The employee picks the outlet here, every time, because they are not tied to
/// one. The price comes from the catalogue and is not editable at the till: one
/// price applies at every outlet, and a discount is a different decision than a
/// sale.
class SalesScreen extends ConsumerStatefulWidget {
  const SalesScreen({super.key});

  @override
  ConsumerState<SalesScreen> createState() => _SalesScreenState();
}

class _SalesScreenState extends ConsumerState<SalesScreen> {
  final TextEditingController _search = TextEditingController();
  final List<_CartLine> _cart = <_CartLine>[];
  String _query = '';
  String? _outletId;
  bool _busy = false;

  @override
  void dispose() {
    _search.dispose();
    for (final _CartLine line in _cart) {
      line.dispose();
    }
    super.dispose();
  }

  int get _totalPaise => _cart.fold<int>(
    0,
    (int sum, _CartLine line) =>
        sum + (line.product.pricePaise * line.quantity).round(),
  );

  /// The picked outlet, or the first open one so the till is never blocked by
  /// an empty selection.
  Outlet _chosen(List<Outlet> open) {
    for (final Outlet outlet in open) {
      if (outlet.id == _outletId) return outlet;
    }
    return open.first;
  }

  void _add(Product product) {
    if (_cart.any((_CartLine line) => line.product.id == product.id)) {
      _toast('Already in this sale', 'Change its quantity in the basket.');
      return;
    }
    setState(() {
      _cart.add(_CartLine(product));
      _query = '';
    });
    _search.clear();
  }

  void _toast(String title, String message) {
    showAppToast(context, title: title, description: message);
  }

  Future<void> _record(Outlet outlet) async {
    final String? businessId = ref.read(businessIdProvider);
    if (businessId == null || _busy) return;

    final List<_CartLine> valid = _cart
        .where((_CartLine line) => line.quantity > 0)
        .toList();
    if (valid.isEmpty) {
      _toast('Nothing to sell', 'Add at least one item with a quantity.');
      return;
    }

    final int total = valid.fold<int>(
      0,
      (int sum, _CartLine line) =>
          sum + (line.product.pricePaise * line.quantity).round(),
    );

    setState(() => _busy = true);
    try {
      await ref
          .read(tenancyRepositoryProvider)
          .recordSale(
            businessId: businessId,
            outletId: outlet.id,
            lines: valid
                .map(
                  (_CartLine line) => SaleLineDraft(
                    productId: line.product.id,
                    qty: line.quantity,
                    unitPricePaise: line.product.pricePaise,
                  ),
                )
                .toList(),
            paymentMethod: null,
          );
      for (final _CartLine line in valid) {
        line.dispose();
      }
      setState(() {
        _cart.clear();
        _busy = false;
      });
      refreshBusiness(ref);
      _toast('Sale recorded', '${formatPaise(total)} at ${outlet.name}.');
    } on TenancyFailure catch (failure) {
      if (mounted) {
        setState(() => _busy = false);
        _toast('The sale was not recorded', failure.message);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<Outlet>> outlets = ref.watch(outletsProvider);
    final AsyncValue<List<Product>> products = ref.watch(productsProvider);
    final AsyncValue<List<StockLevel>> stock = ref.watch(stockLevelsProvider);

    return PageScaffold(
      onRefresh: () => reloadBusiness(ref, <PageRead>[
        () => ref.read(outletsProvider.future),
        () => ref.read(productsProvider.future),
        () => ref.read(stockLevelsProvider.future),
        () => ref.read(mySalesProvider.future),
      ]),
      title: 'Sales',
      subtitle:
          'Pick the outlet you are selling from. Prices are set by the '
          'business.',
      children: <Widget>[
        AsyncContent<List<Outlet>>(
          value: outlets,
          height: 96,
          skeleton: const _SalesLoading(),
          onRetry: () => ref.invalidate(outletsProvider),
          builder: (List<Outlet> all) {
            final List<Outlet> open = all
                .where((Outlet outlet) => outlet.active)
                .toList();
            if (open.isEmpty) {
              return const EmptyState(
                title: 'No open outlet',
                body: 'An owner has to open an outlet before anything can be sold.',
                icon: LucideIcons.store,
              );
            }
            final Outlet chosen = _chosen(open);

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text('Selling from', style: ShadTheme.of(context).eyebrow),
                const SizedBox(height: Space.sm),
                Wrap(
                  spacing: Space.sm,
                  runSpacing: Space.sm,
                  children: <Widget>[
                    for (final Outlet outlet in open)
                      outlet.id == chosen.id
                          // Secondary, not primary: the chosen outlet is a
                          // state, and the primary fill belongs to "Record sale"
                          // in the basket a few rows below.
                          ? ShadButton.secondary(
                              height: 48,
                              onPressed: () {},
                              child: ButtonLabel(outlet.name),
                            )
                          : ShadButton.outline(
                              height: 48,
                              onPressed: () =>
                                  setState(() => _outletId = outlet.id),
                              child: ButtonLabel(outlet.name),
                            ),
                  ],
                ),
                const SizedBox(height: Space.lg),
                LayoutBuilder(
                  builder: (BuildContext context, BoxConstraints constraints) {
                    final bool wide = constraints.maxWidth >= 900;
                    final Widget picker = _ProductPicker(
                      products: products,
                      stock: stock,
                      outletId: chosen.id,
                      query: _query,
                      onQuery: (String value) =>
                          setState(() => _query = value.trim().toLowerCase()),
                      search: _search,
                      onAdd: _add,
                      onRetry: () {
                        ref.invalidate(productsProvider);
                        ref.invalidate(stockLevelsProvider);
                      },
                    );
                    final Widget basket = _Basket(
                      lines: _cart,
                      totalPaise: _totalPaise,
                      busy: _busy,
                      onRemove: (_CartLine line) => setState(() {
                        _cart.remove(line);
                        line.dispose();
                      }),
                      onChanged: () => setState(() {}),
                      onRecord: () => _record(chosen),
                    );

                    if (!wide) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          picker,
                          const SizedBox(height: Space.md),
                          basket,
                        ],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Expanded(flex: 6, child: picker),
                        const SizedBox(width: Space.md + 4),
                        Expanded(flex: 5, child: basket),
                      ],
                    );
                  },
                ),
              ],
            );
          },
        ),
        const SizedBox(height: Space.lg),
        const _RecentSalesPanel(),
      ],
    );
  }
}

/// One product in the basket, with an editable quantity.
class _CartLine {
  _CartLine(this.product);

  final Product product;
  final TextEditingController qty = TextEditingController(text: '1');

  double get quantity => double.tryParse(qty.text.trim()) ?? 0;

  void dispose() => qty.dispose();
}

/// The till before the outlet read answers.
///
/// "Selling from" is static copy, so it stays; the outlet chips, the item list
/// and the basket take their real shapes. The basket is genuinely empty on a
/// fresh screen, so it keeps its real empty state rather than a fake list.
class _SalesLoading extends StatelessWidget {
  const _SalesLoading();

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text('Selling from', style: theme.eyebrow),
        const SizedBox(height: Space.sm),
        const Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: <Widget>[
            SkeletonBox(width: 104, height: 48),
            SkeletonBox(width: 88, height: 48),
            SkeletonBox(width: 112, height: 48),
          ],
        ),
        const SizedBox(height: Space.lg),
        LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            const Widget picker = _PickerSkeleton();
            const Widget basket = _BasketSkeleton();

            if (constraints.maxWidth < 900) {
              return const Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  picker,
                  SizedBox(height: Space.md),
                  basket,
                ],
              );
            }
            return const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(flex: 6, child: picker),
                SizedBox(width: Space.md + 4),
                Expanded(flex: 5, child: basket),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _PickerSkeleton extends StatelessWidget {
  const _PickerSkeleton();

  @override
  Widget build(BuildContext context) {
    return AppPanel(
      title: 'Add items',
      subtitle: 'Tap an item to put it in the basket',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const SkeletonBox(height: 40),
          const SizedBox(height: Space.sm),
          const _PickerRowsSkeleton(rows: 5),
        ],
      ),
    );
  }
}

/// Five product rows: a name, its SKU and stock, the price, and the add mark.
class _PickerRowsSkeleton extends StatelessWidget {
  const _PickerRowsSkeleton({required this.rows});

  final int rows;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        for (int i = 0; i < rows; i++) ...<Widget>[
          if (i > 0) const ShadSeparator.horizontal(margin: EdgeInsets.zero),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.sm + 6),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      SkeletonLine(width: i.isEven ? 0.62 : 0.5, height: 12),
                      const SizedBox(height: 2),
                      const SkeletonLine(width: 0.38, height: 9),
                    ],
                  ),
                ),
                const SizedBox(width: Space.sm),
                const SkeletonBox(width: 52, height: 12),
                const SizedBox(width: Space.sm),
                const SkeletonBox(
                  width: 16,
                  height: 16,
                  radius: BorderRadius.all(Radius.circular(8)),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _BasketSkeleton extends StatelessWidget {
  const _BasketSkeleton();

  @override
  Widget build(BuildContext context) {
    return const AppPanel(
      title: 'Basket',
      eyebrow: '0 items',
      child: EmptyState(
        title: 'Nothing in the basket',
        body: 'Add items from the list, then record the sale.',
        icon: LucideIcons.shoppingCart,
      ),
    );
  }
}

class _RecentSalesSkeleton extends StatelessWidget {
  const _RecentSalesSkeleton({required this.rows});

  final int rows;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        for (int i = 0; i < rows; i++) ...<Widget>[
          if (i > 0) const ShadSeparator.horizontal(margin: EdgeInsets.zero),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.sm),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: SkeletonLine(width: i.isEven ? 0.42 : 0.3, height: 11),
                ),
                const SizedBox(width: Space.md),
                const SkeletonBox(width: 68, height: 9),
                const SizedBox(width: Space.md),
                const SkeletonBox(width: 52, height: 11),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _ProductPicker extends StatelessWidget {
  const _ProductPicker({
    required this.products,
    required this.stock,
    required this.outletId,
    required this.query,
    required this.onQuery,
    required this.search,
    required this.onAdd,
    required this.onRetry,
  });

  final AsyncValue<List<Product>> products;
  final AsyncValue<List<StockLevel>> stock;
  final String outletId;
  final String query;
  final ValueChanged<String> onQuery;
  final TextEditingController search;
  final ValueChanged<Product> onAdd;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final Map<String, double> here = <String, double>{
      for (final StockLevel level in stock.value ?? const <StockLevel>[])
        if (level.outletId == outletId) level.productId: level.qty,
    };

    return AppPanel(
      title: 'Add items',
      subtitle: 'Tap an item to put it in the basket',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ShadInput(
            controller: search,
            leading: const Icon(LucideIcons.search, size: 15),
            placeholder: const Text('Search name, SKU or scan'),
            onChanged: onQuery,
          ),
          const SizedBox(height: Space.sm),
          AsyncContent<List<Product>>(
            value: products,
            height: 260,
            skeleton: const _PickerRowsSkeleton(rows: 5),
            onRetry: onRetry,
            builder: (List<Product> all) {
              final List<Product> shown =
                  (query.isEmpty
                          ? all
                          : all
                                .where(
                                  (Product product) =>
                                      product.name.toLowerCase().contains(
                                        query,
                                      ) ||
                                      product.sku.toLowerCase().contains(
                                        query,
                                      ) ||
                                      (product.barcode?.toLowerCase().contains(
                                            query,
                                          ) ??
                                          false),
                                )
                                .toList())
                      .where((Product product) => product.active)
                      .toList();

              if (shown.isEmpty) {
                return EmptyState(
                  title: all.isEmpty ? 'No products yet' : 'Nothing matches',
                  body: all.isEmpty
                      ? 'Add a product from Inventory first.'
                      : 'Try a different name or SKU.',
                  icon: LucideIcons.searchX,
                );
              }

              return Column(
                children: <Widget>[
                  for (int i = 0; i < shown.length; i++) ...<Widget>[
                    if (i > 0)
                      const ShadSeparator.horizontal(margin: EdgeInsets.zero),
                    _PickerRow(
                      product: shown[i],
                      onHand: here[shown[i].id] ?? 0,
                      onAdd: () => onAdd(shown[i]),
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

class _PickerRow extends StatelessWidget {
  const _PickerRow({
    required this.product,
    required this.onHand,
    required this.onAdd,
  });

  final Product product;
  final double onHand;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final bool empty = onHand <= 0;

    return AppRowButton(
      // A plain ShadButton would shrink-wrap the row: it lays its child out with
      // unbounded width, so the expanded name and the trailing price collapse
      // into each other. This keeps the row full width and tappable.
      minHeight: 56,
      onPressed: onAdd,
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  product.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.bodyStrong,
                ),
                Text(
                  '${product.sku} · '
                  '${empty ? 'none at this outlet' : '${formatQty(onHand)} at this outlet'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: empty
                      ? theme.tiny.copyWith(color: theme.dangerText)
                      : theme.tiny,
                ),
              ],
            ),
          ),
          const SizedBox(width: Space.sm),
          Text(
            formatPaise(product.pricePaise),
            style: theme.figure.copyWith(fontSize: 14),
          ),
          const SizedBox(width: Space.sm),
          Icon(LucideIcons.plus, size: 16, color: theme.colorScheme.primary),
        ],
      ),
    );
  }
}

class _Basket extends StatelessWidget {
  const _Basket({
    required this.lines,
    required this.totalPaise,
    required this.busy,
    required this.onRemove,
    required this.onChanged,
    required this.onRecord,
  });

  final List<_CartLine> lines;
  final int totalPaise;
  final bool busy;
  final ValueChanged<_CartLine> onRemove;
  final VoidCallback onChanged;
  final VoidCallback onRecord;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return AppPanel(
      title: 'Basket',
      eyebrow: lines.length == 1 ? '1 item' : '${lines.length} items',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (lines.isEmpty)
            const EmptyState(
              title: 'Nothing in the basket',
              body: 'Add items from the list, then record the sale.',
              icon: LucideIcons.shoppingCart,
            )
          else ...<Widget>[
            for (int i = 0; i < lines.length; i++) ...<Widget>[
              if (i > 0)
                const ShadSeparator.horizontal(margin: EdgeInsets.zero),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: Space.sm),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            lines[i].product.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.bodyStrong,
                          ),
                          Text(
                            '${formatPaise(lines[i].product.pricePaise)} each',
                            style: theme.tiny,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: Space.sm),
                    SizedBox(
                      width: 76,
                      child: FieldSemantics(
                        label: 'Quantity of ${lines[i].product.name}',
                        child: ShadInput(
                          controller: lines[i].qty,
                          textAlign: TextAlign.end,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          inputFormatters: <TextInputFormatter>[
                            FilteringTextInputFormatter.allow(
                              RegExp(r'[0-9.]'),
                            ),
                          ],
                          onChanged: (_) => onChanged(),
                        ),
                      ),
                    ),
                    const SizedBox(width: Space.xs),
                    Semantics(
                      label: 'Remove ${lines[i].product.name}',
                      child: ShadIconButton.ghost(
                        width: 48,
                        height: 48,
                        icon: Icon(
                          LucideIcons.x,
                          size: 16,
                          color: theme.colorScheme.mutedForeground,
                        ),
                        onPressed: busy ? null : () => onRemove(lines[i]),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: Space.sm),
            Row(
              children: <Widget>[
                Expanded(child: Text('Total', style: theme.bodyStrong)),
                Text(
                  formatPaise(totalPaise),
                  style: theme.metric.copyWith(fontSize: 22),
                ),
              ],
            ),
            const SizedBox(height: Space.md),
            ShadButton(
              height: 48,
              onPressed: busy || totalPaise <= 0 ? null : onRecord,
              child: ButtonLabel(busy ? 'Recording…' : 'Record sale'),
            ),
          ],
        ],
      ),
    );
  }
}

class _RecentSalesPanel extends ConsumerWidget {
  const _RecentSalesPanel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShadThemeData theme = ShadTheme.of(context);
    final AsyncValue<List<Map<String, dynamic>>> sales = ref.watch(
      mySalesProvider,
    );
    final List<Outlet> outlets =
        ref.watch(outletsProvider).value ?? const <Outlet>[];
    final Map<String, String> names = <String, String>{
      for (final Outlet outlet in outlets) outlet.id: outlet.name,
    };

    return AppPanel(
      title: 'Your recent sales',
      subtitle: 'Only your own, at any outlet',
      child: AsyncContent<List<Map<String, dynamic>>>(
        value: sales,
        skeleton: const _RecentSalesSkeleton(rows: 4),
        onRetry: () => ref.invalidate(mySalesProvider),
        builder: (List<Map<String, dynamic>> rows) {
          if (rows.isEmpty) {
            return const EmptyState(
              title: 'No sales yet',
              body: 'The first sale you record will appear here.',
              icon: LucideIcons.receipt,
            );
          }
          return Column(
            children: <Widget>[
              for (int i = 0; i < rows.length; i++) ...<Widget>[
                if (i > 0)
                  const ShadSeparator.horizontal(margin: EdgeInsets.zero),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: Space.sm),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          names[rows[i]['outlet_id']] ?? 'An outlet',
                          style: theme.body,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        DateFormat('d MMM, HH:mm').format(
                          DateTime.parse(rows[i]['sold_at'] as String)
                              .toLocal(),
                        ),
                        style: theme.tiny,
                      ),
                      const SizedBox(width: Space.md),
                      Text(
                        formatPaise((rows[i]['total_paise'] as num).toInt()),
                        style: theme.figure.copyWith(fontSize: 14),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

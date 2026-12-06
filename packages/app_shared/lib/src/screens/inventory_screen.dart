import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../tenancy/tenancy_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/inventory/product_detail_page.dart';
import '../widgets/inventory/product_form.dart';
import '../widgets/ui/app_page_route.dart';
import '../widgets/ui/app_row_button.dart';
import '../widgets/ui/async_content.dart';
import '../widgets/ui/button_label.dart';
import '../widgets/ui/data_table.dart';
import '../widgets/ui/page_scaffold.dart';
import '../widgets/ui/skeleton.dart';

/// The catalogue and the stock behind it.
///
/// Prices belong to the business, so a row shows one price. Stock is counted
/// outlet by outlet, so a row shows the total and where it sits. An owner edits
/// and the change applies at once; an employee proposes and waits for one.
class InventoryScreen extends ConsumerStatefulWidget {
  const InventoryScreen({super.key});

  @override
  ConsumerState<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends ConsumerState<InventoryScreen> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final BusinessRole? role = ref.watch(roleProvider);
    final bool owner = role == BusinessRole.owner;
    final AsyncValue<List<Product>> products = ref.watch(productsProvider);
    final AsyncValue<List<StockLevel>> stock = ref.watch(stockLevelsProvider);
    final AsyncValue<List<Outlet>> outlets = ref.watch(outletsProvider);

    return PageScaffold(
      onRefresh: () => reloadBusiness(ref, <PageRead>[
        () => ref.read(productsProvider.future),
        () => ref.read(stockLevelsProvider.future),
        () => ref.read(outletsProvider.future),
        () => ref.read(changeRequestsProvider.future),
        () => ref.read(myChangeRequestsProvider.future),
      ]),
      title: 'Inventory',
      subtitle:
          'One price for every outlet. Stock is counted outlet by outlet.',
      eyebrow: owner
          ? 'Owner · edits apply immediately'
          : 'Employee · changes wait for an owner',
      actions: <Widget>[
        ShadButton(
          height: 48,
          leading: const Icon(LucideIcons.plus, size: 15),
          onPressed: () => _openForm(context),
          child: ButtonLabel(owner ? 'Add product' : 'Propose product'),
        ),
      ],
      children: <Widget>[
        ShadInput(
          controller: _search,
          leading: const Icon(LucideIcons.search, size: 15),
          placeholder: const Text('Search name or barcode'),
          onChanged: (String value) =>
              setState(() => _query = value.trim().toLowerCase()),
        ),
        const SizedBox(height: Space.lg),
        _ProductTable(
          products: products,
          stock: stock,
          outlets: outlets,
          query: _query,
          onRetry: () {
            ref.invalidate(productsProvider);
            ref.invalidate(stockLevelsProvider);
            ref.invalidate(outletsProvider);
          },
          onOpen: (Product product) => _openProduct(context, product),
        ),
        if (!owner) ...<Widget>[
          const SizedBox(height: Space.lg),
          const _MyProposalsPanel(),
        ],
      ],
    );
  }

  /// Adding and editing are pages, not overlays: a form with a stock section
  /// does not fit in a dialog on a phone, and a page is what the back gesture
  /// and the browser history expect.
  Future<void> _openForm(BuildContext context) {
    return Navigator.of(context)
        .push(appPageRoute<void>(const ProductFormPage()));
  }

  /// A row opens the product's own page, where its stock and history live.
  Future<void> _openProduct(BuildContext context, Product product) {
    return Navigator.of(context)
        .push(appPageRoute<void>(ProductDetailPage(product: product)));
  }
}

class _ProductTable extends StatelessWidget {
  const _ProductTable({
    required this.products,
    required this.stock,
    required this.outlets,
    required this.query,
    required this.onRetry,
    required this.onOpen,
  });

  final AsyncValue<List<Product>> products;
  final AsyncValue<List<StockLevel>> stock;
  final AsyncValue<List<Outlet>> outlets;
  final String query;
  final VoidCallback onRetry;
  final ValueChanged<Product> onOpen;

  @override
  Widget build(BuildContext context) {
    return AsyncContent<List<Product>>(
      value: products,
      height: 260,
      skeleton: const _ProductTableSkeleton(),
      onRetry: onRetry,
      builder: (List<Product> all) {
        final List<Product> shown = query.isEmpty
            ? all
            : all
                  .where(
                    (Product product) =>
                        product.name.toLowerCase().contains(query) ||
                        (product.barcode?.toLowerCase().contains(query) ??
                            false),
                  )
                  .toList();

        if (shown.isEmpty) {
          return EmptyState(
            title: all.isEmpty ? 'No products yet' : 'Nothing matches',
            body: all.isEmpty
                ? 'Add the first product to start selling.'
                : 'Try a different name or barcode.',
            icon: LucideIcons.boxes,
          );
        }

        return _ProductRows(
          products: shown,
          stock: stock.value ?? const <StockLevel>[],
          outlets: outlets.value ?? const <Outlet>[],
          onOpen: onOpen,
        );
      },
    );
  }
}

/// The catalogue before the product read answers.
///
/// Above 820 px it is the six-column table with its real headings; below, the
/// stacked product row. The product count under the list waits as a short bar
/// in the same place.
class _ProductTableSkeleton extends StatelessWidget {
  const _ProductTableSkeleton();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool compact = constraints.maxWidth < 820;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (compact)
              Column(
                children: <Widget>[
                  for (int i = 0; i < 3; i++) ...<Widget>[
                    if (i > 0)
                      const ShadSeparator.horizontal(margin: EdgeInsets.zero),
                    const _ProductCardSkeleton(),
                  ],
                ],
              )
            else
              const AppTableSkeleton(
                minWidth: 820,
                rows: 4,
                columns: <AppColumn>[
                  AppColumn('Product', flex: 4),
                  AppColumn('Price', flex: 2, numeric: true),
                  AppColumn('Margin', flex: 2, numeric: true),
                  AppColumn('On hand', flex: 2, numeric: true),
                  AppColumn('Where', flex: 4),
                  AppColumn('', width: 48),
                ],
              ),
            const SizedBox(height: Space.sm),
            const SkeletonLine(width: 0.12, height: 9),
          ],
        );
      },
    );
  }
}

class _ProductCardSkeleton extends StatelessWidget {
  const _ProductCardSkeleton();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: Space.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(child: SkeletonLine(width: 0.52, height: 12)),
              SizedBox(width: Space.sm),
              SkeletonBox(width: 16, height: 16),
            ],
          ),
          SkeletonLine(width: 0.72, height: 9),
          SizedBox(height: 2),
          SkeletonLine(width: 0.56, height: 9),
        ],
      ),
    );
  }
}

class _ProposalsSkeleton extends StatelessWidget {
  const _ProposalsSkeleton({required this.rows});

  final int rows;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        for (int i = 0; i < rows; i++) ...<Widget>[
          if (i > 0) const ShadSeparator.horizontal(margin: EdgeInsets.zero),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.md),
            child: Row(
              children: <Widget>[
                const SkeletonBox(width: 15, height: 12),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: SkeletonLine(width: i.isEven ? 0.6 : 0.46, height: 11),
                ),
                const SizedBox(width: Space.sm),
                const SkeletonBox(width: 46, height: 9),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _ProductRows extends StatelessWidget {
  const _ProductRows({
    required this.products,
    required this.stock,
    required this.outlets,
    required this.onOpen,
  });

  final List<Product> products;
  final List<StockLevel> stock;
  final List<Outlet> outlets;
  final ValueChanged<Product> onOpen;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final Map<String, String> outletNames = <String, String>{
      for (final Outlet outlet in outlets) outlet.id: outlet.name,
    };
    final Map<String, double> totals = <String, double>{};
    final Map<String, List<(String, double)>> where =
        <String, List<(String, double)>>{};
    for (final StockLevel level in stock) {
      totals[level.productId] = (totals[level.productId] ?? 0) + level.qty;
      if (level.qty != 0) {
        (where[level.productId] ??= <(String, double)>[]).add((
          outletNames[level.outletId] ?? 'Outlet',
          level.qty,
        ));
      }
    }

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        // On a phone the six-column table only ever shows its first two
        // columns, which hides both the stock and the way into the product.
        // Below 820 - the table's own minimum - the same product is a stacked
        // row that opens the product's page on a tap.
        final bool compact = constraints.maxWidth < 820;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (compact)
              Column(
                children: <Widget>[
                  for (int i = 0; i < products.length; i++) ...<Widget>[
                    if (i > 0)
                      const ShadSeparator.horizontal(margin: EdgeInsets.zero),
                    _ProductCard(
                      product: products[i],
                      onHand: totals[products[i].id] ?? 0,
                      places:
                          where[products[i].id] ?? const <(String, double)>[],
                      onOpen: () => onOpen(products[i]),
                    ),
                  ],
                ],
              )
            else
              AppTable(
                minWidth: 820,
                columns: const <AppColumn>[
                  AppColumn('Product', flex: 4),
                  AppColumn('Price', flex: 2, numeric: true),
                  AppColumn('Margin', flex: 2, numeric: true),
                  AppColumn('On hand', flex: 2, numeric: true),
                  AppColumn('Where', flex: 4),
                  AppColumn('', width: 48),
                ],
                rows: <List<Widget>>[
                  for (final Product product in products)
                    _cells(
                      theme: theme,
                      product: product,
                      onHand: totals[product.id] ?? 0,
                      places: where[product.id] ?? const <(String, double)>[],
                      onOpen: () => onOpen(product),
                    ),
                ],
              ),
            const SizedBox(height: Space.sm),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                products.length == 1
                    ? '1 product'
                    : '${products.length} products',
                style: theme.tiny,
              ),
            ),
          ],
        );
      },
    );
  }

  /// One table row. The cells share the column tracks with the header above
  /// them, which is the whole reason a row is a list of plain widgets.
  List<Widget> _cells({
    required ShadThemeData theme,
    required Product product,
    required double onHand,
    required List<(String, double)> places,
    required VoidCallback onOpen,
  }) {
    final bool low =
        product.active &&
        isLowStock(onHand: onHand, reorderPoint: product.reorderPoint);
    final int margin = product.pricePaise - product.costPaise;

    final String placeText = places.isEmpty
        ? 'not stocked yet'
        : places
              .map(
                ((String, double) place) =>
                    '${place.$1} ${formatQty(place.$2)}',
              )
              .join(' · ');

    return <Widget>[
      AppRowButton(
        minHeight: 48,
        padding: EdgeInsets.zero,
        onPressed: onOpen,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                Flexible(
                  child: Text(
                    product.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.bodyStrong,
                  ),
                ),
                if (!product.active) ...<Widget>[
                  const SizedBox(width: Space.sm),
                  ShadBadge.secondary(child: const Text('Removed')),
                ] else if (low) ...<Widget>[
                  const SizedBox(width: Space.sm),
                  ShadBadge.destructive(child: const Text('Low')),
                ],
              ],
            ),
            const SizedBox(height: 2),
            Text(
              product.category ?? 'No category',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.tiny,
            ),
          ],
        ),
      ),
      Text(formatPaise(product.pricePaise), style: theme.figure),
      Text(
        '${formatPaise(margin)} / ${product.unit}',
        style: theme.tiny.copyWith(color: theme.fg),
      ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            formatQty(onHand),
            style: theme.figure.copyWith(color: low ? theme.dangerText : null),
          ),
          const SizedBox(height: 2),
          Text(
            product.reorderPoint > 0
                ? 'reorder at ${formatQty(product.reorderPoint)}'
                : 'no reorder point',
            style: theme.tiny,
          ),
        ],
      ),
      Text(placeText, style: theme.tiny, maxLines: 2),
      Align(
        alignment: Alignment.centerRight,
        child: AppRowButton(
          minHeight: 48,
          padding: EdgeInsets.zero,
          onPressed: onOpen,
          label: 'Open ${product.name}',
          excludeSemantics: true,
          child: SizedBox(
            width: 48,
            height: 48,
            child: Center(
              child: Icon(
                LucideIcons.chevronRight,
                size: 16,
                color: theme.colorScheme.mutedForeground,
              ),
            ),
          ),
        ),
      ),
    ];
  }
}

/// One product as a stacked row, for phones.
///
/// The same facts as a table row, in three lines instead of six columns: the
/// name and its state, the money, then the stock. The whole row opens the
/// product's page, where editing, stock and removal live.
class _ProductCard extends StatelessWidget {
  const _ProductCard({
    required this.product,
    required this.onHand,
    required this.places,
    required this.onOpen,
  });

  final Product product;
  final double onHand;
  final List<(String, double)> places;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final bool low =
        product.active &&
        isLowStock(onHand: onHand, reorderPoint: product.reorderPoint);
    final int margin = product.pricePaise - product.costPaise;
    final String placeText = places.isEmpty
        ? 'not stocked yet'
        : places
              .map(
                ((String, double) place) =>
                    '${place.$1} ${formatQty(place.$2)}',
              )
              .join(' · ');

    return AppRowButton(
      minHeight: 64,
      padding: const EdgeInsets.symmetric(vertical: Space.md),
      onPressed: onOpen,
      label:
          '${product.name}, ${formatPaise(product.pricePaise)}, '
          '${formatQty(onHand)} on hand, $placeText',
      excludeSemantics: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        product.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.bodyStrong,
                      ),
                    ),
                    const SizedBox(width: Space.sm),
                    if (!product.active)
                      ShadBadge.secondary(child: const Text('Removed'))
                    else if (low)
                      ShadBadge.destructive(child: const Text('Low')),
                  ],
                ),
                Text(
                  '${formatPaise(product.pricePaise)} · '
                  '${formatPaise(margin)} margin per ${product.unit}',
                  maxLines: 2,
                  style: theme.tiny,
                ),
                const SizedBox(height: 2),
                Text(
                  '${formatQty(onHand)} on hand · $placeText',
                  maxLines: 2,
                  style: low
                      ? theme.tiny.copyWith(color: theme.dangerText)
                      : theme.tiny,
                ),
              ],
            ),
          ),
          const SizedBox(width: Space.sm),
          Icon(
            LucideIcons.chevronRight,
            size: 16,
            color: theme.colorScheme.mutedForeground,
          ),
        ],
      ),
    );
  }
}

class _MyProposalsPanel extends ConsumerWidget {
  const _MyProposalsPanel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShadThemeData theme = ShadTheme.of(context);
    final AsyncValue<List<ChangeRequest>> requests = ref.watch(
      myChangeRequestsProvider,
    );

    return AsyncContent<List<ChangeRequest>>(
      value: requests,
      skeleton: const _ProposalsSkeleton(rows: 3),
      onRetry: () => ref.invalidate(myChangeRequestsProvider),
      builder: (List<ChangeRequest> all) {
        if (all.isEmpty) {
          return const EmptyState(
            title: 'No proposals yet',
            body: 'A change you propose is listed here until an owner decides it.',
            icon: LucideIcons.clipboardList,
          );
        }
        return Column(
          children: <Widget>[
            for (int i = 0; i < all.length; i++) ...<Widget>[
              if (i > 0)
                const ShadSeparator.horizontal(margin: EdgeInsets.zero),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: Space.md),
                child: Row(
                  children: <Widget>[
                    Icon(
                      all[i].kind == ChangeKind.delete
                          ? LucideIcons.trash2
                          : all[i].kind == ChangeKind.add
                          ? LucideIcons.plus
                          : LucideIcons.pencil,
                      size: 15,
                      color: theme.colorScheme.mutedForeground,
                    ),
                    const SizedBox(width: Space.sm),
                    Expanded(
                      child: Text(
                        '${all[i].kind.label} '
                        '${all[i].payload['name'] ?? 'a product'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.body,
                      ),
                    ),
                    Text(switch (all[i].status) {
                      RequestStatus.pending => 'Waiting',
                      RequestStatus.approved => 'Approved',
                      RequestStatus.rejected => 'Declined',
                      RequestStatus.cancelled => 'Replaced',
                    }, style: theme.tiny),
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

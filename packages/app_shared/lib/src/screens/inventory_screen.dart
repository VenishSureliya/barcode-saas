import 'package:app_core/app_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../tenancy/tenancy_providers.dart';
import '../tenancy/tenancy_repository.dart';
import '../theme/app_theme.dart';
import '../widgets/inventory/stock_dialog.dart';
import '../widgets/ui/async_content.dart';
import '../widgets/ui/button_label.dart';
import '../widgets/ui/data_table.dart';
import '../widgets/ui/dialog_close_button.dart';
import '../widgets/ui/field_semantics.dart';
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
          onPressed: () => _openForm(context, ref),
          child: ButtonLabel(owner ? 'Add product' : 'Propose product'),
        ),
      ],
      children: <Widget>[
        ShadInput(
          controller: _search,
          leading: const Icon(LucideIcons.search, size: 15),
          placeholder: const Text('Search name, SKU or barcode'),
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
          onEdit: (Product product) => _openForm(context, ref, product),
          onStock: (Product product) => _openStock(context, product),
          onRemove: (Product product) => _remove(context, ref, product),
        ),
        if (!owner) ...<Widget>[
          const SizedBox(height: Space.lg),
          const _MyProposalsPanel(),
        ],
      ],
    );
  }

  Future<void> _remove(
    BuildContext context,
    WidgetRef ref,
    Product product,
  ) async {
    final bool owner = ref.read(roleProvider) == BusinessRole.owner;
    final String? businessId = ref.read(businessIdProvider);
    if (businessId == null) return;

    try {
      if (owner) {
        await ref.read(tenancyRepositoryProvider).deactivateProduct(product.id);
      } else {
        await ref
            .read(tenancyRepositoryProvider)
            .requestProductChange(
              businessId: businessId,
              kind: ChangeKind.delete,
              productId: product.id,
            );
      }
      refreshBusiness(ref);
      if (context.mounted) {
        _toast(
          context,
          title: owner ? 'Removed' : 'Sent for approval',
          message: owner
              ? '${product.name} is no longer sold. Its history stays.'
              : 'An owner will decide whether to remove ${product.name}.',
        );
      }
    } on TenancyFailure catch (failure) {
      if (context.mounted) {
        _toast(context, title: 'That did not work', message: failure.message);
      }
    }
  }

  Future<void> _openForm(
    BuildContext context,
    WidgetRef ref, [
    Product? product,
  ]) {
    return showShadDialog<void>(
      context: context,
      builder: (BuildContext context) => _ProductFormDialog(product: product),
    );
  }

  Future<void> _openStock(BuildContext context, Product product) {
    return showShadDialog<void>(
      context: context,
      builder: (BuildContext context) => StockDialog(product: product),
    );
  }

  static void _toast(
    BuildContext context, {
    required String title,
    required String message,
  }) {
    ShadToaster.of(context)
        .show(ShadToast(title: Text(title), description: Text(message)));
  }
}

class _ProductTable extends StatelessWidget {
  const _ProductTable({
    required this.products,
    required this.stock,
    required this.outlets,
    required this.query,
    required this.onRetry,
    required this.onEdit,
    required this.onStock,
    required this.onRemove,
  });

  final AsyncValue<List<Product>> products;
  final AsyncValue<List<StockLevel>> stock;
  final AsyncValue<List<Outlet>> outlets;
  final String query;
  final VoidCallback onRetry;
  final ValueChanged<Product> onEdit;
  final ValueChanged<Product> onStock;
  final ValueChanged<Product> onRemove;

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
                        product.sku.toLowerCase().contains(query) ||
                        (product.barcode?.toLowerCase().contains(query) ??
                            false),
                  )
                  .toList();

        if (shown.isEmpty) {
          return EmptyState(
            title: all.isEmpty ? 'No products yet' : 'Nothing matches',
            body: all.isEmpty
                ? 'Add the first product to start selling.'
                : 'Try a different name, SKU or barcode.',
            icon: LucideIcons.boxes,
          );
        }

        return _ProductRows(
          products: shown,
          stock: stock.value ?? const <StockLevel>[],
          outlets: outlets.value ?? const <Outlet>[],
          onEdit: onEdit,
          onStock: onStock,
          onRemove: onRemove,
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
                  AppColumn('', width: 152),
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
              SkeletonBox(width: 48, height: 48),
              SkeletonBox(width: 48, height: 48),
              SkeletonBox(width: 48, height: 48),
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
    required this.onEdit,
    required this.onStock,
    required this.onRemove,
  });

  final List<Product> products;
  final List<StockLevel> stock;
  final List<Outlet> outlets;
  final ValueChanged<Product> onEdit;
  final ValueChanged<Product> onStock;
  final ValueChanged<Product> onRemove;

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
        // columns, which hides both the stock and the edit button behind a
        // sideways scroll nobody discovers. Below 820 - the table's own
        // minimum - the same product is a stacked row with its actions in
        // reach.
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
                      onEdit: () => onEdit(products[i]),
                      onStock: () => onStock(products[i]),
                      onRemove: () => onRemove(products[i]),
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
                  AppColumn('', width: 152),
                ],
                rows: <List<Widget>>[
                  for (final Product product in products)
                    _cells(
                      theme: theme,
                      product: product,
                      onHand: totals[product.id] ?? 0,
                      places: where[product.id] ?? const <(String, double)>[],
                      onEdit: () => onEdit(product),
                      onStock: () => onStock(product),
                      onRemove: () => onRemove(product),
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
    required VoidCallback onEdit,
    required VoidCallback onStock,
    required VoidCallback onRemove,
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
      Column(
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
          Text(product.sku, style: theme.tiny),
        ],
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
      if (product.active)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            _RowAction(
              label: 'Stock for ${product.name}',
              icon: LucideIcons.packagePlus,
              onPressed: onStock,
            ),
            _RowAction(
              label: 'Edit ${product.name}',
              icon: LucideIcons.pencil,
              onPressed: onEdit,
            ),
            _RowAction(
              label: 'Remove ${product.name}',
              icon: LucideIcons.trash2,
              onPressed: onRemove,
            ),
          ],
        )
      else
        const SizedBox.shrink(),
    ];
  }
}

/// One product as a stacked row, for phones.
///
/// The same facts as a table row, in three lines instead of six columns: the
/// name and its state, the money, then the stock. Editing stays on the row.
class _ProductCard extends StatelessWidget {
  const _ProductCard({
    required this.product,
    required this.onHand,
    required this.places,
    required this.onEdit,
    required this.onStock,
    required this.onRemove,
  });

  final Product product;
  final double onHand;
  final List<(String, double)> places;
  final VoidCallback onEdit;
  final VoidCallback onStock;
  final VoidCallback onRemove;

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

    return Semantics(
      container: true,
      label:
          '${product.name}, ${product.sku}, ${formatPaise(product.pricePaise)}, '
          '${formatQty(onHand)} on hand, $placeText',
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.md),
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
                '${product.sku} · ${formatPaise(product.pricePaise)} · '
                '${formatPaise(margin)} margin per ${product.unit}',
                maxLines: 2,
                style: theme.tiny,
              ),
              const SizedBox(height: 2),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      '${formatQty(onHand)} on hand · $placeText',
                      maxLines: 2,
                      style: low
                          ? theme.tiny.copyWith(color: theme.dangerText)
                          : theme.tiny,
                    ),
                  ),
                  if (product.active) ...<Widget>[
                    _RowAction(
                      label: 'Stock for ${product.name}',
                      icon: LucideIcons.packagePlus,
                      onPressed: onStock,
                    ),
                    _RowAction(
                      label: 'Edit ${product.name}',
                      icon: LucideIcons.pencil,
                      onPressed: onEdit,
                    ),
                    _RowAction(
                      label: 'Remove ${product.name}',
                      icon: LucideIcons.trash2,
                      onPressed: onRemove,
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RowAction extends StatelessWidget {
  const _RowAction({
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return Semantics(
      label: label,
      child: ShadIconButton.ghost(
        width: 48,
        height: 48,
        icon: Icon(icon, size: 16, color: theme.colorScheme.mutedForeground),
        onPressed: onPressed,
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

class _ProductFormDialog extends ConsumerStatefulWidget {
  const _ProductFormDialog({this.product});

  final Product? product;

  @override
  ConsumerState<_ProductFormDialog> createState() => _ProductFormDialogState();
}

class _ProductFormDialogState extends ConsumerState<_ProductFormDialog> {
  late final TextEditingController _name = TextEditingController(
    text: widget.product?.name ?? '',
  );
  late final TextEditingController _sku = TextEditingController(
    text: widget.product?.sku ?? '',
  );
  late final TextEditingController _unit = TextEditingController(
    text: widget.product?.unit ?? 'pc',
  );
  late final TextEditingController _price = TextEditingController(
    text: widget.product == null ? '' : _rupees(widget.product!.pricePaise),
  );
  late final TextEditingController _cost = TextEditingController(
    text: widget.product == null ? '' : _rupees(widget.product!.costPaise),
  );
  late final TextEditingController _reorder = TextEditingController(
    text: widget.product == null
        ? '0'
        : formatQty(widget.product!.reorderPoint),
  );
  late final TextEditingController _category = TextEditingController(
    text: widget.product?.category ?? '',
  );
  late final TextEditingController _barcode = TextEditingController(
    text: widget.product?.barcode ?? '',
  );
  final TextEditingController _opening = TextEditingController();
  String? _openingOutletId;
  String? _createdProductId;
  bool _busy = false;
  String? _error;

  static String _rupees(int paise) =>
      paise % 100 == 0 ? '${paise ~/ 100}' : (paise / 100).toStringAsFixed(2);

  @override
  void dispose() {
    _name.dispose();
    _sku.dispose();
    _unit.dispose();
    _price.dispose();
    _cost.dispose();
    _reorder.dispose();
    _category.dispose();
    _barcode.dispose();
    _opening.dispose();
    super.dispose();
  }

  List<Outlet> _activeOutlets(AsyncValue<List<Outlet>> value) =>
      (value.value ?? const <Outlet>[])
          .where((Outlet outlet) => outlet.active)
          .toList();

  Future<void> _submit() async {
    if (_busy) return;
    final String name = _name.text.trim();
    final String sku = _sku.text.trim();
    if (name.isEmpty || sku.isEmpty) {
      setState(() => _error = 'A name and a SKU are required.');
      return;
    }

    final int? price = _paise(_price.text);
    final int? cost = _paise(_cost.text);
    final double? reorder = double.tryParse(_reorder.text.trim());
    if (price == null || cost == null) {
      setState(() => _error = 'Enter the selling price and the cost price.');
      return;
    }
    if (reorder == null || reorder < 0) {
      setState(() => _error = 'The reorder point must be zero or more.');
      return;
    }

    final String? businessId = ref.read(businessIdProvider);
    final bool owner = ref.read(roleProvider) == BusinessRole.owner;
    if (businessId == null) return;

    // Opening stock is a movement against an outlet, so it only exists once
    // the product does. An employee's proposal has no product to attach it to:
    // they record stock after an owner approves the product.
    final bool creating = widget.product == null;
    final List<Outlet> outlets = _activeOutlets(ref.read(outletsProvider));
    final String? openingOutlet =
        _openingOutletId ?? (outlets.length == 1 ? outlets.first.id : null);
    final bool takesOpening = owner && creating && outlets.isNotEmpty;
    double opening = 0;
    if (takesOpening && _opening.text.trim().isNotEmpty) {
      final double? parsed = double.tryParse(_opening.text.trim());
      if (parsed == null || parsed < 0) {
        setState(() => _error = 'Opening stock must be zero or more.');
        return;
      }
      opening = parsed;
      if (opening > 0 && openingOutlet == null) {
        setState(() => _error = 'Pick the outlet the opening stock is at.');
        return;
      }
    }

    final ProductDraft draft = ProductDraft(
      sku: sku,
      name: name,
      unit: _unit.text.trim().isEmpty ? 'pc' : _unit.text.trim(),
      costPaise: cost,
      pricePaise: price,
      reorderPoint: reorder,
      category: _category.text.trim().isEmpty ? null : _category.text.trim(),
      barcode: _barcode.text.trim().isEmpty ? null : _barcode.text.trim(),
    );

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final TenancyRepository repo = ref.read(tenancyRepositoryProvider);
      final Product? existing = widget.product;

      if (owner) {
        if (existing == null) {
          // If the product was created before stock failed, the retry only
          // records the stock: creating it again would duplicate the catalogue.
          _createdProductId ??= await repo.createProduct(
            businessId: businessId,
            draft: draft,
          );
        } else {
          await repo.updateProduct(existing.id, draft);
        }
      } else {
        await repo.requestProductChange(
          businessId: businessId,
          kind: existing == null ? ChangeKind.add : ChangeKind.edit,
          productId: existing?.id,
          draft: draft,
        );
      }

      final String? productId = existing?.id ?? _createdProductId;
      if (opening > 0 && openingOutlet != null && productId != null) {
        await repo.recordStock(
          businessId: businessId,
          outletId: openingOutlet,
          productId: productId,
          kind: 'purchase',
          qty: opening,
          note: 'Opening stock',
        );
      }

      refreshBusiness(ref);
      if (mounted) Navigator.of(context).pop();
    } on TenancyFailure catch (failure) {
      if (mounted) {
        setState(
          () => _error = _createdProductId == null
              ? failure.message
              : 'The product is saved, but its stock was not recorded: '
                    '${failure.message} Save again to retry the stock.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static int? _paise(String raw) {
    final double? rupees = double.tryParse(raw.trim());
    if (rupees == null || rupees < 0) return null;
    return (rupees * 100).round();
  }

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final bool owner = ref.watch(roleProvider) == BusinessRole.owner;
    final bool creating = widget.product == null;
    final List<Outlet> outlets = _activeOutlets(ref.watch(outletsProvider));
    final String? openingOutlet =
        _openingOutletId ?? (outlets.length == 1 ? outlets.first.id : null);
    final bool takesOpening = owner && creating && outlets.isNotEmpty;

    return ShadDialog(
      title: Semantics(
        header: true,
        child: Text(creating ? 'Add a product' : 'Edit product'),
      ),
      description: Text(
        owner
            ? 'The price applies at every outlet. Stock is counted outlet by '
                  'outlet.'
            : 'An owner has to approve this before it takes effect.',
      ),
      constraints: const BoxConstraints(maxWidth: 460),
      closeIcon: const DialogCloseButton(),
      closeIconPosition: ShadPosition.directional(
        top: 8,
        end: 8,
        textDirection: Directionality.of(context),
      ),
      scrollable: true,
      actions: <Widget>[
        ShadButton.outline(
          height: 48,
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const ButtonLabel('Cancel'),
        ),
        ShadButton(
          height: 48,
          onPressed: _busy ? null : _submit,
          child: ButtonLabel(owner ? 'Save' : 'Send for approval'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          FieldSemantics(
            label: 'Product name',
            child: ShadInput(
              controller: _name,
              placeholder: const Text('Product name'),
              enabled: !_busy,
            ),
          ),
          const SizedBox(height: Space.sm),
          FieldSemantics(
            label: 'SKU',
            child: ShadInput(
              controller: _sku,
              placeholder: const Text('SKU'),
              enabled: !_busy,
            ),
          ),
          const SizedBox(height: Space.sm),
          Row(
            children: <Widget>[
              Expanded(
                child: FieldSemantics(
                  label: 'Selling price in rupees',
                  child: ShadInput(
                    controller: _price,
                    placeholder: const Text('Price ₹'),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: <TextInputFormatter>[
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                    ],
                    enabled: !_busy,
                  ),
                ),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: FieldSemantics(
                  label: 'Cost price in rupees',
                  child: ShadInput(
                    controller: _cost,
                    placeholder: const Text('Cost ₹'),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: <TextInputFormatter>[
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                    ],
                    enabled: !_busy,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.sm),
          Row(
            children: <Widget>[
              Expanded(
                child: FieldSemantics(
                  label: 'Unit',
                  child: ShadInput(
                    controller: _unit,
                    placeholder: const Text('Unit (pc, kg)'),
                    enabled: !_busy,
                  ),
                ),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: FieldSemantics(
                  label: 'Reorder point',
                  child: ShadInput(
                    controller: _reorder,
                    placeholder: const Text('Reorder at'),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    enabled: !_busy,
                  ),
                ),
              ),
            ],
          ),
          if (takesOpening) ...<Widget>[
            const SizedBox(height: Space.sm),
            FieldSemantics(
              label: 'Opening stock',
              child: ShadInput(
                controller: _opening,
                placeholder: const Text('Opening stock'),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: <TextInputFormatter>[
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                ],
                enabled: !_busy,
              ),
            ),
            if (outlets.length > 1) ...<Widget>[
              const SizedBox(height: Space.sm),
              Text('Opening stock sits at', style: theme.eyebrow),
              const SizedBox(height: Space.xs),
              Wrap(
                spacing: Space.sm,
                runSpacing: Space.sm,
                children: <Widget>[
                  for (final Outlet outlet in outlets)
                    outlet.id == openingOutlet
                        ? ShadButton.secondary(
                            height: 48,
                            onPressed: () {},
                            child: ButtonLabel(outlet.name),
                          )
                        : ShadButton.outline(
                            height: 48,
                            onPressed: _busy
                                ? null
                                : () => setState(
                                    () => _openingOutletId = outlet.id,
                                  ),
                            child: ButtonLabel(outlet.name),
                          ),
                ],
              ),
            ],
            const SizedBox(height: Space.xs),
            Text(
              'How many are on the shelf right now. Leave it blank to record '
              'stock later.',
              style: theme.tiny,
            ),
          ],
          const SizedBox(height: Space.sm),
          FieldSemantics(
            label: 'Category',
            child: ShadInput(
              controller: _category,
              placeholder: const Text('Category (optional)'),
              enabled: !_busy,
            ),
          ),
          const SizedBox(height: Space.sm),
          FieldSemantics(
            label: 'Barcode',
            child: ShadInput(
              controller: _barcode,
              placeholder: const Text('Barcode (optional)'),
              enabled: !_busy,
            ),
          ),
          if (_error != null) ...<Widget>[
            const SizedBox(height: Space.sm),
            Semantics(
              liveRegion: true,
              child: Text(
                _error!,
                style: theme.body.copyWith(color: theme.dangerText),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

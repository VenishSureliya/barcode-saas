import 'package:app_core/app_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../navigation/app_paths.dart';
import '../../providers/sale_providers.dart';
import '../../tenancy/tenancy_providers.dart';
import '../../theme/app_theme.dart';
import '../sales/sale_quantity_stepper.dart';
import '../ui/app_row_button.dart';
import '../ui/button_label.dart';
import '../ui/field_semantics.dart';

/// The home page's direct sell entry: search by name or barcode, add a match
/// straight to the cart, or open its product page.
///
/// While there is a query the results replace [child] under the search bar,
/// the way a store search takes over its page, instead of pushing the
/// dashboard down. Clearing the query brings the dashboard back.
class ProductSearch extends ConsumerStatefulWidget {
  const ProductSearch({required this.child, super.key});

  /// What the home page shows while the search is empty.
  final Widget child;

  @override
  ConsumerState<ProductSearch> createState() => _ProductSearchState();
}

class _ProductSearchState extends ConsumerState<ProductSearch> {
  final TextEditingController _field = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  double _quantityIn(List<SaleBasketLine> basket, String productId) {
    for (final SaleBasketLine line in basket) {
      if (line.product.id == productId) return line.quantity;
    }
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final AsyncValue<List<Product>> products = ref.watch(productsProvider);
    final List<SaleBasketLine> basket = ref.watch(saleBasketProvider);
    final List<Outlet> outlets =
        ref.watch(outletsProvider).value ?? const <Outlet>[];
    final Outlet? outlet = chosenSaleOutlet(
      outlets,
      ref.watch(selectedSaleOutletProvider),
    );
    final AsyncValue<List<StockLevel>> stock = ref.watch(stockLevelsProvider);
    final String query = _query.trim();
    final List<Product> matches = query.isEmpty
        ? <Product>[]
        : <Product>[
            for (final Product product in products.value ?? const <Product>[])
              if (product.active && productMatchesQuery(product, query))
                product,
          ];
    matches.sort(
      (Product a, Product b) =>
          a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );

    final Widget results;
    if (products.hasError) {
      results = Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: Text(
          'The catalogue could not be read. Pull down to try again.',
          style: theme.muted,
        ),
      );
    } else if (!products.hasValue) {
      results = Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: Text('Reading the catalogue…', style: theme.muted),
      );
    } else if (matches.isEmpty) {
      results = Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: Text('No products match “$query”.', style: theme.muted),
      );
    } else {
      results = Column(
        children: <Widget>[
          for (int i = 0; i < matches.length; i++) ...<Widget>[
            if (i > 0) const ShadSeparator.horizontal(margin: EdgeInsets.zero),
            _ResultRow(
              product: matches[i],
              outlet: outlet,
              onHand: stockAtSaleOutlet(stock, outlet?.id, matches[i].id),
              inCart: _quantityIn(basket, matches[i].id),
              onAdd: () =>
                  ref.read(saleBasketProvider.notifier).increment(matches[i]),
            ),
          ],
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        FieldSemantics(
          label: 'Search products to sell',
          child: ShadInput(
            controller: _field,
            leading: const Icon(LucideIcons.search, size: 16),
            placeholder: const ExcludeSemantics(
              child: Text('Search products to sell'),
            ),
            textInputAction: TextInputAction.search,
            onChanged: (String value) => setState(() => _query = value),
          ),
        ),
        if (query.isNotEmpty) ...<Widget>[
          const SizedBox(height: Space.xs),
          results,
        ] else ...<Widget>[const SizedBox(height: Space.lg), widget.child],
      ],
    );
  }
}

class _ResultRow extends StatelessWidget {
  const _ResultRow({
    required this.product,
    required this.outlet,
    required this.onHand,
    required this.inCart,
    required this.onAdd,
  });

  final Product product;
  final Outlet? outlet;

  /// Stock at the chosen outlet, or null while it is still loading.
  final double? onHand;

  /// How many of this product are already in the sale.
  final double inCart;

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final String? category = product.category?.trim();
    final String? barcode = product.barcode?.trim();
    final bool noOutlet = outlet == null;
    final bool noneHere = outlet != null && onHand != null && onHand! <= 0;
    final bool atCeiling =
        outlet != null && onHand != null && onHand! > 0 && inCart >= onHand!;
    final bool canAdd = !noOutlet && !noneHere && !atCeiling;

    final String detail;
    if (noOutlet) {
      detail = 'No open outlet';
    } else if (noneHere) {
      detail = 'None at ${outlet!.name}';
    } else if (atCeiling) {
      detail = 'All stock is in the cart';
    } else {
      detail = <String>[
        if (category != null && category.isNotEmpty) category,
        if (barcode != null && barcode.isNotEmpty) barcode,
      ].join(' · ');
    }

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: Space.md,
        vertical: Space.xs,
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: AppRowButton(
              minHeight: 56,
              padding: EdgeInsets.zero,
              label: 'Open ${product.name}',
              excludeSemantics: true,
              onPressed: () => context.go(
                AppPath.product(product.id),
                // Back returns to the page the search was typed on.
                extra: AppPath.dashboard,
              ),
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
                  if (detail.isNotEmpty)
                    Text(
                      detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: noneHere
                          ? theme.tiny.copyWith(color: theme.dangerText)
                          : theme.tiny,
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: Space.sm),
          if (inCart > 0)
            SaleQuantityStepper(
              product: product,
              quantity: inCart,
              canIncrement: canAdd,
            )
          else
            Semantics(
              button: true,
              enabled: canAdd,
              label: 'Add ${product.name} to cart',
              onTap: canAdd ? onAdd : null,
              excludeSemantics: true,
              child: ShadButton(
                height: AppTheme.controlHeight,
                enabled: canAdd,
                leading: const Icon(LucideIcons.shoppingCart, size: 15),
                onPressed: canAdd ? onAdd : null,
                child: const ButtonLabel('Add'),
              ),
            ),
        ],
      ),
    );
  }
}

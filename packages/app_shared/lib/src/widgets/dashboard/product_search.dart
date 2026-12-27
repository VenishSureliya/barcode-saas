import 'package:app_core/app_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../feedback.dart';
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
  const ProductSearch({
    required this.child,
    this.notice,
    this.productBackPath = AppPath.dashboard,
    this.onQueryChanged,
    super.key,
  });

  /// What the page shows while the search is empty.
  final Widget child;

  /// Optional strip under the search field, such as an unknown scanned code.
  final Widget? notice;

  /// The page the product page's Back names when a result is opened.
  final String productBackPath;

  /// Called with every query change, so a page can clear a stale notice.
  final ValueChanged<String>? onQueryChanged;

  @override
  ConsumerState<ProductSearch> createState() => _ProductSearchState();
}

class _ProductSearchState extends ConsumerState<ProductSearch> {
  /// How many result rows are drawn at once. A shop with thousands of SKUs
  /// can match many products on a short query; the person narrows with another
  /// word instead of the page building every row.
  static const int _resultLimit = 50;

  final TextEditingController _field = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  void _clearSearch() {
    _field.clear();
    setState(() => _query = '');
    widget.onQueryChanged?.call('');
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
    final AsyncValue<List<Outlet>> outletsState = ref.watch(outletsProvider);
    final List<Outlet> outlets = outletsState.value ?? const <Outlet>[];
    final Outlet? outlet = chosenSaleOutlet(
      outlets,
      ref.watch(selectedSaleOutletProvider),
    );
    final AsyncValue<List<StockLevel>> stock = ref.watch(stockLevelsProvider);
    final String query = _query.trim();

    final List<({Product product, int score})> scored =
        <({Product product, int score})>[];
    if (query.isNotEmpty) {
      for (final Product product in products.value ?? const <Product>[]) {
        if (!product.active) continue;
        final int score = productSearchScore(product, query);
        if (score > 0) scored.add((product: product, score: score));
      }
      scored.sort((
        ({Product product, int score}) a,
        ({Product product, int score}) b,
      ) {
        final int byScore = b.score.compareTo(a.score);
        if (byScore != 0) return byScore;
        return a.product.name.toLowerCase().compareTo(
          b.product.name.toLowerCase(),
        );
      });
    }
    final List<Product> matches = <Product>[
      for (final ({Product product, int score}) match in scored) match.product,
    ];

    final Widget results;
    if (products.hasError && !products.isLoading) {
      results = Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Semantics(
              liveRegion: true,
              child: Text(
                readFailureMessage(
                  products.error!,
                  fallback:
                      'The catalogue could not be read. Check your '
                      'connection and try again.',
                ),
                style: theme.muted,
              ),
            ),
            const SizedBox(height: Space.md),
            ShadButton.outline(
              height: AppTheme.controlHeight,
              onPressed: () {
                ref.invalidate(productsProvider);
                ref.invalidate(stockLevelsProvider);
              },
              child: const ButtonLabel('Try again'),
            ),
          ],
        ),
      );
    } else if (!products.hasValue) {
      results = Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: Semantics(
          liveRegion: true,
          child: Text('Reading the catalogue…', style: theme.muted),
        ),
      );
    } else if (matches.isEmpty) {
      results = Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Semantics(
              liveRegion: true,
              child: Text('No products match “$query”.', style: theme.muted),
            ),
            const SizedBox(height: Space.xs),
            Text(
              'Try fewer words, check the spelling, or add it to the '
              'catalogue.',
              style: theme.tiny,
            ),
            const SizedBox(height: Space.md),
            Wrap(
              spacing: Space.sm,
              runSpacing: Space.sm,
              children: <Widget>[
                ShadButton.outline(
                  height: AppTheme.controlHeight,
                  leading: const Icon(LucideIcons.x, size: 15),
                  onPressed: _clearSearch,
                  child: const ButtonLabel('Clear search'),
                ),
                ShadButton(
                  height: AppTheme.controlHeight,
                  leading: const Icon(LucideIcons.plus, size: 15),
                  onPressed: () => context.go(
                    AppPath.newProduct,
                    // Back returns to the page the search was typed on.
                    extra: widget.productBackPath,
                  ),
                  child: const ButtonLabel('Add product'),
                ),
              ],
            ),
          ],
        ),
      );
    } else {
      final int shown = matches.length > _resultLimit
          ? _resultLimit
          : matches.length;
      results = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (matches.length > shown)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Space.md,
                Space.xs,
                Space.md,
                Space.sm,
              ),
              child: Text(
                'Showing the first $shown of ${matches.length} matches. '
                'Type more words to narrow.',
                style: theme.tiny,
              ),
            ),
          for (int i = 0; i < shown; i++) ...<Widget>[
            if (i > 0) const ShadSeparator.horizontal(margin: EdgeInsets.zero),
            _ResultRow(
              product: matches[i],
              outlet: outlet,
              onHand: stockAtSaleOutlet(stock, outlet?.id, matches[i].id),
              inCart: _quantityIn(basket, matches[i].id),
              backPath: widget.productBackPath,
              onAdd: () =>
                  ref.read(saleBasketProvider.notifier).increment(matches[i]),
            ),
          ],
        ],
      );
    }

    final String outletLabel;
    if (outlet != null) {
      outletLabel = 'Selling from ${outlet.name}';
    } else if (outletsState.hasValue) {
      outletLabel = 'No open outlet';
    } else {
      outletLabel = 'Checking outlet…';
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
            // The same search bar as the home page.
            onChanged: (String value) {
              setState(() => _query = value);
              widget.onQueryChanged?.call(value);
            },
          ),
        ),
        if (widget.notice case final Widget notice) ...<Widget>[
          const SizedBox(height: Space.sm),
          notice,
        ],
        if (query.isNotEmpty) ...<Widget>[
          const SizedBox(height: Space.md),
          Text(
            outletLabel,
            style: outlet == null && outletsState.hasValue
                ? theme.tiny.copyWith(color: theme.dangerText)
                : theme.tiny,
          ),
          const SizedBox(height: Space.sm),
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
    required this.backPath,
    required this.onAdd,
  });

  final Product product;
  final Outlet? outlet;

  /// Stock at the chosen outlet, or null while it is still loading.
  final double? onHand;

  /// How many of this product are already in the sale.
  final double inCart;

  /// Where Back returns from the product page.
  final String backPath;

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final bool noOutlet = outlet == null;
    final bool shelfLoading = !noOutlet && onHand == null;
    final bool noneHere = !noOutlet && onHand != null && onHand! <= 0;
    final bool atCeiling =
        !noOutlet && onHand != null && onHand! > 0 && inCart >= onHand!;
    final bool canAdd = !noOutlet && !noneHere && !atCeiling;

    final String stock;
    if (noOutlet) {
      stock = 'No open outlet';
    } else if (shelfLoading) {
      stock = 'Checking stock at ${outlet!.name}…';
    } else if (noneHere) {
      // Kept as plain words: the seller reads "none" without decoding a colour.
      stock = 'None at ${outlet!.name}';
    } else {
      final bool low = isLowStock(
        onHand: onHand!,
        reorderPoint: product.reorderPoint,
      );
      final String cover = low ? 'Low stock' : 'In stock';
      final String inCartNote = atCeiling ? ' · all in cart' : '';
      stock =
          '$cover: ${formatQty(onHand!)} ${product.unit} at ${outlet!.name}'
          '$inCartNote';
    }

    final TextStyle stockStyle = noneHere
        ? theme.tiny.copyWith(color: theme.dangerText)
        : theme.tiny;

    final String semanticsLabel =
        'Open ${product.name}, ${formatPaise(product.pricePaise)} per '
        '${product.unit}, $stock';

    final Widget control;
    if (inCart > 0) {
      control = SaleQuantityStepper(
        product: product,
        quantity: inCart,
        canIncrement: canAdd,
      );
    } else {
      control = Semantics(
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
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: Space.md,
        vertical: Space.xs,
      ),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final bool stacked =
              MediaQuery.textScalerOf(context).scale(14) > 19 ||
              constraints.maxWidth < 220;
          final Widget info = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(product.name, style: theme.bodyStrong),
              const SizedBox(height: Space.xs),
              Wrap(
                spacing: Space.sm,
                runSpacing: 0,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  Text(formatPaise(product.pricePaise), style: theme.figure),
                  Text('per ${product.unit}', style: theme.tiny),
                ],
              ),
              const SizedBox(height: Space.xs),
              Text(stock, style: stockStyle),
            ],
          );

          final Widget action = stacked
              ? (inCart > 0
                    ? Align(alignment: Alignment.centerLeft, child: control)
                    : SizedBox(width: double.infinity, child: control))
              : control;

          final Widget details = AppRowButton(
            minHeight: 56,
            padding: EdgeInsets.zero,
            label: semanticsLabel,
            excludeSemantics: true,
            onPressed: () => context.go(
              AppPath.product(product.id),
              // Back returns to the page the search was typed on.
              extra: backPath,
            ),
            child: info,
          );

          if (stacked) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                details,
                const SizedBox(height: Space.sm),
                action,
                const SizedBox(height: Space.xs),
              ],
            );
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              Expanded(child: details),
              const SizedBox(width: Space.sm),
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 96, minHeight: 48),
                child: action,
              ),
            ],
          );
        },
      ),
    );
  }
}

import 'package:app_core/app_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../navigation/app_paths.dart';
import '../../tenancy/tenancy_providers.dart';
import '../../theme/app_theme.dart';
import '../ui/app_row_button.dart';
import '../ui/app_surface.dart';
import '../ui/field_semantics.dart';

/// The home page's direct sell path: find a product by name or barcode and
/// open its page, where it can be added to the one sale basket.
///
/// Results only appear once there is a query, so the dashboard still opens on
/// its own numbers. The matching rule is the shared catalogue rule, the same
/// one the till and Inventory use.
class ProductSearch extends ConsumerStatefulWidget {
  const ProductSearch({super.key});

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

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final AsyncValue<List<Product>> products = ref.watch(productsProvider);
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
            _ResultRow(product: matches[i]),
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
          const SizedBox(height: Space.sm),
          AppSurface(padding: EdgeInsets.zero, clip: true, child: results),
        ],
      ],
    );
  }
}

class _ResultRow extends StatelessWidget {
  const _ResultRow({required this.product});

  final Product product;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final String? category = product.category?.trim();
    final String? barcode = product.barcode?.trim();
    final String detail = <String>[
      if (category != null && category.isNotEmpty) category,
      if (barcode != null && barcode.isNotEmpty) barcode,
    ].join(' · ');

    return AppRowButton(
      minHeight: 56,
      padding: const EdgeInsets.symmetric(
        horizontal: Space.md,
        vertical: Space.sm,
      ),
      label: 'Open ${product.name}, ${formatPaise(product.pricePaise)}',
      excludeSemantics: true,
      onPressed: () => context.go(
        AppPath.product(product.id),
        // Back returns to the page the search was typed on.
        extra: AppPath.dashboard,
      ),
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
                if (detail.isNotEmpty)
                  Text(
                    detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.tiny,
                  ),
              ],
            ),
          ),
          const SizedBox(width: Space.sm),
          Text(
            formatPaise(product.pricePaise),
            style: theme.figure.copyWith(fontSize: 14),
          ),
          const SizedBox(width: Space.xs),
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

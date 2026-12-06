import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../tenancy/tenancy_providers.dart';
import '../../tenancy/tenancy_repository.dart';
import '../../theme/app_theme.dart';
import '../ui/app_back_button.dart';
import '../ui/app_dialog.dart';
import '../ui/app_page_route.dart';
import '../ui/app_panel.dart';
import '../ui/app_surface.dart';
import '../ui/app_toast.dart';
import '../ui/async_content.dart';
import '../ui/button_label.dart';
import '../ui/page_scaffold.dart';
import '../ui/skeleton.dart';
import 'product_form.dart';
import 'product_movements.dart';
import 'stock_breakdown.dart';
import 'stock_movement_form.dart';

/// Everything about one product, on its own page.
///
/// A row in the catalogue is a summary. This page is where the row's facts,
/// the split across outlets and the ledger behind the count sit together, and
/// where the three actions that change the product live.
class ProductDetailPage extends ConsumerWidget {
  const ProductDetailPage({required this.product, super.key});

  final Product product;

  Product _current(List<Product>? all) {
    for (final Product candidate in all ?? const <Product>[]) {
      if (candidate.id == product.id) return candidate;
    }
    return product;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final Product current = _current(ref.watch(productsProvider).value);
    final List<Outlet> outlets =
        ref.watch(outletsProvider).value ?? const <Outlet>[];
    final List<StockLevel> levels =
        ref.watch(stockLevelsProvider).value ?? const <StockLevel>[];
    final AsyncValue<List<StockMovement>> movements = ref.watch(
      stockMovementsProvider(current.id),
    );

    final String subtitle = _subtitle(current);

    return PageScaffold(
      leading: const AppBackButton(label: 'Inventory'),
      title: current.name,
      subtitle: subtitle,
      eyebrow: current.active ? null : 'No longer sold',
      actions: current.active
          ? <Widget>[
              ShadButton.outline(
                height: 48,
                leading: const Icon(LucideIcons.packagePlus, size: 15),
                onPressed: () => Navigator.of(
                  context,
                ).push(appPageRoute<void>(StockMovementPage(product: current))),
                child: const ButtonLabel('Stock'),
              ),
              ShadButton.outline(
                height: 48,
                leading: const Icon(LucideIcons.pencil, size: 15),
                onPressed: () => Navigator.of(
                  context,
                ).push(appPageRoute<void>(ProductFormPage(product: current))),
                child: const ButtonLabel('Edit'),
              ),
              ShadButton.destructive(
                height: 48,
                leading: const Icon(LucideIcons.trash2, size: 15),
                onPressed: () => _remove(context, ref, current),
                child: const ButtonLabel('Remove'),
              ),
            ]
          : const <Widget>[],
      children: <Widget>[
        _ProductSummary(product: current),
        const SizedBox(height: Space.lg),
        StockBreakdown(product: current, levels: levels, outlets: outlets),
        const SizedBox(height: Space.lg),
        AppPanel(
          title: 'Stock history',
          subtitle: 'Newest first, up to 50 entries.',
          child: AsyncContent<List<StockMovement>>(
            value: movements,
            height: 160,
            skeleton: const _MovementsSkeleton(rows: 3),
            onRetry: () => ref.invalidate(stockMovementsProvider(current.id)),
            builder: (List<StockMovement> all) => ProductMovements(
              product: current,
              movements: all,
              outlets: outlets,
            ),
          ),
        ),
      ],
    );
  }

  static String _subtitle(Product product) {
    final String? category = product.category;
    if (category != null && category.trim().isNotEmpty) return category;
    return 'Price, stock and history in one place.';
  }

  Future<void> _remove(
    BuildContext context,
    WidgetRef ref,
    Product product,
  ) async {
    final bool owner = ref.read(roleProvider) == BusinessRole.owner;
    final bool confirmed =
        await showShadDialog<bool>(
          context: context,
          builder: (BuildContext context) => AppDialog(
            title: Semantics(
              header: true,
              child: Text('Remove ${product.name}?'),
            ),
            description: Text(
              owner
                  ? 'It leaves the catalogue and stops being sold. Past sales '
                        'and stock stay in the history.'
                  : 'An owner has to approve this. Past sales and stock stay '
                        'in the history.',
            ),
            actions: <Widget>[
              ShadButton.outline(
                height: 48,
                onPressed: () => Navigator.of(context).pop(false),
                child: const ButtonLabel('Keep it'),
              ),
              ShadButton.destructive(
                height: 48,
                onPressed: () => Navigator.of(context).pop(true),
                child: ButtonLabel(owner ? 'Remove' : 'Propose removal'),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed) return;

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
      if (!context.mounted) return;
      showAppToast(
        context,
        title: owner ? 'Removed' : 'Sent for approval',
        description: owner
            ? '${product.name} is no longer sold. Its history stays.'
            : 'An owner will decide whether to remove ${product.name}.',
      );
      Navigator.of(context).pop(true);
    } on TenancyFailure catch (failure) {
      if (!context.mounted) return;
      showAppToast(
        context,
        title: 'That did not work',
        description: failure.message,
      );
    }
  }
}

class _ProductSummary extends StatelessWidget {
  const _ProductSummary({required this.product});

  final Product product;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final int margin = product.pricePaise - product.costPaise;

    return AppSurface(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            spacing: Space.xl,
            runSpacing: Space.lg,
            children: <Widget>[
              _Fact(
                label: 'Selling price',
                value: formatPaise(product.pricePaise),
              ),
              _Fact(label: 'Cost price', value: formatPaise(product.costPaise)),
              _Fact(
                label: 'Margin per ${product.unit}',
                value: formatPaise(margin),
              ),
              _Fact(
                label: 'Reorder at',
                value: product.reorderPoint <= 0
                    ? 'Not set'
                    : '${formatQty(product.reorderPoint)} ${product.unit}',
              ),
            ],
          ),
          const SizedBox(height: Space.md),
          Row(
            children: <Widget>[
              Icon(
                product.barcode == null
                    ? LucideIcons.barcode
                    : LucideIcons.scanBarcode,
                size: 15,
                color: theme.colorScheme.mutedForeground,
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: Text(
                  product.barcode == null
                      ? 'No barcode linked. Edit the product to scan one.'
                      : 'Barcode ${product.barcode}',
                  style: theme.tiny,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value});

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
        const SizedBox(height: Space.xs),
        Text(value, style: theme.bodyStrong),
      ],
    );
  }
}

class _MovementsSkeleton extends StatelessWidget {
  const _MovementsSkeleton({required this.rows});

  final int rows;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        for (int i = 0; i < rows; i++) ...<Widget>[
          if (i > 0) const ShadSeparator.horizontal(margin: EdgeInsets.zero),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: Space.md),
            child: Row(
              children: <Widget>[
                Expanded(child: SkeletonLine(width: 0.5, height: 11)),
                SizedBox(width: Space.sm),
                SkeletonBox(width: 44, height: 11),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

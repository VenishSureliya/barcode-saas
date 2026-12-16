import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../feedback.dart';
import '../../navigation/app_paths.dart';
import '../../tenancy/tenancy_providers.dart';
import '../../theme/app_theme.dart';
import '../ui/app_back_button.dart';
import '../ui/app_dialog.dart';
import '../ui/app_panel.dart';
import '../ui/app_surface.dart';
import '../ui/app_toast.dart';
import '../ui/async_content.dart';
import '../ui/button_label.dart';
import '../ui/page_scaffold.dart';
import 'product_movements.dart';
import 'stock_breakdown.dart';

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

    return PageScaffold(
      leading: const AppBackButton(label: 'Inventory'),
      actions: current.active
          ? <Widget>[
              ShadButton.outline(
                height: 48,
                leading: const Icon(LucideIcons.packagePlus, size: 15),
                onPressed: () => context.go(AppPath.productStock(current.id)),
                child: const ButtonLabel('Stock'),
              ),
              ShadButton.outline(
                height: 48,
                leading: const Icon(LucideIcons.pencil, size: 15),
                onPressed: () => context.go(AppPath.editProduct(current.id)),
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
            loading: 'Reading stock history',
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
        tone: AppToastTone.success,
      );
      // The product is gone, so the page that described it goes too.
      context.go(AppPath.inventory);
    } on Object catch (error) {
      if (!context.mounted) return;
      showAppToast(
        context,
        title: 'That did not work',
        description: failureMessage(error),
        tone: AppToastTone.error,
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
    final String? category = product.category?.trim();

    return AppSurface(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      product.name,
                      style: theme.cardTitle.copyWith(fontSize: 19),
                    ),
                    if (category != null && category.isNotEmpty)
                      Text(category, style: theme.tiny),
                  ],
                ),
              ),
              if (!product.active) _InactiveChip(),
            ],
          ),
          const SizedBox(height: Space.md),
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

class _InactiveChip extends StatelessWidget {
  const _InactiveChip();

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: 3),
      decoration: ShapeDecoration(
        color: theme.colorScheme.muted,
        shape: AppTheme.squircle(radius: BorderRadius.circular(999)),
      ),
      child: Text('No longer sold', style: theme.tiny),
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

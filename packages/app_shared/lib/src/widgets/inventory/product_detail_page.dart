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
import '../ui/app_toast.dart';
import '../ui/async_content.dart';
import '../ui/button_label.dart';
import '../ui/page_scaffold.dart';
import '../ui/stat_tile.dart';
import 'product_movements.dart';
import 'stock_breakdown.dart';

/// Everything about one product, on its own page.
///
/// The page answers four questions in the order a shopkeeper asks them: how much
/// is there, at what price, on which shelf, and what happened. The first answer
/// is a strip of figures, the way the reports page opens; the rest are panels
/// whose rows are separated by a hairline rather than boxed one by one, so a
/// page with four sections still reads as one page.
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
        _Heading(product: current),
        const SizedBox(height: Space.lg),
        _Numbers(product: current, levels: levels),
        const SizedBox(height: Space.xxl),
        AppPanel(
          title: 'Where it is',
          subtitle:
              levels.any(
                (StockLevel level) =>
                    level.productId == current.id && level.qty > 0,
              )
              ? 'One shelf per outlet. The count above is these added up.'
              : 'Nothing is on a shelf right now.',
          child: StockBreakdown(
            product: current,
            levels: levels,
            outlets: outlets,
          ),
        ),
        const SizedBox(height: Space.lg),
        AppPanel(
          title: 'What it is',
          subtitle: 'What the label and the ledger use.',
          child: _Details(product: current),
        ),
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

/// The page's subject: the name, and the word the catalogue files it under.
class _Heading extends StatelessWidget {
  const _Heading({required this.product});

  final Product product;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final String? category = product.category?.trim();

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (category != null && category.isNotEmpty) ...<Widget>[
                Text(category, style: theme.eyebrow),
                const SizedBox(height: Space.xs),
              ],
              Semantics(
                header: true,
                child: Text(
                  product.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.pageTitle,
                ),
              ),
            ],
          ),
        ),
        if (!product.active) ...<Widget>[
          const SizedBox(width: Space.md),
          const _InactiveChip(),
        ],
      ],
    );
  }
}

class _InactiveChip extends StatelessWidget {
  const _InactiveChip();

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return Container(
      margin: const EdgeInsets.only(top: Space.xs),
      padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: 3),
      decoration: ShapeDecoration(
        color: theme.colorScheme.muted,
        shape: AppTheme.squircle(radius: BorderRadius.circular(999)),
      ),
      child: Text('No longer sold', style: theme.tiny),
    );
  }
}

/// The four numbers worth reading before any list.
class _Numbers extends StatelessWidget {
  const _Numbers({required this.product, required this.levels});

  final Product product;
  final List<StockLevel> levels;

  @override
  Widget build(BuildContext context) {
    final double total = levels
        .where((StockLevel level) => level.productId == product.id)
        .fold<double>(0, (double sum, StockLevel level) => sum + level.qty);
    final int margin = product.pricePaise - product.costPaise;
    final bool belowReorder =
        product.reorderPoint > 0 && total <= product.reorderPoint;
    final int outlets = levels
        .where(
          (StockLevel level) => level.productId == product.id && level.qty > 0,
        )
        .length;
    final String share = product.pricePaise <= 0
        ? 'no selling price set'
        : '${(margin * 100 / product.pricePaise).round()}% of the selling price';

    return StatStrip(
      tiles: <Widget>[
        StatTile(
          label: 'On hand',
          value: '${formatQty(total)} ${product.unit}',
          memo: belowReorder
              ? 'at or below the reorder point of '
                    '${formatQty(product.reorderPoint)} ${product.unit}'
              : total <= 0
              ? 'nothing is on a shelf'
              : product.reorderPoint > 0
              ? 'above the reorder point'
              : outlets == 1
              ? 'on one shelf'
              : 'across $outlets outlets',
          lead: true,
          alert: belowReorder,
        ),
        StatTile(
          label: 'Selling price',
          value: formatPaise(product.pricePaise),
          memo: 'per ${product.unit}',
        ),
        StatTile(
          label: 'Margin per ${product.unit}',
          value: formatPaise(margin),
          memo: share,
          alert: margin < 0,
        ),
        StatTile(
          label: 'Stock value',
          value: compactPaise((total * product.costPaise).round()),
          memo: 'at cost, all outlets',
        ),
      ],
    );
  }
}

/// The facts that never change with the count: what the product is.
class _Details extends StatelessWidget {
  const _Details({required this.product});

  final Product product;

  @override
  Widget build(BuildContext context) {
    final String? barcode = product.barcode?.trim();
    final PricingConfig pricing = product.pricingConfig;
    final String pricingLabel = pricing.method == PricingMethod.margin
        ? 'Margin ${formatQty(pricing.marginPercentage ?? 0)}%'
        : 'Selling ${formatQty(pricing.sellingDiscountPercentage ?? 0)}% · '
              'Purchasing '
              '${formatQty(pricing.purchasingDiscountPercentage ?? 0)}%';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _FactRow(label: 'Unit', value: product.unit),
        _FactRow(label: 'Cost price', value: formatPaise(product.costPaise)),
        _FactRow(label: 'MRP', value: formatPaise(pricing.mrpPaise)),
        _FactRow(label: 'GST', value: '${formatQty(pricing.gstPercentage)}%'),
        _FactRow(label: 'Pricing', value: pricingLabel),
        _FactRow(
          label: 'Barcode',
          value: barcode?.isNotEmpty == true ? barcode! : 'No barcode',
          figures: barcode?.isNotEmpty == true,
        ),
        if (product.createdAt case final DateTime added)
          _FactRow(
            label: 'Added',
            value: DateFormat('d MMM yyyy').format(added),
          ),
      ],
    );
  }
}

/// One line of the product's specification.
class _FactRow extends StatelessWidget {
  const _FactRow({
    required this.label,
    required this.value,
    this.figures = false,
  });

  final String label;
  final String value;

  /// A code reads as a column of digits, not as prose.
  final bool figures;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final bool stacked = MediaQuery.textScalerOf(context).scale(14) > 19;

    final Widget name = Text(label, style: theme.body);
    final Widget fact = Text(
      value,
      style: figures
          ? theme.bodyStrong.copyWith(
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            )
          : theme.bodyStrong,
    );

    return Semantics(
      container: true,
      label: '$label, $value',
      child: ExcludeSemantics(
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: theme.colorScheme.border)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.md),
            child: stacked
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      name,
                      const SizedBox(height: Space.xs),
                      fact,
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      SizedBox(width: 220, child: name),
                      const SizedBox(width: Space.md),
                      Expanded(child: fact),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

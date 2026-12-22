import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../providers/sale_providers.dart';
import '../../tenancy/tenancy_providers.dart';
import '../../theme/app_theme.dart';
import '../ui/app_icon_action.dart';
import '../ui/app_surface.dart';
import '../ui/button_label.dart';

/// The direct sell path on a product page: one tap adds the product to the
/// shared sale basket, then minus and plus step the quantity without leaving
/// the page.
///
/// The shelf check matches the till: the chosen outlet's stock is the ceiling,
/// so the page cannot offer a quantity the counter would be refused later.
class ProductSaleControl extends ConsumerWidget {
  const ProductSaleControl({required this.product, super.key});

  final Product product;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!product.active) return const SizedBox.shrink();

    final ShadThemeData theme = ShadTheme.of(context);
    final double quantity = ref.watch(
      saleBasketProvider.select((List<SaleBasketLine> lines) {
        for (final SaleBasketLine line in lines) {
          if (line.product.id == product.id) return line.quantity;
        }
        return 0;
      }),
    );
    final List<Outlet> open =
        (ref.watch(outletsProvider).value ?? const <Outlet>[])
            .where((Outlet outlet) => outlet.active)
            .toList();
    final String? chosenId = ref.watch(selectedSaleOutletProvider);
    Outlet? outlet;
    for (final Outlet candidate in open) {
      if (candidate.id == chosenId) {
        outlet = candidate;
        break;
      }
    }
    if (outlet == null && open.isNotEmpty) outlet = open.first;

    final AsyncValue<List<StockLevel>> stock = ref.watch(stockLevelsProvider);
    double? onHand;
    if (stock.hasValue && outlet != null) {
      onHand = 0;
      for (final StockLevel level in stock.value!) {
        if (level.outletId == outlet.id && level.productId == product.id) {
          onHand = level.qty;
          break;
        }
      }
    }

    final bool hasOutlet = outlet != null;
    final bool noneHere = hasOutlet && onHand != null && onHand <= 0;
    final bool canAdd = hasOutlet && !noneHere;
    final bool canAddMore = canAdd && (onHand == null || quantity < onHand);

    final String availability;
    if (!hasOutlet) {
      availability = 'Open an outlet before selling.';
    } else if (noneHere) {
      availability = 'None at this outlet';
    } else if (onHand != null) {
      availability =
          '${formatQty(onHand)} ${product.unit} at ${outlet.name} · '
          '${formatPaise(product.pricePaise)} each';
    } else {
      availability = '${formatPaise(product.pricePaise)} each';
    }

    final Widget info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text('Sell this product', style: theme.eyebrow),
        const SizedBox(height: Space.xs),
        Text(
          availability,
          style: noneHere
              ? theme.tiny.copyWith(color: theme.dangerText)
              : theme.tiny,
        ),
      ],
    );

    final Widget control;
    if (quantity > 0) {
      control = Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          AppIconAction(
            label: 'Decrease quantity of ${product.name}',
            tooltip: 'Decrease',
            icon: LucideIcons.minus,
            onPressed: () =>
                ref.read(saleBasketProvider.notifier).decrement(product.id),
          ),
          const SizedBox(width: Space.sm),
          Semantics(
            label: '${formatQty(quantity)} in basket',
            liveRegion: true,
            excludeSemantics: true,
            child: Text(
              formatQty(quantity),
              style: theme.figure.copyWith(fontSize: 18),
            ),
          ),
          const SizedBox(width: Space.sm),
          AppIconAction(
            label: 'Increase quantity of ${product.name}',
            tooltip: 'Increase',
            icon: LucideIcons.plus,
            primary: true,
            onPressed: canAddMore
                ? () => ref.read(saleBasketProvider.notifier).increment(product)
                : null,
          ),
        ],
      );
    } else {
      control = ShadButton(
        height: AppTheme.controlHeight,
        enabled: canAdd,
        leading: const Icon(LucideIcons.shoppingCart, size: 15),
        onPressed: canAdd
            ? () => ref.read(saleBasketProvider.notifier).add(product)
            : null,
        child: const ButtonLabel('Add to cart'),
      );
    }

    return AppSurface(
      padding: const EdgeInsets.all(Space.lg),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final bool stacked =
              constraints.maxWidth < 480 ||
              MediaQuery.textScalerOf(context).scale(14) > 19;
          if (stacked) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                info,
                const SizedBox(height: Space.md),
                Align(alignment: Alignment.centerLeft, child: control),
              ],
            );
          }
          return Row(
            children: <Widget>[
              Expanded(child: info),
              const SizedBox(width: Space.lg),
              control,
            ],
          );
        },
      ),
    );
  }
}

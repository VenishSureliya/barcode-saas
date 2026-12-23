import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../providers/sale_providers.dart';
import '../../theme/app_theme.dart';
import '../ui/app_icon_action.dart';

/// The minus, live quantity and plus for one product in the shared sale.
///
/// Used wherever a product is already in the basket — the product page and the
/// home search results — so the same control appears in both places. The
/// buttons keep their screen-reader names but do not pop pointer tooltips.
class SaleQuantityStepper extends ConsumerWidget {
  const SaleQuantityStepper({
    required this.product,
    required this.quantity,
    required this.canIncrement,
    super.key,
  });

  final Product product;
  final double quantity;
  final bool canIncrement;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShadThemeData theme = ShadTheme.of(context);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        AppIconAction(
          label: 'Decrease quantity of ${product.name}',
          icon: LucideIcons.minus,
          showTooltip: false,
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
          icon: LucideIcons.plus,
          primary: true,
          showTooltip: false,
          onPressed: canIncrement
              ? () => ref.read(saleBasketProvider.notifier).increment(product)
              : null,
        ),
      ],
    );
  }
}

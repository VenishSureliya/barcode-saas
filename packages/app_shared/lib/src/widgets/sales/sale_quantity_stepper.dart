import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../providers/sale_providers.dart';
import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import '../ui/app_pressable.dart';
import 'quantity_edit_dialog.dart';

/// The minus, live quantity and plus for one product in the shared sale.
///
/// Used wherever a product is already in the basket — the product page, the
/// home search results and the Cart lines — so the same control appears in
/// every place. The visual buttons are 40 px with a 48 px target around each,
/// and no pointer tooltip. Tapping the quantity opens a small dialog for an
/// exact amount, including fractions such as 1.5 kg or 12.5 m.
class SaleQuantityStepper extends ConsumerWidget {
  const SaleQuantityStepper({
    required this.product,
    required this.quantity,
    required this.canIncrement,
    this.enabled = true,
    super.key,
  });

  final Product product;
  final double quantity;
  final bool canIncrement;
  final bool enabled;

  Future<void> _edit(BuildContext context, WidgetRef ref) async {
    final double? next = await showQuantityDialog(
      context,
      productName: product.name,
      unit: product.unit,
      initialQuantity: quantity,
    );
    if (next == null || !context.mounted) return;
    ref.read(saleBasketProvider.notifier).setQuantity(product.id, next);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShadThemeData theme = ShadTheme.of(context);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        _StepButton(
          label: 'Decrease quantity of ${product.name}',
          icon: LucideIcons.minus,
          onPressed: enabled
              ? () =>
                    ref.read(saleBasketProvider.notifier).decrement(product.id)
              : null,
        ),
        const SizedBox(width: Space.md),
        AppPressable(
          onTap: enabled ? () => _edit(context, ref) : () {},
          enabled: enabled,
          label: '${formatQty(quantity)} in basket',
          excludeSemantics: true,
          builder: (BuildContext context, PressableState state) {
            final ShadColorScheme scheme = theme.colorScheme;
            return AnimatedContainer(
              duration: Motion.of(context, Motion.fast),
              curve: Motion.standard,
              constraints: const BoxConstraints(
                minWidth: AppTheme.controlHeight,
                minHeight: AppTheme.controlHeight,
              ),
              alignment: Alignment.center,
              decoration: ShapeDecoration(
                color: state.hovered
                    ? scheme.accent
                    : AppTheme.hidden(scheme.accent),
                shape: AppTheme.squircle(
                  radius: BorderRadius.circular(AppTheme.corner),
                  color: state.focused
                      ? scheme.ring
                      : AppTheme.hidden(scheme.ring),
                  width: 2,
                ),
              ),
              child: Text(
                formatQty(quantity),
                style: theme.figure.copyWith(fontSize: 18),
              ),
            );
          },
        ),
        const SizedBox(width: Space.md),
        _StepButton(
          label: 'Increase quantity of ${product.name}',
          icon: LucideIcons.plus,
          filled: true,
          onPressed: enabled && canIncrement
              ? () => ref.read(saleBasketProvider.notifier).increment(product)
              : null,
        ),
      ],
    );
  }
}

/// A 40 px visual control inside a full 48 px tap target, with no tooltip.
class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.filled = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;
    final bool enabled = onPressed != null;
    final Color border = theme.brightness == Brightness.dark
        ? scheme.input
        : scheme.border;

    return AppPressable(
      onTap: onPressed ?? () {},
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      builder: (BuildContext context, PressableState state) {
        final Color fill;
        final Color foreground;
        final Color stroke;
        if (filled) {
          final Color base = enabled ? scheme.primary : scheme.muted;
          fill = !enabled
              ? base
              : state.pressed
              ? Color.lerp(base, scheme.foreground, .14) ?? base
              : state.hovered
              ? Color.lerp(base, scheme.foreground, .06) ?? base
              : base;
          foreground = enabled
              ? scheme.primaryForeground
              : scheme.mutedForeground;
          stroke = state.focused ? scheme.ring : AppTheme.hidden(scheme.ring);
        } else {
          fill = !enabled
              ? scheme.muted
              : state.pressed
              ? scheme.border
              : state.hovered
              ? scheme.accent
              : scheme.card;
          foreground = enabled ? scheme.primary : scheme.mutedForeground;
          stroke = state.focused
              ? scheme.ring
              : enabled
              ? border
              : AppTheme.hidden(border);
        }

        return SizedBox(
          width: AppTheme.controlHeight,
          height: AppTheme.controlHeight,
          child: Center(
            child: AnimatedContainer(
              duration: Motion.of(context, Motion.fast),
              curve: Motion.standard,
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: ShapeDecoration(
                color: fill,
                shape: AppTheme.squircle(
                  radius: BorderRadius.circular(AppTheme.corner),
                  color: stroke,
                  width: state.focused ? 2 : 1,
                ),
              ),
              child: Icon(icon, size: 18, color: foreground),
            ),
          ),
        );
      },
    );
  }
}

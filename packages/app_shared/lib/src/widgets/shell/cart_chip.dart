import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../navigation/app_paths.dart';
import '../../providers/sale_providers.dart';
import '../../theme/app_theme.dart';
import '../ui/app_pressable.dart';
import '../ui/app_surface.dart';

/// The persistent floating cart chip, shown across the app while the sale has
/// items. Tapping it opens the cart/checkout page; the X dismisses it until the
/// basket changes again.
class CartChip extends ConsumerWidget {
  const CartChip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<SaleBasketLine> lines = ref.watch(saleBasketProvider);
    final List<SaleBasketLine>? dismissed = ref.watch(dismissedCartProvider);
    if (lines.isEmpty || identical(dismissed, lines)) {
      return const SizedBox.shrink();
    }

    final double count = lines.fold<double>(
      0,
      (double sum, SaleBasketLine line) =>
          sum + (line.quantity > 0 ? line.quantity : 0),
    );
    if (count <= 0) return const SizedBox.shrink();
    final int total = lines.fold<int>(
      0,
      (int sum, SaleBasketLine line) => sum + line.totalPaise,
    );
    final String countText = count == 1
        ? '1 item'
        : '${formatQty(count)} items';
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: AppSurface(
        padding: EdgeInsets.zero,
        color: scheme.card,
        borderColor: scheme.border,
        radius: BorderRadius.circular(999),
        clip: true,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Flexible(
              child: AppPressable(
                onTap: () => context.go(AppPath.cart),
                label: 'View cart, $countText, ${formatPaise(total)}',
                excludeSemantics: true,
                builder: (BuildContext context, PressableState state) {
                  return Container(
                    height: 56,
                    padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                    color: state.hovered ? scheme.accent : null,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          LucideIcons.shoppingCart,
                          size: 18,
                          color: theme.link,
                        ),
                        const SizedBox(width: Space.sm),
                        Flexible(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Text(
                                'View cart',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.bodyStrong.copyWith(
                                  color: theme.link,
                                ),
                              ),
                              Text(
                                '$countText · ${formatPaise(total)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.tiny,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: Space.xs),
                        Icon(
                          LucideIcons.chevronRight,
                          size: 15,
                          color: scheme.mutedForeground,
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            AppPressable(
              onTap: () =>
                  ref.read(dismissedCartProvider.notifier).dismiss(lines),
              label: 'Dismiss cart',
              excludeSemantics: true,
              builder: (BuildContext context, PressableState state) {
                return Container(
                  width: 48,
                  height: 56,
                  alignment: Alignment.center,
                  color: state.hovered ? scheme.accent : null,
                  child: Icon(
                    LucideIcons.x,
                    size: 18,
                    color: scheme.mutedForeground,
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

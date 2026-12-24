import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../auth/session.dart';
import '../../providers/sale_providers.dart';
import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import '../ui/app_pressable.dart';
import '../ui/count_badge.dart';
import '../ui/initials_avatar.dart';

/// The app bar. It names the page you are on and carries the two controls
/// that are true everywhere: the cart and the account page.
///
/// The business is not repeated here. It lives under the wordmark in the rail,
/// where it is also the control that switches between businesses. Theme and
/// account actions live on the Account page; owner approvals live on Manage.
class TopBar extends ConsumerWidget {
  const TopBar({
    this.compact = false,
    required this.title,
    required this.session,
    required this.onOpenCart,
    required this.onOpenAccount,
    super.key,
  });

  final bool compact;

  /// The name of the page in the body, read from its address.
  final String title;
  final Session session;
  final VoidCallback onOpenCart;
  final VoidCallback onOpenAccount;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;
    final double cartCount = ref
        .watch(saleBasketProvider)
        .fold<double>(
          0,
          (double sum, SaleBasketLine line) =>
              sum + (line.quantity > 0 ? line.quantity : 0),
        );
    final bool hasCart = cartCount > 0;
    final String cartLabel = hasCart
        ? 'Cart, ${formatQty(cartCount)} ${cartCount == 1 ? 'item' : 'items'}'
        : 'Cart, empty';

    return Container(
      color: scheme.background,
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 20 : Space.xl,
        vertical: Space.sm,
      ),
      constraints: const BoxConstraints(minHeight: 64),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.cardTitle.copyWith(fontSize: 17, height: 1.2),
              ),
            ),
          ),
          _IconAction(
            label: cartLabel,
            icon: LucideIcons.shoppingCart,
            onPressed: onOpenCart,
            badgeText: hasCart
                ? (cartCount > 99 ? '99+' : formatQty(cartCount))
                : null,
          ),
          const SizedBox(width: Space.xs),
          AppPressable(
            onTap: onOpenAccount,
            label: 'Account, ${session.fullName}',
            excludeSemantics: true,
            builder: (BuildContext context, PressableState state) {
              return AnimatedContainer(
                duration: Motion.of(context, Motion.fast),
                curve: Motion.standard,
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: ShapeDecoration(
                  shape: AppTheme.squircle(
                    radius: BorderRadius.circular(999),
                    color: state.focused
                        ? scheme.ring
                        : AppTheme.hidden(scheme.ring),
                    width: 2,
                  ),
                  color: state.hovered ? scheme.accent : null,
                ),
                child: InitialsAvatar(initials: session.initials, size: 32),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// A compact icon-only control with a screen-reader name and a 48 px target.
class _IconAction extends StatelessWidget {
  const _IconAction({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.badgeText,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;

  /// An already-formatted badge, for a count that may be fractional or capped.
  final String? badgeText;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;
    final String? shownBadge = badgeText;

    return AppPressable(
      onTap: onPressed,
      label: label,
      excludeSemantics: true,
      builder: (BuildContext context, PressableState state) {
        return AnimatedContainer(
          duration: Motion.of(context, Motion.fast),
          curve: Motion.standard,
          width: 48,
          height: 48,
          alignment: Alignment.center,
          decoration: ShapeDecoration(
            color: state.hovered
                ? scheme.accent
                : AppTheme.hidden(scheme.accent),
            shape: AppTheme.squircle(
              radius: BorderRadius.circular(999),
              color: state.focused ? scheme.ring : AppTheme.hidden(scheme.ring),
              width: 2,
            ),
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              Icon(
                icon,
                size: 18,
                color: state.hovered
                    ? scheme.foreground
                    : scheme.mutedForeground,
              ),
              if (shownBadge != null)
                Positioned(
                  top: -7,
                  right: -9,
                  child: CountBadge(text: shownBadge),
                ),
            ],
          ),
        );
      },
    );
  }
}

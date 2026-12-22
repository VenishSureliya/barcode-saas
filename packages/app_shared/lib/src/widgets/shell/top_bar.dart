import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../auth/account_dialog.dart';
import '../../auth/session.dart';
import '../../navigation/app_paths.dart';
import '../../providers/app_providers.dart';
import '../../providers/sale_providers.dart';
import '../../tenancy/tenancy_providers.dart';
import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import '../ui/app_pressable.dart';
import '../ui/initials_avatar.dart';

/// The app bar. It names the page you are on, and carries the two controls that
/// are true everywhere: the theme, and you.
///
/// The business is not repeated here. It lives under the wordmark in the rail,
/// where it is also the control that switches between businesses.
class TopBar extends ConsumerWidget {
  const TopBar({
    this.compact = false,
    required this.title,
    required this.session,
    required this.member,
    required this.onOpenApprovals,
    super.key,
  });

  final bool compact;

  /// The name of the page in the body, read from its address.
  final String title;
  final Session session;
  final Membership member;

  /// Owners are told where their two queues live; on a phone this is the only
  /// way to reach them without a tab of their own.
  final VoidCallback onOpenApprovals;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;
    final bool dark = ref.watch(darkModeProvider);
    final int waiting = ref.watch(pendingApprovalsProvider);
    final bool owner = member.role == BusinessRole.owner;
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

    void toggleTheme() => ref.read(darkModeProvider.notifier).toggle();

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
            onPressed: () => context.go(AppPath.sales),
            badgeText: hasCart
                ? (cartCount > 99 ? '99+' : formatQty(cartCount))
                : null,
          ),
          _IconAction(
            label: dark ? 'Switch to light theme' : 'Switch to dark theme',
            icon: dark ? LucideIcons.sun : LucideIcons.moon,
            onPressed: toggleTheme,
          ),
          if (owner)
            _IconAction(
              label: waiting == 1
                  ? 'Approvals, 1 waiting'
                  : 'Approvals, $waiting waiting',
              icon: LucideIcons.bell,
              onPressed: onOpenApprovals,
              badge: waiting,
            ),
          const SizedBox(width: Space.xs),
          AppPressable(
            onTap: () => showAccountDialog(context),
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
    this.badge = 0,
    this.badgeText,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;

  /// A count worth interrupting for: approvals waiting. Drawn as a small ink
  /// pill rather than a red dot, because nothing here has failed.
  final int badge;

  /// An already-formatted badge, for a count that may be fractional or capped.
  final String? badgeText;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;
    final String? shownBadge =
        badgeText ?? (badge > 0 ? (badge > 9 ? '9+' : '$badge') : null);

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
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 17),
                    height: 17,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    alignment: Alignment.center,
                    decoration: ShapeDecoration(
                      color: scheme.primary,
                      shape: AppTheme.squircle(
                        radius: BorderRadius.circular(999),
                        color: scheme.background,
                        width: 1.5,
                      ),
                    ),
                    child: Text(
                      shownBadge,
                      style: theme.tiny.copyWith(
                        fontSize: 9.5,
                        height: 1,
                        fontWeight: FontWeight.w600,
                        color: scheme.primaryForeground,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

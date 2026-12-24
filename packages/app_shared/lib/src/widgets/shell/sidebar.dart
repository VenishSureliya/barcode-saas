import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../auth/session.dart';
import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import '../../update/version_chip.dart';
import '../brand_mark.dart';
import '../ui/app_pressable.dart';
import '../ui/count_badge.dart';
import '../ui/initials_avatar.dart';
import 'business_switcher.dart';
import 'nav_destination.dart';

/// Desktop navigation rail: brand, the destinations the role has, the account.
class Sidebar extends StatelessWidget {
  const Sidebar({
    required this.destinations,
    required this.selected,
    required this.onSelect,
    required this.session,
    required this.member,
    required this.manageBadge,
    required this.onOpenAccount,
    super.key,
  });

  static const double width = 258;

  final List<NavDestination> destinations;
  final NavSection? selected;
  final ValueChanged<NavSection> onSelect;
  final Session session;
  final Membership member;

  /// Approvals and join requests waiting on an owner, shown on Manage.
  final int manageBadge;
  final VoidCallback onOpenAccount;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return Container(
      width: width,
      // The rail is a column of words on the same paper as the page: no stroke
      // between them. The gap and the alignment are what hold them apart.
      color: theme.colorScheme.background,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 24, 22, 22),
            child: BrandMark(
              // The shop's name is the business switcher: the rail is where a
              // person looks to see which shop they are working in, and it is
              // one tap from the list of the others.
              subtitle: BusinessNameButton(session: session, current: member),
              footer: const VersionChip(),
              showMark: false,
              titleSize: 26,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, Space.xs, 22, Space.sm),
            child: Row(
              children: <Widget>[
                Text('Workspace', style: theme.eyebrow),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: Container(height: 1, color: theme.colorScheme.border),
                ),
              ],
            ),
          ),
          Expanded(
            // At 200 % text a long destination list no longer fits a
            // laptop-height rail. The list scrolls instead of pushing the
            // account row off screen.
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  for (final NavDestination destination in destinations)
                    _RailItem(
                      destination: destination,
                      active: selected == destination.section,
                      badge: destination.section == NavSection.manage
                          ? manageBadge
                          : 0,
                      onTap: () => onSelect(destination.section),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: Space.md),
          // No rule above the account: the rail's spacing is what separates the
          // list from the person, not a line.
          Padding(
            padding: const EdgeInsets.all(Space.lg),
            child: _AccountRow(
              session: session,
              member: member,
              onTap: onOpenAccount,
            ),
          ),
        ],
      ),
    );
  }
}

class _RailItem extends StatelessWidget {
  const _RailItem({
    required this.destination,
    required this.active,
    required this.badge,
    required this.onTap,
  });

  final NavDestination destination;
  final bool active;
  final int badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;

    return AppPressable(
      onTap: onTap,
      label: destination.label,
      selected: active,
      excludeSemantics: true,
      builder: (BuildContext context, PressableState state) {
        final Color foreground = active
            ? theme.link
            : state.hovered
            ? scheme.foreground
            : scheme.mutedForeground;

        return AnimatedContainer(
          duration: Motion.of(context, Motion.fast),
          curve: Motion.standard,
          constraints: const BoxConstraints(minHeight: 46),
          margin: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 1),
          padding: const EdgeInsets.symmetric(
            horizontal: Space.md,
            vertical: 8,
          ),
          decoration: ShapeDecoration(
            // The rail sits on the paper now, so the hover step is the hairline
            // tone rather than a tinier tint nobody would notice.
            color: active
                ? scheme.card
                : state.hovered
                ? scheme.border
                : AppTheme.hidden(scheme.border),
            shape: AppTheme.squircle(
              radius: AppTheme.radius,
              color: active
                  ? scheme.border
                  : state.focused
                  ? scheme.ring
                  : AppTheme.hidden(scheme.ring),
            ),
          ),
          child: Row(
            children: <Widget>[
              // A fixed-width slot, so the label does not shift as the
              // selection moves. The rule is the anchor; the tint is secondary.
              AnimatedContainer(
                duration: Motion.of(context, Motion.fast),
                curve: Motion.standard,
                width: 3,
                height: active ? 18 : 10,
                decoration: ShapeDecoration(
                  color: active
                      ? scheme.primary
                      : AppTheme.hidden(scheme.primary),
                  shape: AppTheme.squircle(radius: BorderRadius.circular(999)),
                ),
              ),
              const SizedBox(width: Space.sm + 1),
              Stack(
                clipBehavior: Clip.none,
                children: <Widget>[
                  Icon(destination.icon, size: 17, color: foreground),
                  if (badge > 0)
                    Positioned(
                      top: -8,
                      right: -10,
                      child: CountBadge(text: CountBadge.format(badge)),
                    ),
                ],
              ),
              const SizedBox(width: Space.md - 2),
              Expanded(
                child: Text(
                  destination.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.body.copyWith(
                    color: foreground,
                    fontWeight: active ? FontWeight.w500 : FontWeight.w400,
                  ),
                ),
              ),
              if (active)
                Icon(
                  LucideIcons.chevronRight,
                  size: 14,
                  color: theme.link.withValues(alpha: .8),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _AccountRow extends StatelessWidget {
  const _AccountRow({
    required this.session,
    required this.member,
    required this.onTap,
  });

  final Session session;
  final Membership member;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;

    return AppPressable(
      onTap: onTap,
      label: 'Account, ${session.fullName}, ${member.role.label}',
      excludeSemantics: true,
      builder: (BuildContext context, PressableState state) {
        return AnimatedContainer(
          duration: Motion.of(context, Motion.fast),
          curve: Motion.standard,
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(
            horizontal: Space.sm,
            vertical: Space.xs,
          ),
          decoration: ShapeDecoration(
            color: state.hovered
                ? scheme.border
                : AppTheme.hidden(scheme.border),
            shape: AppTheme.squircle(
              color: state.focused ? scheme.ring : AppTheme.hidden(scheme.ring),
              width: 2,
            ),
          ),
          child: Row(
            children: <Widget>[
              InitialsAvatar(initials: session.initials),
              const SizedBox(width: Space.sm + 2),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      session.fullName,
                      style: theme.bodyStrong,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(member.role.label, style: theme.tiny),
                  ],
                ),
              ),
              const SizedBox(width: Space.xs),
              Icon(
                LucideIcons.chevronsUpDown,
                size: 16,
                color: scheme.mutedForeground,
              ),
            ],
          ),
        );
      },
    );
  }
}

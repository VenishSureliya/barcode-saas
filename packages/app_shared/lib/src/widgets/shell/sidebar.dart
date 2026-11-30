import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../auth/account_dialog.dart';
import '../../auth/session.dart';
import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import '../../update/version_chip.dart';
import '../brand_mark.dart';
import '../ui/app_pressable.dart';
import '../ui/button_label.dart';
import '../ui/initials_avatar.dart';
import 'nav_destination.dart';

/// Desktop navigation rail: brand, destinations, plan usage and the account.
class Sidebar extends StatelessWidget {
  const Sidebar({
    required this.selected,
    required this.onSelect,
    required this.member,
    super.key,
  });

  final int selected;
  final ValueChanged<int> onSelect;
  final Membership member;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return Container(
      width: 248,
      decoration: BoxDecoration(
        color: theme.colorScheme.background,
        border: Border(right: BorderSide(color: theme.colorScheme.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
            child: BrandMark(
              subtitle: member.orgName,
              footer: const VersionChip(),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, Space.xs, 20, Space.sm),
            child: Text('Workspace', style: theme.eyebrow),
          ),
          Expanded(
            // At 200 % text the five destinations and the plan card no longer
            // fit a laptop-height rail. The list scrolls instead of pushing
            // the account row off screen; at normal text there is nothing to
            // scroll, so it looks exactly like a fixed rail.
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  for (int i = 0; i < appDestinations.length; i++)
                    _RailItem(
                      destination: appDestinations[i],
                      active: selected == i,
                      onTap: () => onSelect(i),
                    ),
                  const SizedBox(height: Space.lg),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: Space.lg),
                    child: _PlanCard(),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: Space.md),
          const ShadSeparator.horizontal(margin: EdgeInsets.zero),
          Padding(
            padding: const EdgeInsets.all(Space.lg),
            child: _AccountRow(member: member),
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
    required this.onTap,
  });

  final NavDestination destination;
  final bool active;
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
            ? scheme.secondaryForeground
            : state.hovered
            ? scheme.foreground
            : scheme.mutedForeground;

        return AnimatedContainer(
          duration: Motion.of(context, Motion.fast),
          curve: Motion.standard,
          constraints: const BoxConstraints(minHeight: 48),
          margin: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 2),
          padding: const EdgeInsets.symmetric(
            horizontal: Space.md,
            vertical: 9,
          ),
          decoration: BoxDecoration(
            color: active
                ? scheme.secondary
                : state.hovered
                ? scheme.accent
                : null,
            borderRadius: theme.radius,
            border: Border.all(
              color: state.focused ? scheme.ring : const Color(0x00000000),
              width: 2,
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
                height: 16,
                decoration: BoxDecoration(
                  color: active ? scheme.primary : const Color(0x00000000),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              const SizedBox(width: Space.sm + 1),
              Icon(destination.icon, size: 17, color: foreground),
              const SizedBox(width: Space.md - 2),
              Expanded(
                child: Text(
                  destination.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.body.copyWith(
                    color: foreground,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w500,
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

class _PlanCard extends StatelessWidget {
  const _PlanCard();

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return Container(
      padding: const EdgeInsets.all(Space.md + 2),
      decoration: BoxDecoration(
        color: theme.colorScheme.card,
        border: Border.all(color: theme.colorScheme.border),
        borderRadius: theme.radius,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text('Plan', style: theme.eyebrow),
          const SizedBox(height: Space.sm),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Expanded(child: Text('Free plan', style: theme.bodyStrong)),
              Text('82%', style: theme.figure.copyWith(fontSize: 15)),
            ],
          ),
          const SizedBox(height: Space.sm),
          const ShadProgress(
            value: 0.82,
            minHeight: 6,
            semanticsLabel: 'Plan usage',
            semanticsValue: '410 of 500 SKUs used',
          ),
          const SizedBox(height: Space.xs + 2),
          Text('410 of 500 SKUs used', style: theme.tiny),
          const SizedBox(height: Space.md - 2),
          ShadButton.outline(
            height: 48,
            width: double.infinity,
            onPressed: () {},
            child: const ButtonLabel('Upgrade'),
          ),
        ],
      ),
    );
  }
}

class _AccountRow extends StatelessWidget {
  const _AccountRow({required this.member});

  final Membership member;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;

    return AppPressable(
      onTap: () => showAccountDialog(context),
      label: 'Account, ${member.fullName}, ${member.role.label}',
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
          decoration: BoxDecoration(
            color: state.hovered ? scheme.accent : null,
            borderRadius: theme.radius,
            border: Border.all(
              color: state.focused ? scheme.ring : const Color(0x00000000),
              width: 2,
            ),
          ),
          child: Row(
            children: <Widget>[
              InitialsAvatar(initials: member.initials),
              const SizedBox(width: Space.sm + 2),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      member.fullName,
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

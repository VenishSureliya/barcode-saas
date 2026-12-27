import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../navigation/app_paths.dart';
import '../../providers/app_providers.dart';
import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import '../inventory/scanner_launcher.dart';
import '../ui/app_dialog.dart';
import '../ui/app_pressable.dart';
import '../ui/app_row_button.dart';
import '../ui/count_badge.dart';
import 'nav_destination.dart';

/// The phone tab bar: the role's destinations split around one filled Scan
/// control in the middle.
///
/// Every destination is a full-height 60 px target with a short indicator, so
/// it stays reachable one-handed and reads as selected without relying on
/// colour alone. The centre control is the one strong blue block in the bar:
/// one tap opens the camera, and the code it reads is handed to the till's
/// basket before Cart opens.
///
/// Five slots (up to four destinations plus Scan) keep a comfortable 48 px
/// target on the narrowest phones. If a future role adds more destinations,
/// below 360 px the tail folds into a More sheet so the bar never squeezes.
class BottomBar extends ConsumerWidget {
  const BottomBar({
    required this.destinations,
    required this.selected,
    required this.onSelect,
    required this.manageBadge,
    super.key,
  });

  final List<NavDestination> destinations;
  final NavSection? selected;
  final ValueChanged<NavSection> onSelect;

  /// Approvals and join requests waiting on an owner, shown on Manage.
  final int manageBadge;

  /// The narrowest width where six destinations and the centre action still
  /// give every tab a 48 px target.
  static const double _fullBarWidth = 360;

  /// The height the bar takes at the bottom of the window, including its
  /// gutters and any 200 % text growth. Toasts use it to stay above the
  /// navigation instead of covering the tabs.
  static double heightOf(BuildContext context) {
    // At 200 % text the tabs keep their named icons and semantics, with the
    // page name in the top bar, instead of squeezing wrapping words into a
    // narrow tab. Both the tab and Scan label step aside, so the bar stays the
    // same 68 px target height.
    if (iconOnlyOf(context)) {
      return Space.xs * 2 + math.max(60, 48);
    }
    final double text = MediaQuery.textScalerOf(context).scale(10.5);
    final double scan = 48 + 2 + text * 1.1;
    final double tab = 2.5 + 6 + 22 + 4 + text * 1.2;
    return Space.xs * 2 + math.max(60, math.max(scan, tab));
  }

  /// True when labels no longer fit a phone tab at the current text scale.
  static bool iconOnlyOf(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(14) > 19;

  Future<void> _scan(BuildContext context, WidgetRef ref) async {
    final String? code = await ref.read(barcodeScannerProvider)(context);
    if (code == null || code.trim().isEmpty || !context.mounted) return;

    // The till reads from this queue once the catalogue is ready, so the scan
    // is not lost while the Cart route is opening or loading.
    ref.read(pendingSaleScansProvider.notifier).offer(code);
    final String from = GoRouterState.of(context).uri.path;
    if (from != AppPath.cart) {
      context.go(AppPath.cart, extra: from);
    }
  }

  Future<void> _openMore(
    BuildContext context,
    List<NavDestination> overflow,
  ) async {
    final NavSection? picked = await showAppDialog<NavSection>(
      context: context,
      builder: (BuildContext context) {
        final ShadThemeData theme = ShadTheme.of(context);
        return AppDialog(
          title: const Text('More destinations'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (final NavDestination destination in overflow)
                AppRowButton(
                  minHeight: 48,
                  selected: selected == destination.section,
                  label: destination.label,
                  excludeSemantics: true,
                  onPressed: () =>
                      Navigator.of(context).pop(destination.section),
                  child: Row(
                    children: <Widget>[
                      Icon(
                        destination.icon,
                        size: 18,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: Space.md),
                      Expanded(
                        child: Text(
                          destination.label,
                          style: theme.body.copyWith(
                            color: theme.fg,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      Icon(
                        LucideIcons.chevronRight,
                        size: 15,
                        color: theme.colorScheme.mutedForeground,
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
    if (picked != null) onSelect(picked);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShadThemeData theme = ShadTheme.of(context);

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool collapse =
            constraints.maxWidth < _fullBarWidth && destinations.length > 4;

        final List<NavDestination> leading;
        final List<NavDestination> trailing;
        final List<NavDestination> overflow;
        if (collapse) {
          leading = destinations.sublist(0, 2);
          trailing = <NavDestination>[destinations[2]];
          overflow = destinations.sublist(3);
        } else {
          final int middle = destinations.length ~/ 2;
          leading = destinations.sublist(0, middle);
          trailing = destinations.sublist(middle);
          overflow = const <NavDestination>[];
        }

        return Container(
          padding: const EdgeInsets.symmetric(
            horizontal: Space.xs,
            vertical: Space.xs,
          ),
          decoration: BoxDecoration(
            color: theme.colorScheme.background,
            border: Border(top: BorderSide(color: theme.colorScheme.border)),
          ),
          child: Row(
            children: <Widget>[
              for (final NavDestination destination in leading)
                Expanded(
                  child: _Tab(
                    destination: destination,
                    active: selected == destination.section,
                    badge: destination.section == NavSection.manage
                        ? manageBadge
                        : 0,
                    onTap: () => onSelect(destination.section),
                  ),
                ),
              const SizedBox(width: Space.xxs),
              _ScanAction(onTap: () => _scan(context, ref)),
              const SizedBox(width: Space.xxs),
              for (final NavDestination destination in trailing)
                Expanded(
                  child: _Tab(
                    destination: destination,
                    active: selected == destination.section,
                    badge: destination.section == NavSection.manage
                        ? manageBadge
                        : 0,
                    onTap: () => onSelect(destination.section),
                  ),
                ),
              if (overflow.isNotEmpty)
                Expanded(
                  child: _MoreTab(
                    active: overflow.any(
                      (NavDestination destination) =>
                          destination.section == selected,
                    ),
                    onTap: () => _openMore(context, overflow),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// The filled action at the centre of the bar. The whole 60 px slot is the
/// target; the blue disc is what makes it read as the primary thing to press.
class _ScanAction extends StatelessWidget {
  const _ScanAction({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;
    final bool iconOnly = BottomBar.iconOnlyOf(context);

    return AppPressable(
      onTap: onTap,
      label: 'Scan a barcode',
      excludeSemantics: true,
      builder: (BuildContext context, PressableState state) {
        return Container(
          width: 60,
          constraints: const BoxConstraints(minHeight: 60),
          alignment: Alignment.center,
          decoration: ShapeDecoration(
            color: state.hovered
                ? scheme.accent
                : AppTheme.hidden(scheme.accent),
            shape: AppTheme.squircle(
              radius: BorderRadius.circular(20),
              color: state.focused ? scheme.ring : AppTheme.hidden(scheme.ring),
              width: 2,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              AnimatedContainer(
                duration: Motion.of(context, Motion.fast),
                curve: Motion.standard,
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: ShapeDecoration(
                  color: state.pressed
                      ? Color.lerp(scheme.primary, scheme.foreground, .14) ??
                            scheme.primary
                      : scheme.primary,
                  shape: AppTheme.squircle(radius: BorderRadius.circular(999)),
                ),
                child: Icon(
                  LucideIcons.scanBarcode,
                  size: 22,
                  color: scheme.primaryForeground,
                ),
              ),
              if (!iconOnly) ...<Widget>[
                const SizedBox(height: 2),
                AnimatedDefaultTextStyle(
                  duration: Motion.of(context, Motion.fast),
                  curve: Motion.standard,
                  style: theme.tiny.copyWith(
                    fontSize: 10.5,
                    height: 1.1,
                    fontWeight: FontWeight.w600,
                    color: theme.link,
                  ),
                  child: const Text('Scan', maxLines: 1, softWrap: false),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({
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
    return _BarItem(
      label: destination.label,
      icon: destination.icon,
      active: active,
      badge: badge,
      onTap: onTap,
    );
  }
}

class _MoreTab extends StatelessWidget {
  const _MoreTab({required this.active, required this.onTap});

  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _BarItem(
      label: 'More',
      icon: LucideIcons.ellipsis,
      active: active,
      badge: 0,
      onTap: onTap,
    );
  }
}

class _BarItem extends StatelessWidget {
  const _BarItem({
    required this.label,
    required this.icon,
    required this.active,
    required this.badge,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool active;
  final int badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;
    final Color foreground = active ? theme.link : scheme.mutedForeground;
    final bool iconOnly = BottomBar.iconOnlyOf(context);

    return AppPressable(
      onTap: onTap,
      label: label,
      selected: active,
      excludeSemantics: true,
      builder: (BuildContext context, PressableState state) {
        return Container(
          constraints: const BoxConstraints(minHeight: 60),
          alignment: Alignment.center,
          decoration: ShapeDecoration(
            color: state.hovered ? scheme.accent : null,
            shape: AppTheme.squircle(
              color: state.focused ? scheme.ring : AppTheme.hidden(scheme.ring),
              width: 2,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              AnimatedContainer(
                duration: Motion.of(context, Motion.fast),
                curve: Motion.standard,
                width: active ? 20 : 0,
                height: 2.5,
                margin: const EdgeInsets.only(bottom: 6),
                decoration: ShapeDecoration(
                  color: scheme.primary,
                  shape: AppTheme.squircle(radius: BorderRadius.circular(999)),
                ),
              ),
              SizedBox(
                width: 36,
                height: 22,
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.center,
                  children: <Widget>[
                    Icon(icon, size: 19, color: foreground),
                    if (badge > 0)
                      Positioned(
                        top: -6,
                        right: -4,
                        child: CountBadge(text: CountBadge.format(badge)),
                      ),
                  ],
                ),
              ),
              if (!iconOnly) ...<Widget>[
                const SizedBox(height: 4),
                AnimatedDefaultTextStyle(
                  duration: Motion.of(context, Motion.fast),
                  curve: Motion.standard,
                  style: theme.tiny.copyWith(
                    fontSize: 10.5,
                    height: 1.2,
                    color: foreground,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                  ),
                  child: Text(
                    label,
                    maxLines: 2,
                    softWrap: true,
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

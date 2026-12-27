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
import '../sales/sale_scan_resolver.dart';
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
    // Labels stay visible at 200 % text and wrap over as many lines as the tab
    // needs, so the bar grows instead of hiding the words. Measure the worst
    // case of four tabs beside Scan at the current window width so toasts
    // clear the grown bar.
    final MediaQueryData media = MediaQuery.of(context);
    final TextScaler scaler = media.textScaler;
    final double text = scaler.scale(10.5);
    final double tabWidth =
        (media.size.width - Space.xs * 2 - 60 - Space.xxs * 2) / 4;
    int lines = 1;
    if (tabWidth > 0) {
      for (final String label in const <String>[
        'Dashboard',
        'Inventory',
        'Reports',
        'Manage',
        'More',
      ]) {
        final TextPainter painter = TextPainter(
          text: TextSpan(
            text: label,
            style: const TextStyle(
              fontFamily: AppTheme.fontFamily,
              fontSize: 10.5,
              height: 1.2,
              fontWeight: FontWeight.w400,
            ),
          ),
          textDirection: TextDirection.ltr,
          textScaler: scaler,
        )..layout(maxWidth: tabWidth);
        final int count = painter.computeLineMetrics().length;
        if (count > lines) lines = count;
        painter.dispose();
      }
    }
    final double scan = 48 + 2 + (text * 1.1).ceilToDouble();
    final double tab = 2.5 + 6 + 22 + 4 + (text * 1.2).ceilToDouble() * lines;
    return Space.xs * 2 + math.max(60, math.max(scan, tab));
  }

  Future<void> _scan(BuildContext context, WidgetRef ref) async {
    final String? code = await ref.read(barcodeScannerProvider)(context);
    if (code == null || code.trim().isEmpty || !context.mounted) return;

    final String from = GoRouterState.of(context).uri.path;
    // A bill barcode opens that bill directly with Back returning here; only
    // an ordinary product barcode continues into the till's basket.
    final SaleScanOutcome outcome = await openSaleBillScan(
      context,
      ref,
      raw: code,
      origin: from == AppPath.cart ? AppPath.cart : from,
    );
    if (!context.mounted) return;
    if (outcome != SaleScanOutcome.notSale) return;

    // The till reads from this queue once the catalogue is ready, so the scan
    // is not lost while the Cart route is opening or loading.
    ref.read(pendingSaleScansProvider.notifier).offer(code);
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
                    badge:
                        overflow.any(
                          (NavDestination destination) =>
                              destination.section == NavSection.manage,
                        )
                        ? manageBadge
                        : 0,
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
                child: const Text(
                  'Scan',
                  textAlign: TextAlign.center,
                  softWrap: true,
                ),
              ),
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
  const _MoreTab({
    required this.active,
    required this.badge,
    required this.onTap,
  });

  final bool active;
  final int badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _BarItem(
      label: 'More',
      icon: LucideIcons.ellipsis,
      active: active,
      badge: badge,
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
                child: Text(label, softWrap: true, textAlign: TextAlign.center),
              ),
            ],
          ),
        );
      },
    );
  }
}

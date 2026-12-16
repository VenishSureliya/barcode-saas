import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import '../ui/app_pressable.dart';
import 'nav_destination.dart';

/// The phone tab bar. Each destination is a full-height 56 px target with a
/// short indicator, so it stays reachable one-handed and reads as selected
/// without relying on colour alone.
///
/// The list comes from the role: an owner has six places, an employee four.
class BottomBar extends StatelessWidget {
  const BottomBar({
    required this.destinations,
    required this.selected,
    required this.onSelect,
    super.key,
  });

  final List<NavDestination> destinations;
  final NavSection selected;
  final ValueChanged<NavSection> onSelect;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return Container(
      padding: const EdgeInsets.symmetric(vertical: Space.xs),
      decoration: BoxDecoration(
        color: theme.colorScheme.background,
        border: Border(top: BorderSide(color: theme.colorScheme.border)),
      ),
      child: Row(
        children: <Widget>[
          for (final NavDestination destination in destinations)
            Expanded(
              child: _Tab(
                destination: destination,
                active: selected == destination.section,
                onTap: () => onSelect(destination.section),
              ),
            ),
        ],
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({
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
    final Color foreground = active ? theme.link : scheme.mutedForeground;

    return AppPressable(
      onTap: onTap,
      label: destination.label,
      selected: active,
      excludeSemantics: true,
      builder: (BuildContext context, PressableState state) {
        return Container(
          constraints: const BoxConstraints(minHeight: 56),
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
              Icon(destination.icon, size: 19, color: foreground),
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
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(destination.label, maxLines: 1, softWrap: false),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

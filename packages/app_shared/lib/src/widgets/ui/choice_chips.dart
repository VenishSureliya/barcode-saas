import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import 'app_pressable.dart';

/// A row of choices where exactly one is current.
///
/// Filters, sorts and pickers use this tab-like control instead of buttons:
/// the current option is blue with a short underline and the rest are quiet
/// text. There is no border or fill to mistake them for an action, and every
/// target stays 48 px tall. The same control is used for a report period, a
/// ledger direction, an outlet filter and a form choice, so these decisions
/// look the same everywhere.
class ChoiceChips<T> extends StatelessWidget {
  const ChoiceChips({
    required this.values,
    required this.selected,
    required this.labelOf,
    required this.onChoose,
    this.enabled = true,
    super.key,
  });

  final List<T> values;
  final T selected;
  final String Function(T value) labelOf;
  final ValueChanged<T> onChoose;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: Space.xs,
      runSpacing: 0,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        for (final T value in values)
          _FilterTab(
            label: labelOf(value),
            selected: value == selected,
            enabled: enabled,
            onTap: () => onChoose(value),
          ),
      ],
    );
  }
}

/// One option in a filter strip: quiet text, blue underline when chosen.
class _FilterTab extends StatelessWidget {
  const _FilterTab({
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;

    return AppPressable(
      onTap: selected ? () {} : onTap,
      enabled: enabled,
      selected: selected,
      label: label,
      excludeSemantics: true,
      builder: (BuildContext context, PressableState state) {
        final Color foreground = !enabled
            ? scheme.mutedForeground
            : selected
            ? theme.link
            : state.hovered
            ? theme.fg
            : scheme.mutedForeground;
        final Color underline = selected
            ? scheme.primary
            : AppTheme.hidden(scheme.primary);

        return AnimatedContainer(
          duration: Motion.of(context, Motion.fast),
          curve: Motion.standard,
          constraints: const BoxConstraints(minHeight: AppTheme.controlHeight),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: Space.sm),
          decoration: ShapeDecoration(
            color: state.hovered && !selected
                ? scheme.accent
                : AppTheme.hidden(scheme.accent),
            shape: AppTheme.squircle(
              radius: BorderRadius.circular(AppTheme.corner),
              color: state.focused ? scheme.ring : AppTheme.hidden(scheme.ring),
              width: 2,
            ),
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: underline, width: 2)),
            ),
            child: Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.body.copyWith(
                  color: foreground,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// A named group of filter choices, so several strips stay readable on a page.
class FilterGroup extends StatelessWidget {
  const FilterGroup({required this.label, required this.child, super.key});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(label, style: theme.eyebrow),
        const SizedBox(height: Space.xxs),
        child,
      ],
    );
  }
}

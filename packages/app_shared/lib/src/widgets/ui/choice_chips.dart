import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import 'app_pressable.dart';

/// A row of choices where exactly one is current.
///
/// The shared segmented control: a quiet track with one filled blue pill for
/// the current option. It replaced the old underline tabs so the period,
/// outlet and direction pickers read as one system. A tight parent (a page
/// column, a card) stretches the up-to-four options evenly across the track;
/// a loose parent keeps the control as wide as its words. The visual track is
/// 40 px tall, but each option keeps a 48 px touch target, and the whole
/// control collapses to an instant swap under reduced motion.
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
    final ShadThemeData theme = ShadTheme.of(context);
    final bool largeText = MediaQuery.textScalerOf(context).scale(14) > 19;

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool tight =
            constraints.hasBoundedWidth &&
            constraints.minWidth >= constraints.maxWidth - 0.5;
        final bool fill = tight && values.length <= 4;
        final List<Widget> segments = <Widget>[
          for (final T value in values)
            _Segment(
              label: labelOf(value),
              selected: value == selected,
              enabled: enabled,
              stretch: fill,
              onTap: () => onChoose(value),
            ),
        ];

        final Widget content;
        if (fill) {
          content = Row(
            children: <Widget>[
              for (int i = 0; i < segments.length; i++) ...<Widget>[
                if (i > 0) const SizedBox(width: 2),
                Expanded(child: segments[i]),
              ],
            ],
          );
        } else {
          content = Wrap(
            spacing: 2,
            runSpacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: segments,
          );
        }

        // The pill and track are slimmer than the 48 px hit area: the track
        // hugs that center while the invisible top and bottom of each option
        // still catches a finger. Large text lets the track grow with words.
        return Stack(
          alignment: Alignment.center,
          children: <Widget>[
            Positioned.fill(
              top: largeText ? 0 : 4,
              bottom: largeText ? 0 : 4,
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  color: theme.quiet,
                  shape: AppTheme.squircle(
                    radius: BorderRadius.circular(999),
                    color: theme.colorScheme.border,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: content,
            ),
          ],
        );
      },
    );
  }
}

/// One option in the segmented track: a quiet word, or the filled brand pill
/// when chosen.
class _Segment extends StatelessWidget {
  const _Segment({
    required this.label,
    required this.selected,
    required this.enabled,
    required this.stretch,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool enabled;
  final bool stretch;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;
    final bool largeText = MediaQuery.textScalerOf(context).scale(14) > 19;

    return AppPressable(
      onTap: selected ? () {} : onTap,
      enabled: enabled,
      selected: selected,
      label: label,
      excludeSemantics: true,
      builder: (BuildContext context, PressableState state) {
        final bool hovered = enabled && state.hovered;
        // A selected pill that cannot be tapped (a locked outlet or a busy
        // form) keeps a quiet blue-tinted fill and a full-contrast muted label,
        // rather than white-ish text on a muted-foreground fill.
        final Color foreground = selected
            ? (enabled ? scheme.primaryForeground : scheme.mutedForeground)
            : hovered
            ? theme.fg
            : scheme.mutedForeground;
        // Rest and hover share the paper hue, so the hover fade only changes
        // alpha instead of passing through a dark blue-grey frame.
        final Color fill = selected
            ? (enabled ? scheme.primary : theme.wash)
            : hovered
            ? scheme.background.withValues(alpha: .72)
            : AppTheme.hidden(scheme.background);

        return ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppTheme.controlHeight),
          child: Align(
            alignment: Alignment.center,
            widthFactor: stretch ? null : 1,
            heightFactor: 1,
            child: AnimatedContainer(
              duration: Motion.of(context, Motion.fast),
              curve: Motion.standard,
              width: stretch ? double.infinity : null,
              constraints: BoxConstraints(
                minHeight: largeText ? AppTheme.controlHeight : 38,
              ),
              padding: EdgeInsets.symmetric(
                horizontal: Space.md,
                vertical: largeText ? Space.xs : 0,
              ),
              decoration: ShapeDecoration(
                color: fill,
                shape: AppTheme.squircle(
                  radius: BorderRadius.circular(999),
                  color: state.focused
                      ? scheme.ring
                      : AppTheme.hidden(scheme.ring),
                  width: 2,
                ),
              ),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Text(
                  label,
                  maxLines: largeText ? 2 : 1,
                  overflow: largeText
                      ? TextOverflow.visible
                      : TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: theme.body.copyWith(
                    color: foreground,
                    fontSize: 13.5,
                    fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
                  ),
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

import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import 'app_pressable.dart';

/// A full-width row that behaves like a button.
///
/// [ShadButton] lays its child out inside a `Row(mainAxisSize: min)`, so a child
/// that wants to fill the width - an expanded label, a price pushed to the edge
/// - is given unbounded width and asserts. List rows need exactly the opposite:
/// the label takes the slack and the trailing detail sits at the end. Building
/// that on [AppPressable] keeps the hover, keyboard and screen-reader behaviour
/// of the rest of the app.
class AppRowButton extends StatelessWidget {
  const AppRowButton({
    required this.onPressed,
    required this.child,
    this.selected = false,
    this.minHeight = 48,
    this.padding = const EdgeInsets.symmetric(
      horizontal: Space.sm,
      vertical: Space.sm,
    ),
    this.label,
    this.excludeSemantics = false,
    super.key,
  });

  /// Null disables the row: it stops responding to pointer and keyboard, and
  /// screen readers hear it as disabled.
  final VoidCallback? onPressed;
  final Widget child;

  /// Marks the current choice in a list of choices.
  final bool selected;
  final double minHeight;
  final EdgeInsetsGeometry padding;

  /// Screen-reader label. Omit when the child already reads well.
  final String? label;

  /// True when [label] fully replaces the child's text for screen readers.
  final bool excludeSemantics;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;

    return AppPressable(
      onTap: onPressed ?? () {},
      enabled: onPressed != null,
      label: label,
      excludeSemantics: excludeSemantics,
      selected: selected,
      builder: (BuildContext context, PressableState state) {
        final Color fill = selected
            ? scheme.accent
            : state.hovered
            ? scheme.muted
            : const Color(0x00000000);

        return AnimatedContainer(
          duration: Motion.of(context, Motion.fast),
          curve: Motion.standard,
          constraints: BoxConstraints(minHeight: minHeight),
          padding: padding,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: AppTheme.radius,
            border: Border.all(
              color: state.focused ? scheme.ring : const Color(0x00000000),
            ),
          ),
          child: child,
        );
      },
    );
  }
}

import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import '../../theme/motion.dart';

/// A compact page action shown as an icon, keeping the 48 px target.
///
/// The icon carries the action's name for a screen reader and a tooltip for a
/// pointer. A destructive action uses the destructive outline: red border and
/// red icon on the paper, never a filled red block that shouts across the page.
class AppIconAction extends StatelessWidget {
  const AppIconAction({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.showTooltip = true,
    this.destructive = false,
    this.primary = false,
    super.key,
  }) : assert(!(destructive && primary));

  /// The screen-reader name, for example "Edit Solstice Desk Lamp".
  final String label;

  final IconData icon;
  final VoidCallback? onPressed;

  /// Short pointer label; defaults to [label].
  final String? tooltip;

  /// Whether hovering or long-pressing opens the pointer tooltip. Stepper
  /// controls keep their screen-reader label but stay quiet on press.
  final bool showTooltip;

  final bool destructive;

  /// The one primary action on a page, drawn as a filled blue control.
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;
    final bool dark = theme.brightness == Brightness.dark;
    final Color borderColor = destructive
        ? theme.dangerText
        : dark
        ? scheme.input
        : scheme.border;
    final bool enabled = onPressed != null;

    final Widget action = Semantics(
      button: true,
      enabled: enabled,
      label: label,
      onTap: onPressed,
      excludeSemantics: true,
      child: primary
          ? ShadButton(
              width: AppTheme.controlHeight,
              height: AppTheme.controlHeight,
              padding: EdgeInsets.zero,
              enabled: enabled,
              onPressed: onPressed,
              child: Icon(icon, size: 18),
            )
          : ShadButton.outline(
              width: AppTheme.controlHeight,
              height: AppTheme.controlHeight,
              padding: EdgeInsets.zero,
              enabled: enabled,
              foregroundColor: destructive ? theme.dangerText : null,
              hoverForegroundColor: destructive ? theme.dangerText : null,
              decoration: AppTheme.controlDecoration(
                borderColor: borderColor,
                focusColor: scheme.ring,
                errorColor: scheme.destructive,
              ),
              onPressed: onPressed,
              child: Icon(icon, size: 18),
            ),
    );

    if (!showTooltip) return action;
    final bool reduced = Motion.reduced(context);
    return ShadTooltip(
      builder: (BuildContext context) => Text(tooltip ?? label),
      effects: reduced
          ? const <AnimateEffect<dynamic>>[]
          : const <AnimateEffect<dynamic>>[
              FadeEffect(duration: Motion.base, curve: Motion.standard),
            ],
      duration: Motion.of(context, Motion.base),
      reverseDuration: Motion.of(context, Motion.fast),
      child: action,
    );
  }
}

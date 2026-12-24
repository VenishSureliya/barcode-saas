import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import 'app_icon_action.dart';
import 'button_label.dart';

/// Tells page actions whether the page is in its compact action row.
class PageActionScope extends InheritedWidget {
  const PageActionScope({
    required this.compact,
    required super.child,
    super.key,
  });

  /// True on a phone or narrow window, where actions become icon controls.
  final bool compact;

  static bool compactOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PageActionScope>()?.compact ??
      false;

  @override
  bool updateShouldNotify(PageActionScope oldWidget) =>
      compact != oldWidget.compact;
}

/// One page-level action with both forms: a labelled button on a desk and a
/// compact 48 px icon control in the phone action row.
///
/// The label stays on the control for screen readers and the pointer tooltip;
/// only the drawn text is dropped when space is tight. A primary action keeps
/// its filled blue treatment, while a destructive action is a red outline and
/// red icon without a filled red block.
class PageAction extends StatelessWidget {
  const PageAction({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.enabled = true,
    this.primary = false,
    this.destructive = false,
    this.tooltip,
    this.semanticsLabel,
    super.key,
  }) : assert(!(primary && destructive));

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  /// Reflects the action's truth: false dims both forms and disables the tap.
  final bool enabled;

  final bool primary;
  final bool destructive;

  /// Short pointer label; defaults to [label].
  final String? tooltip;

  /// Full screen-reader name when [label] is a short desk button, such as
  /// "Remove" for a product whose name the icon must still announce.
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final bool active = enabled && onPressed != null;
    if (PageActionScope.compactOf(context)) {
      return AppIconAction(
        label: semanticsLabel ?? label,
        tooltip: tooltip ?? label,
        icon: icon,
        onPressed: active ? onPressed : null,
        primary: primary,
        destructive: destructive,
      );
    }

    final ShadThemeData theme = ShadTheme.of(context);
    if (destructive) {
      return ShadButton.outline(
        height: AppTheme.controlHeight,
        enabled: active,
        foregroundColor: theme.dangerText,
        hoverForegroundColor: theme.dangerText,
        leading: Icon(icon, size: 15, color: theme.dangerText),
        decoration: AppTheme.controlDecoration(
          borderColor: theme.dangerText,
          focusColor: theme.colorScheme.ring,
          errorColor: theme.colorScheme.destructive,
        ),
        onPressed: active ? onPressed : null,
        child: ButtonLabel(label),
      );
    }
    if (primary) {
      return ShadButton(
        height: AppTheme.controlHeight,
        enabled: active,
        leading: Icon(icon, size: 15),
        onPressed: active ? onPressed : null,
        child: ButtonLabel(label),
      );
    }
    return ShadButton.outline(
      height: AppTheme.controlHeight,
      enabled: active,
      leading: Icon(icon, size: 15),
      onPressed: active ? onPressed : null,
      child: ButtonLabel(label),
    );
  }
}

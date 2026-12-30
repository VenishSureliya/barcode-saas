import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import 'button_label.dart';

/// Tells page actions whether the page is in its compact action row.
class PageActionScope extends InheritedWidget {
  const PageActionScope({
    required this.compact,
    required super.child,
    super.key,
  });

  /// True on a phone or narrow window, where actions use the compact labelled
  /// button row.
  final bool compact;

  static bool compactOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PageActionScope>()?.compact ??
      false;

  @override
  bool updateShouldNotify(PageActionScope oldWidget) =>
      compact != oldWidget.compact;
}

/// One page-level action: a labelled button on a desk, and on a phone an
/// icon-plus-word button in the compact action row.
///
/// The visible word is kept at every width for older and low-literacy users;
/// the label can wrap and the target grows at 200 % text instead of turning
/// into an icon-only control. A primary action keeps its filled blue
/// treatment, while a destructive action is a red outline and red icon without
/// a filled red block.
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
      return _CompactPageAction(
        label: label,
        semanticsLabel: semanticsLabel ?? label,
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

/// The compact action: still a labelled 48 px button, with the icon beside its
/// word. ShadButton gets height 0 so a wrapped label can grow the button past
/// 48 px at 200 % text.
class _CompactPageAction extends StatelessWidget {
  const _CompactPageAction({
    required this.label,
    required this.semanticsLabel,
    required this.icon,
    required this.onPressed,
    required this.primary,
    required this.destructive,
  });

  final String label;
  final String semanticsLabel;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool primary;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final bool enabled = onPressed != null;
    final Widget child = Flexible(
      fit: FlexFit.loose,
      child: Text(label, textAlign: TextAlign.center, softWrap: true),
    );
    const EdgeInsets padding = EdgeInsets.symmetric(
      horizontal: Space.md,
      vertical: Space.sm,
    );
    final Widget button;
    if (primary) {
      button = ShadButton(
        height: 0,
        enabled: enabled,
        onPressed: onPressed,
        padding: padding,
        leading: Icon(icon, size: 15),
        child: child,
      );
    } else if (destructive) {
      button = ShadButton.outline(
        height: 0,
        enabled: enabled,
        foregroundColor: theme.dangerText,
        hoverForegroundColor: theme.dangerText,
        decoration: AppTheme.controlDecoration(
          borderColor: theme.dangerText,
          focusColor: theme.colorScheme.ring,
          errorColor: theme.colorScheme.destructive,
        ),
        padding: padding,
        leading: Icon(icon, size: 15, color: theme.dangerText),
        onPressed: onPressed,
        child: child,
      );
    } else {
      button = ShadButton.outline(
        height: 0,
        enabled: enabled,
        onPressed: onPressed,
        padding: padding,
        leading: Icon(icon, size: 15),
        child: child,
      );
    }
    return Semantics(
      button: true,
      enabled: enabled,
      label: semanticsLabel,
      onTap: onPressed,
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppTheme.controlHeight),
        child: button,
      ),
    );
  }
}

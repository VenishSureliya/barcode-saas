import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';

/// Which visual weight a [WrappingButton] draws.
enum AppButtonVariant { primary, outline, ghost }

/// A button whose label wraps and grows vertically at large text.
///
/// The shared [ButtonLabel] shrinks long words with a `FittedBox` to keep a
/// fixed 48 px button. Cart outcomes such as "Record sale · ₹1,000 udhaar" and
/// form actions must stay readable at 200 %, so this button lets the label wrap
/// onto as many lines as it needs and lets the button grow with it while
/// keeping a 48 px minimum target.
class WrappingButton extends StatelessWidget {
  const WrappingButton({
    required this.label,
    required this.onPressed,
    this.variant = AppButtonVariant.primary,
    this.enabled = true,
    this.leading,
    this.padding = const EdgeInsets.symmetric(
      horizontal: Space.lg,
      vertical: Space.sm,
    ),
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final bool enabled;
  final Widget? leading;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    // A zero height lets ShadButton grow with a wrapped two- or three-line
    // label at any text size; the ConstrainedBox below keeps the 48 px minimum
    // target when the label fits on one line.
    final Widget child = Flexible(
      fit: FlexFit.loose,
      child: Text(label, textAlign: TextAlign.center, softWrap: true),
    );
    final VoidCallback? action = enabled ? onPressed : null;
    final Widget button = switch (variant) {
      AppButtonVariant.primary => ShadButton(
        height: 0,
        enabled: enabled,
        onPressed: action,
        padding: padding,
        leading: leading,
        child: child,
      ),
      AppButtonVariant.outline => ShadButton.outline(
        height: 0,
        enabled: enabled,
        onPressed: action,
        padding: padding,
        leading: leading,
        child: child,
      ),
      AppButtonVariant.ghost => ShadButton.ghost(
        height: 0,
        enabled: enabled,
        onPressed: action,
        padding: padding,
        leading: leading,
        child: child,
      ),
    };
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppTheme.controlHeight),
      child: button,
    );
  }
}

import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';

/// The status a bill should show, with cancellation always winning over the
/// stored payment status.
BillPaymentStatus billStatusOf({
  required bool cancelled,
  required BillPaymentStatus status,
}) => cancelled ? BillPaymentStatus.cancelled : status;

/// A bill's status as a word plus an icon, never colour alone.
///
/// Paid is neutral, pending and partially paid sit in the pale blue wash with
/// readable link-coloured text, and cancelled is red with a ban icon. The
/// surface colours come from the theme so both light and dark clear AA.
class BillStatusAtom extends StatelessWidget {
  const BillStatusAtom({
    required this.status,
    this.emphasised = false,
    super.key,
  });

  final BillPaymentStatus status;

  /// Slightly larger type for the bill page's lead atom.
  final bool emphasised;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;
    final bool dark = theme.brightness == Brightness.dark;

    final ({IconData icon, Color foreground, Color fill, Color border}) style =
        switch (status) {
          BillPaymentStatus.paid => (
            icon: LucideIcons.circleCheck,
            foreground: scheme.mutedForeground,
            fill: theme.quiet,
            border: scheme.border,
          ),
          BillPaymentStatus.pending => (
            icon: LucideIcons.clock,
            foreground: theme.link,
            fill: theme.wash,
            border: theme.link.withValues(alpha: dark ? .38 : .22),
          ),
          BillPaymentStatus.partiallyPaid => (
            icon: LucideIcons.circleDollarSign,
            foreground: theme.link,
            fill: theme.wash,
            border: theme.link.withValues(alpha: dark ? .38 : .22),
          ),
          BillPaymentStatus.cancelled => (
            icon: LucideIcons.ban,
            foreground: theme.dangerText,
            fill: AppTheme.hidden(scheme.destructive),
            border: theme.dangerText.withValues(alpha: dark ? .55 : .4),
          ),
        };

    return Semantics(
      container: true,
      label: 'Status: ${status.label}',
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: AppTheme.surface(
          color: style.fill,
          borderColor: style.border,
          radius: BorderRadius.circular(999),
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: Space.sm,
            vertical: emphasised ? Space.xs : 3,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                style.icon,
                size: emphasised ? 15 : 13,
                color: style.foreground,
              ),
              const SizedBox(width: Space.xs),
              Flexible(
                child: Text(
                  status.label,
                  softWrap: true,
                  style: theme.tiny.copyWith(
                    color: style.foreground,
                    fontSize: emphasised ? 13.5 : 12.5,
                    height: 1.2,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

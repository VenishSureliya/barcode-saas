import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';

/// One small labelled figure inside a finance row: `Total` over `₹4,000`.
///
/// Keeping the label above its own value lets every row wrap figure by figure
/// on a narrow phone or at 200 % text without squeezing a column off the edge.
class FinanceFigure extends StatelessWidget {
  const FinanceFigure({
    required this.label,
    required this.value,
    this.emphasize = false,
    this.alert = false,
    super.key,
  });

  final String label;
  final String value;
  final bool emphasize;
  final bool alert;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final Color color = alert ? theme.dangerText : theme.fg;
    return Semantics(
      container: true,
      label: '$label, $value',
      child: ExcludeSemantics(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              label,
              style: theme.tiny.copyWith(
                color: alert ? theme.dangerText : null,
                fontWeight: emphasize ? FontWeight.w600 : null,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              value,
              style: (emphasize ? theme.figure : theme.body).copyWith(
                color: color,
                fontWeight: emphasize ? FontWeight.w600 : FontWeight.w500,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A state word such as `Pending`, `Approved` or `Overdue`. The word is always
/// present so colour is never the only signal.
class FinanceStatusWord extends StatelessWidget {
  const FinanceStatusWord({
    required this.label,
    this.alert = false,
    this.icon,
    super.key,
  });

  final String label;
  final bool alert;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final Color color = alert ? theme.dangerText : theme.fg;
    final Widget word = Text(
      label,
      style: theme.tiny.copyWith(color: color, fontWeight: FontWeight.w600),
    );
    if (icon == null) return word;
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        Icon(icon, size: 14, color: color),
        const SizedBox(width: Space.xs),
        Flexible(child: word),
      ],
    );
  }
}

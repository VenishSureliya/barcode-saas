import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';

/// One figure in a borderless metric grid.
///
/// A label, the number and its memo are separated by space rather than wrapped
/// in another card or led by a rule, so a page can show its headline numbers
/// without turning into a wall of boxes. Tone is carried by type: an alert
/// figure turns its label, value and memo red, and the lead figure names itself
/// in blue. The whole figure is one semantics sentence.
class MetricFigure extends StatelessWidget {
  const MetricFigure({
    required this.label,
    required this.value,
    required this.memo,
    this.alert = false,
    this.lead = false,
    this.prominent = false,
    super.key,
  });

  final String label;
  final String value;
  final String memo;

  /// A number that means something is wrong; label, value and memo turn red.
  final bool alert;

  /// Marks the one leading figure with a blue label.
  final bool lead;

  /// A larger figure for a detail page's headline numbers.
  final bool prominent;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final TextStyle labelStyle = theme.eyebrow.copyWith(
      color: alert
          ? theme.dangerText
          : lead
          ? theme.link
          : null,
      fontWeight: alert || lead ? FontWeight.w600 : null,
    );
    final TextStyle valueStyle = prominent
        ? theme.metric.copyWith(
            fontSize: 26,
            fontWeight: FontWeight.w400,
            color: alert ? theme.dangerText : theme.fg,
          )
        : theme.figure.copyWith(
            fontSize: 19,
            fontWeight: FontWeight.w500,
            color: alert ? theme.dangerText : theme.fg,
          );

    return Semantics(
      container: true,
      label: '$label, $value, $memo',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(label, style: labelStyle, maxLines: 2),
            const SizedBox(height: Space.xs + 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value, maxLines: 1, style: valueStyle),
            ),
            const SizedBox(height: Space.xs),
            Text(
              memo,
              style: alert
                  ? theme.tiny.copyWith(color: theme.dangerText)
                  : theme.tiny,
            ),
          ],
        ),
      ),
    );
  }
}

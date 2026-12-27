import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';

/// One field, named the way a shopkeeper reads it.
///
/// The label sits above the control and stays there while something is typed.
/// A placeholder alone is the usual mistake: it disappears exactly when the
/// person needs the name most, and a 55-year-old filling in forty products
/// should never have to remember what the fourth box was for.
///
/// The control itself names itself to a screen reader in almost every case
/// ([AppTextField], [ChoiceField], a row of choices), so the visible label is
/// left out of the semantics tree by default. Keeping both would make a screen
/// reader read the same word twice: once as a loose label and again on the
/// control. A group whose child controls carry only their option text - such as
/// [StockByOutlet] - can pass `excludeLabelSemantics: false` so the label stays
/// as its heading.
class AppField extends StatelessWidget {
  const AppField({
    required this.label,
    required this.child,
    this.hint,
    this.error,
    this.excludeLabelSemantics = true,
    super.key,
  });

  /// What the box wants, in the words the shop uses: "Selling price".
  final String label;

  final Widget child;

  /// One short line under the control: an example, or what happens next.
  final String? hint;

  /// What is wrong with the value, shown directly under the control and
  /// announced when it appears. Null while the value is accepted.
  final String? error;

  /// Whether the visible label is hidden from screen readers because the
  /// control already carries the same name.
  final bool excludeLabelSemantics;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final Widget visibleLabel = Text(label, style: theme.bodyStrong);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (excludeLabelSemantics)
          ExcludeSemantics(child: visibleLabel)
        else
          visibleLabel,
        const SizedBox(height: Space.sm),
        child,
        if (hint case final String hint) ...<Widget>[
          const SizedBox(height: Space.xs),
          Text(hint, style: theme.tiny),
        ],
        if (error case final String error) ...<Widget>[
          const SizedBox(height: Space.xs),
          Semantics(
            liveRegion: true,
            child: Text(
              error,
              style: theme.body.copyWith(color: theme.dangerText),
            ),
          ),
        ],
      ],
    );
  }
}

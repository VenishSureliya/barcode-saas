import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';

/// One field, named the way a shopkeeper reads it.
///
/// The label sits above the control and stays there while something is typed.
/// A placeholder alone is the usual mistake: it disappears exactly when the
/// person needs the name most, and a 55-year-old filling in forty products
/// should never have to remember what the fourth box was for.
class AppField extends StatelessWidget {
  const AppField({
    required this.label,
    required this.child,
    this.hint,
    super.key,
  });

  /// What the box wants, in the words the shop uses: "Selling price".
  final String label;

  final Widget child;

  /// One short line under the control: an example, or what happens next.
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(label, style: theme.bodyStrong),
        const SizedBox(height: Space.sm),
        child,
        if (hint case final String hint) ...<Widget>[
          const SizedBox(height: Space.xs),
          Text(hint, style: theme.tiny),
        ],
      ],
    );
  }
}

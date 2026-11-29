import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// The dialog close control, used by every dialog in the app.
///
/// shadcn's default is a 20 px icon with no accessibility name: too small for a
/// thumb on a phone, and announced as "button" alone. This keeps the same look
/// with a 48 px target and a spoken name.
class DialogCloseButton extends StatelessWidget {
  const DialogCloseButton({super.key});

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return MergeSemantics(
      child: Semantics(
        label: 'Close',
        child: ShadIconButton.ghost(
          width: 48,
          height: 48,
          icon: Icon(
            LucideIcons.x,
            size: 18,
            color: theme.colorScheme.mutedForeground,
          ),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
    );
  }
}

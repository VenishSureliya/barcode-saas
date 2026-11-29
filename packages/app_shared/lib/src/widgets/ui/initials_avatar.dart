import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';

/// A letter avatar with one shape and one type scale everywhere.
///
/// The avatar is decorative: the name is always adjacent in the layout, so it
/// is excluded from the accessibility tree instead of being read twice.
class InitialsAvatar extends StatelessWidget {
  const InitialsAvatar({required this.initials, this.size = 32, super.key});

  final String initials;
  final double size;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return ExcludeSemantics(
      child: ShadAvatar(
        null,
        size: Size.square(size),
        placeholder: Text(
          initials,
          style: theme.tiny.copyWith(
            color: theme.colorScheme.secondaryForeground,
            fontSize: size * 0.37,
            fontWeight: FontWeight.w600,
            height: 1,
          ),
        ),
      ),
    );
  }
}

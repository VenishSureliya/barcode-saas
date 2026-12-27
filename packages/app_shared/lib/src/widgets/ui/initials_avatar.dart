import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';

/// A letter avatar: a tinted squircle with the person's initials.
///
/// The avatar is decorative: the person's full name is carried by the row's
/// accessible label, context or a tooltip on the avatar, so the initials are
/// excluded from the accessibility tree instead of being read twice.
class InitialsAvatar extends StatelessWidget {
  const InitialsAvatar({required this.initials, this.size = 32, super.key});

  final String initials;
  final double size;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;

    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: ShapeDecoration(
          color: scheme.secondary,
          shape: AppTheme.squircle(
            radius: BorderRadius.all(Radius.circular(size * 0.34)),
          ),
        ),
        child: Text(
          initials,
          style: theme.tiny.copyWith(
            color: scheme.secondaryForeground,
            fontSize: size * 0.36,
            fontWeight: FontWeight.w500,
            height: 1,
          ),
        ),
      ),
    );
  }
}

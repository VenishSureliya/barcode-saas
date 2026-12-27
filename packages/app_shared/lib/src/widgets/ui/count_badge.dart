import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';

/// The small blue count pill used on the cart and Manage icons.
///
/// It sits above its icon like the unread chip on a messaging app: a filled
/// blue pill with a paper-coloured cut so it stays legible over both themes.
class CountBadge extends StatelessWidget {
  const CountBadge({required this.text, super.key});

  final String text;

  /// Shortens a count so a tab badge never grows wider than its icon.
  static String format(int count, {int cap = 9}) {
    if (count <= 0) return '';
    return count > cap ? '$cap+' : '$count';
  }

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;

    return Container(
      constraints: const BoxConstraints(minWidth: 17, minHeight: 17),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: ShapeDecoration(
        color: scheme.primary,
        shape: AppTheme.squircle(
          radius: BorderRadius.circular(999),
          color: scheme.background,
          width: 1.5,
        ),
      ),
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: Text(
          text,
          style: theme.tiny.copyWith(
            fontSize: 9.5,
            height: 1,
            fontWeight: FontWeight.w600,
            color: scheme.primaryForeground,
          ),
        ),
      ),
    );
  }
}

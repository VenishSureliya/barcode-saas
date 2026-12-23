import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import 'app_pressable.dart';

/// A checkbox with its words beside it, and the whole row as the target.
///
/// A 20 px box is the wrong thing to ask a thumb to find. The row is 48 px
/// tall, the text can be tapped too, and the screen reader hears one control
/// with a name and a checked state rather than an unlabelled box.
class AppCheckRow extends StatelessWidget {
  const AppCheckRow({
    required this.value,
    required this.onChanged,
    required this.label,
    this.hint,
    this.enabled = true,
    super.key,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final String label;
  final String? hint;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return MergeSemantics(
      child: Semantics(
        checked: value,
        child: AppPressable(
          onTap: () => onChanged(!value),
          enabled: enabled,
          label: label,
          excludeSemantics: true,
          builder: (BuildContext context, PressableState state) {
            return Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.symmetric(vertical: Space.xs),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  // The row owns the tap; the box only paints the state.
                  IgnorePointer(
                    child: ShadCheckbox(
                      value: value,
                      duration: Motion.of(context, Motion.fast),
                      onChanged: enabled ? (_) {} : null,
                    ),
                  ),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          label,
                          style: enabled
                              ? theme.body
                              : theme.body.copyWith(
                                  color: theme.colorScheme.mutedForeground,
                                ),
                        ),
                        if (hint case final String hint)
                          Text(hint, style: theme.tiny),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

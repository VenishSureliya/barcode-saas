import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import '../ui/app_field.dart';
import '../ui/button_label.dart';

/// Pick the outlet a stock figure belongs to.
///
/// Stock is counted outlet by outlet, so a quantity without a place is
/// meaningless. Both the product form and the stock form ask the same question
/// with the same control, and one outlet is chosen for you because there is
/// nothing to choose.
class OutletChoice extends StatelessWidget {
  const OutletChoice({
    required this.outlets,
    required this.selectedId,
    required this.onSelected,
    this.label = 'At',
    this.hint,
    this.enabled = true,
    super.key,
  });

  final List<Outlet> outlets;
  final String? selectedId;
  final ValueChanged<String> onSelected;
  final String label;
  final String? hint;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return AppField(
      label: label,
      hint: hint,
      child: outlets.isEmpty
          ? Text(
              'Open an outlet before recording stock: stock belongs to a shop.',
              style: theme.muted,
            )
          : Wrap(
              spacing: Space.sm,
              runSpacing: Space.sm,
              children: <Widget>[
                for (final Outlet outlet in outlets)
                  outlet.id == selectedId
                      ? Semantics(
                          button: true,
                          selected: true,
                          label: '${outlet.name}, chosen',
                          child: ShadButton.secondary(
                            height: AppTheme.controlHeight,
                            enabled: enabled,
                            onPressed: enabled ? () {} : null,
                            child: ButtonLabel(outlet.name),
                          ),
                        )
                      : ShadButton.outline(
                          height: AppTheme.controlHeight,
                          enabled: enabled,
                          onPressed: enabled
                              ? () => onSelected(outlet.id)
                              : null,
                          child: ButtonLabel(outlet.name),
                        ),
              ],
            ),
    );
  }
}

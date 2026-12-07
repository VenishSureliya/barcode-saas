import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import 'button_label.dart';

/// A row of choices where exactly one is current.
///
/// The same control is used for a report period, a ledger direction and an
/// outlet filter, so the selected chip looks the same everywhere and the tap
/// target stays 48 px. The current chip is a filled button that does nothing
/// when pressed; the others are outlines that choose.
class ChoiceChips<T> extends StatelessWidget {
  const ChoiceChips({
    required this.values,
    required this.selected,
    required this.labelOf,
    required this.onChoose,
    super.key,
  });

  final List<T> values;
  final T selected;
  final String Function(T value) labelOf;
  final ValueChanged<T> onChoose;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: Space.sm,
      runSpacing: Space.sm,
      children: <Widget>[
        for (final T value in values)
          if (value == selected)
            Semantics(
              selected: true,
              child: ShadButton(
                height: 48,
                onPressed: () {},
                child: ButtonLabel(labelOf(value)),
              ),
            )
          else
            ShadButton.outline(
              height: 48,
              onPressed: () => onChoose(value),
              child: ButtonLabel(labelOf(value)),
            ),
      ],
    );
  }
}

import 'package:app_core/app_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import 'app_field.dart';
import 'field_semantics.dart';

/// The minus, the number and the plus, without a label above them.
///
/// [QtyStepper] puts these under a label. A list of counts - one per shop -
/// uses them bare, because each row's own text already says which place the
/// number belongs to.
class StepperControls extends StatelessWidget {
  const StepperControls({
    required this.controller,
    required this.label,
    this.unit,
    this.step = 1,
    this.min = 0,
    this.enabled = true,
    super.key,
  });

  final TextEditingController controller;

  /// What a screen reader calls the controls, for example "Opening stock at
  /// Main Road". The visible label is the caller's job.
  final String label;

  /// The unit printed after the buttons: "pc", "kg". Null hides it.
  final String? unit;

  final double step;
  final double min;
  final bool enabled;

  double get _value => double.tryParse(controller.text.trim()) ?? 0;

  void _set(double next) {
    final double value = next < min ? min : next;
    final String text = formatQty(value);
    controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    // The buttons read the number from the controller, so a step has to redraw
    // them; without this, two quick taps both add one to the same old value.
    return ListenableBuilder(
      listenable: controller,
      builder: (BuildContext context, Widget? child) {
        final double value = _value;
        final bool canStepDown = enabled && value > min;

        return Row(
          children: <Widget>[
            Semantics(
              button: true,
              label: 'One less $label',
              onTap: canStepDown ? () => _set(_value - step) : null,
              excludeSemantics: true,
              child: ShadIconButton.outline(
                width: 48,
                height: 48,
                iconSize: 18,
                onPressed: canStepDown ? () => _set(_value - step) : null,
                icon: const Icon(LucideIcons.minus),
              ),
            ),
            const SizedBox(width: Space.sm),
            Expanded(
              child: FieldSemantics(
                label: unit == null ? label : '$label in $unit',
                child: ShadInput(
                  controller: controller,
                  // The number sits where every other field's text begins.
                  textAlign: TextAlign.start,
                  padding: const EdgeInsets.symmetric(
                    horizontal: Space.md,
                    vertical: Space.md,
                  ),
                  enabled: enabled,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: <TextInputFormatter>[
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                  ],
                ),
              ),
            ),
            const SizedBox(width: Space.sm),
            Semantics(
              button: true,
              label: 'One more $label',
              onTap: enabled ? () => _set(_value + step) : null,
              excludeSemantics: true,
              child: ShadIconButton.outline(
                width: 48,
                height: 48,
                iconSize: 18,
                onPressed: enabled ? () => _set(_value + step) : null,
                icon: const Icon(LucideIcons.plus),
              ),
            ),
            if (unit case final String unit) ...<Widget>[
              const SizedBox(width: Space.sm),
              SizedBox(
                width: 32,
                child: Text(unit, style: theme.body, maxLines: 1),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// A number with a button either side, under its own label.
///
/// Typing "4" is fine until the count is 400 and someone wants 401. The buttons
/// are the answer to "one more", and they are what makes the count feel like a
/// shelf rather than a database column. They never take the number below zero,
/// because a negative opening count is not a fact.
class QtyStepper extends StatelessWidget {
  const QtyStepper({
    required this.controller,
    required this.label,
    this.hint,
    this.unit,
    this.step = 1,
    this.min = 0,
    this.enabled = true,
    super.key,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;

  /// The unit printed beside the number: "pc", "kg". Null hides it.
  final String? unit;

  final double step;
  final double min;
  final bool enabled;

  @override
  Widget build(BuildContext context) => AppField(
    label: label,
    hint: hint,
    child: StepperControls(
      controller: controller,
      label: label,
      unit: unit,
      step: step,
      min: min,
      enabled: enabled,
    ),
  );
}

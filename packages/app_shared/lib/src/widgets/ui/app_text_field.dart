import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'app_field.dart';
import 'field_semantics.dart';

/// A text box with a name above it and an example inside it.
///
/// The label never disappears, the placeholder only ever holds an example, and
/// the two are merged into one screen-reader announcement. Every text field in
/// the app should be built from this rather than from a bare [ShadInput],
/// because "text box" with no name is what a shopkeeper hears otherwise.
class AppTextField extends StatelessWidget {
  const AppTextField({
    required this.label,
    required this.controller,
    this.hint,
    this.placeholder,
    this.prefix,
    this.enabled = true,
    this.autofocus = false,
    this.keyboardType,
    this.inputFormatters,
    this.onChanged,
    this.onSubmitted,
    super.key,
  });

  final String label;
  final TextEditingController controller;
  final String? hint;

  /// An example of a real answer: "e.g. Surf Excel 1 kg".
  final String? placeholder;

  /// A fixed mark inside the box, such as "₹".
  final String? prefix;

  final bool enabled;
  final bool autofocus;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    return AppField(
      label: label,
      hint: hint,
      child: FieldSemantics(
        label: label,
        child: ShadInput(
          controller: controller,
          enabled: enabled,
          autofocus: autofocus,
          keyboardType: keyboardType,
          inputFormatters: inputFormatters,
          onChanged: onChanged,
          onSubmitted: onSubmitted,
          leading: prefix == null ? null : Text(prefix!),
          placeholder: placeholder == null ? null : Text(placeholder!),
        ),
      ),
    );
  }
}

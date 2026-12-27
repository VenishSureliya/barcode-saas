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
    this.error,
    this.semanticsLabel,
    this.placeholder,
    this.prefix,
    this.enabled = true,
    this.autofocus = false,
    this.focusNode,
    this.keyboardType,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.obscureText = false,
    this.autocorrect = true,
    this.autofillHints,
    this.inputFormatters,
    this.onChanged,
    this.onSubmitted,
    super.key,
  });

  final String label;
  final TextEditingController controller;
  final String? hint;

  /// What is wrong with the value, shown under the field and announced.
  final String? error;

  /// The name a screen reader speaks when it needs more than the short visible
  /// label, for example "Quantity in kg" under the label "Quantity".
  final String? semanticsLabel;

  /// An example of a real answer: "e.g. Surf Excel 1 kg".
  final String? placeholder;

  /// A fixed mark inside the box, such as "₹".
  final String? prefix;

  final bool enabled;
  final bool autofocus;
  final FocusNode? focusNode;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final bool obscureText;
  final bool autocorrect;
  final List<String>? autofillHints;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    return AppField(
      label: label,
      hint: hint,
      error: error,
      child: FieldSemantics(
        label: semanticsLabel ?? label,
        child: ShadInput(
          controller: controller,
          focusNode: focusNode,
          enabled: enabled,
          autofocus: autofocus,
          keyboardType: keyboardType,
          textInputAction: textInputAction,
          textCapitalization: textCapitalization,
          obscureText: obscureText,
          autocorrect: autocorrect,
          autofillHints: autofillHints ?? const <String>[],
          inputFormatters: inputFormatters,
          onChanged: onChanged,
          onSubmitted: onSubmitted,
          decoration: error == null
              ? null
              : const ShadDecoration(hasError: true),
          leading: prefix == null ? null : Text(prefix!),
          placeholder: placeholder == null
              ? null
              : ExcludeSemantics(child: Text(placeholder!)),
        ),
      ),
    );
  }
}

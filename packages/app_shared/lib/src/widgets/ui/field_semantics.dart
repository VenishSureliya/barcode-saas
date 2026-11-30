import 'package:flutter/widgets.dart';

/// Gives a text field the name a screen reader should speak.
///
/// `ShadInput` has no label parameter: it draws a placeholder inside an
/// `EditableText`, and the visual label above the field is a separate `Text`.
/// A screen-reader user therefore lands on an unnamed "text box", and once the
/// placeholder disappears behind typed text even the hint is gone. Merging the
/// label into the field's own node fixes both, without changing what is drawn.
class FieldSemantics extends StatelessWidget {
  const FieldSemantics({required this.label, required this.child, super.key});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Semantics(label: label, child: child),
    );
  }
}
